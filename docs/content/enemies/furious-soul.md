# Furious Soul (prototype enemy)

Prototype enemy from D1: a weak, fast melee attacker that is dangerous in numbers. Like all prototype enemies it is a floating spirit, and it targets by threat ([combat.md](../../systems/combat.md)).

- **Behaviour:** approaches its target and attacks with its claws once in range.
- **Role:** attacks quickly but deals little damage, so it depends on numbers.
- **Spawn share:** 35%.

## E1 placeholders

Values the brief left open, as set in `data/combat/enemies/furious_soul.tres`. Placeholders, tuned through play.

- 140 HP. Claw: 25 damage, 1.6 m reach, 90° arc.
- 0.35 s wind-up, 0.1 s swing, 0.45 s recovery; moves at 30% speed while attacking. The wind-up is about the limit for a parry on reaction; holding the guard is the safer answer.
- 5 m/s, slower than every test class (the Scholar runs at 5.4 m/s), so players can outrun it.
