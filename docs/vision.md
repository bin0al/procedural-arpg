# Vision

A 3D top-down action RPG with couch co-op roots, deep systems and a serious tone. Its worlds are assembled by rules from hand-made pieces. The working title is a placeholder (Q15).

**References:** Champions of Norrath and Baldur's Gate: Dark Alliance for core play, co-op and loot; Baldur's Gate 3 for character and gear screens.

## Pillars

1. **Action combat from a fixed top-down camera**, controller-first, with mouse and keyboard supported. *Settled.*
2. **Easy, drop-in co-op with friends**, local and online in the same session, with no matchmaking and no large hosted servers. Low-friction setup and joining is the goal, wherever each player is playing from. *Settled.*
3. **Gear worth looking at:** distinct item sets, distinguished rares, and transmog plus dyes that separate style from build. *Settled.*
4. **Worlds built from hand-made rooms joined by rules**, with generation itself acting as a progression system. *Settled.*
5. **Serious tone with simple, generation-friendly visuals.** The goal is *Settled*; the method is *Leaning* (see [art-direction.md](systems/art-direction.md)).

**Release posture:** no release is committed. PC (Steam) and Nintendo Switch stay possible without a rebuild. *Settled.*

## Balance philosophy

Balance only guards against imbalance players stumble into by accident. *Settled.*

- Deliberate exploits are tolerated: efficient farming layouts, duplicated items and gold, maximum XP rates. *Settled.*
- Balance work targets only imbalance a player would hit without seeking it. *Settled.*
- Default content must not be degenerate: no "the forest is all treasure rooms". *Settled.*
- The main source of accidental imbalance is a strong friend joining a weaker host's world (Q3). *Open.*

## Development approach

Build the core engine and content pipelines first, then create content with in-house tools. *Settled.* Build each tool when content needs it, not ahead of time, so building generators doesn't become the game. *Leaning.*

The line between the two phases is milestone M1, the engine-core branch point ([roadmap.md](roadmap.md)).
