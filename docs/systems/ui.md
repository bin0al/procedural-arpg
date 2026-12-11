# UI

Menus, HUD, inventory, inspection and session flows. The session flows are decided (Q21); layouts are not yet discussed (D8).

## Dependencies

- Needs: D8 (UI and session flows).
- Unlocks: E16 (UI shell), E4 (session flows), E11 (inventory).

## Design

- Controller-first: every screen is fully navigable by gamepad focus. KB+M is supported for one local player. *Settled.*
- Inspection screen: see [gear-rendering.md](gear-rendering.md). *Settled.*
- Joining is low-friction, locally and remotely (Q8).
- HUD and inventory layout: D8. *Open.* With split screen (Q16), each pane carries its own players' HUD. Off-screen players from other machines show as edge arrows in their marker colour.

### Map

- **Three modes**, cycled by the map button (B, M on the keyboard): off, minimap, full map. Both maps are drawn with heavy transparency so play shows through them. The minimap sits beside the play area and suits exploring; the full map is centred over the screen and suits crossing safe areas. *Settled* (Travis, 2026-12-11; after Champions of Norrath).
- **Fog of war:** unexplored ground is left off the map entirely, rather than painted over. *Settled.*
- **Only walkable ground, in flat translucent white:** no walls, fill or void, and no tile colours; the map is a high-level navigation guide and colour distracts. Neither map has a frame. *Settled.*
- **The full map sits on the player:** it is laid over the screen so the player's marker lies on the player's character, at a scale that fits the region on screen. *Settled* (after Champions of Norrath).
- **Prototype** (`MapOverlay`, `src/ui/`): the minimap is an unframed square area in the top-right corner, about 144 m across, centred on this machine's players. The full map is scaled to fit the region's active chunks and placed so the local players' markers sit on them on screen (on their average, with several). Both draw walkable ground white at 30% opacity, from the tile codes in a shader (`MapImage`), so nothing loops over pixels. Players are dots in their class colour with a facing tick.
  - `ExploredMap` (`src/world/`) reveals 4 m cells within 18 m of every player each machine sees, so co-op needs no network traffic for it. It isn't saved yet; it belongs in the world save's deltas once there is one.
  - Split screen still has one map for the whole screen; a minimap per pane would come with D8.
  - Dev tools on the full map: the aim stick or the mouse moves a cursor, A (E, or a click) teleports that player to the nearest walkable pixel (host only), and Y (2) toggles showing the whole map, explored or not. While the full map is open, those buttons and aiming act on the map, not in combat. `-- --map=off|mini|full` picks the starting mode.

### Session flows (Q21)

*Settled* (D8 progress, 2026-12-10).

- **Main menu:** single-player or multiplayer.
- **Single-player:** pick a saved campaign. A campaign remembers the character that started it, and loads that character's latest save, including anything it gained in friends' sessions. That character is never swapped out: the campaign's key items and progression are tied to it.
- **Opening to friends:** from the pause menu, only in a town or other safe area, choose "open to multiplayer". The host gets a join code to share.
- **Multiplayer → Host:** the same as a single-player launch, but the join code is shown as soon as the game starts.
- **Multiplayer → Join:** pick a saved character or create a new one, then enter the host's code.
- **When friends can join:** only while the host is in a safe area. A friend who lost their connection can reconnect anywhere.
- **Join codes** are as short as possible and never mix look-alike characters (1/I/l, 0/O). The code has to carry the host's address and a password, and Crockford base32 is shorter than hex for that, with no look-alikes, so it is used (*Leaning*). Codes are shown in groups of four.
- **Open details:**
  - Which character each extra local player brings into a campaign.
  - What counts as a safe area. Proposal: towns and checkpoint rooms.
  - Whether a join attempt outside a safe area is refused with a "try again in town" reason, or waits until the host reaches one. *Proposed:* refused.
  - Who owns which progress (quests, fast-travel unlocks) is still Q4.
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

- Q4: what belongs to the character and what to the campaign, which the campaign screens show.
