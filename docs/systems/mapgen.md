# Map generation

Layouts are built from hand-made room bitmaps joined by connector rules. The room is the unit of design: larger structures emerge from rules on individual rooms, not from special-case code. *Settled.*

## Dependencies

- Needs: Foundations (Seeds, contact sheets), D2 (room authoring spec).
- Unlocks: E5 (mapgen layout), then E6 (world realization), E14 (modifier hook), E18 (room editor), D3 (biome content).
- Decisions: Q17 (room format), Q18 (room editor), Q19 (JSON definitions).

## Design

### Generation flow

1. Critical paths between exit zones (for example, Town A to Town B). *Settled.*
2. Side paths grown from open connectors, up to a room count or space limit. *Settled.*
3. Loop closing: unused connectors within a set proximity get a generated passage between them. *Settled.*

### Emergent structures

- Features unique to a tileset add up to cohesive structures through the connector rules. *Settled.*
- **The early road:** a wide, straight road connector, used by both town exits, forces a simple straight path between Town A and Town B. Side paths branch off it into normal generation. *Settled.*
- Road rooms may only attach through road connectors (the spine rule), and jog pieces allow gentle bends without breaking the guarantee. *Proposed.*
- Other spine candidates: rivers, city walls, mine-cart rails, cliff edges, chasms, a dungeon's descending stairs. *Proposed.*

### Loops and shortcuts

- Prefer connector pairs that are close in a straight line but far apart by walking distance; those make loops worth having. *Proposed.*
- Shortcuts must not skip gates or bosses on the critical path, unless they are one-way, openable only from the far side. *Proposed.*

### Hand-made versus generated

- Exit areas and their approaches stay hand-made rooms; generated corridors are mostly for closing loops among dead ends. *Settled.*
- **Exit rooms are designed one by one for their destination.** They're the player's first sight of a region and hint at what lies beyond: stone ruins and a stair into darkness for a dungeon, a small log wall and gate that opens into wide areas for the home village, a run of rooms that widen and show more and more civilization up to a town's gates. *Settled.*
- An approach that spans several rooms is a chain of rooms whose connector shapes only fit each other, so it assembles in order with no special code. *Settled.*
- **Transition rooms** blend one tile set into another (a forest path climbing into rock), so rooms from different sets meet inside one region without a load screen. Because connector keys include the tiles beneath them (Q17), sets only meet through such rooms. *Leaning.*
- **Props:** hand-placed props and encounters carry environmental storytelling (an ambush around a ransacked cart, a curated mansion); scatter areas fill the rest by rules (a messy dungeon's barrels). Every room can use both. *Settled.*
- **Room scale:** 1 px = 1 m (Q17). A 2 m gap is the narrowest players pass and works as a deliberate choke point in co-op; 1 m gaps are for small creatures (or a shrunken player). Normal paths are 3–4 m and fight spaces 6–8 m or more. *Leaning* (the widths; the scale is Settled).
- Leftover connectors are sealed (a bricked-up arch, a collapsed doorway), hinting at secrets, later unlocks or atmosphere. *Proposed.*
- Room outlines are smoothed for caves and forests and kept crisp for built architecture, chosen per room. *Proposed.*

### Nesting and height

- A smaller room can sit inside a larger room's empty space. In 3D, that space becomes a courtyard, chasm or pit, and the nested room an island, a building or a raised platform. *Proposed.*
- No stacked levels: a map never has one walkable area above another. Going up or down a level uses an exit, and each level is its own map. *Leaning.*
- Height within a level is a design tool: raised areas create one-way movement (dropping off a ledge) and natural walls in combat. *Leaning.*
- Connectors can carry a height value, so rooms at different elevations join by stairs or ramps. *Proposed.*

## Technical

### Room format (Q17)

The file-level details (fields, markers, validator errors) are in [room-format.md](room-format.md).

- A room is `<name>.png` plus `<name>.json` in `content/rooms/`, at 1 px = 1 m. Rooms are any size. Transparent pixels are outside the room and ignored by every rule, so rooms can nest inside another room's void. There is no global grid.
- **Palette:** the sidecar maps each colour the PNG uses to a tile: `{ "tile": "forest.grass" }`, or `{ "tile": "forest.grass", "connector": true }` for connector pixels. A colour means nothing outside its own room; every rule reads tile IDs.
- **Tile registry** (JSON, Q19): each tile must set every required field, or the validator rejects it: `name`, `walkable`, `blocks_sight`, `material` (one family per tile, driving footsteps, impacts and decals), and later others. Tile `tags` (`wet`, `flammable`, …) hold gameplay interactions that cut across materials, added when a mechanic needs one.
- **Size classes:** a gap N px wide passes creatures up to class N (1 small, 2 players and normal enemies, 3+ large). Navigation uses one navmesh per class. Realization must keep widths: smoothing an outline never narrows a gap below its pixel width.
- **Connectors** are 8-connected blobs of connector pixels (so angled ones count as one). Each blob must touch the room's outer edge (which gives its facing), and no two blobs may touch. A join overlays two connectors into one shared seam: their shapes and the tile under every pixel must match exactly, compared by tile ID. The same shape over different tiles is a different key. Properties a connector needs beyond that (height, spine type) go in the sidecar, keyed by blob.
- **Orientation (Q23):** layout may turn a room by quarter turns and mirror it east–west or north–south, giving up to 8 placements, unless its tags `no_rotate`, `no_mirror_ew` or `no_mirror_ns` forbid it. Markers move with the room. Connector keys are compared after orienting both rooms.
- **Collision** between rooms is pixel-exact (bounding boxes are irrelevant). Only connector pixels may overlap.
- **Sidecar contents:** palette; room tags (exit destination, checkpoint, boss, …), weight and count limits; markers (spawn groups, chests); hand-placed props and NPCs; trigger areas; encounters that group them; scatter areas with rules (density, prop pool). Positions are room pixels. Prop footprints come from the prop's definition, and the validator checks them against terrain. Sidecars carry a `format_version`.
- **Loader and validator:** the loader takes bytes (PNG + JSON), not `res://` paths, so repo rooms, the editor's preview and any later custom rooms (Q20) share one path. The GDScript validator is authoritative: CI runs it over `content/rooms/`, the game runs it before using a room, and the editor preview reports its results. Godot packs only imported textures into exports, not the source PNG, so room PNGs must be exported as raw files (a "Keep File" import, or an export include filter for `content/rooms/`).
- **Authoring:** the room editor (Q18, E18). Until it exists, any paint program plus a hand-written sidecar works.
- **Filling the void:** after layout, realization fills transparent space with the nearest wall tile (an exact integer distance transform, as in `PixelSdf`), so a forest region sits inside thick forest.

### Layout

- **Spine connector types:** a room containing a spine-type connector may only be placed by attaching through that type. This guarantees continuous roads, rivers and walls. Each spine grows from a single root.
- **Order:** paths between exit zones (growth steered toward unmet zones) → side branches → loop closing.
- **Exit zones:** exit rooms must land inside designated zones. Only relative positions matter, since regions are separated by load screens.
- **Repair:** on failure, remove the whole branch (subtree) near the failure and regrow. After N attempts, regenerate the region. Attempt seeds are derived from the main seed.
- **Generated corridors:** pathfind through empty pixels with clearance, use a straight segment perpendicular to each connector, smooth the path, and stamp the endpoint keys. Both ends must use the same key type.
- Tiles belong to the room (Q17): a room is part of its tile set and isn't reskinned for other biomes. What a region still supplies (lighting, the mob pool behind role-tagged spawn markers, scatter pools) is D2's to settle.
- Generators are pure: `(definition, seed, modifiers) -> layout data`, in `src/mapgen/`, with no scene tree. Golden-seed tests and a contact sheet are required.
- Inputs for D2 from D1: enemies wait in groups at spawn markers for players to approach, rather than spawning continuously ([combat.md](combat.md)). Checkpoint rooms ([world.md](world.md)) need a way to be marked. So do boss rooms, the room before each (the party gathers there), and the entrance gate between them (Q22).

## Open questions

- Q20: player-made rooms and themes.
