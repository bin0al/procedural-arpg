# Art direction

"Simple" means simple shapes, not low detail. Seriousness comes from proportion, colour, light, surface and motion rather than polygon count. *Leaning.* The style is **dither** (Q5, *Settled* 2026-12-12), chosen from the style test (E8).

## Dependencies

- Needs: E6 (one room realized in 3D) for the style test. E8 ✓ built it (below).
- Unlocks: Q5 (settled: dither), then E9, E10 and D3.

## Design

| Lever | Reads playful | Reads serious |
| --- | --- | --- |
| Proportion | Big heads, rounded edges, chunky shapes | Long, angular silhouettes; tall verticals; the player small in the frame |
| Colour | Bright, many saturated hues | Limited, dark palette with one or two accent colours |
| Light | Flat, even lighting | Darkness, a pool of light around players, fog, hard directional light |
| Surface | Clean, plain | Grime, wear, dithering, rough texture |
| Motion | Bouncy squash and stretch | Weight: wind-up, hit-pause, follow-through |

### Direction

- **World:** simple models with heavy atmosphere; lighting and darkness do most of the work. *Leaning.*
- **Gear and characters:** generated detail that scales up for the inspection screen (see [gear-rendering.md](gear-rendering.md)). *Leaning.*
- **Palette:** each biome mapped to its own palette by the dither pass, with characters left out so dyes show true (Q5, *Settled*).
- **Avoid:** PS1-style vertex wobble, which reads as retro homage, and low-resolution textures stretched across close-ups. *Proposed.*
- **Dither** won the style test over lit and engraved (Q5, *Settled*). Its clarity concerns were met by sizing cells from the screen's height and matching floor colours by hue first. How it works: [The look](#the-look-q5).

**References:** Death's Door (top-down action, simple shapes, melancholy tone), Valheim (simple models, strong light), Signalis (low-poly with pixel textures), Ashen (faceless characters, serious tone).

## The look (Q5)

Dither, chosen from the style test (E8). `WorldStyle` (`src/world/style/`) sets one dark scene for every biome: warm hard sunlight, cool ambient, fog, and a warm pool of light over each player. Full-screen passes on every camera (`style_pass.gdshader`, which reads the frame; works on the Compatibility renderer) then dither it:

- **Palettes** are named files, `data/palettes/<name>.json` (`Palette`): `colors` (2 to 16, `"#rrggbb"`) and an optional `hue_weight` (default 2.5). The colours are exactly what reaches the screen (see Colours below).
- **Several palettes per region:** a tile set's feature kit names its default `palette`, and any tile may name its own (the forest's water uses `water`). `RegionPalettes` numbers the palettes a region uses (the kit's is 0, the rest by name), `RegionView` splits each chunk's floor, water, wall meshes and features by palette, and their materials (`WorldMaterials`, one group per palette) write the palette's number to the stencil buffer. `WorldStyle` draws one pass per palette, each dithering only the pixels whose stencil holds its number. Every world material writes its number, palette 0 included, so whatever is in front decides. Transition rooms between two sets work the same way: each tile carries its own set's palette. A kit without a palette shows the frame as rendered, as does `-- --no-dither` (for looking at the scene underneath).
- **Cells** are sized from the screen's height, the same for every palette so their patterns line up: 700 rows (`WorldStyle.CELL_ROWS`) gives 1-pixel cells at 1080p, 2 at 1440p, 3 at 4K. Dithering is 4×4 ordered (Bayer).
- **Matching:** each pixel takes the palette colour nearest in hue and chroma (weighted `hue_weight` times above lightness), or the nearest on the other side of its lightness, mixed by lightness. Matching hue first keeps a light pool or the ground's noise from flipping grass to path, so tile borders hold still as players move.
- **Colours:** while dithering, the engine's tonemapper is linear at exposure 1, so the passes write palette colours as they are. Before matching, each sample goes through the look's tone curve: Godot's filmic curve at exposure 1.5, twice. The first is what the engine would have shown; the second is the look's extra contrast (bright mid-tones, crushed shadows). Matching is in OKLab on properly linearized colour. One known limit: on the Compatibility renderer the darkest output loses about 0.0015 in linear light, so channel values below about `#40` show a few levels darker (`#0c` as `#06`, `#20` as `#1e`), and values between `#01` and `#05` aren't reachable.
- **Characters stay out of the pass,** so their colours, and later dyes, show true: their materials draw after it (`WorldStyle.exclude`: the transparent queue at full opacity, still writing depth). Gear and bodies (E9, E10) use the same call. Combat markers (timing bars, swing arcs, rings, aim lines, damage numbers) also draw after it.
- **Reviewing:** `src/dev/style_sheet/style_sheet.tscn` renders each forest room in the look at the game's camera distance; `src/dev/tile_sheet/` shows the forest's tiles up close.

**History.** E8 compared three looks on the same scene, switchable in play: *lit* (the scene as rendered, with a vignette), *dither*, and *engraved* (the shading redrawn as world-fixed ink hatching with outlines). The first dither version matched by overall distance with 2-pixel cells, which made borders shift and blotch; hue-first matching and screen-sized cells fixed it. Dither won (2026-12-12), and the other two were removed. The first version kept one palette per biome in the kit, so ponds dithered dark green; per-tile palettes on the stencil buffer replaced it the same day. That version also passed the palette to the screen linearized and then tonemapped, so what showed was darker and more saturated than the file, and the frame was tonemapped twice. The approved look came from that, so the palette files now list the colours it actually showed, and the double tone curve is kept on purpose.

## Technical

- Core visuals must look correct on the Compatibility renderer (WebGL 2). Fog is shader-based. Forward+ features are optional polish with a fallback.
- Budget for Switch-class hardware: MultiMeshInstance3D for scatter, modest draw calls.

## Open questions

- Q9: desktop renderer.
