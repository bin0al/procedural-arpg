# Art direction

"Simple" means simple shapes, not low detail. Seriousness comes from proportion, colour, light, surface and motion rather than polygon count. *Leaning.* The final style is Q5, settled by the style test (E8).

## Dependencies

- Needs: E6 (one room realized in 3D) for the style test. E8 ✓ built it (below).
- Unlocks: Q5, then E9, E10 and D3.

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
- **Palette:** each biome mapped to its own palette as a final full-screen pass, with characters left out so dyes show true. *Proposed.*
- **Avoid:** PS1-style vertex wobble, which reads as retro homage, and low-resolution textures stretched across close-ups. *Proposed.*
- **Alternatives still on the table:** engraving-style hatched shading; dithering with a few colours per area. *Open.*

**References:** Death's Door (top-down action, simple shapes, melancholy tone), Valheim (simple models, strong light), Signalis (low-poly with pixel textures), Ashen (faceless characters, serious tone).

## Style test (E8)

One generated scene, the forest dressed by its feature kit (Q27, [world.md](world.md#features-e8)), in three candidate looks. `WorldStyle` sets the environment, the sun, a pool of light over each player, and a full-screen pass on every camera (`style_pass.gdshader`, which reads the frame and its depth; both work on the Compatibility renderer):

- **Lit:** flat-shaded facets, a dark limited palette, warm hard sunlight, fog, cool ambient, a vignette, and warm light pools around players.
- **Dither:** the lit scene quantized to the forest's 12-colour palette by 4×4 ordered dithering on 2-pixel cells, each pixel taking its nearest palette colour or the next nearest (in OKLab) in proportion to their distances.
- **Engraved:** ink hatching on paper washed with the scene's hue: up to three line sets, thicker and crossed in shade, fixed to the world (rebuilt from depth) so they don't swim as the camera moves, and outlines where depth jumps.

To compare: in the playable build F7 cycles the looks (`-- --style=lit|dither|engraved` starts in one); `src/dev/style_sheet/style_sheet.tscn` renders each forest room in each look at the game's camera distance. Characters still go through the pass; leaving them out, so dyes show true, waits for Q5's pick. Once Q5 is settled, the chosen look's settings move into biome data and the others go.

## Technical

- Core visuals must look correct on the Compatibility renderer (WebGL 2). Fog is shader-based. Forward+ features are optional polish with a fallback.
- Budget for Switch-class hardware: MultiMeshInstance3D for scatter, modest draw calls.

## Open questions

- Q5: final art style.
- Q9: desktop renderer.
