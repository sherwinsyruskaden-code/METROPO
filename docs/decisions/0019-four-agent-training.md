# ADR-0019: Training four agents on the connected grid

- Status: Accepted
- Date: 2026-12-22

## Decision
`CityEnvironment` exposes the connected 2x2 grid through the existing protocol: one 28-float local observation, six actions and one local reward per junction.

- **Independent PPO:** four actors, four critics, four optimisers, own reward only.
- **MAPPO:** four actors with local input, one critic on the 112-float joint observation, 0.5 own + 0.5 team reward (as ADR-0014).
- Both use the same scenarios, budget, learning rate, warm start and seeds. The warm start is the Phase 6 policy; its unchanged reuse at all four junctions is evaluated as a separate reference ("zero-shot") so that any effect of the four-agent training is visible.
- **Parallel rollouts:** one training process collects its episodes from several headless Godot workers. The number of workers does not change the data: every episode's seed, scenario and action sampling are fixed before it starts.

## Alternatives
One worker (as before) is several times slower. Several training processes at once would break the project's resource rule.

## Consequences
Extra memory per worker (measured in `docs/architecture/FOUR_AGENTS.md`). Results on the connected grid are not comparable with Phase 8-10 numbers, which used another road model.
