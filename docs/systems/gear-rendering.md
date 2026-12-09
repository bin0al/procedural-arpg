# Gear rendering

Gear is a showcase. A close-up inspection screen is a core feature, and transmog plus dyes separate how a character looks from how it is built. *Settled.*

## Dependencies

- Needs: Foundations (OKLab, PixelSdf), E9 (body and skeleton), Q5 (art style), Q6 (mask channels), D6 (item set 1 rulebook).
- Unlocks: E10 (gear generator), E11 (loot shows on characters), transmog and dye branch.

## Design

### Goals

- An inspection screen showing the character and their gear up close, about 3/4 of the screen's height, in the spirit of Champions of Norrath and Baldur's Gate 3. Assets must hold up at that size. *Settled.*
- Transmog and dyes. *Settled.*

### How gear is built

- **Armour in layers:** base garment, mail, plates, straps and buckles, trim, ornament. *Leaning.* Whether transmog works per slot or per layer is Q13.
- **Item sets as rulebooks:** each set defines its allowed parts, proportion ranges, material palette and motif library. Switching set makes the big differences; parameters vary items within a set. *Leaning.*
- **Rarity shown through depth:** rarer items add layers, inlays, filigree, engraving, gem sockets or glowing glyphs. Uniques get hand-tuned settings and one-off motifs. *Proposed.*
- **Materials over textures:** plates use an appropriate metal, each with its own reflectivity, shade and weathering. *Settled.*
- **Weathering by material:** steel rusts in seams, bronze greens in recesses, silver tarnishes in crevices, gold barely changes. *Proposed.* An age value per item lets a relic look centuries old, which doubles as a lore lever. *Proposed.*

### Dyes

- Each piece has dyeable regions (primary, secondary, accent, metal, leather). Dyes change colour but never shading. *Proposed.*
- A curated dye palette keeps the tone serious: muted dyes are common, saturated ones rare and earned. *Proposed.*
- For metal, a dye swaps the finish (blued, blackened, gilded, bronzed) rather than tinting it. *Proposed.*

### Motifs and faces

- Small pixel-art motifs on gear form one consistent symbol language across the world, so attentive players slowly learn to read their loot. *Proposed.*
- Helmets, hoods, masks or veils are the norm, which avoids detailed faces and hair at close range and suits the tone. *Proposed.*

## Technical

- One shared base body and skeleton. All equipment fits it.
- Armour is a layer stack per slot. Rigid pieces attach to bones; soft layers are skinned shells derived from the body.
- **Materials over textures:**
  - A material library defines how each material reflects light and how it weathers.
  - Generators bake masks (cavity, edges/curvature, AO), likely into vertex colours. Channel layout is Q6.
  - Shared tiling detail normals. No per-asset painted textures.
- **Dyes:**
  - Per-piece region masks (primary / secondary / accent / metal / leather).
  - Dyes set hue and chroma in **OKLab**; lightness always comes from the baked grayscale. Too much chroma for the lightness is clipped (lightness and hue kept). `OkLab` (`src/gen/color/oklab.gd`) is the reference; `oklab.gdshaderinc` mirrors it for shaders. Keep them in step: `dye_sheet.tscn` shows both side by side.
  - Metal "dyes" are finish swaps (blued, blackened, gilded, etc.).
- **Motifs** are authored as pixel art and converted to SDF textures, giving crisp decals at any scale. `PixelSdf` (`src/gen/sdf/`) does the conversion with an exact, integer distance transform (golden-tested). Its `scale` (texels per art pixel) is the detail level: about 7 ms at scale 4 and about 110 ms at scale 16 for 16×16 art. Use `sdf_preview.gdshader` to see how to draw a field. Single-channel for now; multi-colour emblems would need one field per colour region.
- **Detail level:** generators take gameplay (cheap) or inspection (high detail) as a parameter. Same generator.
- **Inspection screen:** its own controlled lighting rig, including a reflection environment for metals. Requests high-detail generator output.
- World palette grading (post-process) excludes characters and gameplay-critical elements. Those keep a reserved readability channel (rim light/outline).

## Open questions

- Q5: art style.
- Q6: mask channel layout.
- Q13: transmog granularity.
