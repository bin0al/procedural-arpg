# Art direction

"Simple" means simple shapes, not low detail. Seriousness comes from proportion, colour, light, surface and motion rather than polygon count. *Leaning.* The final style is Q5, settled by the style test (E8).

## Dependencies

- Needs: E6 (one room realized in 3D) for the style test.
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

## Technical

- Core visuals must look correct on the Compatibility renderer (WebGL 2). Fog is shader-based. Forward+ features are optional polish with a fallback.
- Budget for Switch-class hardware: MultiMeshInstance3D for scatter, modest draw calls.

## Open questions

- Q5: final art style.
- Q9: desktop renderer.
