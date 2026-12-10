# Thoughtful Soul (prototype enemy)

Prototype enemy from D1: a weak ranged caster. Like all prototype enemies it is a floating spirit, and it targets by threat ([combat.md](../../systems/combat.md)).

- **Behaviour:** approaches its target, stops at a set distance and fires magic bolts.
- **Role:** low HP and low damage. It relies on melee enemies holding the players' attention so it can deal chip damage. Left alone, a crowd of them builds up into a real threat.
- **Spawn share:** 60%.

## E1 placeholders

Values the brief left open, as set in `data/combat/enemies/thoughtful_soul.tres`. Placeholders, tuned through play.

- 90 HP, 3.5 m/s.
- Bolt: 30 damage, 0.6 s wind-up, 1.4 s recovery (about one bolt every 2 s). Fires from up to 12 m and prefers 8 m.
- Bolts travel at 9 m/s, slow enough to sidestep at range.
- Backs away when a player comes within 5 m.
- Bolts are blocked and parried from the front like any other hit.
- A group's first shots are spread over up to 0.8 s, so they don't fire in unison.
