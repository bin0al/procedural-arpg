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
- **Inputs from D1** ([combat.md](combat.md)):
  - The HUD shows the skill and D-pad item icons. While a player holds the modifier (L1), their HUD shows that it is held and swaps to the modified set (skills 3–6, assigned items). *Settled.*
  - Start opens inventory and skills, Select opens pause and settings, B opens the map. *Settled* (default mapping).
  - **Loadout screen:** a dedicated screen assigns skills to slots 1–6 and items to the modified D-pad. It only opens in towns and checkpoint rooms, so players never manage inventory or spells under pressure. *Settled.*
  - **Rebinding:** controls become player-configurable later, once the design of modifier-style buttons settles. *Leaning.*

## Technical

- UI never mutates game state directly: it issues commands and reacts to signals.
- With several local players, per-player UI (inventory, inspection) needs a layout that works on one shared screen. Part of D8.
- Bind gamepad actions by button position, not by label, and draw button glyphs for the device each player holds: Nintendo controllers swap A/B and X/Y relative to Xbox. *Proposed.*
- Rebinding is per player, since each local player owns one device. *Proposed.*

## Open questions

- Q16: camera framing in mixed sessions affects HUD layout.
