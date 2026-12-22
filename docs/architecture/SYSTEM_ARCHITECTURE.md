# System Architecture — METROPO

Status: describes the system as built (Phases 0-15). Changes are recorded in the ADRs.

## 1. Overview
A **modular monolith**: one repository, one deployable "application" composed of two runtimes — Godot (simulation and visualisation) and Python (AI) — with a narrow, explicit interface between them.

```mermaid
flowchart LR
  subgraph G[Godot 4]
    TS[Traffic simulation core]
    VIS[3D visualisation and cameras]
    TS --> VIS
  end
  IF{{Simulation interface\nspec in interfaces/}}
  subgraph P[Python AI backend]
    ENV[RL environment]
    AG[Agents / controllers]
    TR[Training]
    EV[Evaluation and experiment records]
    ENV --- AG
    TR --> AG
    TR --> ENV
    EV --> ENV
  end
  TS <--> IF <--> ENV
```

## 2. Components and responsibilities
| Component | Location | Responsibility | Must not |
|---|---|---|---|
| Traffic simulation core | `godot/scripts/{network,city,simulation,control,rl}` | Road network, vehicles, signals, controllers, time stepping, metrics | Depend on cameras/meshes |
| Visualisation | `godot/scripts/{visual,camera}`, `godot/assets/shaders` | Draw state, cameras ([VISUALS.md](VISUALS.md)) | Alter simulation state |
| App shell | `godot/scripts/{app,ui}`, `configs/app` | Startup screen, session, HUD, live controls (ADR-0018) | Contain traffic or learning logic |
| Simulation interface | `interfaces/` | Specify messages: reset, step, observe, apply action, metrics | Contain logic |
| RL environment | `python/metropo/env.py` | Gym-style wrapper: observation, action, reward definitions | Contain learning code |
| Agents | `python/metropo/{ppo,mappo}.py` | Policy and value networks, update rules (the baselines run inside Godot) | Talk to Godot directly |
| Training | `python/metropo/train*.py`, `city_rollout.py` | PPO loop, rollouts, checkpoints | Require rendering |
| Evaluation | `python/metropo/evaluate*.py`, `experiments` | Scenario runs, metrics, comparison, records | Change training code |

## 3. Separation of concerns
- Simulation correctness is independent of rendering and of AI.
- The RL environment owns *what the agent sees and is rewarded for*; the simulator owns *what physically happens*.
- Agents only know the environment API.
- Reward/observation design changes never require simulator changes unless new metrics are exposed.

## 4. Data flow (one control step)
1. Python sends `action` (e.g. requested signal phase per intersection).
2. Godot advances the simulation N fixed time steps.
3. Godot returns observation inputs (queue lengths, speeds, current phase, time) and metrics.
4. The RL environment converts these to observation, reward, `done`.
5. The agent selects the next action.
Rendering (if enabled) happens in Godot independently of this loop.

## 5. Godot–Python communication
Loopback TCP with one JSON message per line, synchronous (ADR-0011). The message format is specified in [interfaces/README.md](../../interfaces/README.md). Trained policies reach the app as exported JSON weight files, so watching an agent needs no Python process.

## 6. Simulation and AI boundaries
The simulator is authoritative for state. Python never mutates vehicles directly; it only issues control actions (signal phases). The simulator must remain usable without Python (baseline controllers can run inside Godot or via the interface).

## 7. Modes
- **Visual mode**: rendering on, real-time-ish pacing, camera controls, decision overlay. Used for demos and inspection. Can run a trained agent.
- **Headless mode**: no rendering, no real-time pacing, as fast as the CPU allows, used for training and evaluation. Same simulation code path as visual mode, so results transfer.
- Training and visualisation are separate processes/modes; a trained model is a file loaded later by visual mode.

## 8. Expected failure points
- Simulation non-determinism (frame-rate-dependent physics, unseeded RNG) → fixed time step, seeded RNG, determinism tests.
- Interface desynchronisation or stalls (one side waits forever) → timeouts, explicit handshake and versioned messages.
- Overhead of crossing the interface per step dominating training speed → measure; batch multiple sim ticks per action.
- Vehicle gridlock/teleporting/collisions from model edge cases → invariants checked in tests and debug asserts.
- Reward hacking or degenerate policies → compare to baselines, inspect behaviour visually.
- Memory/CPU pressure from running Godot editor, training and other apps together → one training process, headless mode, profiling.
- Windows/Godot/Python version drift → record versions per experiment.

## 9. Trade-offs
- Custom simulator: full control and visuals, but vehicle-dynamics correctness is our burden (vs. mature SUMO). See ADR-0001.
- Two runtimes: best tool for each job, but an interface to build and maintain. See ADR-0002, ADR-0005.
- Monolith: simple to develop/debug; modules must be disciplined to avoid coupling. See ADR-0004.
- Deferring multi-agent work: slower to headline features, much lower debugging risk. See ADR-0006.
