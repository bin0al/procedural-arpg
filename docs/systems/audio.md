# Audio

Basic audio is part of M1, enough to test the engine's fundamentals (E15). Proper sound design and music come in a later branch.

## Dependencies

- Needs: E1 (combat events to hang sounds on).
- Unlocks: E15 (basic audio); full audio and music branch after M1.

## Design

- Sound effects are layered from short samples (impact, material, tail) with randomised pitch, volume and variant. *Proposed.* The layering system is in M1; good samples are not.
- Music adapts by layering stems in and out with game state; fully generated music is an optional deep end. *Proposed.* After M1.

## Technical

- Sound randomisation is presentation, not simulation: it may use its own RNG and need not be deterministic across peers.
- Audio files go in Git LFS.

## Open questions

None yet.
