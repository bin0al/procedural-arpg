# Combat

Action combat from a fixed 3/4 top-down camera, controller-first, with heavy, deliberate hits. Classes, abilities and the enemy roster are not designed yet (D1).

## Dependencies

- Needs: D1 (combat brief).
- Unlocks: E1 (combat prototype), E7 (enemies and AI), E15 (basic audio hooks).

## Design

### Camera

- Fixed 3/4 top-down camera at roughly the distance of the PS2-era references. *Leaning.*
- **One camera band:** assets only need to read from one range of angles, so detail goes on tops and silhouettes. *Leaning.*
- **Occlusion:** tree canopies and walls near players fade or cut away. Trees hit this first, so solve it early. *Proposed.*
- **Shared screen:** in local co-op, one camera frames every local player, and players are held within the screen as in Dark Alliance. *Proposed.* How this works in mixed local and online sessions is Q16.

### Feel

- **Weight:** wind-up, hit-pause and follow-through. This also supports the serious tone. *Leaning.*
- **Readability:** characters, enemies and attack warnings get a visual channel the environment never uses (rim light, outline or saturation). *Leaning.*

### Classes, abilities, enemies

*Open.* Classes will be distinct, with varied combat styles. D1 defines the control scheme (including ability and spell selection, parry and counter), a few abstract test classes that span those styles, basic abilities for each, and three enemy behaviours for the prototype. The test classes are throwaway; final classes come later. Specific classes go in `content/classes/`, enemies in `content/enemies/`.

## Technical

- Read gameplay input per player through `LocalPlayers` (`src/input/`), never the global `Input` singleton.
- Combat resolves on the host (Q1). Clients predict their own movement; hits, damage and deaths are host decisions.
- Hit-pause must not desynchronise the simulation: treat it as a presentation effect, or apply it identically on all peers. To be settled in E1/E3.

## Open questions

- Q16: camera framing in mixed sessions.
