# Items and loot

Item data, stats, rarity, drops and how loot works in co-op. Mostly undesigned: D4 covers it. How gear *looks* is in [gear-rendering.md](gear-rendering.md); the inventory and comparison screens are in [ui.md](ui.md#inventory-q32).

## Dependencies

- Needs: D4 (stats, items and co-op rules), E3 (game state core), E10 (gear generator).
- Unlocks: E11 (loot and inventory), E17 (XP and levels).

## Design

- Cohesive item sets with strong variety between sets, and rarer items that look distinguished. *Settled.*
- Subtle details on items that hint at lore. *Settled.*
- Every feature works in multiplayer, including dropping items and gold. *Settled.*
- **Inventories have no capacity limit**, so dungeon length and long expeditions never have to be balanced around carrying space (Q32). *Settled.*
- **Every gear slot is unique** (one glove slot, one ring slot, one earring slot), so no unique effect can be counted twice (Q32). *Settled.* The exact slots are for D4 and D6.
- To design in D4: damage model, item data, affixes, rarity tiers, death and revive in co-op. *Open.* Per-player drops were decided during D8 (Q33, below).

### Loot in multiplayer (Q33)

*Settled* (decided during D8, 2026-12-12).

- **Drops are instanced per player:** each player gets and sees their own drops, so nobody competes for loot.
- **Party bonuses add up for everyone.** Drop bonuses from gear and skills (gold found, rarity chances and the like) are summed across the party and apply to every player: with a 20% and a 40% gold bonus in the party, both players get +60%.
- **World bonuses count once.** A bonus from the world, such as an NPC service that raises gold drops by 40% for an hour, adds 40% for the whole party however many players there are, and still adds to the gear and skill bonuses.
- **Gold drops are per player** too.
- **Only items a player drops on purpose can change hands.** Anyone can pick up an item another player dropped. Drops from enemies and chests belong to the player they dropped for and nobody else can pick them up.
- **Open details:**
  - Whether the same rule settles Q29's open detail for generation modifiers carried by characters (several players with "+10% treasure rooms" adding to +20%). It reads that way, but Q29 is left open until confirmed.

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
- Per-player drops (Q33): the host rolls each player's drops from their own seeded stream and replicates a drop only to the machine that player is on. Remote players' drops are never sent elsewhere. An item a player drops on purpose is replicated to every machine. Picking it up is a transfer, so it fails toward duplication. *Proposed.*
- Item appearance is generated from item data plus a seed, so saves store the seed and parameters, never meshes.

## Open questions

None recorded yet; D4 will raise them.
