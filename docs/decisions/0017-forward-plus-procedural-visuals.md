# ADR-0017: Forward+ renderer and procedural visuals

- Status: Accepted, supersedes [ADR-0007](0007-godot-mobile-renderer-baseline.md)
- Date: 2026-12-22

## Context
The Mobile baseline used 0.6 ms of GPU time at 1080p, so there is a large unused budget, and the owner asked for a much more realistic presentation: ambient occlusion, night lighting with many lamps, detailed vehicles and city.

## Decision
Use **Forward+** (clustered lights, SSAO). Build roads, vehicles, buildings and street furniture procedurally in GDScript with small shaders. Vehicles are drawn with one `MultiMesh` per type; lamps, paint and wheel motion are per-instance data derived from simulation state.

## Alternatives
- Free asset packs (CC0 car kits, scanned textures): good quality, but styles differ between packs, wheels and lamps would need rework, and binaries would enter the repository. Can be revisited per model.
- Stay on Mobile: no SSAO and a low per-object light limit, which rules out a convincing night view.

## Consequences
Everything stays text and has no licence obligations. Vehicle shapes are stylised, not scans of real cars. Rendering cost rises and must be measured (see `docs/architecture/VISUALS.md`). Headless runs are unaffected.
