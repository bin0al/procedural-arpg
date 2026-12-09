# Persistence

Character and world saves.

## Dependencies

- Needs: E3 (game state core), Q4 (ownership).
- Unlocks: E12 (saves).

## Design

- Characters and adventures (worlds) are separate saves. A character travels into any friend's world. *Settled.*

## Technical

- Saves store **seeds + modifiers + deltas** (player-made changes), never generated content.
- **Character data** (gear, XP, stats) and **world data** (region seeds, modifiers, world progress) are separate saves.
- Saves and settings use `user://`. Save locations sit behind the platform interface in `src/platform/`.
- Each local player on a machine has their own character save (Q8).

## Open questions

- Q4: which of quest progress, fast-travel unlocks, generation modifiers and saved designs belong to the character and which to the world.
