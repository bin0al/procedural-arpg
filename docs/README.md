# Docs

Design and technical documentation, split so that a task only needs to read the docs for the system it touches. CLAUDE.md holds the rules that apply to every task; everything system-specific lives here.

## Start here

| Doc | What it holds | Read when |
|---|---|---|
| [vision.md](vision.md) | Pillars, tone, references, balance philosophy | Any design discussion |
| [roadmap.md](roadmap.md) | Dependency graph, milestones, design queue | Choosing what to work on next |
| [decisions.md](decisions.md) | Every decision (open and settled) with its ID | Before deciding anything; when a doc cites a `Q` ID |

## Systems

One file per system. Each holds both the design (what the player experiences) and the technical rules (how it's built), so a task reads one file.

| Doc | Covers |
|---|---|
| [systems/combat.md](systems/combat.md) | Camera, controls, combat feel, readability |
| [systems/multiplayer.md](systems/multiplayer.md) | Sessions, local and online players, joining, transport |
| [systems/mapgen.md](systems/mapgen.md) | Room bitmaps, connectors, layout generation |
| [systems/room-format.md](systems/room-format.md) | Room PNG and JSON sidecar, tile registry, validator rules |
| [systems/room-editor.md](systems/room-editor.md) | The web room editor: using it, how it works, running it locally |
| [systems/world.md](systems/world.md) | World map, regions, dungeons, travel, regeneration |
| [systems/world-shaping.md](systems/world-shaping.md) | Generation as progression: modifiers, steering, player-designed layouts |
| [systems/stats.md](systems/stats.md) | Attributes, stat stacking, crits, damage and damage reduction |
| [systems/items-loot.md](systems/items-loot.md) | Gear slots, item data, affixes, rarity, drops, co-op loot rules |
| [systems/gear-rendering.md](systems/gear-rendering.md) | Gear meshes, materials, weathering, dyes, motifs, inspection screen |
| [systems/characters-animation.md](systems/characters-animation.md) | Base body, skeleton, animation, enemy shapes |
| [systems/progression.md](systems/progression.md) | XP, levels, skill trees |
| [systems/persistence.md](systems/persistence.md) | Character and world saves |
| [systems/ui.md](systems/ui.md) | Menus, HUD, inventory, session flows |
| [systems/art-direction.md](systems/art-direction.md) | Visual style, palette, lighting |
| [systems/audio.md](systems/audio.md) | Sound effects and music |

## Content

[content/](content/README.md) holds specs for specific authored content (classes, enemies, biomes, item sets). Content docs shrink as their data moves into `data/` and `content/` in the project.

## Conventions

**Status tags.** Every design item carries one:

- **Settled**: decided; change only deliberately.
- **Leaning**: the current direction, likely to hold but not locked.
- **Proposed**: raised during planning, not yet adopted.
- **Open**: needs a decision. Claude flags these and never decides them alone.

**IDs.** Decisions are `Q#` and live only in [decisions.md](decisions.md); other docs cite the ID instead of restating the question. Roadmap work items are `D#` (design work), `E#` (engineering) and `M#` (milestones), defined in [roadmap.md](roadmap.md).

**System doc template.**

```
# <System>
One-paragraph summary.

## Dependencies     roadmap items and decisions this system needs or unlocks
## Design           player-facing behaviour, with status tags
## Technical        rules for building it
## Open questions   Q IDs, one line each
```

**Keeping docs current.** When a decision is made, update decisions.md first, then the system docs that cite it. When a roadmap item finishes, mark it done in roadmap.md (graph class `done`).
