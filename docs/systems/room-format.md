# Room format v1

The file format for rooms and tiles: what a room PNG may contain, its JSON sidecar, and the tile registry. Decisions behind it: Q17 (format), Q19 (JSON). The rules mapgen applies to rooms are in [mapgen.md](mapgen.md). v1 covers what E5 (layout) and E7 (enemy groups) need; [Later](#later) lists what's deliberately left out.

## Dependencies

- Needs: Q17, Q19.
- Unlocks: E5 (loader and validator), E18a ([room editor](room-editor.md)), D3 (room content).

## Files

| File | Holds |
|---|---|
| `data/tiles/<set>.json` | The tile registry for one tile set. |
| `content/rooms/<set>/<room>.png` | The room's shape: one pixel per square metre. |
| `content/rooms/<set>/<room>.json` | The room's sidecar: palette, metadata, markers. Same name as the PNG. |
| `content/rooms/<set>/<room>.height.png` | Optional: the room's [height layer](#height-layer-q25). |

A room belongs to the set of the folder it's in. Its palette may still use tiles from any set, which is how transition rooms blend one set into another.

`content/` has a `.gdignore`, so Godot never imports room PNGs as textures: rooms are read as raw bytes. Files Godot ignores aren't exported on their own, so a small editor export plugin (`src/editor/room_export.gd`) adds every file under `content/rooms/` to each export, byte for byte.

All JSON files carry `"format_version": 1`. Coordinates are `[x, y]` in PNG pixels: origin at the top-left, x to the right, y down. A marker at `[x, y]` sits at that pixel's centre. Distances are in pixels (metres).

## Tile registry

```json
{
  "format_version": 1,
  "set": "forest",
  "tiles": {
    "forest.dense_forest": { "name": "Dense forest", "color": "#043213", "walkable": "none", "blocks_sight": true,  "material": "foliage" },
    "forest.grass":        { "name": "Grass",        "color": "#3bd46d", "walkable": "all",  "blocks_sight": false, "material": "grass" },
    "forest.dirt_path":    { "name": "Dirt path",    "color": "#a59571", "walkable": "all",  "blocks_sight": false, "material": "earth" },
    "forest.long_grass":   { "name": "Long grass",   "color": "#1f8f3f", "walkable": "all",  "blocks_sight": false, "material": "grass" },
    "forest.water":        { "name": "Water",        "color": "#2f7fbf", "walkable": "none", "blocks_sight": false, "material": "water" }
  }
}
```

Tile IDs are `<set>.<name>` in lowercase `snake_case`, and the prefix must match the file's `set`.

| Field | Required | Values |
|---|---|---|
| `name` | yes | Display name for the editor. |
| `walkable` | yes | `"all"` or `"none"`. (`"small"`, passable only by small creatures, is reserved for later.) |
| `blocks_sight` | yes | `true` or `false`. Line of sight for detection and targeting. |
| `material` | yes | `earth`, `grass`, `foliage`, `stone`, `wood` or `water`. Drives footsteps, impacts and decals. Add to the list when a set needs it. |
| `color` | no | `"#rrggbb"`: the colour the editor suggests when a room first uses the tile. It has no meaning in rooms. |

`walkable` and `blocks_sight` together say what a tile is:

| `walkable` | `blocks_sight` | Tile | Realized as (world.md) |
|---|---|---|---|
| `"all"` | `false` | Floor (grass, path, long grass) | Ground fighters walk on. |
| `"none"` | `true` | Wall (dense forest) | A wall block, or the kit's fill features. |
| `"none"` | `false` | Low (water) | A surface below the floor that fighters can't enter but sight, aim and projectiles cross. `material: "water"` makes it water. |

After layout, realization fills the space outside every room with the nearest wall tile (see mapgen.md); low tiles never fill it.

## Room PNG

- Any PNG colour type works (the loader converts to RGBA). Every pixel is either fully transparent (alpha 0) or fully opaque (alpha 255). Turn off antialiasing and soft brushes.
- Transparent pixels are outside the room. Their colour is ignored.
- Every opaque colour must be in the sidecar's palette.
- Enemy spawns, chests and other markers are **not** pixels. They live in the sidecar, over terrain that is fully painted.

### Connectors

Connector pixels are those whose palette entry has `"connector": true`. The colour also names the tile under the connector, so a path that crosses a seam uses a different connector colour from the grass beside it.

- A connector is one **8-connected** blob of connector pixels (diagonal neighbours count, so angled connectors are one blob). Most connectors are a flat line along the room's edge, with walls included at its ends:

  ```
  ..............     W, G, P = connector over dense forest, grass, path
  WWGGGPPPPGGGWW     w, g, p = dense forest, grass, path    . = transparent
  wwgggppppgggww
  ```

- Each blob must touch the outside: at least one pixel must be next to (4-adjacent) a transparent pixel or the image border.
- Two rooms join when every connector pixel of one lands on a connector pixel of the other with the same tile, and every other opaque pixel of each lands on a transparent pixel of the other. A flat connector becomes a shared one-pixel seam. Shaped connectors (angled, or one-way special cases) follow the same rule.
- Shape and tiles together are the key. Two connectors with the same shape but different tiles never join.
- Every room has at least one connector.

## Height layer (Q25)

An optional greyscale PNG, `<room>.height.png`, gives each pixel's floor height: grey level N is N × 0.25 m (`RoomDef.HEIGHT_STEP`). Without one, the room is flat at 0.

- It must be the same size as the room PNG, and grey (red, green and blue equal). Alpha and pixels outside the room are ignored.
- Every pixel of a connector must have the same height. Different connectors may differ.
- Heights are relative: layout raises or lowers the whole room so each joined connector meets its partner level. Only differences within the room matter, so a room's absolute grey levels are arbitrary (the forest rooms sit around 40).
- Neighbouring pixels up to 2 levels (0.5 m) apart form a slope, drawn smooth. More is a ledge: a sheer face that can be dropped off but not climbed, and that navigation doesn't cross.
- Wall tiles stand a fixed height above their own floor height, so a wall on high ground is taller.

The room editor paints it in its heights mode ([room-editor.md](room-editor.md#using-it)), and any image tool that keeps the pixels grey can too. The editor writes 0 outside the room.

## Room sidecar

```json
{
  "format_version": 1,
  "palette": {
    "#043213": { "tile": "forest.dense_forest" },
    "#3bd46d": { "tile": "forest.grass" },
    "#a59571": { "tile": "forest.dirt_path" },
    "#ff00ff": { "tile": "forest.grass", "connector": true },
    "#ff8000": { "tile": "forest.dirt_path", "connector": true }
  },
  "weight": 1,
  "max_count": 2,
  "tags": ["checkpoint"],
  "markers": [
    { "type": "spawn_group", "at": [96, 60], "radius": 6 },
    { "type": "chest", "at": [40, 120], "facing": "s" }
  ]
}
```

| Field | Required | Values |
|---|---|---|
| `format_version` | yes | `1` |
| `palette` | yes | Colour (`"#rrggbb"`, lowercase) → `{ "tile": <tile ID>, "connector": <bool, default false> }`. A colour means nothing outside its room. It may list colours the PNG doesn't use, so the rooms of a set can share one palette and each room adds only its special-case tiles. |
| `weight` | no | Number above 0, default 1. Relative chance of picking this room among the rooms that fit. |
| `max_count` | no | Integer, at least 1. The most copies of this room in one region. No limit by default. |
| `exit` | no | Destination ID, such as `"town_a"`. Makes this an exit room: the region definition maps each destination to an exit zone, and the room is placed only there. |
| `tags` | no | v1 knows six tags: `"checkpoint"` (a safe room for changing loadouts; see world.md); `"no_rotate"`, `"no_mirror_ew"` and `"no_mirror_ns"`, which stop layout from turning the room, mirroring it east–west, or mirroring it north–south (Q23; all are allowed by default); and `"treasure"` (a small reward room with little combat) and `"lair"` (guarantees rare enemies), which describe content for modifiers to weight (Q29). |
| `markers` | no | List of markers, below. |

### Markers

| `type` | Fields | Meaning |
|---|---|---|
| `spawn_group` | `at` (required), `radius` (required, integer ≥ 1), `count` (integer 1–20), `enemy` (an enemy ID from `data/enemies/`) | A group of enemies waiting at `at`, within `radius`, until players approach (combat.md). `count` fixes how many; without it the region's `group_size` decides. `enemy` makes every member that enemy; without it each is rolled from the region's mob pool. A region without a mob pool (a town) has no enemies either way. |
| `chest` | `at` (required), `facing` (`"n"`, `"e"`, `"s"` or `"w"`; default `"s"`) | A chest. Contents come from loot rules, not the room. |

The pixel at `at` must not be a connector. A chest's pixel must be walkable. A spawn group may sit on any tile (in a stand of trees, say, so its members split between the paths around it), but the square of its radius must hold at least `count` walkable, non-connector pixels (at least one without a `count`); its members stand only on those.

## Validator

`RoomLoader` (`src/mapgen/`) loads and validates a room from its PNG bytes and sidecar text, against the tiles in `TileRegistry`; the [room editor](room-editor.md) shows its results as you paint, through the web build. These errors stop a room from loading and fail CI (`tests/unit/mapgen/test_room_content.gd` loads every room). Each names the file and, for pixels, the first few coordinates. To check rooms by hand: `godot_console --headless --path . -s res://src/dev/room_check.gd`.

- A PNG without a sidecar, or a sidecar without a PNG.
- A file that isn't a readable PNG, or a sidecar that isn't valid JSON.
- A height layer that isn't a readable PNG, is a different size from the room, has pixels that aren't grey, or has a connector that isn't level.

- The PNG has partly transparent pixels.
- The PNG has an opaque colour that isn't in the palette.
- The palette names an unknown tile.
- A tile is missing a required field, or has an invalid value.
- The room has no connectors, or a connector doesn't touch the outside.
- A marker sits outside the image or on a connector, a chest isn't on a walkable pixel, or a spawn group's radius covers fewer walkable pixels than its `count` (or none).
- A spawn group `count` outside 1–20, or an `enemy` with no file in `data/enemies/`.
- An unknown field, marker type or tag. This catches typos.
- `format_version` isn't 1.

## Later

Not in v1, added when the work that needs them arrives:

- Per-connector properties (spine type, seal style), keyed by a pixel of the blob. Heights come from the height layer.
- Hand-placed props and NPCs, trigger areas, encounters that group them, and scatter areas with rules (E6, E7, D3).
- Tile `tags` (`wet`, `flammable`, …) and `walkable: "small"`.
- Spawn group roles (a tag the region maps to enemies), once a region's mob pool is designed. Counts and single-enemy groups are in.
