# UI

Menus, HUD, inventory, inspection and session flows. Layout is not yet discussed (D8).

## Dependencies

- Needs: D8 (UI and session flows).
- Unlocks: E16 (UI shell), E4 (session flows), E11 (inventory).

## Design

- Controller-first: every screen is fully navigable by gamepad focus. KB+M is supported for one local player. *Settled.*
- Inspection screen: see [gear-rendering.md](gear-rendering.md). *Settled.*
- Joining is low-friction, locally and remotely (Q8). The flows for hosting, joining by code, joining locally, leaving and rejoining are D8. *Open.*
- HUD and inventory layout: D8. *Open.*

## Technical

- UI never mutates game state directly: it issues commands and reacts to signals.
- With several local players, per-player UI (inventory, inspection) needs a layout that works on one shared screen. Part of D8.

## Open questions

- Q16: camera framing in mixed sessions affects HUD layout.
