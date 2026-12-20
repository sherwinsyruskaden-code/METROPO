# METROPO — Permanent Instructions for AI Coding Assistants

Read this first in every session. Keep it current; changes to it are reviewed like code.

## Project context
METROPO: custom 3D traffic simulation (Godot 4) + Python/PyTorch RL backend (PPO first, MAPPO later) for traffic-signal control. The owner is an AI/Data Science engineering student: explain important decisions and jargon briefly. Current phase is tracked in `docs/roadmap/DEVELOPMENT_ROADMAP.md` and README. **Only work on the phase the owner has approved.**

## Architecture principles
- Modular monolith. No microservices, databases, containers or cloud services without an ADR.
- Strict separation: Godot (visualisation + simulation execution) | traffic logic | RL environment | agents | training | evaluation.
- Godot and Python meet only through the specified interface in `interfaces/`. Neither imports the other's internals.
- Simulation must support a headless mode; training must never depend on rendering.
- Avoid speculative abstraction. Add a layer only when two concrete uses exist.

## Hard rules
1. Do not implement future phases prematurely.
2. Do not add dependencies without owner approval and an ADR or documented justification.
3. Do not modify modules unrelated to the task.
4. Do not make performance claims without measurements (record method, hardware, numbers).
5. Explain important implementation decisions (commit body, ADR, or docs).
6. Do not claim tests passed unless you ran them and saw the result.
7. Prefer small, reviewable changes: one concern per commit.
8. Update documentation in the same change that alters architecture or interfaces.
9. If a consequential decision is unclear, ask the owner.
10. Never commit secrets, large binaries, datasets, checkpoints or downloaded assets without approval.

## Resource constraints (16 GB RAM, 8 GB VRAM, other apps open)
- No unnecessary background processes. Never run more than one training process.
- Small models and CPU-first experiments. Justify any heavy dependency.
- Profile before optimising; record the measurement.
- Prefer free, local, open-source tools.

## Coding standards
- **Python**: 3.11+, type hints on public functions, PEP 8, formatter/linter chosen when Python is introduced (documented then). Pure logic separate from I/O. Seed all randomness explicitly.
- **GDScript**: static typing (`var x: int`), one script per scene responsibility, signals over polling where practical. Simulation logic must not depend on camera or rendering nodes.
- Configuration lives in `configs/` (YAML/JSON), not hard-coded constants.
- Units: SI (metres, seconds, m/s, m/s²) everywhere; name them in identifiers where ambiguous (`speed_mps`).

## Naming conventions
- Python: `snake_case` modules/functions, `PascalCase` classes, `UPPER_SNAKE` constants.
- GDScript: `snake_case` files/functions/variables, `PascalCase` classes and nodes.
- Docs: `UPPER_SNAKE.md` for top-level specs; ADRs `NNNN-short-title.md`.
- Branches: `phase-N/short-topic`, `feature/…`, `fix/…`, `docs/…`.
- Commits: Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `test:`, `refactor:`).

## Git workflow
- **Direct-to-main workflow (owner decision, Dec 2026):** no phase branches and no PRs. Commit completed milestones straight to `main` and push regularly. `main` must stay working: run the headless checks (`godot/tests/run_headless_checks.ps1`) before every push; never push a failing suite. Use small commits with Conventional Commit messages.
- Stage files explicitly (no `git add -A` blindly); review the diff before committing.
- Never force-push or rewrite shared history. Never expose credentials.
- The owner has authorised autonomous work through the roadmap: routine decisions, commits and pushes need no approval. Ask only for genuine blockers.
- Do not add AI-tool attribution lines or tool mentions to commits, PRs, code comments or repo files (owner's standing preference). Commit under the owner's identity.

## Testing requirements
- Traffic logic: unit tests with deterministic seeds (`tests/simulation`).
- RL environment/agents: shape, reset/step contract and determinism tests (`tests/ai`).
- Godot↔Python: protocol tests, headless where possible (`tests/integration`).
- Report exactly what was run and its output. If tests could not run, say so.

## Documentation requirements
- Each phase updates README status and the roadmap.
- Significant, hard-to-reverse choices get an ADR in `docs/decisions/`. ADRs are superseded, not silently edited.
- Interface changes update `interfaces/` first, then both sides.

## Agent coordination rules
Full strategy: `docs/architecture/AGENT_STRATEGY.md`. Summary:
- Default is a single session. Spawn parallel agents only for genuinely independent tasks on disjoint files.
- The Lead Architect owns shared interfaces (`interfaces/`, `configs/` schemas, `docs/`) and integration.
- No agent edits another role's module without the Lead's approval.
- Do not spawn agents to appear productive or to inflate token use.
