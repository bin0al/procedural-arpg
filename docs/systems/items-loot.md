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

### Inputs from D1

The combat brief ([combat.md](combat.md)) fixed a few rules that D4 builds on:

- **Baseline:** stats are designed relative to an "average" character (medium armour, a basic straightsword, a medium shield, a new character's stats). Items and stats modify it by percentages of the baseline, summed: +10% from light armour and −20% from a greatsword give −10%. *Settled.*
- **Weapon classes** set the default primary and secondary functions. Items in a class differ mostly in speed and damage; special and rare items carry their own secondary abilities. *Settled.*
- **Costs:** primary functions are free, and basic arrows and bolts are unlimited. MP costs belong on special abilities, mostly on caster items (staves, wands, tomes) and rares. This binds common items only: a special item may break it, such as a cursed sword whose primary costs HP. *Leaning.*
- **Gear adds threat**, which decides which character enemies target and how far away they notice them. *Settled.*
- **Defense** is a percentage damage reduction (0–30% on the test classes). *Leaning.* How it combines with block and parry reduction and with buffs such as "+10% defense" (added points or a relative increase) is for D4. *Open.*
- **Consumables on the D-pad:** a health potion (up) and a magic potion (left) are default items; the defaults for down and right are not chosen yet. The modified D-pad holds four items the player assigns. *Settled.*
- **Friendly fire:** whether area damage such as the Scholar's Fireball hurts other players is a co-op rule for D4. *Open.*

## Technical

- Item transfers interrupted mid-way (disconnects) fail toward duplication, never deletion.
- Items belong to characters, which are portable between worlds.
- Item appearance is generated from item data plus a seed, so saves store the seed and parameters, never meshes.

## Open questions

None recorded yet; D4 will raise them.
