# Combat

Action combat from a fixed 3/4 top-down camera, controller-first, with heavy, deliberate hits. Every weapon has two functions on the triggers, skills sit on the face buttons, and the main non-boss combat is fighting crowds of enemies that the players chose to engage. The D1 combat brief (2026-12-10) set the control scheme, the feel targets, four throwaway test classes and three prototype enemies.

## Dependencies

- Needs: D1 (combat brief), done.
- Unlocks: E1 (combat prototype, done 2026-12-10), E7 (enemies and AI), and E15 (basic audio hooks) through E1.
- Feeds: D4 (done: stats and damage model in [stats.md](stats.md), items in [items-loot.md](items-loot.md)), D8 (HUD and loadout screen, see [ui.md](ui.md)).

## Design

### Camera

- **Fixed camera, closer to straight down than a classic 3/4 view,** so room layouts read the same whichever way they're placed. *Settled.* E1 uses a 68° pitch. *Leaning.*
- **Pulled out for awareness,** so players see approaching groups before they arrive and several local players have room. E1 shows about 31 m across at its closest and zooms out to about 38 m away as players spread. *Leaning.*
- **One camera band:** assets only need to read from one range of angles, so detail goes on tops and silhouettes. *Leaning.*
- **Occlusion:** walls between a player and the camera dither away (Q26, *Settled*): fragments near the line from each player toward the camera are discarded in an ordered pattern, which needs no transparency sorting and works on the Compatibility renderer ([world.md](world.md#realization-e6)). Tree canopies will use the same approach.
- **Each machine frames only its own local players** (Q16, *Settled*). Players on other machines can go anywhere; off-screen, each shows as an arrow at the screen edge, in the colour of their marker circle. That colour is the player's own, not their class's (Q31, [ui.md](ui.md#player-colours-q31)); the prototype still uses class colours.
- **Local players share one screen while they fit** (Q16, *Settled*). The camera zooms out as they spread, up to a maximum zoom-out set in the menus. Past it the screen splits, as smoothly as possible: the divider starts across the line between the two players, then quickly turns until the split is vertical, each player centred in their half. At most 4 local players per machine, never split finer than quarters.
  - **How** (E4, `src/camera/`): `PartyFraming` is the pure logic (tested headless) and `PartyView` renders it. Each pane is a camera in its own SubViewport onto the same 3D world, so the scene's own viewport has no camera. During the turn, two full-screen views are blended by a shader along the moving divider; it works on the Compatibility renderer and the web build. The split starts as two exact copies of the single view, cut halfway between the two players on screen, so nothing jumps. Once the split is vertical, each view renders only its half, as the matching off-centre part of its full view. Players split once one would pass 90% of the way to the screen edge at the zoom limit, and merge again inside 65%, so hovering at the threshold doesn't flicker.
  - **Cost:** every pane draws the scene again, so 4 panes cost roughly 4× the draw calls; the pixels add up to one screen. On Switch-class hardware and the web, panes may render at reduced resolution and skip optional polish. *Proposed.*
  - **3–4 players** *(Proposed, open detail)*: players close together share a pane. Panes tile the screen in two columns of one or two panes each (two halves; a half and two quarters; four quarters). Groups only split or merge, so nobody jumps from one pane to another: a group that splits keeps its pane and a new one grows beside it from nothing, revealing its view rather than squashing it; groups that merge first shrink all but one of their panes away. Going from one screen to three or more panes passes through the turning two-way split. `src/dev/split_demo/` walks 1–4 scripted players apart and back (`-- --players=N`) for review.
  - **Default zoom limit:** open detail, to tune in play. `PartyFraming.max_distance` is 38 m for now, until the menus (E16) set it.
  - **Edge arrows:** a player from another machine whom no pane shows gets an arrow in every pane, at its edge, pointing their way from that pane's players.
  - **Pointer aim** goes through the pane that shows the player.

### Controls

The default mapping, in Xbox layout. *Settled* as the default. Players will be able to rebind once the design of modifier-style buttons has settled. *Leaning.*

| Input | Default | While the modifier (L1) is held |
|---|---|---|
| Left stick | Move; speed scales with stick tilt | |
| Right stick | Aim direction | |
| R2 (RT) | Weapon primary function | Two-hand the right-hand weapon, or return to normal |
| L2 (LT) | Weapon secondary function | Two-hand the left-hand weapon, or return to normal |
| R1 (RB) | Swap weapon set | |
| L1 (LB) | Modifier (hold) | |
| X | Skill 1 | Skill 3 |
| Y | Skill 2 | Skill 4 |
| A | Interact | Skill 5 |
| B | Map | Skill 6 |
| D-pad | Default items: up health potion, left magic potion, down and right not yet chosen | The player's assigned items |
| Start | Inventory and skills | |
| Select | Pause and settings | |
| R3 (right stick press) | Aim lock on or off | |
| L3 (left stick press) | Aim lock off | |
| Guide (Xbox) button | Never bound. Platform overlays such as Steam Big Picture own it. | |

- While the modifier is held, the HUD's two + shapes change colour and swap their skill and item icons to the modified set (Q31, [ui.md](ui.md#hud-q31)). *Settled.*
- **Loadouts:** skills go into slots 1–6 and items onto the modified D-pad on a dedicated screen, which only opens in towns and checkpoint rooms. Players should never manage inventory or spells under pressure. *Settled.*
- **Mouse and keyboard mapping** for the one KB+M player, drafted in E1 (`src/input/game_actions.gd`). *Proposed.*
  - WASD move. The mouse aims: the character faces the cursor while attacking or casting, and its movement direction otherwise.
  - Left and right mouse buttons: primary and secondary. Q swaps weapon sets. Shift is the modifier.
  - 1, 2, E and M are the X, Y, A and B buttons (skill 1, skill 2, interact, map; skills 3–6 with Shift). Keys 3–6 also cast skills 3–6 directly.
  - R, F, C and V are D-pad up, left, down and right. Tab is Start, Esc is Select.
- **Facing:** the character faces its movement direction. Using the right stick turns it away from that to aim. *Settled.* Weapons and skills may later add their own auto-aim, which is a lever to balance around. *Proposed.*
- **Aim stick deadzone:** wide and radial, so letting go of the stick returns to neutral without a flick the other way. Aiming starts past half tilt and stops below 0.4. *Settled;* the values are *Leaning.*
- **Aim lock:** pressing R3 locks the aim, so moving no longer turns the character. It keeps its last aim, which frees the right thumb for skills while kiting. The right stick still re-aims while locked. R3 again or L3 ends it. A faint line from the player's ring shows the locked aim, up to the first enemy or fading out past about 5–10 m. *Settled.* The ring, the aim line, the guard arc and swing wedges lie on the terrain (`GroundOverlay`: the floor's height sampled along them each frame), so they follow slopes instead of sinking into them.
- **Aim assist** by angular remapping, never by sticking to targets: around each enemy in range, a band of stick angles is bent towards it, so aiming near an enemy points at it, while every direction stays reachable and the aim never jumps. It applies to right-stick aim, locked or not, so a locked aim makes small corrections while kiting. Movement facing and the mouse get none. *Settled.* E1 values: enemies within 18 m, windows of 8–20° each side depending on distance, an inner half of the window aiming at its inner quarter, and no assist through walls. *Leaning.*
- **Two-handing:** what it changes is not yet defined. One reading: it empties the offhand, so the weapon's own secondary function becomes available. *Open.*

### Weapon functions

- Two weapon functions are always available: primary (R2) and secondary (L2). *Settled.*
- **Primary** is the attack. Each weapon class has a default primary shared across the class; items in a class differ mostly in speed and damage. *Settled.* Examples, not committed: wands fire a short-range projectile, bows a long-range one, and each tome has its own effect (MP restoration, a defence buff). *Proposed.*
- **Secondary** is the weapon's own secondary only when the offhand is empty. Otherwise L2 triggers the offhand item's primary (a shield's primary is block and parry). Valid dual-wield pairs are an exception: two light weapons of the same class (Q38, [items-loot.md](items-loot.md#hands-and-dual-wielding-q38)). *Settled.* What the offhand weapon's trigger does in a pair is designed with the light weapon classes. *Open.*
- Secondary functions carry most special and rare weapon abilities. For most weapons the secondary is shared across the class. *Settled.*
- Each weapon class should change the playstyle and the tempo of combat. *Settled.* Examples: most martial weapons block and parry; rapiers and scimitars parry well and block poorly; greatswords block strongly, so parry timing matters less; a longbow's secondary roots the archer for more damage and range; a crossbow's secondary reloads, which is needed after every shot. *Proposed.*
- **Costs:** primaries cost nothing, and basic arrows and bolts are unlimited. Secondaries cost MP only for special abilities, most often on caster items (staves, wands, tomes) and rares. This is a rule for common items only; special items may break it, such as a cursed sword whose primary costs HP. *Leaning.*
- R1 swaps between two weapon sets. *Settled.*

### Block and parry

- **Blocking** is holding the secondary (or a shield's primary). A **parry** is a block whose button was pressed within the parry window before the hit lands; nothing else distinguishes it. *Settled.*
- Block and parry damage reduction, and the gap between them, are set per weapon class. The gap decides how much timing matters for that class. *Settled.*
- **Parries control damage; they are not counters.** A well-timed block always reduces damage further, by the class's parry value. Effects beyond that, such as the Stoic Soul's stun, belong to individual enemies, and mostly to rarer enemies that deserve more attention. Crowds, the main non-boss fight, stay simple. *Settled.*
- **No limit on blocking:** no guard meter or other cost. *Settled.*
- **While blocking,** the character can't attack or use skills, and moves at the same penalty as while attacking. *Settled* for the medium shield. Blocking is likely to keep this default. Greatshields may root the character in exchange for more reduction, and medium shields may get a slightly larger penalty so light shields have an edge. *Proposed.*
- **Block arc:** a block covers only damage arriving from the half the character faces (180°). *Settled.* E1 treats projectiles like any other hit, so a block stops them from the front. *Proposed.*
- **Block and defense multiply** (Q37, replacing D1's "the higher applies"): a block is one more damage reduction layer. With 40% from armour and a 50% block, a blocked hit is reduced by 70% ([stats.md](stats.md#damage-model-q37)). *Settled.* The test classes' block values were set for the old rule and may need retuning: the Knight's 80% block on 30% armour now takes 86% off. E19 implements it.

### Feel

- **Weight:** wind-up, hit-pause and follow-through. This also supports the serious tone. *Leaning.*
- **Readability:** characters, enemies and attack warnings get a visual channel the environment never uses (rim light, outline or saturation). *Leaning.*
- **Baseline:** all speed and responsiveness numbers are for an "average" character: medium armour, a basic straightsword, a medium shield and a new character's stats. Stats and items modify them by percentages of this baseline, summed: +10% from light armour and −20% from a greatsword give −10%. *Settled.*

Starting values for the average character. *Leaning:* tune in E1.

| Measure | Value |
|---|---|
| Max run speed | 0.3 screen lengths per second |
| Parry window | 0.2 s (the brief's 0.5 s proved too wide on review) |
| Attack wind-up | 0.3 s |
| Swing | 0.15 s |
| Hit-stop | 0.1 s |
| Recovery | 0.4 s |

- The first attack from idle takes 0.95 s. While the attack button is held, follow-up attacks skip the wind-up and the recovery stands in for it, so held attacks repeat every 0.65 s. Recovery also delays any other action. *Leaning.*
- These totals assume a hit; a miss has no hit-stop.
- **Holding, not tapping:** combat works in modes: attacking repeatedly, blocking, and kiting to cast or shoot. A player who taps pays the wind-up on every attack, a deliberate small penalty that tells players to hold. *Settled.*
- **Moving while acting:** unless an action says otherwise, the character can move and turn through its wind-up, swing and recovery, at 30% less speed. *Leaning.*
- **Getting hit** doesn't interrupt attacks or skills, except those that say so (the Scholar's tome cast and Fireball). A poise-style system may come later. *Settled* for now.
- **Speed** on classes and items means movement speed only. Weapon timings are set per weapon. Some later stats may change both. *Settled.*
- **Hit-stop** scales with weapon weight (about 0.06 s for scimitars, 0.15 s for the greataxe), happens once per swing however many enemies it hits, and freezes only the attacker and its targets. *Leaning.*
- **Parry windows by weapon:** about 0.2 s on the Knight's medium shield and 0.3 s on scimitars, wide enough that parrying doesn't feel like a big risk on parry-oriented weapons. *Leaning.* In the first E1 playtest (2026-12-10) they felt good, perhaps slightly easy with the timing bars showing exact wind-ups. They stay as they are until animations replace the bars, then get re-tuned if needed. *Settled* for now.
- **Run speed** was a ballpark in horizontal screen widths. E1 stores it in metres per second (6 m/s) so camera zoom doesn't change it. With the camera pulled out to about 31 m across, that is now about 0.2 screen widths per second, slower on screen than the brief's 0.3. *Leaning.*
- **Timing bars (stopgap):** a bar over each fighter fills through its wind-up (amber for players, red-orange for enemies) and recovery (slate) and disappears when full. Players are animated now (E9), and the bars stay alongside the animation during early testing, to judge where windows fall in each clip (`-- --no-timing-bars` hides them; see [characters-animation.md](characters-animation.md)). *Settled* as a stopgap.
- **Reference clips:** none; the timing numbers stand in for them.

### Classes and abilities

- Four test classes, all throwaway: stats, weapons and armour are defined as part of each class. *Settled.* Specs are in [content/classes/](../content/classes/).

| Combat style (D1) | Test class |
|---|---|
| Sword and shield | [Knight](../content/classes/knight.md), weapon set 1 |
| Heavy two-handed melee | [Barbarian](../content/classes/barbarian.md) |
| Light caster | [Scholar](../content/classes/scholar.md) |
| Light dual-wield | [Ranger](../content/classes/ranger.md), weapon set 1 |
| Archer | Ranger, weapon set 2 (longbow). The Knight's weapon set 2 (crossbow) adds a second ranged style. |
| Heavy close-range caster | Dropped from the test: the Scholar's cast timing and the Barbarian's slow melee cover the fundamentals. *Settled.* |

- Six skill slots: 1–2 unmodified, 3–6 with the modifier. *Settled.*
- Each class recovers MP its own way (blocking, kills, hits, passive regeneration). *Settled* for the test classes.
- Values the brief left out (damage, MP costs, cooldowns, ranges) start as E1 placeholders, tuned through play. *Settled.*

### Enemies

- **Targeting by threat:** enemies target characters by a calculated threat value. Actions, skills and gear all raise a character's threat. *Settled.*
- Hitting an enemy raises the attacker's threat for that enemy only, in proportion to the damage. *Settled.*
- **Deaths raise threat nearby** (Q28): every enemy within the witness radius of an enemy's death gains threat toward the whole party. This replaces kill threat on the killer. *Settled.*
- **Detection range scales with threat:** low-threat characters are noticed later. This allows limited stealth that still works in co-op. A character's threat for an enemy is their own (skills, buffs, later gear) plus that enemy's threat toward them. Being hit always makes an enemy aware of its attacker. *Settled.*
- **Losing interest** (Q28): an enemy's threat holds while it keeps rising, and while the character keeps hurting enemies near it; then it decays. An engaged enemy follows its target to twice the detection range, so once the threat has decayed enough and the character is out of reach, it goes home. It keeps its damage, so underlevelled players can chip away at an enemy, inefficiently. Groups don't wake as one: deaths alert their neighbours. *Settled.*
- **No attack slots:** any number of melee enemies attack one character at once; they spread around the target rather than stacking. *Settled.*
- Keep the threat system simple. Extras, such as a one-time threat bonus for every enemy on screen when combat starts, are added only if tuning needs them. *Leaning.*
- Enemies' first attacks out of idle or movement get a random delay, so a group never attacks in lockstep. *Settled.*
- **Encounters:** enemies wait in groups for players to approach and start the fight, instead of spawning continuously and streaming toward them. Crowds build up and must be dealt with. *Settled.*
- **Prototype enemies:** three spirits ([content/enemies/](../content/enemies/), data in `data/enemies/`): the ranged [Thoughtful Soul](../content/enemies/thoughtful-soul.md), the swarming [Furious Soul](../content/enemies/furious-soul.md) and the guarding [Stoic Soul](../content/enemies/stoic-soul.md). Spawn mix: 60% Thoughtful, 35% Furious, 5% Stoic. *Settled.* Both common types deal little damage and die quickly; left alone, they build up until their chip damage becomes a real threat. Spirits float, so their animation stays simple.
- Enemy numbers, group sizes, when enemies lose interest and threat numbers start as E1 placeholders. *Leaning.*

## Technical

- Read gameplay input per player through `LocalPlayers` (`src/input/`), never the global `Input` singleton. The modifier is a held layer on top of the per-player action state.
- Combat resolves on the host (Q1). Clients predict their own movement; hits, damage and deaths are host decisions. Threat and AI also run on the host.
- Hit-pause must not desynchronise the simulation: treat it as a presentation effect, or apply it identically on all peers. To be settled in E1/E3. It applies to the attacker and its targets only, never globally, because several players fight at once. *Settled.*
- **Parry timing under latency:** judge a parry against what the defending player saw (their block press relative to the attack's wind-up on their own screen). Friends-only play means the host can trust the client's timing, and latency won't shrink the window. *Settled.*
- **Percentage modifiers:** sum them, apply them once, and clamp the result to a floor so stacked penalties never reach zero. *Proposed.* Damage reduction is the exception: its layers multiply (Q37).
- **Enemy AI (E7):** `EnemyFighter` keeps a threat table per character (`ThreatRules` holds the placeholder numbers: 8 threat per witnessed death within 12 m, 0.1 per point of damage, a 5 s hold, then a 4 s half-life). `CombatWorld` tells a fighter's living allies when one of them dies or is hit, through `on_ally_died` and `on_ally_hit`; poison ticks count as damage. In a region an enemy walks a navmesh path for its `size_class` (re-queried every 0.5 s, straight within 2.5 m), and allies closer than both radii plus 0.8 m push it aside, minus any push away from its target. `SpawnPlan` (`src/world/`) places each region's groups from its mob pool on free walkable pixels, deterministically from the region seed.
- **Test classes are replaceable:** each class is one flattened definition (stats, weapons, armour). Combat code reads stats, weapon functions and timings through a small interface, so the real item, stat and class systems (D4, E11, E17) can replace the test data without changes to combat code.

## Open questions

- Q16's open details: the 3–4 player split layout and the default zoom limit.
