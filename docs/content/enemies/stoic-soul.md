# Stoic Soul (prototype enemy)

Prototype enemy from D1: a strong, slow, guarding melee attacker. Like all prototype enemies it is a floating spirit, and it targets by threat ([combat.md](../../systems/combat.md)).

- **Behaviour:** approaches its target and strikes downward with a spectral hammer.
- **Guard:** blocks whenever it is not attacking. A parry stuns it and opens it up. Its guard is also down during its attack's wind-up and its long recovery.
- **Role:** strong, slow attacks behind a constant guard.
- **Spawn share:** 5%.

## E1 placeholders

Values the brief left open, as set in `data/combat/enemies/stoic_soul.tres`. Placeholders, tuned through play.

- 700 HP, 10% defense, 2.6 m/s.
- Hammer: 180 damage, 2.6 m reach, 100° arc. 0.9 s wind-up, 0.15 s swing, 0.15 s hit-stop, 1.2 s recovery; rooted while attacking.
- Guard: 90% reduction, front 180° only, so co-op partners can flank it. It stops projectiles and spells from the front, and nothing breaks it.
- Stunned for 2 s after a parry.
