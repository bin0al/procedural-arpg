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

Dither, chosen from the style test (E8). `WorldStyle` (`src/world/style/`) sets one dark scene for every biome: warm hard sunlight, cool ambient, fog, and a warm pool of light over each player. A full-screen pass on every camera (`style_pass.gdshader`, which reads the frame; works on the Compatibility renderer) then dithers it:

- **Palette per biome:** the frame is quantized to the biome's palette (at most 16 colours) by 4×4 ordered dithering. The palette lives in the tile set's feature kit, in a `dither` block with `palette`, `cell_rows` and `hue_weight` (`data/kits/<set>.json`, `FeatureKit.Dither`). A kit without one shows the frame as rendered, as does `-- --no-dither` (for looking at the scene underneath).
- **Cells** are sized from the screen's height: `cell_rows` 700 gives 1-pixel cells at 1080p, 2 at 1440p, 3 at 4K.
- **Matching:** each pixel takes the palette colour nearest in hue and chroma (weighted `hue_weight` times above lightness), or the nearest on the other side of its lightness, mixed by lightness. Matching hue first keeps a light pool or the ground's noise from flipping grass to path, so tile borders hold still as players move.
- **Characters stay out of the pass,** so their colours, and later dyes, show true: their materials draw after it (`WorldStyle.exclude`: the transparent queue at full opacity, still writing depth). Gear and bodies (E9, E10) use the same call. Combat markers (timing bars, swing arcs, rings, aim lines, damage numbers) also draw after it.
- **Reviewing:** `src/dev/style_sheet/style_sheet.tscn` renders each forest room in the look at the game's camera distance; `src/dev/tile_sheet/` shows the forest's tiles up close.
- **Known gap:** the forest palette has no water colours, so ponds dither to dark green. A palette with a water ramp (within 16 colours) is for D3.

**History.** E8 compared three looks on the same scene, switchable in play: *lit* (the scene as rendered, with a vignette), *dither*, and *engraved* (the shading redrawn as world-fixed ink hatching with outlines). The first dither version matched by overall distance with 2-pixel cells, which made borders shift and blotch; hue-first matching and screen-sized cells fixed it. Dither won (2026-12-12), and the other two were removed.

## Technical

- Core visuals must look correct on the Compatibility renderer (WebGL 2). Fog is shader-based. Forward+ features are optional polish with a fallback.
- Budget for Switch-class hardware: MultiMeshInstance3D for scatter, modest draw calls.

## Open questions

- Q9: desktop renderer.
