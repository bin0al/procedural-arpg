# Characters and animation

The shared base body, its skeleton, and how characters and enemies get animated. Animation, not modelling, is the likeliest production bottleneck for an action game built by one person, so enemy design leans toward what can be animated by code. *Proposed.*

## Dependencies

- Needs: Q5 (art style: dither, settled).
- Unlocks: E9 (body, skeleton, animation pipeline), E10 (gear fits the body), E7 (enemies beyond capsules).

## Design

- **Base body (Q42):** Quaternius's UAL2 mannequin, male and female, with smooth, featureless faces and skin tone as a material colour. Helmets that cover the face will be common. *Settled* (2026-12-14).
- **Body proportions:** mostly realistic, lightly stylized. The body has to hold up from the front, close up on the inventory and inspection screens, as well as from the top-down game camera. *Settled* (2026-12-14).
- **M1 animation set, per weapon type rather than per class:** idle, run, hit react, down, revive, death; one-handed melee attacks, block and parry (the Knight's kit); bow fire; crossbow fire and reload; an offensive cast (Fireball, magic missile); an untargeted cast (the tome's MP regen skill); possibly a dual light-weapon parry. M1 needs at least a melee, a ranged and a magic fighter. *Settled* (2026-12-14).
- **Timing bars stay alongside animation** during early testing, to check precisely where wind-up, parry and recovery windows start and end in each animation. *Settled* (2026-12-14).
- **Source licences:** the repository is public, so only licences that allow redistributing the source files (CC0 and the like) can be committed. Mixamo and Unity Asset Store files can't. *Proposed.*
- **Humanoids:** a stock animation library as the baseline, transferred onto the shared skeleton, with hand-keyed animation only where it matters. The library is Quaternius's Universal Animation Libraries 1 and 2 (CC0, Q42). We have the full libraries (UAL1 Pro and UAL2 Source, bought 2026-12-14): bows, light and heavy sword sets, directional walks and jogs, dodges, spells, hit reacts, going down and getting up. Crossbow fire and reload and the parries aren't in either and need hand-keying, starting from the pistol and block clips. *Settled* (2026-12-14).
- **Enemy shapes that animate by code:** constructs, many-legged creatures, floating geometry and swarms. *Proposed.*
- **Prototype enemies are floating spirits** (D1, [combat.md](combat.md)), so they need no walk cycles. *Settled* for the prototype.
- **The camera helps:** a top-down view hides much animation detail, so effort goes into silhouettes and timing. *Proposed.*
- **An optional theme:** generators tend to produce slightly wrong, alien-feeling shapes. If parts of the world are meant to be incomprehensible (anomalies, artifacts, things that obey rules the player must work out), that weakness becomes the look. Part of Q14. *Open.*

## Technical

- One shared base body and skeleton; all equipment fits it (see [gear-rendering.md](gear-rendering.md)).
- **Assets (Q43):** the full Quaternius packs (UAL1 Pro, UAL2 Source) sit in the local asset vault. `tools/asset-pull/assets.json` lists what the game uses: the two bodies (`assets/characters/bodies/`, mesh and skeleton, no clips) and clip sets by purpose (`assets/characters/animations/`: locomotion, melee, ranged_magic, reactions; skeleton, no mesh). `node tools/asset-pull/pull.js` writes them, copying clip data unchanged; to add a clip, add its name and pull again. Both packs share one rig, so the in-place clips (not the `_RM` root-motion ones) from either play on either body.
- **Retargeting:** every body and clip set imports with a `BoneMap` to Godot's `SkeletonProfileHumanoid` (`assets/characters/bone_map_ue.tres`, written into each new `.import` by the pull tool) and the silhouette fixer on, so tracks address `%GeneralSkeleton:<humanoid bone>` and any clip plays on any body. Godot strips `_Loop` from clip names and makes those clips loop.
- **Body lab** (`src/dev/body_lab/body_lab.tscn`): bodies side by side in several skin tones, playing any clip, seen from the game camera and close up (F frames the face).
- Animation must read well with combat weight: wind-up, hit-pause, follow-through (see [combat.md](combat.md)). E1's timing bars stay on screen alongside it; animation has to make those phases at least as readable before the bars go.

### In game (E9)

- **Who:** players are bodies (`BodyView`, `src/actors/animation/`); enemies are still spirit capsules. `FighterView` builds the body and stays presentation only: `CharacterAnimator` reads the fighter's state each frame (the same state a replica gets from snapshots, so remote players animate the same way) and never changes it. Hits reach the view through the session's `hit_landed`, on host and clients alike.
- **Look:** until characters choose a body and skin tone, each player colour gets a placeholder (bodies alternate, the body lab's three tones cycle). The skin material covers every surface and is drawn after the dither pass (`WorldStyle.exclude`). Where a look is chosen and stored (character creation, the character save) isn't decided yet.
- **Motions** (`data/animation/motions.json`, `MotionTable`): `ActionSpec.motion` and `GuardSpec.motion` name an entry; the class files set them. A motion gives each action phase a track of clip segments `[clip, from, to]`. Each phase's track is stretched over the phase using the timeline's progress, which counts in the action's own seconds, so the clip's strike lines up with the active phase at any attack speed (E19's rates). Hit-stop holds the strike's last frame. Phases listed as `natural` play at clip speed and loop their last segment (Meditate's channel). Variants alternate per swing (the Knight's two straightsword swings). Segment times were read off the clips' hand speed and are tuning data.
- **The M1 set:** `sword_1h` (Knight), `sword_light` (scimitars, quick chop), `heavy_swing` (greataxe stand-in), `bow_fire`, `crossbow_fire` and `crossbow_reload` (the pistol clips, marked `stand_in`), `cast_bolt`, `cast_charged`, `cast_untargeted`, `channel`; guards `shield_block` and `blade_block`. Each guard has an empty `parry` slot: once parry clips are hand-keyed, they play while a block would still be a parry; until then the block shows. Apply Poison and Escape Plan have no motion yet (bars only).
- **Precedence:** dead (lying, or Death01 if they died on their feet), down (IdleToLay at `down_speed`), the current action, a raised guard, getting up after a revive (LayToIdle, cut short by moving), a hit react (not on blocks), otherwise locomotion only.
- **The tree:** a BlendSpace2D of idle and the eight walk and jog directions, by velocity in the character's frame (aim lock strafes; faster than `jog_speed` plays the jogs faster). The action layer goes over it twice: over the upper body (spine up) whenever an action shows, so legs keep moving, and over the whole body when standing still or lying. Each layer has two slots that cross-fade when the clip changes; a slot is frozen and seeked to the exact time each frame. Hit-stop freezes the feet too.
- **Timing bars** stay on by default; `-- --no-timing-bars` hides them.

## Open questions

- Q14: whether the anomaly theme fits.
