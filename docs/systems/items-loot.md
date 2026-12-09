# Items and loot

Item data, stats, rarity, drops and how loot works in co-op. Mostly undesigned: D4 covers it. How gear *looks* is in [gear-rendering.md](gear-rendering.md).

## Dependencies

- Needs: D4 (stats, items and co-op rules), E3 (game state core), E10 (gear generator).
- Unlocks: E11 (loot and inventory), E17 (XP and levels).

## Design

- Cohesive item sets with strong variety between sets, and rarer items that look distinguished. *Settled.*
- Subtle details on items that hint at lore. *Settled.*
- Every feature works in multiplayer, including dropping items and gold. *Settled.*
- To design in D4: damage model, item data, affixes, rarity tiers, shared or per-player drops, death and revive in co-op. *Open.*

## Technical

- Item transfers interrupted mid-way (disconnects) fail toward duplication, never deletion.
- Items belong to characters, which are portable between worlds.
- Item appearance is generated from item data plus a seed, so saves store the seed and parameters, never meshes.

## Open questions

None recorded yet; D4 will raise them.
