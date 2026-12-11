# Room editor

The in-house tool for painting rooms (E18a): a client-side web app in plain JavaScript, served on GitHub Pages at `/editor/` next to the web build (Q18). It reads and writes [room format v1](room-format.md) and shows the game's own validator results as you edit. The 3D preview (E18b) comes after E6.

## Dependencies

- Needs: Q18, room format v1, E5's loader and validator (`RoomLoader`, `TileRegistry`).
- Unlocks: D3 (room content), E18b (3D preview).

## Using it

- **Open the project:** in Chrome or Edge, *Open project folder…* and pick the repository's top folder. The editor reads `data/tiles/*.json` and `content/rooms/<set>/`, and *Save* writes the PNG and sidecar straight back. The browser remembers the folder: next time, *Reopen* asks for permission again. Other browsers can't open folders: *Open files…* takes a tile set plus room PNGs and sidecars, and saving downloads them.
- **Paint** by tile, not colour. Each tile in the room's set has a plain swatch and a connector swatch. **X** switches between them.
  - Tools: pencil (B), eraser (E), filled rectangle (R), flood fill (G) and pick (I, or Alt+click).
  - Brush size: `[` and `]`.
  - The eraser makes pixels transparent, which counts as outside the room.
- **Markers:** *+ Spawn group* or *+ Chest*, then click in the room. Markers (V) selects and drags them. The panel edits coordinates, radius and facing. Delete removes the selected one.
  - Spawn radii are drawn over the tiles, with pixels enemies can't stand on (not walkable, a connector or outside) shaded red.
  - Toggle the radii with H and the connectors with C.
- **Connectors:** the panel lists each connector's side, size and tiles, and which rooms in the set it joins (same shape and tiles, opposite side). Hover a connector to highlight it; click to centre on it.
- **Problems** come from the game's validator. Clicking one centres on its first pixel, and every pixel an error names is outlined in red.
- **Navigate:**
  - Zoom with the wheel; 0 fits the room.
  - Pan with middle- or right-drag, or Space+drag.
  - Undo with Ctrl+Z and redo with Ctrl+Y; save with Ctrl+S.
  - The status bar shows the cursor's coordinates, tile and colour.
- *Reload* reads everything from disk again, e.g. after editing a PNG in another program.
  - Colours the sidecar doesn't name are listed under Tiles, where each can be given a tile.
- *New room…* makes a room in a set, filled with one tile. *Resize…* changes the canvas around an anchor; new pixels are transparent.

## How it works

Plain ES modules in `tools/room-editor/js/`, no build step or dependencies:

| File | Holds |
|---|---|
| `png.js` | PNG decode and encode, done by hand so colours are exact: the browser's image pipeline may colour-manage or premultiply. Reads 8-bit and lower depths, every colour type, and non-interlaced files; writes 8-bit RGBA tagged sRGB, like Aseprite. |
| `format.js` | The room model (pixels as palette indices), reading and writing the sidecar in the hand-written style (one palette entry or marker per line), and the shared palette. |
| `connectors.js` | Connector blobs (8-connected), their side, tile runs, and partners. |
| `project.js` | The project folder (File System Access API) or opened files, loading and saving rooms. |
| `validator.js`, `validator.html` | The validator bridge (below). |
| `view.js`, `tools.js`, `history.js`, `main.js` | Canvas and overlays, paint operations, snapshot undo, and the page. |

**Palette.** A set shares one palette. A tile no room in the set has used yet gets the registry's suggested `color`, or a generated one that no room in the set uses. Saving writes the room's own palette entries in their order, then any shared colours it lacks, so saving an unchanged room changes nothing.

**Validator.** The editor never judges rooms itself; it shows what `RoomLoader` says.
- `validator.html` runs the web build (`../index.js`) in a hidden iframe, started with the user argument `--room-service`. Release builds can't be told which scene to run, so the main scene switches to `RoomService` (`src/dev/room_service/`) when it sees that argument.
- The editor posts each change, debounced, as `{set, name, png (base64), sidecar, tile_sets}`. RoomService parses it with the tile sets as they are on disk and answers with the errors.
- The validator therefore needs the web build next to the editor: on Pages it is, and locally see below. Without it the editor still works, and the problems panel says the validator isn't running.

**Deploy.** CI runs the editor's tests (`node --test` in `tools/room-editor`) and copies the editor into `build/web/editor/` before the Pages upload.

## Running it locally

1. Export the web build: `godot_console --headless --path . --export-release "Web" build/web/index.html`.
2. Start the local server: `node tools/room-editor/serve.js` (or the `room-editor` config in `.claude/launch.json`). It serves `/editor/` from `tools/room-editor/` and everything else from `build/web/`, as Pages does. Open `http://localhost:8070/editor/`.
3. To run the tests: `node --test` in `tools/room-editor/`. They check PNG round trips, sidecar round trips and connectors against the real rooms.

Editing the editor needs only a reload. Changes to `RoomLoader` reach the editor's validator after a new web export.

## Later

- The 3D preview (E18b), with the real renderer.
- Changing a set's colour for a tile across every room in the set.
- Selection, copy and paste, and mirroring rooms.
- Painting several rooms side by side to check that connectors line up.
