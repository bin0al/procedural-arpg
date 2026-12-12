# Characters and animation

The shared base body, its skeleton, and how characters and enemies get animated. Animation, not modelling, is the likeliest production bottleneck for an action game built by one person, so enemy design leans toward what can be animated by code. *Proposed.*

## Dependencies

- Needs: Q5 (art style: dither, settled).
- Unlocks: E9 (body, skeleton, animation pipeline), E10 (gear fits the body), E7 (enemies beyond capsules).

## Design

- **Humanoids:** a stock animation library as the baseline, transferred onto the shared skeleton, with hand-keyed animation only where it matters. *Proposed.*
- **Enemy shapes that animate by code:** constructs, many-legged creatures, floating geometry and swarms. *Proposed.*
- **Prototype enemies are floating spirits** (D1, [combat.md](combat.md)), so they need no walk cycles. *Settled* for the prototype.
- **The camera helps:** a top-down view hides much animation detail, so effort goes into silhouettes and timing. *Proposed.*
- **An optional theme:** generators tend to produce slightly wrong, alien-feeling shapes. If parts of the world are meant to be incomprehensible (anomalies, artifacts, things that obey rules the player must work out), that weakness becomes the look. Part of Q14. *Open.*

## Technical

- One shared base body and skeleton; all equipment fits it (see [gear-rendering.md](gear-rendering.md)).
- Animation must read well with combat weight: wind-up, hit-pause, follow-through (see [combat.md](combat.md)). Until it exists, E1's timing bars show wind-up and recovery; animation has to make those phases at least as readable before the bars go.

## Open questions

- Q14: whether the anomaly theme fits.
