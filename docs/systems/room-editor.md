# Room editor

The in-house tool for painting rooms (E18a): a client-side web app in plain JavaScript, served on GitHub Pages at `/editor/` next to the web build (Q18). It reads and writes [room format v1](room-format.md), shows the game's own validator results as you edit, and shows the room built in 3D by the game itself (E18b).

## Dependencies

- Needs: Q18, room format v1, E5's loader and validator (`RoomLoader`, `TileRegistry`).
- Unlocks: D3 (room content). The 3D preview (E18b) also needs E6's realization.

## Using it

- **Open a folder:** *Open folder…* takes one set's folder (`content/rooms/forest`), all of `content/rooms`, or the repository. In Chrome and Edge, *Save* writes the PNG and sidecar straight back into it, and the browser remembers the folder: next time, *Reopen* asks for permission again. Other browsers can only read the folder, so saving downloads the files.
  - Tile sets come from the folder's `data/tiles` when you open the repository, otherwise from the copy deployed with the editor (`/editor/tiles/`, as of the last push). The header says which. A tile you haven't pushed yet needs the repository open.
- **Paint** by tile, not colour. Each tile in the room's set has a plain swatch and a connector swatch. **X** switches between them.
  - Tools: pencil (B), eraser (E), filled rectangle (R), flood fill (G), path (P), select (M) and pick (I, or Alt+click).
  - Brush size: `[` and `]`; shape, square or circle: O.
  - The eraser makes pixels transparent, which counts as outside the room.
- **Paths** (P) are for curved features like the dirt paths. Click to add points; drag while adding one to pull out its handles.
  - Drag a point or a handle to reshape the path. A point's two handles mirror each other unless you drag one with Alt. Delete removes the selected point, and Ctrl+Z takes back the last one.
  - The path's width is the size field. The pixels it will cover show in the selected tile's colour, and nothing is painted until *Draw path* (Enter); Esc drops it.
  - Undoing a drawn path brings it back for editing, so it can be tuned and drawn again.
- **Copy and paste:** select an area (M) and Ctrl+C or Ctrl+X; Ctrl+V pastes at the cursor. Dragging inside a selection moves it.
  - A paste floats until placed. Drag it, turn it (R), mirror it east–west (F) or flip it north–south (Shift+F), then Enter places it and Esc drops it.
  - Markers inside the area come along, and chests turn with it. Transparent pixels in a paste leave the room underneath as it is.
  - Copied areas carry tiles, not colours, so they paste into any room, including another set's. Delete clears the selection to transparent, and Ctrl+A selects the whole room.
- **Heights** (T, or *Heights*): paints the room's [height layer](room-format.md#height-layer-q25) instead of its tiles. The room shows as a height map (dark low, yellow high, over its own range), with a thin line between pixels at different levels and a thick orange one at a ledge (more than 2 levels, 0.5 m, apart). Zoomed in far enough, each pixel shows its level, and the status bar shows the level under the cursor.
  - *Level* is what the pencil, rectangle, fill and path paint (- and = change it; Pick or Alt+click takes it from the room). Each level is 0.25 m, and only differences within the room matter.
  - Fill changes the 4-connected area at the same level. Raise (U) and Lower (D) move what a stroke covers up or down one level, once per stroke.
  - Ramp (A): drag from one level to another for an even slope between the levels at the two ends, *Size* wide, or across the whole selection if there is one. A ramp steeper than 2 levels a pixel is still a ledge.
  - Heights only change pixels inside the room. Floor painted where there was none takes the highest level next to it, so new floor never drops to a cliff. Copying, cutting and pasting carry levels, as absolute values.
  - A room without a layer is flat: the first height edit, or *Add* in the room panel, adds one at level 40. *Remove* makes the room flat again, and saving then deletes its `.height.png`. Picking a tile goes back to painting tiles.
  - Saving writes `<room>.height.png` (8-bit grey) only when the heights changed. A layer of the wrong size or with coloured pixels loads with a note, and saving fixes it. Resizing a room resizes its layer with it.
- **Markers:** *+ Spawn group* or *+ Chest*, then click in the room. Markers (V) selects and drags them. The panel edits coordinates, radius and facing, and for a spawn group its count (empty for the region's group size) and enemy (*Region pool*, or *All <enemy>* for a group of one kind, listed from the web build). The canvas label shows a count and enemy a marker sets. Delete removes the selected one.
  - Spawn radii are drawn over the tiles, with pixels enemies can't stand on (not walkable, a connector or outside) shaded red.
  - Toggle the radii with H and the connectors with C.
- **Connectors:** the panel lists each connector's side, size and tiles, and which rooms in the set it joins: same shape and tiles, facing each other, in some orientation both rooms allow (Q23). It says how a partner has to be turned or mirrored, and counts another copy of the same room unless its max count is 1. Hover a connector to highlight it; click to centre on it.
- **Reuse a connector:** the panel below Connectors lists every distinct connector in the set (shape, tiles and side), from this room as edited and the others as saved, with where each is used. *Use* pastes one as a floating paste, without leaving the room: drag it to the edge, turn it (R), mirror it (F) or flip it (Shift+F), and Enter places it. *Depth* brings that many pixels of the source room from behind the connector too, e.g. the start of a path. Pasted floor takes this room's levels, not the source's.
- **Room panel:** weight, max count, exit and checkpoint, plus *Layout may turn it*, *Layout may mirror it east–west* and *Layout may mirror it north–south*. Unticking those writes the `no_rotate`, `no_mirror_ew` and `no_mirror_ns` tags (Q23).
- **3D preview** (3, or *3D preview*): the stage splits, and the right half shows the room as the game builds it (E6's realization, dressed by the set's feature kit as in the game, Q27), updated as you edit: floor heights from its [height layer](room-format.md#height-layer-q25), walls, connectors outlined in yellow, spawn radii in pink, chests in gold, and a 1.8 m capsule for scale. The room sits in a small region of its own, so its outside fills with walls as in a layout. While the room has problems it keeps the last valid version. In the preview: drag to orbit, right- or middle-drag to pan, wheel to zoom, F to fit, G for the game's camera angle. Click back on the 2D view to use the editor's keys again.
- **Problems** come from the game's validator. Clicking one centres on its first pixel, and every pixel an error names is outlined in red.
- **Navigate:**
  - Zoom with the wheel; 0 fits the room.
  - Pan with middle- or right-drag, or Space+drag.
  - Undo with Ctrl+Z and redo with Ctrl+Y; save with Ctrl+S.
  - The status bar shows the cursor's coordinates, tile and colour.
- *Reload* reads everything from disk again, e.g. after editing a PNG in another program.
  - Colours the sidecar doesn't name are listed under Tiles, where each can be given a tile.
- *New room…* makes a room in a set, filled with one tile. *Resize…* changes the canvas around an anchor; new pixels are transparent. *Trim* crops the room to the smallest rectangle holding every non-transparent pixel, and any marker outside them, which it keeps and mentions.

## How it works

Plain ES modules in `tools/room-editor/js/`, no build step or dependencies:

| File | Holds |
|---|---|
| `png.js` | PNG decode and encode, done by hand so colours are exact: the browser's image pipeline may colour-manage or premultiply. Reads 8-bit and lower depths, every colour type, and non-interlaced files; writes 8-bit RGBA tagged sRGB, like Aseprite. |
| `format.js` | The room model (pixels as palette indices, and an optional height layer of grey levels), reading and writing the sidecar in the hand-written style (one palette entry or marker per line), and the shared palette. |
| `connectors.js` | Connector blobs (8-connected), their side, tile runs, orientations (Q23), and partners. |
| `project.js` | The project folder (File System Access API) or opened files, loading and saving rooms. |
| `validator.js`, `validator.html` | The validator and preview bridge (below). |
| `view.js`, `tools.js`, `history.js`, `main.js` | Canvas, overlays and the height map; brushes, paths, height tools, and copy and paste; snapshot undo; and the page. |

**Palette.** A set shares one palette. A tile no room in the set has used yet gets the registry's suggested `color`, or a generated one that no room in the set uses. Saving writes the room's own palette entries in their order, then any shared colours it lacks, so saving an unchanged room changes nothing.

**Validator and preview.** The editor never judges or builds rooms itself; it shows what `RoomLoader` says and what the game builds.
- `validator.html` runs the web build (`../index.js`) in a hidden iframe, started with the user argument `--room-service`. Release builds can't be told which scene to run, so the main scene switches to `RoomService` (`src/dev/room_service/`) when it sees that argument.
- The editor posts each change, debounced, as `{set, name, png (base64), height (base64, or empty), sidecar, tile_sets}`. `height` is the room's [height layer](room-format.md#height-layer-q25) as edited (lists of rooms treat `*.height.png` files as part of their room). RoomService parses it with the tile sets as they are on disk and answers with the errors.
- While the preview is open, requests also carry `preview: true`, and RoomService builds each valid room in 3D (`RoomPreview`, next to it). The same iframe is the preview: one web build does both, since each instance costs a lot of memory. Closed, the iframe is 1 px and out of sight; open, the editor lays it (fixed position) over the right half of the stage. It's never moved in the page, which would restart the build. The page fills the iframe (`canvasResizePolicy` 2), and RoomService runs in low-processor mode, so it only redraws when something changes.
- The validator therefore needs the web build next to the editor: on Pages it is, and locally see below. Without it the editor still works, and the problems panel says the validator isn't running.

**Deploy.** CI runs the editor's tests (`node --test` in `tools/room-editor`) and copies the editor into `build/web/editor/` before the Pages upload, with `data/tiles/*.json` and an `index.json` listing them in `editor/tiles/`.

## Running it locally

1. Export the web build: `godot_console --headless --path . --export-release "Web" build/web/index.html`.
2. Start the local server: `node tools/room-editor/serve.js` (or the `room-editor` config in `.claude/launch.json`). It serves `/editor/` from `tools/room-editor/`, `/editor/tiles/` from `data/tiles/`, and everything else from `build/web/`, as Pages does. Open `http://localhost:8070/editor/`.
3. To run the tests: `node --test` in `tools/room-editor/`. They check PNG round trips, sidecar round trips and connectors against the real rooms.

Editing the editor needs only a reload. Changes to `RoomLoader`, RoomService or the realization reach the editor's validator and preview after a new web export.

## Later

- Walking the room with a character in the preview, and previewing it in each orientation layout may use (Q23).
- Changing a set's colour for a tile across every room in the set.
- Painting several rooms side by side to check that connectors line up.
