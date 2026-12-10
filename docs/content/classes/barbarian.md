# Barbarian (test class)

Throwaway test class from D1: heavy two-handed attacks in light armour.

| Stat | Value |
|---|---|
| HP | 1200 |
| MP | 100 |
| Defense | 15% |
| Speed | +10% |

## Weapon sets

1. **Greataxe** (two-handed, so the offhand is empty).
   - Primary: a wide swing. A wider arc and more damage than the straightsword, with a slower wind-up and recovery and a longer swing.
   - Secondary: a narrower swing at a much higher attack speed. Lowers the Barbarian's defense while attacking with it. No extra cost.

No weapon set 2.

## Skills

1. **War Cry:** +30% attack for 10 seconds, and increased threat for 20 seconds.

## MP recovery

Killing enemies restores MP.

## E1 placeholders

Values the brief left open, as set in `data/combat/classes/barbarian.tres`. Placeholders, tuned through play.

- **Wide swing (primary):** 0.45 s wind-up, 0.25 s swing, 0.15 s hit-stop, 0.55 s recovery. 170 damage, 2.7 m reach, 160° arc.
- **Quick chop (secondary):** 0.18 s wind-up, 0.1 s swing, 0.08 s hit-stop, 0.2 s recovery. 75 damage, 2.4 m reach, 60° arc. Defense drops by 15 points (15% to 0%) for the length of each chop.
- **War Cry:** 30 MP, no cooldown, can't be recast while active. +30% attack for 10 s; threat doubled for 20 s.
- **MP recovery:** +15 per kill.
