# Architecture Decision Records

Decisions are revisable. To change one, add a new ADR that supersedes it; do not silently rewrite history.

| ADR | Title |
|---|---|
| [0001](0001-use-godot-for-simulation.md) | Use Godot 4 for simulation and visualisation |
| [0002](0002-python-pytorch-for-ai.md) | Python and PyTorch for the AI backend |
| [0003](0003-ppo-as-initial-algorithm.md) | PPO as the initial RL algorithm |
| [0004](0004-modular-monolith.md) | Modular monolithic architecture |
| [0005](0005-separate-training-and-rendering.md) | Separate training from rendering |
| [0006](0006-defer-multi-agent-learning.md) | Defer multi-agent learning |
| [0007](0007-godot-mobile-renderer-baseline.md) | Godot Mobile renderer as the rendering baseline |
| [0008](0008-json-road-network-model.md) | JSON road network with plain typed model classes |
| [0009](0009-simulation-model.md) | Fixed-step IDM simulation with claim-based junction admission |
| [0010](0010-signal-controller-interface.md) | Controller interface that owns the phase state machine |
| [0011](0011-godot-python-transport.md) | Loopback TCP, JSON lines, dependency-light Python package |
| [0012](0012-own-ppo-in-pytorch.md) | A small in-repo PPO on PyTorch (CPU) |
| [0013](0013-linked-corridor-for-multi-agent.md) | Multi-intersection = linked corridor of single-intersection sims |
| [0014](0014-spillback-and-mappo-design.md) | Optional spill-back coupling; MAPPO with a centralised critic |
| [0015](0015-phase10-extensions.md) | Phase 10: gentler fine-tuning ablation and held-out demand test |
| [0016](0016-connected-city-networks.md) | Connected city networks in one engine |
| [0017](0017-forward-plus-procedural-visuals.md) | Forward+ renderer, procedural visuals (supersedes 0007) |
| [0018](0018-app-shell-and-camera.md) | Startup screen, application shell, free camera |
| [0019](0019-four-agent-training.md) | Four agents on the connected grid, parallel rollouts |

Template sections: Context, Decision, Alternatives considered, Advantages, Disadvantages, Consequences.
