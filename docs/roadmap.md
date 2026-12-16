# Roadmap

The path from today to M1, the engine-core branch point, and the branches that follow it. Not a schedule: it shows what depends on what.

## Phases

1. **Engine core (now → M1).** Build every core system end to end with placeholder content. Commit directly to `main`; each push deploys the web build.
2. **Branches (after M1).** Focused work on one aspect at a time (a biome, audio, transmog), on feature branches with PRs, several in flight at once. See Q2.

## M1: engine core (branch point)

M1 is reached when all of this works, with capsules, placeholder rooms and placeholder sounds, on desktop (and on web, without online play):

- [ ] A host starts a session; a second machine joins it with a code; a second local player joins on either machine by pressing a button.
- [ ] The session generates a region from placeholder room bitmaps and builds it in 3D. All machines see the same region from the same seed.
- [ ] Players fight placeholder enemies with class 1's kit, and combat has its intended weight (hit-pause, wind-up, follow-through).
- [ ] Enemies drop generated gear. Players pick it up, equip it, and see it on their character. Gear can be inspected up close.
- [x] Players gain XP and levels.
- [ ] Players travel between two regions through a load screen, together.
- [x] One test modifier changes generation end to end.
- [ ] Characters and worlds save and load separately; a character can join a different world.
- [x] Basic sounds play for hits, footsteps and UI.
- [ ] Every menu needed for the above is navigable by gamepad.
- [ ] The art style has been chosen (Q5) and the pipelines produce it.

## Dependency graph

Legend: gray = done, purple = design work (`D`), amber hexagon = open decision (`Q`, see [decisions.md](decisions.md)), teal = engineering (`E`), coral = milestone or branch.

```mermaid
flowchart TD
  F0["Foundations ✓<br/>seeds, contact sheets, input,<br/>CI, OKLab dyes, pixel SDF"]:::done

  D1["D1 Combat brief ✓"]:::done
  D2["D2 Room authoring spec ✓"]:::done
  D4["D4 Stats, items,<br/>co-op rules ✓"]:::done
  D5["D5 Progression basics ✓"]:::done
  D6["D6 Item set 1 rulebook"]:::design
  D8["D8 UI and session flows ✓"]:::done

  Q4{{"Q4 Character vs<br/>world ownership ✓"}}:::done
  Q5{{"Q5 Art style ✓"}}:::done
  Q6{{"Q6 Mesh mask channels"}}:::decision
  Q11{{"Q11 Transport mix ✓"}}:::done
  Q16{{"Q16 Mixed-session camera ✓"}}:::done

  E1["E1 Combat prototype ✓"]:::done
  E2["E2 Transport spike ✓"]:::done
  E3["E3 Game state core ✓"]:::done
  E4["E4 Sessions and joining ✓"]:::done
  E5["E5 Mapgen layout ✓"]:::done
  E6["E6 World realization ✓"]:::done
  E7["E7 Enemies and AI ✓"]:::done
  E8["E8 Style test ✓"]:::done
  E9["E9 Body, skeleton,<br/>animation ✓"]:::done
  E10["E10 Gear generator,<br/>inspection view"]:::eng
  E11["E11 Loot and inventory ✓"]:::done
  E12["E12 Saves ✓"]:::done
  E13["E13 Regions and travel ✓"]:::done
  E14["E14 Modifier hook ✓"]:::done
  E15["E15 Basic audio ✓"]:::done
  E16["E16 UI shell ✓"]:::done
  E17["E17 XP and levels ✓"]:::done
  E18a["E18a Room editor: 2D ✓"]:::done
  E19["E19 Stats and<br/>damage model ✓"]:::done
  E20["E20 Down, revive<br/>and death ✓"]:::done

  M1(["M1 Engine core:<br/>branch point"]):::ms

  F0 --> E1
  D1 --> E1
  F0 --> E5
  D2 --> E5
  F0 --> E10
  E1 --> E3
  E2 --> E3
  E2 --> Q11
  E3 --> E4
  Q11 --> E4
  D8 --> E4
  Q16 --> E4
  D8 --> E16
  E1 --> E7
  E3 --> E7
  E6 --> E7
  D1 --> E7
  E5 --> E6
  E6 --> E8
  E8 --> Q5
  Q5 --> E9
  Q5 --> E10
  E9 --> E10
  Q6 --> E10
  D6 --> E10
  E3 --> E11
  D4 --> E11
  D8 --> E11
  E10 --> E11
  E3 --> E12
  Q4 --> E12
  E4 --> E13
  E6 --> E13
  E5 --> E14
  D2 --> E18a
  E5 --> E18a
  E1 --> E15
  E3 --> E17
  D4 --> E17
  D5 --> E17
  D4 --> E19
  E1 --> E19
  E19 --> E11
  E19 --> E17
  D4 --> E20
  E3 --> E20
  E13 --> E20

  E4 --> M1
  E7 --> M1
  E11 --> M1
  E12 --> M1
  E13 --> M1
  E14 --> M1
  E15 --> M1
  E16 --> M1
  E17 --> M1

  subgraph POST["After M1: parallel branches"]
    B1(["Vertical slice:<br/>biome 1, 3 enemies + boss"]):::ms
    B2(["Browser online<br/>(dev mode)"]):::ms
    B3(["Transmog and dye UI"]):::ms
    B4(["Full audio and music"]):::ms
    B5(["Skill trees"]):::ms
    B6(["World shaping"]):::ms
    B7(["Co-op balance"]):::ms
    B8(["Economy and crafting"]):::ms
    B9(["Quests and story"]):::ms
  end

  M1 --> POST
  D3["D3 Biome 1 content"]:::design
  E18b["E18b Room editor:<br/>3D preview ✓"]:::done
  D7["D7 Generation<br/>influence v1"]:::design
  Q3{{"Q3 Co-op difficulty"}}:::decision
  Q13{{"Q13 Transmog granularity"}}:::decision
  Q14{{"Q14 Setting and lore"}}:::decision
  Q5 --> D3
  E18a --> E18b
  E6 --> E18b
  E18b --> D3
  D3 --> B1
  Q11 --> B2
  Q13 --> B3
  D7 --> B6
  Q3 --> B7
  Q14 --> B9

  classDef done fill:#F1EFE8,stroke:#5F5E5A,color:#444441
  classDef design fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef decision fill:#FAEEDA,stroke:#854F0B,color:#633806
  classDef eng fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef ms fill:#FAECE7,stroke:#993C1D,color:#712B13
```

## Work items

### Design work (owner: Travis, with Claude drafting where noted)

Ordered by what they unblock. The top of this list is the next design work to do.

| ID | Work | Unblocks | Doc |
|---|---|---|---|
| D6 | **Item set 1 rulebook**: allowed parts, proportion ranges, material palette, motif library. | E10 | [gear-rendering.md](systems/gear-rendering.md), `content/item-sets/` |
| D3 | **Biome 1 content**: room set, mob pool, boss, region definition (Beginner Forest). Q5 is settled (dither), so each biome needs a dither palette (`data/palettes/`), plus any its special tiles need. | Vertical slice | `content/biomes/` |
| D7 | **Generation influence v1**: one NPC, item or skill that steers generation. | World-shaping branch | [world-shaping.md](systems/world-shaping.md) |

Done:

| ID | Work | Finished | Doc |
|---|---|---|---|
| D5 | **Progression basics** (Q40): XP from enemies, bosses and quests, a level-difference multiplier with no bonus for higher-level enemies, quest XP as a share of the level's whole requirement, points per level in four bands with no level cap, HP growing with level and MP not, class starting spreads, a major attribute bonus about 3× a minor one, enemy level from the region, points spent recorded for a later respec, and the level-up screens. Every number is a placeholder to tune in play. Left open: co-op XP for high-level friends (Q41, with Q3) and enemy stats per level. | 2026-12-13 | [progression.md](systems/progression.md) |
| D4 | **Stats, items and co-op rules**: seven attributes and how stats stack, crits, damage tags, and damage reduction as multiplied layers, blocks included (Q37); eleven gear slots, light weapons as the only dual-wieldable class, item data, affixes, seven rarities and the drop roll (Q38); no friendly fire, going down, reviving, dying, party wipes and XP in co-op (Q39). Attribute numbers are left to D5. | 2026-12-13 | [stats.md](systems/stats.md), [items-loot.md](systems/items-loot.md), [multiplayer.md](systems/multiplayer.md#down-death-and-revive-q39) |
| D8 | **UI and session flows**: session flows, safe areas, local join and leave, and the mixed-session camera (Q21, Q22, Q16); the HUD and player colours (Q31); the inventory and Gear screens, with safe-area-only changes and two local players sharing the screen (Q32); per-player loot (Q33, for D4); pausing (Q34). Split screen gives each pane its own minimap, with no full map while split. Left as open details: buffs and debuffs on the HUD, the weapon-set display, exact gear slots and off-hand rules (D4, D6), where skills are assigned. | 2026-12-12 | [ui.md](systems/ui.md), [multiplayer.md](systems/multiplayer.md) |
| D2 | **Room authoring spec**: room format v1 (Q17: PNG + JSON sidecar, per-room palette, tile registry, connectors keyed by shape and tiles), with the forest tile registry and four sample rooms in `content/rooms/forest/`. Props, encounters, scatter areas, height and sealed connectors come later. | 2026-12-11 | [room-format.md](systems/room-format.md) |
| D1 | **Combat brief**: control scheme, feel targets, four test classes (Knight, Barbarian, Scholar, Ranger) and three prototype enemies. Gaps still open are tagged *Open* in combat.md; numbers it left open got E1 placeholders in each content spec. | 2026-12-10 | [combat.md](systems/combat.md), [content/classes/](content/classes/), [content/enemies/](content/enemies/) |

### Engineering (owner: Claude)

| ID | Work | Notes |
|---|---|---|
| E4 | Sessions and joining: host, join by code, drop-in and drop-out, mixed local and remote players | Done (2026-12-13). `SessionNetwork` opens a running session over ENet with UPnP, joins by code with a password and version check, and falls back to single-player; and the split-screen camera with edge arrows (Q16) frames each machine's players; joining only in safe areas and rejoining as a character already in the session (Q21) came with E13; menus came with E16; and a returning player comes back as they left (Q36) ([multiplayer.md](systems/multiplayer.md#sessions-and-joining-e4)). |
| E6 | World realization: layout to 3D, height, occlusion fade, navigation, spawn points | Done (2026-12-11). The height layer and relative heights (Q25), basic heightmaps for the forest rooms, `RegionMap` (tiles, heights, void fill, spawns, arrivals; golden-tested), chunked meshes and one-sided collision with ledges, fighters and projectiles following the floor, a Recast navmesh per size class, the dithered wall fade (Q26), and the main scene playing a generated region ([world.md](systems/world.md#realization-e6)). The E1 arena is behind `-- --arena`. |
| E5 | Mapgen layout: room loading, connectors, placement, critical paths, branches, loops, repair, exit zones | Done (2026-12-11). Pure data, golden-tested, contact sheet. The room loader (from bytes) and validator (`RoomLoader`, `TileRegistry`), which CI runs over `content/rooms/`, and room files shipped raw in exports. Layout, first part: region definitions (`data/regions/`), orientations (Q23), critical paths between exit zones with backtracking and attempt retries, branches, a loop closing with curved or straight generated corridors and their spawn groups (Q24), a contact sheet and golden tests ([mapgen.md](systems/mapgen.md)). `Placeholder_Exit_B` (a copy of Village A's exit, leading to `village_b`) stands in for the second exit until D3. |
| E7 | Enemies and AI: the three prototype spirits, threat targeting, groups that wait to be engaged | Done (2026-12-11). Enemies notice and lose interest through threat alone (Q28): damage and witnessed deaths raise an enemy's threat toward the party, it holds while fighting continues nearby, then decays until the enemy goes home, keeping its damage. Enemies walk the region's navmesh by size class and spread around their target. Enemy definitions are JSON in `data/enemies/` (Q19), and a region's `mob_pool` and `group_size` drive `SpawnPlan` (golden-tested). Specs in `docs/content/enemies/`. Threat numbers, group sizes and spawn spacing are placeholders to tune in play. |
| E8 | Style test: one room in 2–3 candidate styles, side by side | Done (2026-12-11): parametric trees and rocks dressing regions from a feature kit (Q27), and three candidate looks (lit, dither, engraved) compared in play and side by side. Q5 chose dither (2026-12-12): named palettes in `data/palettes/`, chosen per kit and per tile and applied per pixel through the stencil buffer (water has its own); characters draw outside the passes, and the other looks are gone ([art-direction.md](systems/art-direction.md#the-look-q5)). |
| E9 | Base body, skeleton, animation pipeline (stock library retargeting) | Done (2026-12-14). The UAL2 mannequins (Q42) and about 90 stock clips pulled from the asset vault (Q43); players are animated bodies in play, driven by their fighter state (so replicas animate too): directional locomotion, attacks whose wind-up, strike and recovery are stretched onto the action timeline at any attack speed, block, hit react, down, revive and death, with the timing bars kept alongside ([characters-animation.md](systems/characters-animation.md#in-game-e9)). Left for later: hand-keyed crossbow fire and reload (the pistol clips stand in) and parries (the block shows), a body and skin tone chosen by the character (a placeholder per player colour for now), and weapons in hand (E10). |
| E10 | Gear generator: layered armour, materials, weathering masks, dyes on meshes, motifs; basic inspection view | Builds on OKLab and PixelSdf. |
| E11 | Loot and inventory: drops, pickup, equip, transfers that fail toward duplication | Done (2026-12-14). Item data, affixes and the drop roll as JSON (Q38), per-player drops rolled by the host from each player's seeded streams and sent only to their machine (Q33), pickup, dropping, equipping and affixes as host commands that fail toward duplication, gear feeding `apply_stats()` (threat and armour layers included), character save version 4, and the inventory, Gear and Character pages with two local players sharing the screen (Q32) ([items-loot.md](systems/items-loot.md#loot-and-inventory-e11), [ui.md](systems/ui.md#inventory-e11)). Placeholder item set, weapon classes and loot tables; gear doesn't show on the body until E10 (`BodyView.show_gear` is the hook). |
| E12 | Saves: character and world saves (seeds + modifiers + deltas) | Done (2026-12-12). Character and campaign records with versions and upgrade steps, sealed as obfuscated JSON (Q35) and written through a platform storage service with a backup copy; characters join sessions as their own saves and the host sends each change back to their machine; campaigns keep each region's seed, modifiers and explored map. `-- --campaign=NAME` and `--character=NAME` until E16's pickers; `tools/save-tool/` opens saves ([persistence.md](systems/persistence.md#saves-e12)). |
| E13 | Regions and travel: load screens, exit zones, moving the party between regions | Done (2026-12-12). Placeholder towns (Village A, Village B) at either end of the forest; the host travels at an exit with a confirmation, never mid-fight (Q22's proposed rule); every machine builds the region from the host's `RegionTicket` (seed, modifiers, arrival) behind a load screen and the host waits for all of them; joiners get the current ticket. Safe areas (towns, checkpoint rooms) gate new characters joining (Q21) ([world.md](systems/world.md#regions-and-travel-e13)). |
| E14 | Modifier hook: one test modifier end to end through generation | Done (2026-12-11). Modifiers belong to the world, and characters can carry some (Q29). Typed records with neutral-default hooks (`GenModifier`, `GenModifiers`, `src/mapgen/modifiers/`); the first kind, `room_tag_weight`, multiplies the weight of rooms with a tag (new room tags `treasure` and `lair`, also in the room editor) in side branches. Layouts record their modifiers; canonical order makes the set the same whoever hosts. Golden-tested; the main scene and layout sheet take `-- --modifier=room_tag_weight,tag=lair,factor=4`. Carrying modifiers on characters and saving them waits for E12, sending them to joining machines for E13 ([world-shaping.md](systems/world-shaping.md#modifiers-e14)). |
| E15 | Basic audio: layered samples with randomised pitch and variant | Done (2026-12-11). Sound events in `data/audio/sounds.json`, layered and randomised in pitch, volume and variant, with placeholder clips synthesized from small recipes (Q30). Hits, deaths, explosions, footsteps by tile material, and UI sounds on every button (E16 menus get them for free); one listener over this machine's players; buses with a limiter. Works in the web build ([audio.md](systems/audio.md#basic-audio-e15)). |
| E16 | UI shell: main menu, settings, pause, HUD frame, gamepad focus everywhere | Done (2026-12-12). `src/main.tscn` opens the main menu (single-player and host pick or start a campaign; join picks a character and types the code on an on-screen keyboard); dev flags skip it. Select (Esc) opens a pause menu owned by that player's device, pausing unless another machine is connected (Q34): open to multiplayer in safe areas with the code, settings (volumes, full screen), dev tools, leaving (Q21). Local players pick or make saved characters to join. The Q31 HUD frame: panels down the left with player colours (assigned by the host in join order), class icon, HP/MP/XP bars and the two + shapes ([ui.md](systems/ui.md#menus-e16)). |
| E17 | XP and levels: the XP curve, enemy and quest XP, the level-difference multiplier, points per level and HP growth from `data/progression.json` (class starting spreads are already in `data/stats.json`); points spent per attribute in the character save; the attribute screen after a level-up, then the skills screen (Q40). | Done (2026-12-13). `data/progression.json` and `ProgressionTable`; regions have a challenge level and enemies scale with it (+10% HP and damage per level, as proposed); the host awards every living player each kill's XP through their own level-difference multiplier (Q39, Q41 open) and sends progress to every machine; the character save (version 2) records points spent per attribute; Start opens the attribute screen after a level-up, then the skills screen, where skill points bank ([progression.md](systems/progression.md#xp-and-levels-e17)). A level-up refills HP and MP, behind a data flag. Quest XP is a formula only until quests exist. |
| E19 | Stats and damage model: attributes and derived stats, additive bonuses per stat, crits and supercrits, damage tags, reduction layers with blocks as a layer (Q37). Replaces E1's flattened class stats and its "higher of block and defense" rule. | Done (2026-12-13). Attribute point values and class starting spreads in `data/stats.json`, a `StatSheet` per fighter with buffs on top, damage tags and seeded crits and supercrits on every hit (replicated and shown), multiplied reduction layers with blocks as one and enemy resistance with tag modifiers, and every derived stat applied: max HP and MP, move speed, attack speed and skill wind-up through timeline rates, cooldown rate, parry window, projectile speed, threat, MP regen, consumable effectiveness and buff strength ([stats.md](systems/stats.md#stats-and-damage-e19)). E17's points and E11's gear go through `PlayerFighter.apply_stats()`. Starting spreads move new characters a few percent off D1's timings: a tuning question. |
| E20 | Down, revive and death: the death and revive bars, death loss, revival at safe areas, party wipes, and gating travel and boss rooms on downed players (Q39). Replaces E1's respawn timer. | Done (2026-12-13). `data/down.json` and `DownRules`; players go down at 0 HP, teammates revive them by holding Interact, and an empty death bar kills them; the host takes the death loss (character save version 3 adds gold); the dead come back when a standing player reaches a town or checkpoint room; a wiped party comes back at the checkpoint reached in its region, else its last town, else an earlier region's checkpoint (campaign version 2 keeps them), with the region's enemies back; nobody travels while a player is down, and anyone standing leads while the host's player is dead. Boss rooms aren't built yet; their gate asks `downed_players()` ([multiplayer.md](systems/multiplayer.md#built-e20)). |
| E18a | Room editor, 2D: client-side web app in plain JS on Pages (Q18). Paints rooms by named tile from the JSON registries, writes the sidecar's palette, places markers with their radii drawn over the tiles, shows cursor coordinates, saves PNG and sidecar straight into a picked folder, and shows the authoritative validator's results through a small page of the web build. | Done (2026-12-11): [room-editor.md](systems/room-editor.md). Came before the rest of E5, since Travis held off on more rooms until it existed. Not needed for M1. Painting height layers (Q25) added 2026-12-15. |
| E18b | Room editor, 3D preview: embeds the web build to show the room built in 3D. Props, encounters and scatter areas join the editor as their formats arrive. | Done (2026-12-11): the validator's web build also builds each valid room with E6's realization (`RoomPreview`) and shows in a split of the stage, with an orbit camera ([room-editor.md](systems/room-editor.md)). Props, encounters and scatter areas still join it as their formats arrive. |

Done:

| ID | Work | Finished | Notes |
|---|---|---|---|
| E3 | Game state core: commands, entities, host-authoritative replication, simulation separate from presentation. `GameSession` replicates the arena over ENet with compact per-client snapshots, predicts each client's own movement, judges blocks and parries on the defender's screen, and runs single-player through the same path. | 2026-12-10 | Details in [multiplayer.md](systems/multiplayer.md#game-state-core-e3). Joining by code, drop-in and mixed sessions are E4. |
| E2 | Transport spike: desktop over ENet, desktop and browser over WebRTC with a local Node signaling server, and one host taking both through `MultiplexPeer`. | 2026-12-10 | Settled Q11 (ENet for desktop, WebRTC for browsers, desktop hosts take both). Findings in [multiplayer.md](systems/multiplayer.md#transport-spike-e2). The spike scene (`src/dev/transport_spike/`) is throwaway; `src/platform/net/` and `tools/signaling/` are a starting point for E3/E4. |
| E1 | Combat prototype: capsules, camera, movement, the control scheme, the test classes' kits, hit-pause, block and parry. Playtests added aim lock, angular-remapping aim assist, a radial aim deadzone, timing bars and a wider, more top-down camera. | 2026-12-10 | The arena (`src/combat/arena/`) is the main scene. The simulation (`CombatWorld`, fighters, rules) is the starting point for E3 and E7. |

### Branches after M1

| Branch | Needs | Notes |
|---|---|---|
| Browser online (dev mode) | Q11 ✓ | First branch: target relatively early (Q7). Desktop hosts take browser players through `MultiplexPeer`, so desktop builds ship webrtc-native (LFS or a CI fetch: Q11's open detail). Includes estimating VPS load (signaling and relay) by active player count, to judge whether it can safely serve a small community. |
| Vertical slice | D3, Q5 | One biome, one class, three enemies and a boss, about 15 minutes, networked co-op. |
| Transmog and dye UI | Q13 | |
| Full audio and music | | Adaptive stems, richer sound design. |
| Skill trees | | Includes upgrades that act on the world. |
| World shaping | D7, Q12 | Steering generation, regeneration rhythm, later player-designed layouts. |
| Co-op balance | Q3 | |
| Economy and crafting | | Not yet discussed. |
| Quests and story | Q14 | Not yet discussed. |

## Suggested order

Two tracks run side by side before they meet:

- **Combat and network track:** D1 ✓ → E1 ✓, E2 ✓ → E3 ✓ → E4, E7 ✓.
- **World track:** D2 ✓ → E5's loader and validator ✓ → E18a ✓ (the 2D room editor, [room-editor.md](systems/room-editor.md)) → E5's layout ✓ → E6 ✓ → E8 ✓ → Q5 ✓ (dither) → E9 ✓, E10. The editor's 3D preview (E18b) ✓ landed after E6, ahead of D3.

Then loot, saves, travel, levels and UI close out M1. Saves (E12) ✓ came first, then regions and travel (E13), then the UI shell (E16) ✓, then stats (E19) ✓, XP and levels (E17) ✓, down, revive and death (E20) ✓ and loot and inventory (E11) ✓. M1's gear line still waits for E10: gear has to show on the character and be inspectable.
