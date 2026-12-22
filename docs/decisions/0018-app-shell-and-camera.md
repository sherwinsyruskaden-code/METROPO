# ADR-0018: Application shell, startup screen and free camera

- Status: Accepted
- Date: 2026-12-22

## Decision
A new main scene `scenes/app/app.tscn` shows a startup screen (network, controller, density), builds the chosen simulation and returns to the screen on request. A `SessionConfig` object carries the choice; command-line options fill the same object so automated tests use the same path. Options that cannot work (missing trained policy) are disabled with the reason and the command that creates it. The default is an automatic controller, never manual.

The camera has three modes: free (WASD, Q/E, mouse look while the right button is held), presets, and follow. Simulation keys do not overlap with camera keys. Holding the right button for mouse look keeps the pointer free for the HUD and for picking vehicles.

## Consequences
`scenes/main/main.tscn` stays as the Phase 1-10 regression scene but is no longer the startup scene.
