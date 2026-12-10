# Knight (test class)

Throwaway test class from D1. The Knight is the "average" character that every feel number in [combat.md](../../systems/combat.md) is measured against: sword and shield up close, crossbow at range.

| Stat | Value |
|---|---|
| HP | 1000 |
| MP | 100 |
| Defense | 30% |
| Speed | Baseline (+0%) |

## Weapon sets

1. **Straightsword** (main hand) and **medium shield** (offhand).
   - Primary: a basic swing with the baseline timings (0.3 s wind-up, 0.15 s swing, 0.1 s hit-stop, 0.4 s recovery).
   - Secondary: replaced by the shield's primary, block and parry. Parry reduces damage by 100%, block by 80%. Parry window about 0.2 s.
2. **Crossbow** (main hand), offhand empty.
   - Primary: fire a bolt. Basic bolts are unlimited.
   - Secondary: reload a bolt. Needed after every shot.

## Skills

1. **Righteous Oath:** +10% defense and +20% attack for 20 seconds.

## MP recovery

Blocking and parrying attacks restore MP.

## E1 placeholders

Values the brief left open, as set in `data/combat/classes/knight.tres`. Placeholders, tuned through play.

- **Straightsword:** 100 damage, 2.2 m reach, 100° arc.
- **Crossbow:** firing takes 0.1 s wind-up and 0.3 s recovery; reloading takes 1.0 s, and the Knight moves at −30% while reloading. Bolts deal 150 damage at 30 m/s, range 26 m.
- **Righteous Oath:** 40 MP, 0.35 s cast, no cooldown, can't be recast while active. Defense bonuses add percentage points, so +10% takes 30% to 40%.
- **MP recovery:** +3 per block, +8 per parry.
