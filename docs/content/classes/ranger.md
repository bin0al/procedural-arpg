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

## Not yet defined

- Scimitar recovery time.
- Arrow damage, speed and range for both bow functions.
- Apply Poison's MP cost, poison damage and duration; whether bow shots count toward the 10 attacks; whether the poison survives a weapon swap.
- Escape Plan's MP cost, any cooldown, distance and duration.
- MP restored per hit and per parry.
