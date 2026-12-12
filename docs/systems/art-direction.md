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
- **Palette:** each biome mapped to its own palette by the dither pass (Q5, *Settled*), with characters left out so dyes show true (*Proposed*).
- **Avoid:** PS1-style vertex wobble, which reads as retro homage, and low-resolution textures stretched across close-ups. *Proposed.*
- **Dither** won the style test over lit and engraved (Q5, *Settled*). Its clarity concerns were met by sizing cells from the screen's height and matching floor colours by hue first.

**References:** Death's Door (top-down action, simple shapes, melancholy tone), Valheim (simple models, strong light), Signalis (low-poly with pixel textures), Ashen (faceless characters, serious tone).

## Style test (E8)

One generated scene, the forest dressed by its feature kit (Q27, [world.md](world.md#features-e8)), in three candidate looks. All three share one dark scene: warm hard sunlight, cool ambient, fog, and a warm pool of light over each player. `WorldStyle` sets those and a full-screen pass on every camera that makes the difference (`style_pass.gdshader`, which reads the frame and its depth; both work on the Compatibility renderer):

- **Lit:** the scene as rendered: flat-shaded facets in a dark limited palette, with a vignette.
- **Dither:** the lit scene quantized to the forest's 16-colour palette (ramps of greens and browns, darks, fog blues, the pool's warm light) by 4×4 ordered dithering. Cells are sized from the screen's height (1 pixel at 1080p, 2 at 1440p, 3 at 4K). Each pixel takes the palette colour nearest in hue and chroma, or the nearest on the other side of its lightness, mixed by lightness. Matching hue first keeps a light pool or the ground's noise from flipping grass to path, so tile borders hold still as players move; the first version, matching by overall distance with 2-pixel cells, made borders shift and blotch.
- **Engraved:** the scene's own shading part flattened and redrawn in ink: up to three line sets that fade in and thicken as the frame darkens, solid ink in deep shadow, and outlines where depth jumps. Lines are fixed to the world (rebuilt from depth), so they don't swim as the camera moves. They are drawn in the plane each surface faces most (its normal rebuilt from depth), so their spacing holds on steep faces such as tree sides, and they wobble a little like a hand-drawn line; light pools clear them. Tone comes from a 3×3 average, so the wall fade reads as an even half-tone. A first version on white paper (bright where the others are dark) was dropped as unfair to the comparison.

To compare: the playable build starts in dither, the current favourite, and F7 cycles the looks (`-- --style=lit|dither|engraved` starts in one); `src/dev/style_sheet/style_sheet.tscn` renders each forest room in each look at the game's camera distance. The pass draws first among transparent objects, so combat markers (timing bars, swing arcs, rings, aim lines, damage numbers) draw over it unstyled. Characters still go through the pass; leaving them out, so dyes show true, waits for Q5's pick. Q5 picked dither (2026-12-12). Still to do: move its settings (palette, cell size) into biome data, take characters out of the pass, and remove the lit and engraved looks, F7 and the style sheet's other columns.

## Technical

- Core visuals must look correct on the Compatibility renderer (WebGL 2). Fog is shader-based. Forward+ features are optional polish with a fallback.
- Budget for Switch-class hardware: MultiMeshInstance3D for scatter, modest draw calls.

## Open questions

- Q9: desktop renderer.
