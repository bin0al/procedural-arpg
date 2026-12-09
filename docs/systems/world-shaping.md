# World shaping

Players gain growing influence over how the world generates, from early ways to steer it for an advantage to designing areas themselves in the endgame. *Settled.*

## Dependencies

- Needs: E14 (modifier hook), D7 (generation influence v1).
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
- Whether modifiers and saved designs belong to the character or the world is Q4.

## Open questions

- Q4: ownership of modifiers and saved designs.
- Q12: regeneration rhythm (steering mechanics depend on it).
