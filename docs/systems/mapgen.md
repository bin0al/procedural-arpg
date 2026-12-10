# Map generation

Layouts are built from hand-made room bitmaps joined by connector rules. The room is the unit of design: larger structures emerge from rules on individual rooms, not from special-case code. *Settled.*

## Dependencies

- Needs: Foundations (Seeds, contact sheets), D2 (room authoring spec).
- Unlocks: E5 (mapgen layout), then E6 (world realization), E14 (modifier hook), D3 (biome content).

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
- Leftover connectors are sealed (a bricked-up arch, a collapsed doorway), hinting at secrets, later unlocks or atmosphere. *Proposed.*
- Room outlines are smoothed for caves and forests and kept crisp for built architecture, chosen per room. *Proposed.*

### Nesting and height

- A smaller room can sit inside a larger room's empty space. In 3D, that space becomes a courtyard, chasm or pit, and the nested room an island, a building or a raised platform. *Proposed.*
- No stacked levels: a map never has one walkable area above another. Going up or down a level uses an exit, and each level is its own map. *Leaning.*
- Height within a level is a design tool: raised areas create one-way movement (dropping off a ledge) and natural walls in combat. *Leaning.*
- Connectors can carry a height value, so rooms at different elevations join by stairs or ramps. *Proposed.*

## Technical

- Rooms are bitmaps of arbitrary size. Transparent pixels are ignored by every rule, so rooms can nest inside another room's void. There is no global grid.
- **Connectors** are keyed pixel patterns. A valid join overlays identical patterns into one shared seam. Keys must match exactly.
- **Collision** is pixel-exact (bounding boxes are irrelevant). Only connector pixels may overlap.
- **Spine connector types:** a room containing a spine-type connector may only be placed by attaching through that type. This guarantees continuous roads, rivers and walls. Each spine grows from a single root.
- **Order:** paths between exit zones (growth steered toward unmet zones) → side branches → loop closing.
- **Exit zones:** exit rooms must land inside designated zones. Only relative positions matter, since regions are separated by load screens.
- **Repair:** on failure, remove the whole branch (subtree) near the failure and regrow. After N attempts, regenerate the region. Attempt seeds are derived from the main seed.
- **Generated corridors:** pathfind through empty pixels with clearance, use a straight segment perpendicular to each connector, smooth the path, and stamp the endpoint keys. Both ends must use the same key type.
- Room **layout** (bitmap) is separate from **theme** (materials, props, mob pool, lighting), so layouts are reusable across regions.
- Generators are pure: `(definition, seed, modifiers) -> layout data`, in `src/mapgen/`, with no scene tree. Golden-seed tests and a contact sheet are required.
- The pixel legend for room bitmaps is defined by D2 and recorded here once agreed.
- Inputs for D2 from D1: enemies wait in groups at spawn markers for players to approach, rather than spawning continuously ([combat.md](combat.md)). Checkpoint rooms ([world.md](world.md)) need a way to be marked.

## Open questions

None yet beyond D2's content.
