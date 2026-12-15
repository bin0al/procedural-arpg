# Persistence

Character and world saves.

## Dependencies

- Needs: E3 (game state core), Q4 (ownership, settled).
- Unlocks: E12 (saves).

## Design

- Characters and adventures (worlds) are separate saves. A character travels into any friend's world. *Settled.*
- **A campaign** (world save) remembers the character that started it, and loads that character's latest save, so it brings whatever it gained in friends' sessions. It is never replaced by another character. *Settled* (Q21).
- **Progress belongs to the campaign** (Q4, *Settled* 2026-12-12): quest progress, fast-travel unlocks and saved layout designs are in the world save. The character save holds what is the character's own (gear, XP, stats), which is all a friend's character takes home from someone else's campaign.
  - *Open:* how key items needed for a campaign's progress are kept so it can never soft-lock (Q21 already keeps a campaign's character from being swapped), and whether one character can have several campaigns.
- **Reconnecting:** a friend who lost their connection, or a local player who left, rejoins as the same character, even outside safe areas, and only as that character (Q21). The host has to recognise them, so a character save needs a stable ID.

## Technical

- Saves store **seeds + modifiers + deltas** (player-made changes), never generated content.
- **Character data** (gear, XP, stats) and **world data** (region seeds, modifiers, world progress) are separate saves.
- Saves and settings use `user://`. Save locations sit behind the platform interface in `src/platform/`.
- Each local player on a machine has their own character save (Q8).

### Saves (E12)

Built 2026-12-12 (`src/core/save/`, `src/platform/storage/`).

- **Records.** `CharacterSave`: a stable 16-hex-digit `id` (how a host will recognise a returning player, Q21), name, class, level, XP into the level and the attribute points spent per attribute (E17), gold (E20), the inventory and the equipment (E11: each item its id, seed and applied affixes, never its stats or look), carried modifiers (Q29) and a `revision`. `CampaignSave`: id, name, `owner` (the character that started it), world seed, the world's modifiers, the current region and arrival, per region a `RegionRecord` (its seed, derived from the world seed and the region id on first visit, the modifiers it was first made with, and the explored map as a delta), where a wiped party comes back (E20), and placeholders for quests and fast-travel unlocks (Q4). Seeds are written as decimal strings, since 63-bit ints don't survive JSON numbers.
- **Versions.** Every record has `format` and `version`. `SaveFormat` holds the current versions and the upgrade steps that bring an older record up to date one version at a time; a newer record is refused with a message. Parsing checks every field and rejects unknown ones, so a broken or hand-made file is reported rather than half-loaded.
- **The envelope** (Q35, `SaveEnvelope`): `PSAV`, an envelope version, a fresh 16-byte IV, then AES-256-CBC of the sizes, a SHA-256 of the compressed JSON, and the zlib-compressed JSON. The key is the SHA-256 of a constant in the game. The checksum is verified before inflating, so damaged bytes never reach the decompressor.
- **Storage** (`SaveStorage`, a platform service): `UserDirStorage` writes under `user://saves/` (the user data folder on desktop, IndexedDB on the web) through a temporary file, keeping the previous copy as `.bak`; `SaveStore` falls back to it when the newest copy is damaged. Paths are checked, so a record id can't reach outside the folder. `MemoryStorage` serves tests. Steam Cloud or console storage would be another `SaveStorage`.
- **Characters in sessions.** A joining player brings their `CharacterSave` (`GameSession.join_local_character`); the host checks it and refuses a second copy of a character already playing. Whenever the host changes a character (a class change now, XP and gear later) it bumps the revision and sends it back to the machine it belongs to, which emits `character_changed` and saves it there. The host never writes a guest's character; a lost update loses only that change.
- **SaveSession** picks and keeps one machine's saves: the campaign it hosts and its local players' characters. It writes a character on each new revision and the campaign every 30 seconds, when the game closes, and never while this machine is a guest in someone else's session. Until the menus (E16) the main scene takes `-- --campaign=NAME` (made if there's none; `--world-seed=N` for a new one) and `--character=NAME` (repeatable, for local players in join order). A campaign's owner always takes the first local player's place. Without them, nothing is saved.
- **The save tool** (`tools/save-tool/`, plain Node, no dependencies): `node save-tool.js open <file.sav>` prints a save's JSON, `seal <file.json> <out.sav>` makes a save of it. Its tests and the game's open a fixture each sealed, so the two stay in step.
- **Regions (E13):** `SaveSession` always keeps a campaign, in memory when nothing is saved, and makes each `RegionTicket` from it, so a region keeps its seed and modifiers when the party comes back. The explored map is kept per region and saved on travel.
- **Pickers (E16):** the main menu lists and makes campaigns and characters, and local players joining in game pick or make characters ([ui.md](ui.md#menus-e16)). A menu launch hands SaveSession its campaign (`use_campaign`) and first character (`claim`); `--campaign=` and `--character=` still work.
- **Settings** aren't saves: `GameSettings` writes `user://settings/settings.json` as plain JSON.
- **Progression (E17):** character version 2 adds `attributes`, the points spent per attribute, kept apart from the class's starting spread so a respec can come later (Q40). XP changes a character with every kill, so `SaveSession` writes one at most every 5 seconds and flushes on closing. Until the XP curve is locked, tuning may break characters; that's expected.
- **Death (E20):** character version 3 adds `gold` (none until E11 adds a source), which dying costs a share of; campaign version 2 adds `respawn`, the last town visited and the last checkpoint room reached, where a wiped party comes back (Q39).
- **Items (E11):** character version 4 replaces the placeholder `gear` list with `inventory` (a list of items) and `equipment` (slot to item); the upgrade step from version 3 starts both empty. An item change (pickup, equip, drop) is written at once rather than waiting out the 5-second throttle, so a crash right after a pickup doesn't lose it. A character's JSON may be up to 4 MiB on the wire, since inventories have no limit (Q32).
- **Not yet:** deleting saves from the menus.

## Open questions

- Q4's open details: keeping key items so a campaign can't soft-lock, and several campaigns per character.

Generation modifiers are settled (Q29): the world saves its own, characters save those their gear and skills carry, and each region keeps the set it was generated with beside its seed.
