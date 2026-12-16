# UI

Menus, HUD, inventory, inspection and session flows. D8 (done 2026-12-12) decided the session flows (Q21), the HUD (Q31), the inventory and Gear screens (Q32) and pausing (Q34). The details it left are listed as open details in each section.

## Dependencies

- Needs: D8 (UI and session flows, done 2026-12-12).
- Unlocks: E16 (UI shell), E4 (session flows), E11 (inventory, done).

## Design

- Controller-first: every screen is fully navigable by gamepad focus. KB+M is supported for one local player. *Settled.*
- Inspection screen: see [gear-rendering.md](gear-rendering.md). *Settled.*
- Joining is low-friction, locally and remotely (Q8).
- Off-screen players from other machines show as edge arrows in their player colour (Q16).

### Player colours (Q31)

- **Each player gets a colour of their own, not their class's.** It is their identity everywhere: the marker circle under their character, the aim line, the frame of their HUD's class icon, their edge arrow and their map dot. *Settled* (D8).
- **Colours are as far apart as possible without changing earlier ones:** OKHSL hues in the order 0°, 180°, 270°, 90°, 45°, 225°, 135°, 315°, so each new player halves the largest gap left. *Leaning* (proposed in D8). Lightness and saturation are to choose so all eight read well on the ground and the HUD.
- **Open details:** who gets which colour (*Proposed:* the session assigns them in join order, host's first player first, and a player who reconnects keeps theirs), and what a ninth player gets, if sessions can hold more than eight (no session size is set yet).
- **Built as proposed** (E16): `PlayerColors` (`src/ui/`) gives the hues above at OKHSL saturation 0.85, lightness 0.68 (placeholders). The host hands out the lowest colour not in use when a character joins, which is join order while nobody leaves, and a character that comes back this session gets its own again. Past eight the colours repeat. Every machine gets each player's colour, name and level with the player. The ring under a character, its aim line, edge arrow, map dot and HUD frame use it; the body keeps its class colour.

### HUD (Q31)

*Settled* (D8, 2026-12-12).

- **Always visible, small, and never moving.** Layout favours density and stability: each player always knows exactly where to look, nothing shifts or changes place, and the critical information reads at a glance.
- **One panel per player,** along the left edge of the screen:
  - the **class icon** in a circle framed in the player's colour;
  - to its right, the player's **name** and two stacked bars, **HP** (bold crimson) and **MP** (saturated royal blue), over black that shows as they drain. Bars are the same length for every player, whatever their maximums;
  - below the icon and bars, aligned toward the screen edge, **two small + shapes**: one for the D-pad's items, one for the face buttons' skills and actions (A/B/X/Y), each position holding that item's or skill's small icon.
- **The modifier:** while a player holds it, both + shapes change colour noticeably and their icons switch to the modified set (the assigned items, skills 3–6). This settles D1's "the HUD shows that it is held".
- **Local players'** panels stack down the left from the top, in full.
- **Players on other machines** get a panel without the + shapes, stacked up the left from the bottom. On each machine it's the other way round: its own players at the top-left with their + shapes, everyone else's without, from the bottom. If the left side gets too crowded, other machines' panels move to the right side instead. *Open detail:* which, settled by trying it.
- **Split screen** (Q16): panels keep their fixed place on the whole screen when it splits, so a player in the right-hand pane may read their HUD over the left one. Never moving beats following the panes. *Settled;* may be revisited after playtests, and better ideas are welcome.
- **XP:** a third bar with HP and MP, pale yellow and narrower than the other two.
- **Level:** a number at the bottom right of the class icon, styled like item counts but larger, to suit the icon.
- **Skill icons are monochrome white.** On cooldown an icon goes grey and a radial sweep fills it back to white from 0 to 100% as the cooldown runs.
- **Item counts:** a number at the bottom right of each item icon.
- **Gold** isn't on the HUD. It shows only where it matters: shops, selling, and any event that needs it.
- **The active weapon set** shows on the character model as the sets swap, which may be hard to read. *Proposed:* the active set's primary and secondary function icons sit beside the two + shapes.
- **Open details:**
  - **Buffs and debuffs:** their number varies, so showing them on the HUD would make it shift. Travis may limit how they stack and show them as identifiable effects on the character model instead. To decide with testing.
  - MP costs, the aim lock and low-HP warnings aren't placed yet.
- **Built** (E16, 2026-12-12): `CombatHud` and `PlayerHudPanel` (`src/ui/`) lay panels out as above: this machine's down from the top-left, other machines' up from the bottom-left without their + shapes (no move to the right side yet). The class icon is a placeholder (the class's initial in white) in a ring of the player's colour, with the level; HP, MP and XP bars are fixed-length, over black (XP fills with E17). `PlusPad` draws the + shapes: items on the D-pad, skills 1–2 on X and Y with Use and Map on A and B, or items 5–8 and skills 3–6 with the modifier, which tints both. Icons are initials until there's art; a skill's goes grey when it can't be used, with a sweep for its cooldown, and items show their counts. A dim line under the panel keeps the prototype's text: weapon set, being down (with its death and revive bars as percentages, E20), reviving, being dead, aim lock and buffs. The active set's function icons aren't shown yet. A small dev line (region, build, network) sits at the bottom right.

### Map

- **Three modes**, cycled by the map button (B, M on the keyboard): off, minimap, full map. Both maps are drawn with heavy transparency so play shows through them. The minimap sits beside the play area and suits exploring; the full map is centred over the screen and suits crossing safe areas. *Settled* (Travis, 2026-12-11; after Champions of Norrath).
- **Fog of war:** unexplored ground is left off the map entirely, rather than painted over. *Settled.*
- **Only walkable ground, in flat translucent white:** no walls, fill or void, and no tile colours; the map is a high-level navigation guide and colour distracts. Neither map has a frame. *Settled.*
- **Split screen: a minimap per pane,** each centred on that pane's players. While the screen is split, the map button only toggles the minimap on and off: there isn't room for the full map. *Settled* (Travis, 2026-12-12); may change after playtests. *Proposed:* a player who had the full map open when the screen splits drops to the minimap.
- **The full map sits on the player:** it is laid over the screen so the player's marker lies on the player's character, at a scale that fits the region on screen. *Settled* (after Champions of Norrath).
- **Prototype** (`MapOverlay`, `src/ui/`): the minimap is an unframed square area in the top-right corner, about 144 m across, centred on this machine's players. The full map is scaled to fit the region's active chunks and placed so the local players' markers sit on them on screen (on their average, with several). Both draw walkable ground white at 30% opacity, from the tile codes in a shader (`MapImage`), so nothing loops over pixels. Players are dots in their player colour with a facing tick.
  - `ExploredMap` (`src/world/`) reveals 4 m cells within 18 m of every player each machine sees, so co-op needs no network traffic for it. It isn't saved yet; it belongs in the world save's deltas once there is one.
  - Split screen still has one map for the whole screen; a minimap per pane is still to build.
  - Dev tools on the full map: the aim stick or the mouse moves a cursor, A (E, or a click) teleports that player to the nearest walkable pixel (host only), and Y (2) toggles showing the whole map, explored or not. While the full map is open, those buttons and aiming act on the map, not in combat. `-- --map=off|mini|full` picks the starting mode.

### Session flows (Q21)

*Settled* (D8 progress, 2026-12-10).

- **Main menu:** single-player or multiplayer.
- **Single-player:** pick a saved campaign. A campaign remembers the character that started it, and loads that character's latest save, including anything it gained in friends' sessions. That character is never swapped out: the campaign's key items and progression are tied to it.
- **Opening to friends:** from the pause menu, only in a town or other safe area, choose "open to multiplayer". The host gets a join code to share.
- **Multiplayer → Host:** the same as a single-player launch, but the join code is shown as soon as the game starts.
- **Multiplayer → Join:** pick a saved character or create a new one, then enter the host's code.
- **When friends can join:** only while the host is in a safe area. A friend who lost their connection can reconnect anywhere.
- **Join codes** are as short as possible and never mix look-alike characters (1/I/l, 0/O). The code has to carry the host's address and a password, and Crockford base32 is shorter than hex for that, with no look-alikes, so it is used. Codes are shown in groups of four. *Settled* (D8).
- **Safe areas are towns and checkpoint rooms.** *Settled* (D8).
- **Joining outside a safe area is refused,** with an informative message on both machines: the joiner learns the host isn't in a safe area, and the host learns that someone tried to join. *Settled* (D8).
- **The join code** is made when the host opens the session to multiplayer and stays valid for the whole session; whether it lets someone in depends only on where the host is. *Settled* (D8).
- **Reconnecting** works anywhere, at any time, but only as the same character, so it can't be used to swap characters mid-dungeon. *Settled* (D8).
- **Local players join** by pressing a button on an unclaimed controller (Q8), then choose a character saved on that machine that isn't already in the session, or create a new one there and then. *Settled* (D8).
- **The same limits apply to local players:** a new character joins only while the host is in a safe area; a character that was already in the game this session can rejoin anywhere, but no other character can join in its place outside a safe area. *Settled* (D8).
- **Leaving** is from the pause menu. For every player except the host it reads **Leave Game ("CharacterName")**, which makes clear that only that player leaves and the session keeps running. For the host it reads **Leave Game and End Session**. *Settled* (D8). The host is the campaign's character; other local players on the host's machine get the per-player option.
- **Open details:**
  - What a guest machine does when its last local player leaves (*Proposed:* it disconnects and returns to the main menu), and whether a host can close the session to multiplayer again without ending it (`SessionNetwork.close_to_friends` exists).
  - Quest progress and fast-travel unlocks belong to the campaign (Q4), which the campaign screens show.
- **Inputs from D1** ([combat.md](combat.md)):
  - The HUD shows the skill and D-pad item icons. While a player holds the modifier (L1), their HUD shows that it is held and swaps to the modified set (skills 3–6, assigned items). *Settled;* how is Q31 (HUD, above).
  - Start opens inventory and skills, Select opens pause and settings, B opens the map. *Settled* (default mapping).
  - **Loadout changes only in safe areas:** skills go into slots 1–6, and items onto the modified D-pad, only in towns and checkpoint rooms, so players never manage inventory or spells under pressure. *Settled.* Items are assigned from the inventory (Q32), which enforces the same rule. Where skills are assigned (a loadout screen, or a skills page beside the inventory) is an open detail; skill trees come after M1. Spending points after a level-up is below (Q40).
  - **Rebinding:** controls become player-configurable later, once the design of modifier-style buttons settles. *Leaning.*

### Inventory (Q32)

*Settled* (D8, 2026-12-12), after Champions of Norrath's inventory.

- **A block layout:** items are tiles in a grid that scrolls down as the player moves through it.
- **Sections:** Weapons, Armor, Consumables, Crafting, Misc.
- **Equipped gear leaves the inventory** and shows on a separate **Gear screen**, in its slot.
- **Comparing gear:** selecting a piece of gear opens a comparison: the inventory item on the left (labelled Inventory), the equipped one on the right (labelled Equipped), and between them a pane of what equipping it would change (+10% speed, −10% damage, +10% treasure room chance). Since D1's stats are percentages of a baseline, the differences read as percentages too.
- **Weapons: a button switches the hand** the selected weapon would go to, and the comparison swaps to that hand's equipped weapon and the changes it would bring. *Settled* (2026-12-12) for now; it applies to light weapons, the only ones that can go in either hand (Q38).
- **Other items** show an info pane: name, what it does, and flavour text.
- **Consumables** can be assigned to the modified D-pad's four slots from here; the unmodified D-pad keeps its defaults.
- **Safe areas only:** assigning items and equipping gear work only in towns and checkpoint rooms. The inventory still opens anywhere, to look, compare and sort, but those changes are refused outside safe areas. *Settled* (D8).
- **No capacity limit.** *Settled* (D8): weight or slot limits mostly add irritation, force dungeon length to be balanced around them, discourage long expeditions, and invite tedium such as dropping items for the strongest character to carry.
- **Dropping items** is allowed, and a dropped item can be picked up by other players (Q33).
- **Sorting,** per section: by any single stat, gold value, damage per hit, calculated DPS (weapons) and rarity, plus any other criteria that are cheap to add. The sort menu stays tidy: every stat criterion sits in a collapsible "Stats" submenu.
- **Several local players** share the screen as in Champions of Norrath. *Settled* (D8). The first player to open their inventory gets it on the left half of the screen and a full-height preview of their character on the right. A second player who opens theirs takes over the right half, so each has half the screen. While both halves are in use, nobody else can open theirs. The halves cover the whole screen, split or not.
- **Gear screen:** a minimal outline of a human body, with a slot for each piece of gear around it. Selecting a slot shows its name (even when empty) with the gear info pane directly below. **Every slot is unique:** one glove slot, one ring slot, one earring slot. That keeps the screen clear, and balance never has to worry about a unique effect counted twice. *Settled* (D8). The slots are helmet, chest armour, leg armour, gloves, boots, mainhand, offhand, earrings, ring, amulet and trinket (Q38, [items-loot.md](items-loot.md#gear-slots-q38)).
- **Open details:**
  - Which weapon set a comparison uses (*Proposed:* the active one). Which hand each weapon can go in is Q38.
  - Selling, with economy and crafting after M1.

### Inventory (E11)

Built 2026-12-14 (`src/ui/inventory/`), with placeholder looks: item tiles are coloured squares with a two-letter code in their rarity's colour, and the Gear page's body outline is drawn lines.

- **Start (Tab) opens it** (`InventoryScreens`), unless the player has attribute points to spend: then the attribute screen comes first, as Q40 says, and the next Start opens the inventory. Three pages, changed with L1 and R1 (Shift, Q): **Inventory**, **Gear** and **Character** (level, stats, the attribute and skills screens, dropping gold). B or Start (M, Tab) closes it.
- **Driven per player, not by Godot's focus:** each panel listens to its own player's `PlayerInput`, so two halves work at once (Q32). The first opener gets the left half and a preview of their character on the right (`CharacterPreview`, a camera in front of their fighter in the game's own world); a second takes the right half; a third is told to wait. Joining is held while any inventory is open. Q34's pausing covers it: the game pauses unless another machine is connected.
- **Inventory page:** the five sections in a scrolling grid, D-pad or stick to move. Gear opens Q32's comparison (Inventory, the changes, Equipped), A equips, R2 (left click) switches a light weapon's hand. Affixes list the gear they could go on, with the reason any can't. X drops after a confirmation. Y opens the sort menu: picked up (the default, *placeholder*), rarity, gold value, damage per hit, DPS, level, name, and the collapsible Stats submenu with every attribute and stat.
- **Gear page:** the outline with a tile per slot; the D-pad moves to the nearest slot in that direction. A unequips.
- **Safe areas:** equipping, unequipping and applying affixes are refused outside towns and checkpoint rooms, with a note; the host checks again.
- **In the world:** Interact (E, A) picks up the nearest item a player may take, after reviving a downed teammate and before travel. The prompt line names it.
- Not built: assigning consumables to the modified D-pad (consumables aren't items yet), and the hint glyphs per device (*Proposed* below).

### Levelling up (Q40)

- **After Champions of Norrath:** when a player opens the character, inventory and skills menu (Start) with unspent attribute points, an attribute screen comes first. Spending the points there leads on to the skills screen. *Settled.*
- **The skills screen is always available** and doesn't hold the player until they spend their skill points. Until skill trees exist (after M1), skill points only bank. *Settled.*
- **Leaving with points unspent** is allowed: they stay banked, and the attribute screen comes first again on the next Start. **Points can be spent anywhere,** not only in safe areas. *Settled* (Travis, 2026-12-13).
- **Built** (E17): `CharacterMenus` ([progression.md](progression.md#xp-and-levels-e17)). The HUD's XP bar fills with progress into the level.

### Pausing (Q34)

- **Single-player and local co-op pause; online sessions don't.** *Settled* (D8). On one shared screen, everyone sees that the game is paused and knows when it will resume; across machines that awareness is missing. This covers the menus that pause (the pause menu, the inventory).
- *Proposed:* "online" means another machine is connected, so a host who has opened to multiplayer but has nobody connected still pauses. Built that way (E16): a machine that connects while the game is paused unpauses it.

### Menus (E16)

Built 2026-12-12, on Q21's flows. Placeholder look (`MenuTheme`): dark panels, and a bright frame on the focused control.

- **Main** (`src/main.tscn`, the main scene) shows the main menu and starts the game with a `GameLaunch`; leaving the game comes back to it. Dev flags that start the game (`GameLaunch.GAME_FLAGS`: `--play`, `--demo`, `--campaign=`, `--host`, `--join=`, `--region=` and so on) skip the menu.
- **Main menu** (`MainMenu`): Single-player lists the saved campaigns (name, owner, region) and "New campaign": choose or make the character who starts it, then name it. Multiplayer → Host is the same with the game opened to friends at once; Join picks a character, then the host's code. Settings. Quit (not on the web). The web build greys out Multiplayer: ENet isn't available in browsers. The device that makes the last choice plays first. Character and campaign names are unique (case ignored). A character can start several campaigns, since Q4 leaves that open. Saves can't be deleted from the menus yet.
- **Controls:** D-pad or left stick moves focus, A (the bottom face button) chooses and B (the right one) goes back; Enter, Space and Escape on a keyboard. Godot's built-in `ui_accept` and `ui_cancel` have no gamepad buttons, so `GameActions.install_ui()` adds them by position, before the main menu shows.
- **Typing** (`TextEntry`): an on-screen keyboard page for names and codes. Codes take only Crockford letters and show in groups of four. The keyboard types too (Backspace, Enter for Done, Ctrl+V pastes), but in game only when the menu is the keyboard player's.
- **Pause menu** (Select, Esc): Resume; Open to multiplayer (host, desktop only; greyed out outside safe areas), then the join code with a copy button; Settings; dev tools (change class, respawn enemies, gain a level, go down); and leaving. The host's player (the first local player on the host's machine) gets Leave Game and End Session, with a confirmation; it saves and goes back to the main menu. Everyone else gets Leave Game ("Name"). A guest machine whose last player leaves goes back to the main menu (the proposed rule in Session flows), and so does a guest from the menu whose join fails or whose host leaves, with the reason.
- **Joining on one machine** (Q21): in a game from the main menu, Start (Enter) on an unclaimed device opens a picker of saved characters not in the session, or "New character"; the player joins once they've chosen. From dev flags, players still join at once as stand-ins.
- **One menu at a time, owned by one device** (`GameMenus`, `LocalInputRouter.menu_device`): other devices can't move its focus or join meanwhile, but their players' input is still tracked. The owner's character stands still while the menu is open, and presses made in a menu don't act after it closes. Several players in menus at once is the inventory's halves (E11, below), which read each player's input directly.
- **Settings** (`GameSettings`, the `Settings` autoload): volume (Master, Effects, Menus buses) and full screen, applied at once and written as plain JSON to `user://settings/settings.json` when the page is left. Bad values fall back to defaults. The web build doesn't go full screen at start, since browsers need a click.
- **Focus:** every page starts on its first enabled control, comes back to where it was, wraps from the bottom to the top, and refocuses on any direction if focus was lost (a mouse click elsewhere).

## Technical

- UI never mutates game state directly: it issues commands and reacts to signals.
- With several local players, per-player menus take a half of the whole screen each, at most two at once (Q32). Inspection, which is full-screen, still needs a rule for this.
- Bind gamepad actions by button position, not by label, and draw button glyphs for the device each player holds: Nintendo controllers swap A/B and X/Y relative to Xbox. *Proposed.*
- Rebinding is per player, since each local player owns one device. *Proposed.*

## Open questions

None recorded; each section lists its open details.
