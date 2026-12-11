# Content specs

Specs for specific pieces of authored content, one file each:

- `classes/`: a class's role, abilities and feel.
- `enemies/`: an enemy's behaviour, attacks and shape.
- `biomes/`: a biome's room set, mob pool, boss, region definitions and palette.
- `item-sets/`: an item set's rulebook (allowed parts, proportion ranges, material palette, motif library).

A content spec describes intent. Once the content exists as data (`data/` JSON or `.tres`, `content/` bitmaps), the spec keeps only what the data can't say: the why, the feel, the references.

The system rules that content must follow live in [../systems/](../README.md).
