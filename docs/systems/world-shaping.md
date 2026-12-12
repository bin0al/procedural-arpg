# World shaping

Players gain growing influence over how the world generates, from early ways to steer it for an advantage to designing areas themselves in the endgame. *Settled.*

## Dependencies

- Needs: E14 (modifier hook, done 2026-12-11), D7 (generation influence v1).
- Unlocks: the world-shaping branch after M1.

## Design

### Sources of influence

- **Early influence:** ways to steer generation for an advantage, such as an NPC who guarantees certain rare rooms the next time wilds regenerate. The concept is *Settled*; the specific NPCs and methods are *Open* (D7).
- **Skill trees and gear** carry upgrades that act on the world itself. *Settled.*
- **Endgame layout design:** players design areas manually, within limits on rare or valuable room counts and with required exits fixed in their relative locations. *Settled.*

### Endgame design shape

- Players draft rather than draw freely: they place a small hand of rooms paid for from a rarity-weighted budget, and the generator fills the rest. *Proposed.*
- Placement checks reuse the generator's own overlap and connector rules, so the editor is mostly an interface over the existing validator. *Proposed.*
- Efficient farming designs are acceptable, per the balance philosophy. *Settled.*

### Sharing

- Layouts are saved and shared as seeds. *Settled.* Player designs travel the same way, as a seed plus modifiers. *Proposed.*

**References:** Path of Exile's endgame for depth of player-shaped generation; Loop Hero and Luck be a Landlord for world-shaping through a hand of cards.

## Technical

- Every source of influence feeds the generator's single **modifier** system. No special-case generator parameters. *Settled.*
- Modifiers belong to the world, and characters can carry some (Q29). Saved designs belong to the campaign (world save), not the character (Q4, *Settled*).

### Modifiers (E14)

- **Ownership (Q29):** most modifiers come from the world (town NPCs, world progress) and are saved with it. Characters can carry them through gear and skills (a Ranger exploration skill that makes lairs likelier). A carried modifier applies to every region generated while its character is in the session, whoever hosts. *Settled.*
- **Records:** a modifier is a typed record, JSON-ready (`{"type": "room_tag_weight", "tag": "lair", "factor": 3}`), in `src/mapgen/modifiers/`. `GenModifier` is the base class; each hook it offers defaults to "no change". `GenModifiers` holds the set for one generation, parses records (`parse`, and `from_args` for `--modifier=type,key=value,...` on the command line) and answers each hook by combining its modifiers' answers. *Settled* (Q29).
- **`room_tag_weight`**, the first kind: multiplies the weight of rooms with one tag (room-format.md's `tags`; `treasure` and `lair` exist for it). A factor below 1 makes them rarer, 0 rules them out. Layout applies it where it picks rooms by weight: side branches.
- **Adding a kind:** subclass `GenModifier`, implement `_parse` and `to_data`, and add its type to `GenModifiers.make()`. A kind that needs a new hook (a weight by connector facing, which needs the room's orientation; a weight by spawn count; a spawn hook in `SpawnPlan`, which already takes the set) adds the hook to `GenModifier` with a neutral default and to `GenModifiers` with its combining rule, then calls it from the generator. Existing kinds and saves stay untouched.
- **Combining:** `GenModifiers.combine` merges the world's set and each present character's into one, keeping duplicates; weights multiply. The set is kept in canonical order (by each record's data), so it, and its floating-point products, are the same whoever hosts and whoever joined first. Whether one modifier carried by several players should stack is an open detail of Q29; for now it does.
- **Determinism and saves:** a `Layout` records the set it was generated with. With the seed it rebuilds the region exactly, so a world save keeps each region's seed and set (E12) rather than recomputing the set from whoever is in the session later, and joining machines receive both (E13).
- **Saves (E12):** a campaign keeps the world's modifiers (a new campaign takes `-- --modifier=...` as its own) and each region's seed and set; characters save the modifiers they carry. The first region is built before anyone joins, so only the campaign owner's carried modifiers count there; regions made later count the whole party's. Joining machines get each region's seed and set from the host (E13). The layout contact sheet takes the same argument and counts the rooms each layout's modifiers touched.

## Open questions

- Q29's open details: stacking of one modifier carried by several players; whether tag weights also steer critical paths.
- Q12: regeneration rhythm (steering mechanics depend on it).
