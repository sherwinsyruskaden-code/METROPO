# Future Agent Strategy (AI coding assistants)

Not used in Phase 0. Default is one session working sequentially. Parallel agents are used only when tasks are independent (disjoint files, no shared interface changes, no ordering dependency). More agents ≠ more progress; each costs tokens and review time.

## Roles
| Role | Responsibilities | Owns | Depends on | Deliverables |
|---|---|---|---|---|
| Lead Architect / Orchestrator | Plans phases, owns shared interfaces, ADRs, integration, final review | `interfaces/`, `docs/`, `configs/` schemas, `CLAUDE.md` | Owner approval | Specs, ADRs, merged integrated work |
| Simulation Engineer | Godot scenes, traffic logic, headless mode, metrics | `godot/` | Interface spec, config schemas | Working sim features, simulation tests |
| AI / ML Engineer | RL environment, agents, networks, training | `python/` | Interface spec; simulator exposing metrics | Environment, PPO/MAPPO, training scripts |
| QA / Test Engineer | Test strategy, determinism/integration tests, regression checks | `tests/` | Code from other roles | Test suites, honest test reports |
| Research Analyst | Literature/method review, experiment design and analysis | `experiments/`, analysis notes in `docs/` | Results from experiments | Concise summaries with sources, result analysis |

## Integration responsibilities
The Lead Architect alone changes shared interfaces. Other roles request interface changes in writing (an issue or note), the Lead updates `interfaces/` first, then roles update their sides. Integration happens on a branch the Lead reviews; QA runs integration tests; nothing merges to `main` with failing or unrun tests unreported.

## Conflict resolution
1. Module owner decides within their module.
2. Cross-module disagreements go to the Lead Architect, who decides and records it (ADR if consequential).
3. Disagreements with the owner's requirements go to the owner.
4. File conflicts: avoided by ownership; if they occur, the later task rebases and the Lead reviews.

## When to parallelise (examples)
Good: Simulation Engineer builds a road feature while AI Engineer builds a PPO unit-tested on a stub env. Bad: two agents editing the interface, or one agent "reviewing" code that doesn't exist yet.
