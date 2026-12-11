# World structure

The world map is a fixed, hand-authored layout of towns, dungeons and landmarks. Everything between them is generated. *Settled.*

## Dependencies

- Needs: E5 (mapgen layout), E6 (world realization), E4 (sessions, so the party travels together).
- Unlocks: E13 (regions and travel), D3 (biome content).

## Design

- **Wilds** are generated regions between fixed locations, each behind a load screen. *Settled.*
- **Dungeons** have one entrance and an unpredictable interior. They can regenerate when appropriate and be shared by seed. *Settled.*
- **A region definition** gives a mob pool, a challenge level, a themed room set and its required exits. *Settled.*
- **Exit zones:** each exit has a predefined section of the region where its exit room must generate. Only the exits' positions relative to each other matter. *Settled.*

**Example region.** Town A is the starting town. Beginner Forest lies to its north, with exits to Town B on the far north side, Newbie Coast on the north half of the east side, a seaside dungeon entrance on the south half of the east side, and a fairy fountain landmark on the west side.

### Moving through the world

- **Regeneration rhythm** for wilds is Q12. Proposal: a predictable in-world cycle (seasons, a recurring storm, the land shifting), so players, and any mechanic that predicts or steers regeneration, can plan around it. *Proposed.*
- **Fast travel** between towns and discovered landmarks, so regenerated wilds stay fresh rather than tedious. *Proposed.*
- **Checkpoint rooms:** safe rooms where, as in towns, players can change their loadout (skills and assigned items; see [ui.md](ui.md)). The concept is *Settled* (D1); where they appear and what else they offer (respawn, fast travel) is *Open*.
- **Region travel** (Q22, *Settled*): only the host can start it, at an exit, and is always asked to confirm, in single-player too. Party members don't have to be nearby; the whole session travels. The host can't travel while in combat, so leaving a region is never an escape. Open details: what counts as "in combat" (*Proposed:* an enemy is engaged with the host, or the host hit or was hit in the last few seconds), and whether a party member's fight elsewhere should also block travel, since the host could otherwise pull them out of it.
- **Boss rooms** (Q22, *Settled*): nobody enters before the host. When the host reaches the entrance without the whole party, every other machine gets a short message saying so. The host can confirm at the entrance and go in alone (latecomers can still follow, since there's no load screen), or wait until the whole party is in the room before the boss room, when the entrance gate disappears for everyone. Whether downed players count as present depends on D4's death rules.
- **Safe areas:** towns and checkpoint rooms, *Proposed* (Q21). Opening a game to friends, and friends joining, only happen there.
- **Orientation:** distant landmarks (towers, mountains, a giant tree) visible beyond the playable area, so players navigate by sight even when paths change. *Proposed.*

## Technical

- Region definitions are JSON in `data/` (Q19).
- Whether fast-travel unlocks belong to the character or the world is Q4.
- Region transitions move the whole session: the host loads the next region from its seed and every peer rebuilds it locally.

## Open questions

- Q4: character or world ownership of fast-travel unlocks.
- Q12: regeneration rhythm.
