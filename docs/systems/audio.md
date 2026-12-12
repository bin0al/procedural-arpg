# Audio

Basic audio is part of M1, enough to test the engine's fundamentals (E15). Proper sound design and music come in a later branch, with focused design and testing of their own.

## Dependencies

- Needs: E1 (combat events to hang sounds on).
- Unlocks: E15 (basic audio, done 2026-12-11); full audio and music branch after M1.

## Design

- Sound effects are layered from short samples (impact, material, tail) with randomised pitch, volume and variant. *Proposed.* The layering system is in M1; good samples are not.
- M1's placeholder sounds are synthesized in code from small recipes rather than sample files (Q30). *Settled.*
- Music adapts by layering stems in and out with game state; fully generated music is an optional deep end. *Proposed.* After M1.

## Technical

- Sound randomisation is presentation, not simulation: it may use its own RNG and need not be deterministic across peers.
- Audio files go in Git LFS.

### Basic audio (E15)

- **Sound events** are JSON in `data/audio/sounds.json` (Q19), read by `SoundBank`. An event (`hit.spirit`, `step.grass`, `ui.press`) has a `bus` (`SFX` or `UI`), whether it's `positional`, a `limit` (the most starts within 50 ms, so a sweep through a group doesn't play a wall of copies), and `layers`. Each layer has `variants`, a `pitch` range (pitch scale) and a `volume_db` range, and a `synth` recipe. Unknown fields and out-of-range numbers are errors.
- **Synthesis** (`SoundSynth`, Q30): a recipe is a length and parts, each filtered noise (white or brown, optional low- and high-pass) or a swept tone (sine, triangle, square or saw, exponential sweep), with an attack and an exponential decay, summed into a mono 16-bit clip at 22,050 Hz. Each variant has a fixed seed that changes its noise and nudges its pitch and decay. Clips are built on first use and kept. In the audio branch a layer can name recorded samples instead.
- **Playing** (`Sfx`, an autoload): `Sfx.play(event, position)` starts every layer at once, each with a random variant, pitch and volume, from pools of `AudioStreamPlayer3D` (positional) and `AudioStreamPlayer` (flat) voices; the oldest voice is cut when all are busy. Every button in the tree gets `ui.focus` and `ui.press`, so E16's menus need no wiring.
- **Hearing:** Godot only hears positional sound through a viewport with a camera, so `PartyView` puts this machine's one `AudioListener3D` in its first pane's SubViewport (always shown), at the middle of its local players, 2 m up, turned like the cameras so left and right match the screen. One listener for every pane keeps split screens from doubling sounds.
- **Hooks** (`CombatSounds`, in the main scene): hits by what they hit (`hit.spirit`, `hit.player`, `hit.block`, `hit.parry`; damage over time is silent), deaths, explosions, and players' footsteps every 1.7 m walked, by the `material` of the tile underfoot (`step.<material>`, `earth` in the E1 arena). The session's signals fire on every machine, so everyone hears the same events. Capsules have no feet yet (E9), so steps follow distance rather than foot contact. The dev controls play `ui.join` and `ui.toggle`.
- **Buses** (`default_bus_layout.tres`): Master with a hard limiter, SFX at −6 dB, UI at −4 dB. Volume settings are E16's.
- **Web:** the single-threaded web build plays sounds as Web Audio samples. Pitch and volume work there; bus effects such as the limiter don't, so the bus volumes keep stacked hits from clipping.
- **Checking it:** `--write-movie` also writes the audio track as a WAV beside the frames. Under the movie writer the engine reports a few leaked audio playbacks at exit; a normal run doesn't.

## Open questions

None yet.
