# Persistence

Character and world saves.

## Dependencies

- Needs: E3 (game state core), Q4 (ownership).
- Unlocks: E12 (saves).

## Design

- Characters and adventures (worlds) are separate saves. A character travels into any friend's world. *Settled.*
- **A campaign** (world save) remembers the character that started it, and loads that character's latest save, so it brings whatever it gained in friends' sessions. It is never replaced by another character. *Settled* (Q21).
- **Reconnecting:** a friend who lost their connection, or a local player who left, rejoins as the same character, even outside safe areas, and only as that character (Q21). The host has to recognise them, so a character save needs a stable ID.

## Technical

- Saves store **seeds + modifiers + deltas** (player-made changes), never generated content.
- **Character data** (gear, XP, stats) and **world data** (region seeds, modifiers, world progress) are separate saves.
- Saves and settings use `user://`. Save locations sit behind the platform interface in `src/platform/`.
- Each local player on a machine has their own character save (Q8).

## Open questions

- Q4: which of quest progress, fast-travel unlocks and saved designs belong to the character and which to the world. Generation modifiers are settled (Q29): the world saves its own, characters save those their gear and skills carry, and each region keeps the set it was generated with beside its seed.
