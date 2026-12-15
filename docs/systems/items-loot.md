# Items and loot

Gear slots, item data, affixes, rarity, drops and how loot works in co-op, settled in D4 (Q38). Character stats and the damage model are in [stats.md](stats.md). How gear *looks* is in [gear-rendering.md](gear-rendering.md); the inventory and comparison screens are in [ui.md](ui.md#inventory-q32).

## Dependencies

- Needs: D4 (stats, items and co-op rules, done), E3 (game state core), E10 (gear generator), E19 (stats and damage model).
- Unlocks: E11 (loot and inventory, done 2026-12-14), E17 (XP and levels).

## Design

- Cohesive item sets with strong variety between sets, and rarer items that look distinguished. *Settled.*
- Subtle details on items that hint at lore. *Settled.*
- Every feature works in multiplayer, including dropping items and gold. *Settled.*
- **Inventories have no capacity limit**, so dungeon length and long expeditions never have to be balanced around carrying space (Q32). *Settled.*
- **Every gear slot is unique** (one glove slot, one ring slot, one earring slot), so no unique effect can be counted twice (Q32). *Settled.*
- D4 settled the gear slots, hands, item data, affixes, rarities and drops (Q38), and the stats and damage model they feed (Q37, [stats.md](stats.md)).

### Gear slots (Q38)

*Settled* (for now; D6 may refine them). Eleven slots: **helmet, chest armour, leg armour, gloves, boots, mainhand, offhand, earrings, ring, amulet** and **trinket**. Earrings are one slot (a pair). Earrings, ring, amulet and trinket are jewelry, the gear that ARC's jewelry strength scales ([stats.md](stats.md)).

### Hands and dual wielding (Q38)

- Every weapon class goes in the **mainhand only or the offhand only**, except **light weapons**. *Settled.*
- **Light weapons can be dual-wielded:** a light weapon can always go in the mainhand, and goes in the offhand only when the mainhand holds a weapon of the same class. Which classes are light is decided as each weapon class is designed. *Settled.*
- Each of the two weapon sets (R1) has its own mainhand and offhand. *Leaning*, from D1's weapon sets.
- Taking a light weapon out of the mainhand also returns a same-class offhand weapon that depends on it to the inventory. *Proposed.*

### Item data (Q38)

*Settled.* A few fields every item has, a few per kind, then an open-ended list of effects that differs per item:

- **All gear:** slot, rarity, gold value, level requirement, affix slots, threat (gear adds threat, D1), and an appearance seed ([gear-rendering.md](gear-rendering.md)).
- **Weapons:** weapon class (which sets its hand rule and default functions), damage per hit, attacks per second, base crit rate, crit damage and damage tags. Spell weapons (tomes) also have a cooldown.
- **Armour:** its damage resistance layer, with any tag modifiers ([stats.md](stats.md#damage-model-q37)).
- **Effects:** an arbitrary list of stat bonuses (attributes and stats, as additive percentages) and special effects, plus the affixes applied to the item.

Consumables, crafting materials and affixes are items too; their data is designed with them.

### Affixes (Q38)

*Settled.* Socketing in the manner of Champions of Norrath.

- Gear has **affix slots.** How many depends mostly on rarity, with exceptions for unique gear. That is a design standard for individual items, not something the rarity system enforces.
- **Affixes drop as items.** Each takes one affix slot when applied. Some fit only certain kinds of gear; others fit any.
- **Affixes are applied one at a time, only in safe areas** (towns and checkpoint rooms, Q21). They can't be removed, except through certain rare consumables or town NPCs.
- **Weapon (melee and ranged) affixes** mostly add elemental damage with a particle effect. They **merge rather than stack:** the weapon's elemental effect is defined by how many affixes of each element it holds, whatever the order. One fire affix adds fire damage; two might make hellfire (more damage and a resistance debuff on hit); adding frost might turn it into superheated steam (more damage and a lingering damaging cloud, without the debuff). Those are illustrations, not designs. Each affix still uses a slot. **If no combination is defined** for the counts the new affix would make, it can't be applied and isn't used up.
- **Other gear** can merge affixes too, but never refuses one. When an affix is applied, it merges with the earliest-applied unmerged affix it has a combination with (Grave Fragment, +2 Spirit, with Glowing Runestone, +2 Arcana, might become +1 Spirit, +1 Arcana and +15% magic damage). If it has none, it keeps its own stats.
- **Unique affixes** drop from notable rare enemies and bosses. They can have fully custom effects or take more than one slot.
- Combinations are data: a table keyed by affix counts (weapons) or by affix pairs (other gear).

### Rarity tiers (Q38)

*Settled.* Seven rarities, with their unmodified share of drops:

| Rarity | Share |
|---|---|
| Common | 50% |
| Uncommon | 25% |
| Rare | 12.5% |
| Very Rare | 7.5% |
| Legendary | 2.4% |
| Cursed | 2.4% |
| Mythical | 0.2% |

A rarity is only a bucket of items, with no effects of its own. Cursed items have downsides, but those are designed item by item, never applied because of the rarity.

### Drops (Q38)

Each enemy defines its **item drop chance**, its **gold range** and which rarities it can drop. Weak enemies drop items less often and have no Legendary, Cursed or Mythical pools. *Settled.* A drop is rolled per player (Q33):

1. **Whether an item drops,** from the enemy's drop chance. *Settled.*
2. **Rarity,** from the rarities the enemy can drop. Unavailable rarities are left out and the rest keep their proportions: with four rarities at 25% and one unavailable, each of the other three gets 33.3%. *Settled.* Drop rarity then shifts the weights towards an even split.
3. **Pool:** 70% the enemy's own items of that rarity, 30% the global pool of that rarity. If the enemy has none of its own at that rarity, the global pool only. *Settled.* If the global pool has none, the enemy's own only, and a rarity with no items in either counts as unavailable. *Proposed.*
4. **Item,** picked evenly from the pool. *Proposed.*

- **Global pools** hold drops every player should find through normal play without farming, such as basic affixes that add to attributes. An enemy without a rarity drops no global items of it either. *Settled.*
- **Gold:** a roll in the enemy's gold range, raised by the party's gold bonuses (Q33).
- **Drop rarity curve:** a placeholder to tune by playtest. *Leaning.* With a summed drop-rarity bonus `b` (+50% is 0.5), `t = b / (1 + b)`, and each rarity's weight is `(1 − t) × its share + t × an even share`. It approaches an even split but never reaches it.

### Loot in multiplayer (Q33)

*Settled* (decided during D8, 2026-12-12).

- **Drops are instanced per player:** each player gets and sees their own drops, so nobody competes for loot. Dead players get none (Q39): `PlayerFighter.dead`, while downed players aren't dead. Characters carry `gold` since E20 (save version 3); enemies drop it since E11.
- **Party bonuses add up for everyone.** Drop bonuses from gear, skills and attributes (gold found, rarity chances such as ARC's drop rarity, and the like) are summed across the party and apply to every player: with a 20% and a 40% gold bonus in the party, both players get +60%.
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
- **Defense** is a percentage damage reduction (0–30% on the test classes). *Leaning.* Armour, buffs and blocks combine as multiplied layers (Q37, [stats.md](stats.md#damage-model-q37)). *Settled.*
- **Consumables on the D-pad:** a health potion (up) and a magic potion (left) are default items; the defaults for down and right are not chosen yet. The modified D-pad holds four items the player assigns. *Settled.*
- **Friendly fire:** none; area damage such as the Scholar's Fireball never hurts other players (Q39). *Settled.*

## Technical

- Item transfers interrupted mid-way (disconnects) fail toward duplication, never deletion.
- Items belong to characters, which are portable between worlds.
- Per-player drops (Q33): the host rolls each player's drops from their own seeded stream and replicates a drop only to the machine that player is on. Remote players' drops are never sent elsewhere. An item a player drops on purpose is replicated to every machine. Picking it up is a transfer, so it fails toward duplication. *Proposed*, and built that way in E11 (below).
- Item appearance is generated from item data plus a seed, so saves store the seed and parameters, never meshes.

### Loot and inventory (E11)

Built 2026-12-14. Code in `src/items/`, data in `data/items/`, screens in `src/ui/inventory/` ([ui.md](ui.md#inventory-e11)).

- **Data (Q19):** `data/items/rules.json` holds the slots, the rarities (share and display colour), the 70/30 own/global pool split, the weapon classes and their hands, and the affix combination tables (weapons by element counts, other gear by pairs). `data/items/items.json` holds the items. Enemies give their `loot` (drop chance, gold range, rarities, their own items) in `data/enemies/*.json`. `ItemCatalog` loads and checks both files; `tests/unit/items/test_items.gd` checks the shipped files load cleanly.
- **An item** (`Item`) is its id, its seed and the affixes applied to it, in order. Saves store exactly that; everything else (stats, and later its look, E10) comes from the catalog entry and the seed.
- **Equipment** (`Equipment`) applies Q38's hand rules: light weapons dual-wield within a class, and the *Proposed* rule is built (changing the mainhand returns an offhand weapon that depended on it). Equipped gear leaves the inventory (Q32).
- **Stats:** `GearStats` turns equipment into stat bonuses (jewelry scaled by jewelry strength, affixes after merging), one armour layer per piece with resistance (tag modifiers included) and threat, and the mainhand's weapon profile. `PlayerFighter.apply_stats()` uses it, so gear, attributes and buffs all land in the one stat sheet.
- **The drop roll** (`DropRoll`) is Q38's four steps plus gold, from two seeded streams per player (items and gold, `loot.items.<character>` and `loot.gold.<character>` derived from the world seed, the region and its visit), so a new draw in one never shifts the other. Golden-seed test: `test_items.gd`.
- **In a session** (`SessionItems`, a child of `GameSession`): the host rolls per player when an enemy dies (Q33, dead players get nothing, downed ones do), sums the party's drop rarity and gold find for everyone and adds `world_bonuses` once, and sends each drop only to its player's machine. Pickup, dropping items and gold, equipping, unequipping and applying affixes are host commands that change the host's copy of the character, which goes home as a revision. Equipping and affixes are refused outside safe areas.
- **Failing toward duplication:** a remote player's pickup is kept as a grant until their machine confirms the revision. If the machine is lost first, a public item goes back on the ground and the grant is given again if the character rejoins with an older revision. Either can duplicate; neither deletes. Covered by `tests/unit/items/test_session_items.gd` over loopback.
- **Ground drops** (`DropViews`): a tile in the rarity's colour with its name, or a stack of coins, ringed in the owner's player colour when it is theirs alone.
- **Placeholders** (marked in the data and code, to replace with designed content):
  - The item set: about 35 items across every slot and rarity, and the three test enemies' loot tables. Numbers are guesses.
  - Weapon classes (straightsword, dagger as the only light class, bow, shield) and their baselines. An equipped mainhand scales the class's weapon actions by its damage and speed relative to its class baseline, and sets crit rate and crit damage. Real weapon classes come with their own default functions (D1).
  - The class's defense stays as one armour layer beside the gear's, until characters start with armour.
  - One mainhand and one offhand, not one per weapon set (R1's per-set hands are *Leaning* and not built).
  - Gold from enemies is collected by walking over it; items, and gold a player dropped, need Interact.
  - A new stat, `gold_find`, carries gold bonuses ([stats.md](stats.md)).
  - Consumables stay class items (the potions on the D-pad); the inventory's Consumables section is empty until consumables become items. The D-pad's down and right defaults are still open.

## Open questions

- Q33's open detail on generation modifiers (Q29).
