# System architecture guide

How the parts fit together and why they were separated this way. The compact specification is [SYSTEM_ARCHITECTURE](../architecture/SYSTEM_ARCHITECTURE.md); the reasons for each choice are recorded in the [decision records](../decisions/README.md) (ADRs, "architecture decision records": one page per decision with alternatives and consequences).

## 1. The big picture
```mermaid
flowchart TB
  subgraph G["Godot 4.8, GDScript"]
    CFG[configs: networks, demand, vehicles] --> SIM
    CTL["Controllers<br/>fixed-time, actuated, learned"] -->|which phase| SIM["Traffic engine<br/>TrafficSim, 0.1 s steps"]
    SIM -->|read only| VIEW["3D city, vehicles, HUD, cameras"]
    SIM <--> ENVG["RL environment<br/>observation, reward, metrics"]
    ENVG <--> SRV["rl_server<br/>TCP, JSON lines"]
  end
  subgraph P["Python 3.11, PyTorch"]
    CL[client] <--> ENVP["environment<br/>reset / step"]
    ENVP <--> TRAIN["training<br/>PPO, independent PPO, MAPPO"]
    ENVP <--> EVAL[evaluation]
    EVAL --> STAT[statistics and figures]
  end
  SRV <-->|127.0.0.1| CL
  TRAIN -->|weights as JSON| POL[policy files]
  POL --> CTL
```

The project is a **modular monolith**: one repository and one application, divided into modules with strict borders. The alternative, separate services, would have added start-up order, deployment and network failures to a project run by one person on one laptop.

## 2. Why these technologies
| Choice | Why | Price paid |
|---|---|---|
| **Godot 4** for simulation and 3D ([ADR-0001](../decisions/0001-use-godot-for-simulation.md)) | Free, light, runs with or without a window, so *one* engine serves both viewing and training | No ready-made traffic model; correctness had to be built and tested. The established simulator SUMO was ruled out because the aim was to build one |
| **GDScript** | Godot's own language, no build step; typed code was fast enough (measured below) | Slower than C++ or C# |
| **Python** for learning ([ADR-0002](../decisions/0002-python-pytorch-for-ai.md)) | Numerical and statistical tools live there | Two languages, therefore an interface |
| **PyTorch** | Calculates gradients automatically; the algorithm stays readable | Large installation (CPU version used) |
| **NumPy only for playing episodes** | A 64-unit network is so small that calling PyTorch for one decision costs more than the calculation | Two implementations of the same network, kept equal by tests |

**Why no graphics card for training?** The networks have about 12,500 weights. Nearly all training time is spent simulating traffic, which runs on the processor. The GPU is used only to draw the city.

## 3. The most important rule: the engine knows nothing about graphics
`TrafficSim` is a plain object. It has no scene nodes, no camera and no drawing code; the views *read* it and never write to it. Three things follow:

1. **Speed.** Training runs without a window. On one junction, 3600 simulated seconds took 7.1 s, about 500 times real time.
2. **Trust.** What you see in the 3D city is what the agents are trained and tested on. A test runs the engine once plain and once with views, cameras and irregular frame times, and both must end in the same state.
3. **Testability.** Rules can be tested in milliseconds without a screen.

| | Visual mode | Headless mode |
|---|---|---|
| Purpose | Watch, demonstrate, inspect | Train, evaluate, test |
| Who asks for the next step | `CityRunner`, matched to real time (0.5x to 8x) | Python, as fast as possible |
| Learned policy runs in | GDScript, from an exported file | Python |
| Engine code | the same | the same |

## 4. How Python and Godot talk
Python starts Godot as a separate program, picks a free port and connects over **TCP** on `127.0.0.1`, an address that never leaves the computer. TCP is the standard way for two programs to exchange a reliable stream of bytes. Every message is one line of **JSON** (text such as `{"cmd":"step"}`), a format called JSON Lines. Specification: [interfaces/README](../../interfaces/README.md).

```mermaid
sequenceDiagram
  participant T as Training (Python)
  participant S as rl_server (Godot)
  participant E as Traffic engine
  T->>S: hello
  S-->>T: protocol 1, observation and action sizes
  T->>S: reset, seed 7, medium_balanced
  S-->>T: first observations
  loop 360 decisions of 5 s
    T->>S: step, actions I0:0, I1:1, I2:0, I3:2
    S->>E: 50 steps of 0.1 s
    E-->>S: vehicles, queues, signals
    S-->>T: observations, rewards, truncated, info
  end
  T->>S: close
```

**Why strictly question and answer (lock-step)?** The simulation moves only while a `step` request is being handled. A slow learner can therefore never miss traffic, and the same seed with the same actions always gives the same answers.

**Why text and not something faster?** A trivial round trip takes 1.5 to 2 ms, and there are only 360 per episode. Being able to read the messages while debugging was worth more ([ADR-0011](../decisions/0011-godot-python-transport.md)).

**What if something breaks?** Errors come back as `{"ok": false, "error": "..."}`. The server accepts one client, and stops by itself when the client leaves or is silent for 120 s, so no forgotten processes remain. A different protocol version makes the client fail at once.

## 5. The way of an observation, and back
1. The engine knows every vehicle's exact position.
2. The RL environment reduces this to 28 numbers per junction, only things a detector or the signal cabinet could know.
3. They travel to Python as JSON.
4. The policy network turns them into six preferences, one per action. In training an action is drawn at random according to these; in tests the most preferred one is taken.
5. The chosen action travels back and becomes a request to the junction's signal controller.
6. The controller applies the safety rules (6 s minimum green, 3 s all red). **A learned policy cannot bypass them.**
7. The engine advances 5 s, and the reward is calculated from the vehicles that stood still.

## 6. Learned policies in the 3D application
`metropo.export_policy` writes the weights to a JSON file. `PolicyNet` in GDScript repeats the same calculation: multiply, add, tanh, take the largest. A test compares both languages on the same inputs. The application therefore needs no Python installation, and all controllers, learned or not, sit behind one interface ([ADR-0010](../decisions/0010-signal-controller-interface.md)). That is why they can be swapped while traffic is running; the change goes through an all-red interval.

## 7. Several simulations at once
Four-agent training uses six Godot processes, one episode each, inside **one** training program. The number six matches the episodes per update and fits the 8-core processor and 16 GB of memory. Each episode's seed depends only on the training seed and the episode number, so the order in which workers finish does not change the result.

## 8. Where things are
| Folder | Contents |
|---|---|
| `godot/scripts/network`, `city` | Road network model, checks, generator for city networks |
| `godot/scripts/simulation` | The engine |
| `godot/scripts/control`, `rl` | Controllers; RL environments and policies |
| `godot/scripts/visual`, `camera`, `ui`, `app`, `core` | Everything that draws or takes input |
| `godot/scenes/main`, `scripts/environment` | The simple scene of Phases 1 to 10, kept as a regression test |
| `python/metropo` | Client, environments, algorithms, training, evaluation, statistics |
| `configs` | Every setting as JSON, nothing important hidden in code |
| `experiments` | Settings, training curves and results of every experiment |

## 9. Weak points of this design
- Two implementations of the policy network must stay equal; only the parity test guards that.
- JSON over TCP would become a bottleneck with much larger observations.
- GDScript is slow compared with a compiled language: heavy traffic on one junction ran at about 72 to 80 times real time instead of 500.
- The Phase 8 to 10 corridor is a second, simpler multi-junction model that remains only so that old results can be reproduced.
