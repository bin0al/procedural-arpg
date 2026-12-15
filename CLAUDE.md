# CLAUDE.md

## Project

Untitled 3D top-down action RPG in the lineage of Champions of Norrath / Baldur's Gate: Dark Alliance. Solo developer working with Claude Code. Phase 1 is engine-side systems and content pipelines; content is authored afterwards with in-house tools.

Priorities, in order:
1. **Iteration speed:** edit → running in seconds; push → playable web build.
2. **Procedural/parametric content** driven by small hand-authored inputs (bitmaps, profiles, motifs, parameters).
3. **Portability:** never close the door on a PC (Steam) or Nintendo Switch release. Release is not committed; portability is.

## Stack

- **Engine:** Godot 4.7.x stable, standard build (not .NET). Pinned to **4.7.2** (`GODOT_VERSION` in `.github/workflows/ci.yml`, plus the local install). Upgrade deliberately: CI, local install and export templates together, then re-run golden tests.
- **Language:** GDScript only, statically typed. Set `debug/gdscript/warnings/untyped_declaration` to Error.
  - No C#: Godot 4 C# projects cannot export to web, and the web build is a core workflow.
- **Native code:** GDExtension (C++/Rust) only for profiled hot paths, and only after discussion. It requires custom web export templates.
- **Out-of-engine tooling:** Node.js and browser tools in plain JavaScript, no TypeScript or build step (Q18). Python only where a library requires it (e.g. Blender `bpy`).
- **Dev OS:** Windows 11, native (no WSL). CI runs on Linux (`ubuntu-24.04`), so scripts and tooling must work on both.

## Platform targets

| Target | Role | Constraints |
|---|---|---|
| Web (GitHub Pages) | Dev/playtest channel | Single-threaded export (Thread Support off), because Pages can't send COOP/COEP headers. Compatibility renderer (WebGL 2) only. |
| PC (Linux/Windows, Steam) | Primary | Forward+/Mobile features allowed as optional polish. |
| Switch / Switch 2 | Moonshot | Via Godot Foundation console tooling or a porting partner. Code must stay portable. |

Rules that follow:
- Core visuals must look correct on the **Compatibility renderer**. Anything needing Forward+ (volumetric fog, SDFGI, etc.) is optional polish with a fallback. Fog is shader-based.
- No OS-specific code paths, native libraries or absolute paths in game code. Saves and settings use `user://`.
- Platform services (online, achievements, presence, save locations) sit behind interfaces in `src/platform/`. Game code never calls Steam or other SDKs directly.
- Budget for Switch-class hardware: MultiMeshInstance3D for scatter, modest draw calls, no allocation-heavy work in per-frame hot loops.

## Repository conventions

- Godot data is **text only**: `.tscn`, `.tres`, `.gdshader`, `.gd`. Never save binary `.scn`/`.res`.
- Commit `export_presets.cfg`. Credentials live in `.godot/`, which is gitignored.
- **Git LFS** for large binaries (audio, `.glb`, `.blend`, large textures). Small authored bitmaps (rooms, motifs, palettes) stay in plain git: they are source data and must stay readable.
- Never commit anything a generator can rebuild. Generated output goes to gitignored cache/build directories. The exception is what `tools/asset-pull/` pulls from the asset vault, which CI doesn't have (Q43).
- **Third-party packs stay out of git** (Q43). They live in a local vault (`ARPG_VAULT`, default `~/GameAssets`). `tools/asset-pull/assets.json` lists the bodies and clips the game uses, and only those trimmed files are committed (LFS). Group clips by purpose so adding one rewrites one small file.
- Non-Godot directories (`tools/`, `build/`, `docs/`) contain a `.gdignore` so Godot doesn't import them. So does `content/`, whose room files an export plugin (`src/editor/`) ships raw.
- Line endings are LF everywhere (`.gitattributes` overrides `core.autocrlf`), so hashed inputs match across OSes.
- Commit the `.import` and `.uid` files Godot creates next to assets and scripts.

Proposed layout (adjust as it settles):

```
project.godot
src/
  core/        game state, commands, save/load
  platform/    platform service interfaces + implementations
  input/       device <-> player mapping
  mapgen/      pure layout generation (no scene tree)
  world/       builds 3D scenes from layouts
  gen/         parametric asset generators (meshes, materials)
  actors/  combat/  ui/
  audio/       sound events, synthesis, the Sfx autoload
  dev/         dev-only tools (contact sheets, room check)
  editor/      editor-only plugins (export hooks); excluded from exports
data/          JSON definitions (tiles, feature kits, dither palettes, props, encounters, regions, items, sounds, stats, progression, down and death rules, character motions; Q19). enemies too; E1's classes in data/combat/ are still .tres
content/       hand-authored source (rooms as PNG + JSON sidecar, motifs, palettes)
assets/        imported binary assets (LFS)
tests/         GUT tests (unit/, support/ helpers)
addons/        vendored addons (GUT)
tools/         Node tooling and the room editor, plain JS (.gdignore)
docs/          design docs moved out of this file (.gdignore)
build/         export output (gitignored)
```

## Commands

Godot is installed in `%LOCALAPPDATA%\Programs\Godot` (on the user PATH) as two executables:
- `godot`: the GUI build, for the editor or running the game interactively.
- `godot_console`: the console wrapper. Use it for **every scripted/headless command** on Windows. PowerShell doesn't wait for the GUI build or get its exit code.

CI on Linux calls the same commands with `godot`.

- Editor: `godot -e --path .`
- Run: `godot --path .`
- Run one scene: `godot --path . res://path/to/scene.tscn`
- Import: `godot_console --headless --path . --import`. Run before tests whenever `class_name` scripts or assets were added or renamed outside the editor. CI always imports first.
- Tests (headless, GUT): `godot_console --headless --path . -s addons/gut/gut_cmdln.gd -gexit`. Exit code 0 means all passed. Run one file with `-gselect=<file name>` and one test with `-gunit_test_name=<text>`. Config lives in `.gutconfig.json`.
- Web export: `godot_console --headless --path . --export-release "Web" build/web/index.html`. Preview it with the `web-build` config in `.claude/launch.json` (serves `build/web` on port 8060).
- Desktop export: `--export-release "Windows Desktop" build/windows/procedural-arpg.exe` or `"Linux" build/linux/procedural-arpg.x86_64`. Export templates live in `%APPDATA%\Godot\export_templates\4.7.2.stable`.
- Contact sheet to PNG: `godot_console --path . <sheet.tscn> -- --out=<dir>/sheet.png [--first-seed=N] [--count=N] [--columns=N] [--cell-size=WxH]`. It needs a renderer, so don't pass `--headless`. Read the PNG to review it. Run the scene without `--out` to page through seeds with left/right.
- Room editor: export the web build, then `node tools/room-editor/serve.js` (or the `room-editor` config in `.claude/launch.json`) and open `http://localhost:8070/editor/`. Its tests: `node --test` in `tools/room-editor/`. See `docs/systems/room-editor.md`.
- The game opens on the main menu (`src/main.tscn`). Dev flags skip it: `-- --play` starts an unsaved game in the placeholder Village A, `-- --region=forest_test` (or `-- --demo`) in the forest. Select (Esc) opens the pause menu. At an exit the host presses Interact (E) twice to travel. `-- --no-timing-bars` hides the wind-up and recovery bars over fighters.
- Asset pull: `node tools/asset-pull/pull.js` writes the outputs listed in `tools/asset-pull/assets.json` from the vault (unchanged outputs aren't rewritten), then run the import. `--list <source>` prints a pack's clip names, `--check` reports outputs that differ from the vault, `--rehash` accepts a new pack version. Its tests: `node --test` in `tools/asset-pull/`.
- Body lab: `godot --path . res://src/dev/body_lab/body_lab.tscn` shows the bodies in several skin tones playing any pulled clip, from the game camera and close up (left/right: clip, up/down: body, F: face, Tab: capsule).
- Saves: `-- --campaign=NAME --character=NAME` plays saved ones (see `docs/systems/persistence.md`). `node tools/save-tool/save-tool.js open <file.sav>` prints a save's JSON (saves are obfuscated, Q35); `seal <file.json> <out.sav>` writes one. Its tests: `node --test` in `tools/save-tool/`.
- Room check: `godot_console --headless --path . -s res://src/dev/room_check.gd` validates the tile sets and every room in `content/rooms/` (the same checks CI runs) and exits 1 on errors.
- Visual check: `godot_console --path . --write-movie <dir>/frame.png --fixed-fps 30 --quit-after <frames> [res://scene.tscn]` writes numbered PNG frames. On Windows it opens a window briefly. On headless Linux, wrap it in `xvfb-run`. Write frames to a scratch dir, not the repo.
- CI (GitHub Actions, `.github/workflows/ci.yml`): push to `main` runs import, headless tests, Web export, then deploys to GitHub Pages. PRs run everything except the deploy.
  - Before exporting, CI appends `[build_info]` (commit, date) to its workspace copy of `project.godot`. `BuildInfo.describe()` reports it, or "dev" locally.
  - LFS objects are cached between runs, so only changed LFS files count against the monthly LFS bandwidth quota (10 GiB on the free plan).

### Tests

GUT 9.7.1 is vendored in `addons/gut` (the editor plugin is enabled, so tests can also run from the GUT panel). Upgrade it deliberately, like the engine.
- Test files are `tests/**/test_*.gd` and `extends GutTest`.
- Any engine error or `push_error` logged during a test fails it (GUT's `failure_error_types`).
- GUT only *warns* and skips a test file that fails to parse. `tests/unit/test_project.gd` compiles every script under `src/` and `tests/` so that case still fails the run, along with load-time errors in code no other test touches.
- Networked code is tested in one process: a host and clients over `LoopbackPeer`, each with its own `SceneMultiplayer` (see `tests/unit/core/test_game_session.gd`).
- Golden-seed checks: `Golden.sha256_hex(bytes)` / `Golden.image_hex(image)` (`tests/support/golden.gd`) compared with `assert_eq` against a recorded hash.
- Godot excludes `addons/` from GDScript warnings by default, so GUT's untyped code doesn't trip the untyped-declaration error. Our own code must stay outside `addons/`.

## Architecture rules

### Determinism (non-negotiable)
- All generation is seeded. Pass explicit `RandomNumberGenerator` instances. Never use global `randi()`/`randf()`/`randomize()` in generation code.
- Same inputs (definition + seed + modifiers) give identical output on every run and every platform.
- Retries derive their seed from `(seed, attempt)`, so repaired layouts are reproducible.
- Use `Seeds` (`src/core/seeds.gd`): `derive_named(seed, "mapgen.layout")` gives one stream per concern, `derive(seed, attempt)` one per retry or index, and `make_rng(seed)` the RNG. Don't share one RNG across concerns; a new draw in one place must not shift unrelated results.
- Keep generation integer/pixel-based where possible; avoid float accumulation that could differ across CPU architectures.
- **Golden-seed tests** hash generator output for fixed seeds. A changed hash must be intentional.

### Generators are pure functions
- Shape: `(definition, seed, modifiers) -> result data`. No scene-tree side effects, no globals.
- Generation (data) is separate from realization (building nodes from data). Generators run headless in tests.
- **Modifiers** are the single extension point for anything that influences generation (items, skills, NPC services, events, player-authored layouts). Don't add special-case parameters.
- Every generator gets a **contact-sheet scene** that renders N seeds in a grid for visual review: a `ContactSheet` node plus a `ContactSheetSource` subclass that returns one cell per seed (Control, Node2D or Node3D). See `src/dev/contact_sheet/` and its `examples/`.
- Parametric asset generators take a **detail level**: gameplay (cheap) or inspection (high detail). Same generator, different parameter.

### State, saves, multiplayer readiness
- Game state changes only through a small set of command functions. Presentation (nodes, VFX, UI) reacts via signals and never mutates state.
- Saves store **seeds + modifiers + deltas** (player-made changes), never generated content.
- **Character data** (gear, XP, stats) and **world data** (region seeds, modifiers, world progress) are separate saves. Characters are portable between worlds.
- Multiplayer is **online-first and host-authoritative from the start**, independent of Steam. Single-player is a hosted session nobody has joined (one code path). Transport sits behind an interface (ENet / WebRTC / Steam / EOS / console services); game code uses Godot's `MultiplayerAPI`, never a specific peer type.
- Friends-only, so no anti-cheat. Item transfers interrupted mid-way (disconnects) must **fail toward duplication, never deletion**.

### Input
- A player is one input device plus one character. Support N local players. No "player 1" singletons or hardcoded device IDs.
- Controller-first: every UI screen must be fully navigable by gamepad focus. KB+M is supported for one local player.
- Read gameplay input per player, never from the global `Input` singleton. `LocalPlayers` (`src/input/`) owns the device→player slots and per-player action state. `LocalInputRouter` feeds it in-game and emits `unclaimed_input` for join prompts. A disconnected controller's player keeps their slot and gets it back when the same controller (GUID) reconnects.

## Docs

Design and system-specific technical rules live in `docs/` ([index](docs/README.md)). Read only what the task touches:
- **Before working on a system**, read its `docs/systems/<system>.md` (combat, multiplayer, mapgen, world, world-shaping, stats, items-loot, gear-rendering, characters-animation, progression, persistence, ui, art-direction, audio).
- **Choosing what to work on next:** `docs/roadmap.md` (dependency graph, M1 checklist, work-item IDs).
- **Any decision:** `docs/decisions.md`. Decisions have `Q` IDs and live only there; other docs cite the ID.
- Keep docs current: when a decision is made, update decisions.md, then the docs that cite it; when a roadmap item finishes, mark it done in the graph.

## Working conventions for Claude

- Edit text files directly. Prefer Godot's CLI over the editor GUI.
- After code changes, run headless tests. After visual or generator changes, render the relevant contact sheet and look at it.
- Ask before adding addons, plugins or npm dependencies, or introducing GDExtension.
- Don't decide anything marked *Open* or listed as open in `docs/decisions.md` on your own; flag it instead.
- Keep commits small and focused.
- **Git flow:** until milestone M1 (engine core, see `docs/roadmap.md`), commit directly to `main` (each push deploys the web build). From M1 on, use feature branches + PRs; propose the switch when the M1 checklist is complete.
<!-- TODO: import UX standards once written, e.g. @docs/ux-standards.md -->

## Open decisions

See `docs/decisions.md`.
