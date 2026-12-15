# Stats

Character attributes, the stats they feed, how modifiers stack, and how damage is dealt and reduced. Settled in D4 (Q37). Items that carry stats are in [items-loot.md](items-loot.md); what a level gives (attribute points, HP growth) is D5 (Q40, [progression.md](progression.md)).

## Dependencies

- Needs: D1 (baseline character, percentage modifiers, threat), D4 (done).
- Unlocks: E19 (stats and damage model), E11 (loot and inventory), E17 (XP and levels, with D5).

## Design

### Attributes (Q37)

*Settled.* Seven general-purpose attributes, each improving several stats: one major stat and one or more minor ones. The overlaps are deliberate. A careful spread can work surprisingly well, and dumping every point into one attribute maximises a single aspect. Players choose attributes when they level up, and gear and skills can raise them too.

Stats every character needs, such as max HP, grow mainly with level, not with one attribute. Attributes can still add to them a little.

| Attribute | Major | Minor |
|---|---|---|
| **Might** (MGT) | Melee damage | Max HP, melee attack speed, base threat |
| **Alacrity** (ALC) | All attack speed | Skill cooldown rate, move speed, crit damage |
| **Cunning** (CNG) | Crit rate | Crit damage, parry window, move speed, lower base threat |
| **Finesse** (FNS) | Ranged damage | All attack speed, projectile speed, lower base threat |
| **Spirit** (SPI) | MP regen | Max MP, consumable effectiveness, buff strength |
| **Wit** (WIT) | Skill cooldown rate | Max MP, shorter skill wind-up |
| **Arcana** (ARC) | Magic damage | Max MP, jewelry strength, drop rarity |

**Point values** (Q40): where one attribute raises a stat as its major and another as a minor, a point of the major gives about three times as much. *Settled.* Each class starts with its own spread, which mostly hints at where to put points. *Settled.* Points per level and the placeholder values (+3% major, +1% minor, the class spreads) are in [progression.md](progression.md#placeholder-numbers); all of them are tuned in play.

### Stats that need a definition

- **Crit rate** is a percentage of a **base crit rate** that each weapon and skill sets. A skill that uses a weapon and modifies its attack (a Ranger's multi-arrow) uses the weapon's base rate; a skill without a weapon (Fireball) has a base of 0% unless the skill says otherwise. A dagger with a 20% base and a character with +50% crit rate crits 30% of the time. The UI must word it so that it reads as a share of the base, not as +50% chance. Base rates that differ per weapon class and skill give builds and gear room to differ.
- **Supercrit:** crit rate over 100% always crits, and the excess is the chance of a supercrit, which applies the crit damage modifier again on top of the crit. Reaching it takes specific gear plus skills. Only a later rogue-style class should be able to pass 200%, where a third application starts. *Settled* (rule); its numbers are for item and class design.
- **Crit damage:** a crit adds 50% of the hit by default. Skills and gear add to it.
- **MP regen** is a percentage applied to the class's own way of regenerating MP (blocking, kills, hits, passive). The default is 100%; +10% makes the class's method produce 1.1 times as much.
- **Consumable effectiveness** (default 100%) scales the effect of support consumables: potions and buffs. Consumables that deal damage, if they come, don't use it.
- **Buff strength** scales buffs the character casts, including on themselves. It doesn't change buffs they receive from others.
- **Parry window** and **skill wind-up** are percentages of their times (a wider window, a shorter wind-up), not frame counts. Attributes' share of wind-up reduction caps around 60%, and gear's share is limited too. Removing wind-up entirely should be possible in the endgame, but hard.
- **Jewelry strength** scales the stats and effects that jewelry gives (see [items-loot.md](items-loot.md#gear-slots-q38)). ARC that comes from jewelry doesn't raise it, so it never feeds itself.
- **Drop rarity** shifts the rarity weights towards an even split between rarities, with diminishing returns, and never quite reaches it ([items-loot.md](items-loot.md#drops-q38)). The party's bonuses add up for everyone, as Q33 does for other drop bonuses.
- **Base threat** is the character's own threat ([combat.md](combat.md#enemies)). Might raises it; Cunning and Finesse lower it.

### Stacking (Q37)

- **Within one stat, bonuses add**, as simple percentages wherever possible, and apply once to the base (D1's baseline rule). *Settled.*
- **Different stats multiply** where they meet. Melee damage and melee attack speed are separate stats whose product is damage per second. A buff potion is scaled by consumable effectiveness first, then by buff strength. *Settled.*
- Penalties are clamped to a floor so stacked penalties never reach zero (combat.md). *Proposed.*

### Damage model (Q37)

Simple, so players can think builds through.

- **Damage tags:** every damage source carries a list of tags. For now the only tags are **melee**, **ranged** and **magic**, the ones the attributes care about. The list grows when effects that care about a tag arrive (the first affixes will add some elements). *Settled.*
- **Weapons** define damage per hit, attacks per second, base crit rate and crit damage. The inventory shows them with an overall DPS, all after gear and attribute bonuses. Weapons whose primary is a spell (tomes) show their calculated damage the same way, if the spell deals damage, plus their cooldown after the character's cooldown rate.
- **Player damage reduction stacks by multiplying, never by adding:** each armour piece, each defensive buff from a skill, and a block or parry is a separate layer, and a hit takes `damage × (1 − layer₁) × (1 − layer₂) × …`. A 100-damage hit against 20% armour and a 10% buff deals 72. This is a deliberate exception to summing percentages: summed resistance could reach 100%. *Settled.*
- **Blocking is a layer like any other** and replaces D1's "the higher one applies": with 40% from armour and a 50% block, a blocked hit is reduced by 70%. *Settled.* A parry's own reduction is set per weapon class; the test classes' 100% parry still removes the whole hit, as an active, timed defence rather than standing resistance.
- **Tag modifiers** live inside a layer: an armour piece with 40% resistance and −10% lightning resists lightning by 30%. Negative values let gear be weaker against a tag while still protecting overall, and new damage types can be added later without revisiting every item. *Settled.*
- **Enemies** have one inherent resistance value rather than layers, with tag modifiers the same way. *Settled.*
- **No friendly fire** (Q39): player damage never hurts other players.

## Technical

- Damage reduction is computed on the host, like all combat (Q1).
- Stats are character data, saved with the character and portable between worlds.

### Stats and damage (E19)

Done (2026-12-13). Code in `src/combat/stats/`, tests in `tests/unit/combat/test_stats.gd` and `test_combat_sim.gd`.

- **Data:** `data/stats.json` (Q19) holds what a point of each attribute gives each stat (major and minor), caps on what attributes alone can give a stat (skill wind-up: 60%), and each class's starting spread. `StatTable` loads and validates it.
- **`StatSheet`** sums bonuses per stat from every source and applies them once (`multiplier()`, floored at 0.1 so penalties never reach zero). Its helpers combine stats where they meet: damage for a hit's tags (the generic `damage` bonus plus each tag's own stat, summed), attack speed (plus melee attack speed for melee), crit chance as a share of a base rate, crit damage (0.5 plus bonuses, added as points), and the wind-up factor. A fighter's `stats` holds its attribute and class bonuses; `current_stats()` adds active buffs. `PlayerFighter.apply_stats()` sets the sheet and what follows from it (max HP, max MP, move speed); the attribute points spent (E17, through `set_progress()`) and E11's gear go through it. An enemy's sheet holds only its level's damage bonus (E17).
- **Hits** carry damage tags (`DamageTag`: melee, ranged, magic) and a crit tier. `Fighter.make_hit()` scales the base damage and rolls the crit from the effect's `base_crit_rate` on the world's `combat.crits` stream, so a run replays from its seed. Only the host rolls; the tier replicates with the hit and damage numbers show it ("!" per tier). Projectiles carry the hit they were fired with. Test-class weapons have a 5% base crit rate unless an equipped mainhand sets its own (E11); the Scholar's spells are skills without a weapon, so 0%; enemies don't crit.
- **Reduction:** `DamageRules.reduce()` multiplies `ReductionLayer`s, each with optional tag modifiers. A player's layers are its armour (the class's `defense` as one layer until gear gives each piece its own), each defensive buff (`BuffEffect.damage_reduction`), the current action's `defense_change` (negative takes more damage) and a block or parry. An enemy has one layer: `resistance` with `tag_resistances` in its JSON.
- **Timing stats:** weapon actions run at attack speed and skills' wind-ups at the wind-up factor, through rates on `ActionTimeline`. Hit-stop never speeds up. The timeline counts `elapsed` in the action's own seconds, so clients show progress from the replicated phase and time without knowing the rates. Cooldown rate speeds cooldowns, parry window scales each guard's window, projectile speed each projectile.
- **Resources:** MP regen scales the class's own MP sources (per hit, per kill, blocks, parries, regen below half MP); consumable effectiveness scales potions (a `RestoreEffect` used without an action); buff strength scales the buffs a character casts.
- Jewelry strength and drop rarity are used since E11: jewelry strength scales jewelry's stat bonuses (`GearStats`), and drop rarity, summed across the party, shifts the drop roll ([items-loot.md](items-loot.md#loot-and-inventory-e11)). E11 adds `gold_find`, a bonus to gold drops (Q33's "gold found"), summed the same way. *Placeholder* name and stat until gold bonuses are designed.
- **Gear (E11)** adds to the sheet like any source; each armour piece adds a reduction layer, and the mainhand sets the crit rate and crit damage of weapon actions and scales their damage and speed against its class's baseline (a *placeholder*, [items-loot.md](items-loot.md#loot-and-inventory-e11)).
- **Tuning note:** starting spreads are real bonuses, so a new character is no longer exactly D1's baseline (combat.md, Feel). A new Knight swings about 8% faster and moves 2% faster than the D1 timings; tests that pin D1's numbers use a character with no bonuses. Whether the baseline should be the class with its spread or with none is a tuning question for play.

## Open questions

None. Point values are placeholders to tune in play (Q40).
