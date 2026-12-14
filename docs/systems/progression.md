# Progression

Character progression: XP, levels and skill trees. D5 (done 2026-12-13) settled XP and levels (Q40), and E17 (done 2026-12-13) built them. Skill trees come after M1.

## Dependencies

- Needs: D5 (done), D4 (stats model, done: attributes in [stats.md](stats.md), XP in co-op and the death penalty in [multiplayer.md](multiplayer.md#down-death-and-revive-q39)).
- Unlocks: E17 (XP and levels, done); skill trees branch after M1.

## Design

Every number here is a placeholder to tune in play (Q40). Until the curve is locked, tuning may break characters, and test saves are expected to be thrown away.

### XP (Q40)

- **Sources:** defeating enemies and bosses, and completing quests. *Settled.*
- **The curve:** each level needs more XP than the last. Enemy XP grows with enemy level, but more slowly than the requirement, so a level takes more kills as the character grows. The rest is tuned with global multipliers. *Settled.*
- **Early builds get more XP** through a global multiplier, dialled back when balancing, so testing moves quickly. *Settled.*
- **Level difference:** fighting enemies well below the player's level should feel drastically slower than level-appropriate ones, so level-appropriate content stays the efficient choice. A level-difference multiplier does this rather than a steep curve: full XP down to 2 levels below the player, then a steep drop to a small floor. *Settled* (rule).
- **No bonus for higher-level enemies:** they give their own level's XP and nothing more. A bonus would reward skipping content to grind above one's level with cheesy, less interactive builds. *Settled.*
- **In co-op**, every living player gets each enemy's full XP (Q39), each with their own level-difference multiplier. How much a high-level friend in a low-level party should lose is Q41. *Open.*
- **Quest XP** is a flat amount plus a percentage of the full XP from the current level to the next (the level's whole requirement, ignoring progress into it). When a quest is turned in then neither helps nor hurts, and going back for missed quests, which may gate later ones, isn't too punishing. *Settled.* Quests are a branch after M1; E17 only provides the formula.
- **Overflow carries over.** One award can grant several levels at once. That should be rare after the early levels, and is acceptable. *Settled.*
- **Dying** costs 30% of the XP gained since the last level, never a level (Q39).

### Levels (Q40)

- **No level cap** for now. The last band of points per level goes on forever. A cap may come once the amount of content and how repeat campaigns work are known. *Settled* (for now).
- **Points per level**, granted on reaching it (level 1 grants none):

| Reaching level | Attribute points | Skill points |
|---|---|---|
| 2–10 | 1 | 1 |
| 11–30 | 2 | 2 |
| 31–80 | 3 | 2 |
| 81 on | 4 | 3 |

- **Attributes** have no caps, for now; this may change after testing. *Settled* (for now).
- **Max HP grows with level** (Q37); attributes add a little. *Settled.*
- **A level-up refills HP and MP.** *Settled for now* (Travis, 2026-12-13): it could be gamed by timing a level-up for a boss fight, which seems unlikely once levels take long; `refill_on_level_up` in the data turns it off.
- **Max MP doesn't grow with level.** Skill upgrades don't cost more MP, which would punish upgrading a favourite skill, so MP grows only through attributes and gear. Level requirements on skill upgrades keep players from pouring everything into one skill too early. *Leaning.*
- **Enemy level is the region's level** (world.md's challenge level). *Settled* (for now). Later, endgame content that revisits earlier regions with other scaling, or modifiers, may derive enemy levels from the region's.

### Attributes (Q40)

- **A major bonus is about 3× a minor one:** where one attribute raises a stat as its major and another as a minor, a point of the major gives about three times as much. *Settled.* The values themselves are placeholders.
- **Each class starts with its own spread.** At low levels the difference in power is small, and all stats are low regardless; the spread mainly hints at where to put points. *Settled.*

### Skill points and skill trees

- **Skill points bank** until skill trees exist. *Settled.*
- **Shape** (after M1): each class has a core tree and several more trees aimed at different playstyles. A skill in the core tree unlocks each further tree with its first level; each unlocked tree becomes another tab on the skills screen, and the unlocking skill shows both in the core tree and at the root of its own tree. Example: a Rogue's early skill gives +20% crit rate, +5% for each further level up to 10, and its first level unlocks a tree of crit-related skills. *Leaning.*
- Skill upgrades have level requirements (above). *Leaning.*
- Skill trees carry upgrades that act on the world itself (see [world-shaping.md](world-shaping.md)). *Settled.*

### Spending points (Q40)

After Champions of Norrath. When a player opens the character, inventory and skills menu with unspent attribute points, an attribute screen comes first. Spending the points there leads on to the skills screen. The skills screen is always available, but it doesn't hold the player until they spend their skill points. *Settled.* Details in [ui.md](ui.md#levelling-up-q40).

### Placeholder numbers

Starting values, to tune in play. They live in data files so they change without code, and from then on the data files are the authority: the attribute point values and class starting spreads are in `data/stats.json` (E19), and the rest in `data/progression.json` (E17).

- **XP to go from level L to L+1:** `100 × L²` (100 at level 1, 10,000 at 10, 1,000,000 at 100).
- **An enemy's base XP at level L:** `10 × L^1.5` (10 at level 1, 316 at 10, 10,000 at 100). Kills per level at level-appropriate content grow as `10 × √L`: about 10 at level 1, 32 at 10, 100 at 100. Bosses multiply it; the multiplier is set per enemy.
- **Global XP multiplier:** 2 for early builds, which halves the kills per level. It applies to every award, quests included.
- **Level-difference multiplier** by `enemy level − player level`:

| Difference | −2 or more | −3 | −4 | −5 | −6 | −7 | −8 or less |
|---|---|---|---|---|---|---|---|
| XP | 100% | 75% | 50% | 30% | 20% | 12% | 5% |

  With the lower enemy's own lower base XP on top, enemies 5 levels down take about 9 times as many kills per level at level 10, 4 times at 30 and a little over 3 times at high levels.
- **Quest XP:** the flat amount and the percentage are set per quest.
- **Max HP:** the class's base HP grows by 10% of itself per level after the first (`base × (1 + 0.1 × (L − 1))`): a Knight has 1,000 at level 1, 1,900 at 10 and 10,900 at 100.
- **Attribute points:** a major bonus is +3% per point and a minor one +1% (a lowered stat −1%), added like any bonus to that stat ([stats.md](stats.md#stacking-q37)).
- **Class starting spreads** (10 points each, for the D1 test classes):

| Class | MGT | ALC | CNG | FNS | SPI | WIT | ARC |
|---|---|---|---|---|---|---|---|
| Knight | 3 | 1 | 1 | 2 | 2 | 1 | 0 |
| Barbarian | 4 | 3 | 1 | 0 | 1 | 1 | 0 |
| Ranger | 1 | 2 | 2 | 4 | 0 | 1 | 0 |
| Scholar | 0 | 0 | 1 | 0 | 3 | 2 | 4 |

- **Enemy stats per level:** not set by D5. Until it's settled, an enemy's HP and damage grow like player HP, by 10% of its base per level. *Proposed;* built so (E17), as `enemy_growth_per_level`.
- **Region levels:** villages 1, the forest test region 2.

## Technical

- Progression is character data, saved with the character and portable between worlds.
- XP is awarded on the host, like all game state, and sent back to each character's machine (E12).
- **The character save records how points were spent:** the points put into each attribute, apart from the class's starting spread and from gear, so a respec can be added later. Unspent points follow from the level and what was spent. Skill points will be recorded per skill the same way.
- XP and levels are whole numbers. The curve is polynomial, not exponential, so with no level cap the totals stay far inside 64-bit integers.
- Until the curve is locked, a save from an older tuning may be refused or reset rather than upgraded (Q35's upgrade steps are for released formats).

### XP and levels (E17)

Done (2026-12-13). Code in `src/core/progression/`, `src/core/session/game_session.gd` and `src/ui/character_menus.gd`; tests in `tests/unit/core/test_progression.gd`, `test_game_session.gd` (Progression) and `tests/unit/ui/test_menus.gd`.

- **Data:** `data/progression.json` (Q19): the XP curve and enemy XP as `scale × L^power`, the global multiplier, the level-difference table (`full_within`, one step per level below that, then a floor), points per level in bands (the last goes on forever), `hp_per_level`, `enemy_growth_per_level` and `refill_on_level_up`. `ProgressionTable` loads and validates it and holds every rule: `xp_to_next`, `enemy_award`, `quest_award`, `add_xp` (overflow carries over), points granted and unspent, and the HP and enemy factors.
- **Levels in data:** a region's `level` (default 1) is its enemies' level; an enemy's `xp_multiplier` (default 1) is for bosses. `EnemyFighter.setup()` takes the level and scales HP and damage; replicas get the level with their spawn.
- **Awards:** when an enemy dies, the host's `GameSession` gives every living player its XP, each at their own level (Q39; Q41 open), through `grant_xp()`, which quests will use later with `quest_award()`. A level-up refills HP and MP. XP counts from the start of the level; a save holding more than its level needs (older tuning) carries it over on joining.
- **Dying** (E20): the host takes 30% of the XP into the level (rounded down) from a player whose death bar runs out, never a level ([multiplayer.md](multiplayer.md#built-e20)). A downed player isn't dead, so still gets XP; a level-up doesn't refill a downed player.
- **The character save** is version 2 (3 since E20 added gold): `attributes` holds the points spent per attribute (version 1 upgrades with none). Unspent points follow from the level. Skill points aren't recorded: they bank until skill trees exist. The host changes its copy and sends each revision home (E12); `SaveSession` writes a character at most every 5 seconds, since XP changes it with every kill, and flushes when the game closes.
- **Every machine** gets a player's level, XP and spent points with its spawn and whenever they change (`progress_changed`), so max HP, move speed (for prediction) and the HUD's level and XP bar agree everywhere.
- **Stats:** `PlayerFighter.set_progress()` applies the class spread plus the points spent through `StatTable` and `apply_stats()`; max HP is the class's base × `hp_factor(level)` × the max HP bonus.
- **Spending** (`GameSession.spend_attribute_points()`, a command): the host refuses more points than the character has. Anywhere, not only in safe areas.
- **Menus:** Start (Tab) opens the character menu: the attribute screen first while points are unspent, and Confirm leads on to the skills screen (skill points, banked); otherwise a summary (level, XP) that reaches both. On the attribute screen A (or right) adds a point to the focused attribute, left takes one back, and the note says what a point gives. Backing out keeps points banked. The game pauses as for the pause menu (Q34). The pause menu's dev tools gain "Gain a level" (host).

## Open questions

- XP for players far above the enemies' level in co-op: Q41.
- Enemy HP and damage per level (placeholder above).
