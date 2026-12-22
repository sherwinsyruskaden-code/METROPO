# ADR-0007: Godot Mobile renderer as the rendering baseline

- Status: Superseded by [ADR-0017](0017-forward-plus-procedural-visuals.md)
- Date: 2026-12-19

## Context
METROPO runs on a 16 GB laptop with an 8 GB GPU while other applications stay open. Rendering exists for inspection and demos; training will be headless (ADR-0005). Godot 4 offers three renderers: Forward+, Mobile and Compatibility.

## Decision
Use the **Mobile** renderer (`rendering/renderer/rendering_method="mobile"`) with: MSAA 3D 2x; one directional light with 2-split shadows, 2048 map and 160 m range; procedural sky; filmic tonemap; flat `StandardMaterial3D` colours. Do not enable SSAO, SSR, glow, volumetric fog, SDFGI or real-time point lights. Streetlights are emissive meshes. Any extra effect needs a measured justification.

## Alternatives considered
- **Forward+**: the richest features, but heavier and unnecessary for a flat-shaded city at this stage.
- **Compatibility** (OpenGL): lightest and most portable, but with fewer features and a more limited future for shadows and many objects.
- **Mobile + higher quality settings now**: premature; costs resources without a demonstrated need.

## Advantages
Low GPU cost; enough features (shadows, MSAA, PBR materials) for a coherent look; easy to raise quality later by changing settings.

## Disadvantages
Some Forward+-only effects are unavailable; Mobile is less commonly used on desktop, so some tutorials assume Forward+.

## Consequences
Measured baseline (Phase 1, 1600x900, RTX 4060 Laptop): about 130-150 draw calls and 2.9k triangles per view, 0.3-0.4 ms GPU render time, ~166 FPS with VSync on (see [GODOT_FOUNDATION.md](../architecture/GODOT_FOUNDATION.md)). This leaves a very large margin, so the renderer is not currently a constraint. Revisit if visual goals require Forward+ features, or if scenes with many vehicles change the measurements. The renderer choice has no effect on headless simulation.
