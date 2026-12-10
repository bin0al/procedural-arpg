# Scholar (test class)

Throwaway test class from D1: a fragile caster with high damage potential and heavy MP use. The Scholar's weapon restores MP rather than attacking; all of its damage comes from skills.

| Stat | Value |
|---|---|
| HP | 800 |
| MP | 200 |
| Defense | 0% |
| Speed | −10% |

## Weapon sets

1. **Magical tome** (main hand).
   - Primary: a spell that restores 20% of max MP (40 MP). Takes 5 seconds to cast, and the Scholar can't move while casting. Being hit while casting makes the spell fail.
   - Secondary: costs 50 MP and grants MP regeneration for 30 seconds, restoring 200 MP over that time.

No weapon set 2.

## Skills

1. **Magic Missile:** fires a magical bolt that locks on to the closest enemy. Quick to use when cast repeatedly.
2. **Fireball:** fires an exploding ball of fire that deals high damage over an area. High MP cost; a slow start-up that damage easily interrupts.

## MP recovery

MP slowly regenerates at all times while below 50% of max.

## E1 placeholders

Values the brief left open, as set in `data/combat/classes/scholar.tres`. Placeholders, tuned through play.

- **Magic Missile:** 8 MP, 0.25 s wind-up, 0.3 s recovery. 55 damage, 16 m/s, range 18 m; homes on enemies within 15 m. "Quick when cast repeatedly" works like weapon attacks: holding the button skips the wind-up after the first cast.
- **Fireball:** 50 MP, spent only if the cast completes. 1.0 s wind-up that damage interrupts. 220 damage in a 3.5 m explosion, 12 m/s, range 16 m. No friendly fire in E1.
- **Wellspring (tome secondary):** 0.5 s cast; can't be recast while active.
- **Meditate (tome primary):** rooted, and damage interrupts it.
- **Passive regeneration:** 3 MP per second below 50% MP.
