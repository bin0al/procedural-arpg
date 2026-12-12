# World structure

The world map is a fixed, hand-authored layout of towns, dungeons and landmarks. Everything between them is generated. *Settled.*

## Dependencies

- Needs: E5 (mapgen layout), E6 (world realization), E4 (sessions, so the party travels together).
- Unlocks: E13 (regions and travel), D3 (biome content).

## Design

- **Wilds** are generated regions between fixed locations, each behind a load screen. *Settled.*
- **Dungeons** have one entrance and an unpredictable interior. They can regenerate when appropriate and be shared by seed. *Settled.*
- **A region definition** gives a mob pool, a challenge level, a themed room set and its required exits. *Settled.*
- **Exit zones:** each exit has a predefined section of the region where its exit room must generate. Only the exits' positions relative to each other matter. *Settled.*

**Example region.** Town A is the starting town. Beginner Forest lies to its north, with exits to Town B on the far north side, Newbie Coast on the north half of the east side, a seaside dungeon entrance on the south half of the east side, and a fairy fountain landmark on the west side.

### Moving through the world

- **Regeneration rhythm** for wilds is Q12. Proposal: a predictable in-world cycle (seasons, a recurring storm, the land shifting), so players, and any mechanic that predicts or steers regeneration, can plan around it. *Proposed.*
- **Fast travel** between towns and discovered landmarks, so regenerated wilds stay fresh rather than tedious. *Proposed.*
- **Checkpoint rooms:** safe rooms where, as in towns, players can change their loadout (skills and assigned items; see [ui.md](ui.md)). The concept is *Settled* (D1); where they appear and what else they offer (respawn, fast travel) is *Open*.
- **Region travel** (Q22, *Settled*): only the host can start it, at an exit, and is always asked to confirm, in single-player too. Party members don't have to be nearby; the whole session travels. The host can't travel while in combat, so leaving a region is never an escape. Open details: what counts as "in combat" (*Proposed:* an enemy is engaged with the host, or the host hit or was hit in the last few seconds), and whether a party member's fight elsewhere should also block travel, since the host could otherwise pull them out of it.
- **Boss rooms** (Q22, *Settled*): nobody enters before the host. When the host reaches the entrance without the whole party, every other machine gets a short message saying so. The host can confirm at the entrance and go in alone (latecomers can still follow, since there's no load screen), or wait until the whole party is in the room before the boss room, when the entrance gate disappears for everyone. Whether downed players count as present depends on D4's death rules.
- **Safe areas:** towns and checkpoint rooms, *Settled* (Q21, D8). Opening a game to friends, and friends joining, only happen there; reconnecting is the exception.
- **Orientation:** distant landmarks (towers, mountains, a giant tree) visible beyond the playable area, so players navigate by sight even when paths change. *Proposed.*

## Technical

- Region definitions are JSON in `data/` (Q19).
- Fast-travel unlocks belong to the campaign (world save), not the character (Q4, *Settled*).
- Region transitions move the whole session: the host loads the next region from its seed and every peer rebuilds it locally.

### Realization (E6)

`src/world/` builds a layout (mapgen.md) in 3D. Generation stays pure data; only `RegionView` makes nodes.

- **`RegionMap.build(layout, tiles)`** flattens a layout into one grid: a tile and a floor height (Q25) per pixel, golden-tested. Only 64 m chunks within 48 m of a room or corridor are filled. Empty space there takes the nearest wall tile (not walkable, blocks sight) and its height (an exact Euclidean nearest-feature transform), which also seals open connectors. Low tiles never fill it. It also collects spawn groups (room and corridor markers), chests, and an arrival point per exit: the spot in the exit room farthest from its connectors with 3 m of level floor all round.
- **`RegionView.build(map, tiles, materials, kit, seed)`** makes a floor mesh and a wall mesh per chunk. Floors are a quad per walkable pixel; each corner averages the neighbouring pixels within a slope's reach, so slopes are smooth and ledges sheer, with skirts down each ledge. Walls stand 4 m above their floor, rounded to whole metres so tops merge into rectangles. With a feature kit, floors take the kit's ground colours and ground details, blended at each corner, and filling tiles become features (below); without one (tests, tiles a kit doesn't name), the tiles' editor colours and plain blocks.
- **Low tiles** (water): a tile that isn't walkable and doesn't block sight is *low* (`RegionMap.low_codes`). Its surface sits 0.3 m below its floor height. Floor corners touching it (within a slope's reach) dip 0.3 m below that surface, and the surface carries on under those shore pixels, so the waterline crosses them about halfway and a pond's pixel steps read as diagonals. Where the ground can't dip (a ledge, a forest) a bank drops to the surface; walls run their sides down to it. Tiles whose registry `material` is `water` use `water.gdshader`: opaque, coloured by the kit's `ground`, with drifting value-noise ripples that bend the normal and lighten crests, a slight bob, and a pale rim at the shore. Other low tiles would use the floor material. Fighters stand on the dipped shore, so they wade a little at the edge.
- **Collision** is one-sided `ConcavePolygonShape3D` faces per chunk on `Fighter.LAYER_WORLD`: wall sides, ledge faces (blocking from below only), and invisible walls where floor ends at the region's edge. Low tiles are fenced by faces on `Fighter.LAYER_BARRIER` instead, which fighters collide with but sight, aim and projectile tests (`LAYER_WORLD` only) ignore. There is no floor collision: fighters (`MOTION_MODE_FLOATING`) set their height from `CombatWorld.ground_at()` each step, and projectiles fly at aim height above the floor. Walls are checked at the old height, so a ledge taller than aim height stops a shot.
- **Navigation** (`RegionNavigation`): one Recast navmesh per size class, each on its own navigation map, baked from the walkable floor triangles (0.5 m cells; not the forest floor under filling tiles) the first time that class asks for a path. Agents are inset (N − 1) / 2 m, so an N-pixel gap passes class N. Ledges aren't crossed. Maps sync synchronously, so a path works as soon as its map is baked. Enemies (E7) and the demo bot path through `CombatWorld.navigation`; enemies use their definition's `size_class`, and the arena bakes the classes its mob pool needs when the region loads.
- **Occlusion** (Q26): floors, walls and features use `world_surface.gdshader` (`WorldMaterials`: floor, walls, features; plants and water have their own). `WallFade` sends the fading ones (walls, the canopy roof, trees and rocks) and the plants the players' positions each frame, and the shader discards fragments near the line from each player toward the camera in a 4×4 Bayer pattern. The cameras never yaw and share one pitch, so one direction serves every split-screen pane.
- **Main scene:** `combat_arena.tscn` now plays a generated `forest_test` region (seed 20261211, `-- --region-seed=N` for another), with groups of spirits at every spawn point and the party arriving at the Village A exit. `-- --arena` plays the E1 arena. Every machine builds the region from the same default seed until joining sends it (E13). Each split-screen pane's camera is raised to its players' smoothed floor height.
- **Cost:** the forest region builds in about 2 s on desktop and 2.5 s in the web build (map 0.65 s, meshes 1.4 s); a navmesh bake adds about 0.4 s per size class.
- **Contact sheets:** `src/dev/region_sheet/region_sheet.tscn` draws one region map per seed, hill-shaded by height, with spawns (pink), chests (gold) and arrivals (white), and every enemy of its spawn plan (E7) as a dot in its enemy's colour. `src/dev/tile_sheet/tile_sheet.tscn` shows the forest's walkable and low tiles on a made-up patch (grass, dirt path, long grass, two ponds, a slope) with two players, from the game's angle: the whole patch, then close-ups of the slope (ground cues), the long grass and a pond, per dressing seed.
- **Not yet:** sealing leftover connectors with authored pieces, props and authored scatter areas, visibility culling by distance, stairs or ramps across ledges, and drop-off links in the navmesh.


## Features (E8)

Q27: terrain features are parametric, dressed per tile by a biome's feature kit.

- **Kits** (`FeatureKit`, `data/kits/<tile set>.json`): `features` names generators and their params (`tree`: form conifer or broadleaf, height range, trunk and foliage colours; `rock`: size range, colour, optional moss; `grass`: height range, colour, optional tip colour, blade count and width; `flower`: height range, stem and petal colours, optional centre colour), with how many `variants` a region makes. `tiles` gives each tile a `ground` colour; a tile with `fill` (feature → weight) fills with those features at `spacing` metres, over a `canopy` roof `canopy_height` up (default 3 m), and `edge` features (→ instances per m²) scatter along its edge. A walkable tile may have `scatter` features (→ instances per m², at most 8) over its floor and a ground `detail` (`grass` or `pebbles`). Colours are written sRGB and used linear. The validator checks every field and, given the tile registry, the tile IDs.
- **Generators** (`src/gen/terrain/`): `TreeGen` (tiered cones for conifers, clumped icospheres for broadleaf, tapered prism trunks sunk 0.4 m), `RockGen` (an icosphere pushed out in random lobes, squashed and sunk; small sizes make pebbles) and `PlantGen` (`grass`: a clump of tapered three-triangle blades leaning out, few wide ones making a leafy weed; `flower`: one to three stems with leaves and a five-petal head; normals lean straight up so thin blades light like the ground). All flat-shaded (`FlatMesh`), with face colours jittered; about 90 triangles a tree at gameplay detail, 24 a grass clump, more at inspection. Golden-tested. `src/dev/feature_sheet/` shows a kit's features per region seed (`-- --inspection`, `-- --kit=<set>`).
- **Ground details** (`world_surface.gdshader`, floors only): drawn from world position, so they cost no geometry. `grass` adds drier, yellower blotches a metre or two across, darker clumps and fine blade streaks; `pebbles` puts at most one stone in each 40 cm cell (lit from the north, with a soft shadow) over fine grit. Floor vertices carry each detail's weight in UV, blended at corners like the colours.
- **Placement** (`ChunkDressing`, pure, golden-tested): per chunk, a 3-4 chamfer distance to walkable floor; fill features on a world-aligned jittered grid between 0.8 and 9 m from the floor (every cell draws the same numbers, placed or not); edge features within 2.5 m; canopy trees beyond 9 m on a grid 1.6 times wider, scaled 1.1–1.4, from their own random stream. Scatter features stand at random points of their tile's pixels on the floor's surface, each pixel seeded on its own (`Seeds.mix`), so changing one pixel moves nothing elsewhere; per feature, the whole part of the density per pixel plus one more by chance for the fraction. The forest test region holds about 12,200, half of them canopy trees (a full fill at the near spacing would take about 35,000).
- **Realization:** filling tiles get invisible walls where they meet the floor (collision is unchanged from walls), a forest floor out to 6 m, and a low, dark canopy roof from 5 m in, in whole-metre steps with curtains down its edges so nothing shows through. The roof stands for the understory: the canopy trees' crowns rise through it, so the far forest reads as treetops with shadow between them. (It first stood 6 m up and lighter, which read as a flat green slab over the trees.) Features are a MultiMesh per chunk and variant. Scattered features cast no shadow. Plants use `plants.gdshader`: never faded, double-sided, swaying in a gentle wind and bending away from players within about a metre, so long grass parts around a player's ring. Dressing adds about 0.5 s to the forest region's build on desktop; the forest kit's scatter (tufts on grass, pebbles on paths) adds about 0.15–0.4 s and 5,400 instances.
- **The look** (`WorldStyle`, [art-direction.md](art-direction.md#the-look-q5)): the scene's lighting, and the dither pass to the biome palette from the kit's `dither` block (Q5), on top of all this.

## Open questions

- Q12: regeneration rhythm.
