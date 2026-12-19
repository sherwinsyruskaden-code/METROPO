# ADR-0002: Python and PyTorch for the AI backend

- Status: Accepted (revisable — see Consequences)
- Date: 2026-12-19

## Context
The owner studies AI/Data Science; RL needs mature numerical tooling and a debuggable training loop.

## Decision
Implement the RL environment, agents and training in Python, with neural networks in PyTorch. PPO is written clearly by hand or taken from a vetted library only with approval.

## Alternatives considered
- TensorFlow/JAX: viable, less familiar, fewer RL teaching resources for this audience.
- Stable-Baselines3 only: faster start but hides internals; may still be adopted later for cross-checking (needs approval).
- AI inside Godot (GDScript/C#): poor ecosystem.

## Advantages
Largest ML ecosystem, easy debugging, strong learning value, CPU/GPU flexible, aligns with the owner's skills.

## Disadvantages
PyTorch is a large dependency (install deferred, not in Phase 0); two-language system; Windows CUDA setup can be fiddly.

## Consequences
Start CPU-only with small networks. Install PyTorch only at Phase 6 (or earlier if Phase 5 prototypes need it) after approval, pinning the version.
