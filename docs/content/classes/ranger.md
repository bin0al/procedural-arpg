# Ranger (test class)

Throwaway test class from D1: a lightweight fighter who dual-wields up close and uses a bow at range.

| Stat | Value |
|---|---|
| HP | 800 |
| MP | 150 |
| Defense | 15% |
| Speed | +20% |

## Weapon sets

1. **Pair of scimitars**, one in each hand. The pair acts as one weapon, an exception to the offhand rule in [combat.md](../../systems/combat.md).
   - Primary: a melee attack that alternates hands to hit more rapidly. Most phases are about 20% shorter than the straightsword's, and recovery is much shorter.
   - Secondary: block and parry. Block reduces damage by 30%, parry by 100%. Parry window about 0.3 s.
2. **Longbow** (two-handed).
   - Primary: fires an arrow in the aim direction, one every 0.7 seconds.
   - Secondary: roots the Ranger while active and fires more powerful arrows, slightly faster: one every 0.55 seconds.

## Skills

1. **Apply Poison:** the next 10 attacks deal extra poison damage. Only usable when the weapons aren't already poisoned; no stacking.
2. **Escape Plan:** a quick backward jump over a medium distance. The Ranger can't take damage during the jump.

## MP recovery

Hitting enemies and parrying attacks restore MP.

## E1 placeholders

Values the brief left open, as set in `data/combat/classes/ranger.tres`. Placeholders, tuned through play.

- **Scimitars:** 0.24 s wind-up, 0.12 s swing, 0.06 s hit-stop, 0.16 s recovery. 50 damage, 2.0 m reach, 90° arc. Parry window about 0.3 s.
- **Shoot (bow primary):** 75 damage, 34 m/s, range 24 m. Held, one shot every 0.7 s.
- **Planted shot (bow secondary):** 110 damage, 40 m/s, range 32 m. Roots the Ranger. Held, one shot every 0.55 s.
- **Apply Poison:** 30 MP, can't be recast while charges remain. Poison deals 12 damage per second for 4 s. Arrows count toward the 10 attacks (a charge is used when an arrow hits), and the charges survive a weapon swap. A new dose on a poisoned target refreshes the duration instead of stacking.
- **Escape Plan:** 20 MP, 1 s cooldown. Leaps 6 m backwards over 0.3 s, invulnerable during the leap.
- **MP recovery:** +2 per hit, +6 per parry.
