# Decisions

Every decision has one ID and one entry here. Other docs cite the ID. Open decisions are never settled by Claude alone: flag them instead.

## Settled and leaning

| ID | Decision | Status | Date | Why |
|---|---|---|---|---|
| Q1 | **Netcode is online-first and host-authoritative from the start**, independent of Steam. Single-player is a hosted session nobody has joined (one code path). | Settled (one-code-path part: Leaning) | 2026-12-09 | Steam Remote Play Together can't serve the web build and ties multiplayer to Steam. Retrofitting networking is far costlier than building for it. |
| Q2 | **M1 (engine core) is the branch point**: once every core system works end to end with placeholder content, development moves off `main` onto feature branches. Economy, quests and full audio are not in M1; basic audio is. The style test and art-style decision (Q5) come before M1, because the body and gear pipelines depend on the style. The checklist is in roadmap.md. | Settled | 2026-12-09 | Lets later work on design and content run in parallel on separate branches. |
| Q7 | **Web build publicly offers single-player and local co-op only.** Online play in the browser exists behind a developer mode, using WebRTC with signaling (and a relay if needed) on a small self-hosted VPS. Target it relatively early (first branch after M1). | Settled | 2026-12-09 | Browsers can't open ports, so online play needs a signaling server. A VPS is fine for friends, playtests and possibly a small community; a critical server for multiplayer in general is not. |
| Q8 | **Couch co-op stays a priority, mixed with online**: a session can hold several local players on each machine plus remote machines. Joining should be equally easy locally and remotely, whatever platform each player is on. | Settled | 2026-12-09 | Low-friction co-op campaigns are the core goal. |
| Q11 | **ENet for desktop links, WebRTC for browsers, and a desktop host can take both at once** (`MultiplexPeer`). Desktop multiplayer never needs a server; WebRTC and the VPS are only needed for browser online play, which stays behind developer mode (Q7). Open detail: whether desktop builds get the `webrtc-native` GDExtension by committing it (LFS) or by fetching it in CI. | Settled | 2026-12-10 | Avoiding the need for server support outranks browser online play, which is for testing and easy play before the game can be easily distributed. Keeping the VPS to browser play only keeps its load and support needs small. The E2 spike showed every option works and mixing is cheap ([multiplayer.md](systems/multiplayer.md#transport-spike-e2)). |

## Open

Roughly in the order they block work. "Blocks" names roadmap items.

| ID | Question | Blocks | Notes |
|---|---|---|---|
| Q4 | Does quest progress, fast-travel unlocks, generation modifiers and saved designs belong to the character or the world? | E12 saves | |
| Q6 | Channel layout for masks in generated meshes (vertex colours or textures). | E10 gear generator | Technical; Claude can propose. |
| Q5 | Final art style, settled by the side-by-side style test. | E9, E10, D3 | |
| Q16 | Camera in mixed sessions: how each machine frames its local players, and whether they're held on screen together as in Dark Alliance. | E4 sessions | |
| Q3 | Co-op difficulty model: party scaling, host-set world tier, or level sync. | Co-op balance branch | |
| Q9 | Desktop renderer: Forward+ or Mobile. Compatibility parity is required either way. Interim: Compatibility everywhere. | Nothing yet | |
| Q10 | Offline bake path, if ever needed: Blender headless or Node (manifold-3d + glTF-Transform). | Nothing yet | |
| Q12 | Regeneration rhythm for the wilds. | World-shaping branch | Proposal: a predictable in-world cycle. |
| Q13 | Transmog granularity: per slot or per layer. | Transmog branch | |
| Q14 | Setting and lore, including whether the anomaly theme fits. | Story branch, enemy look | |
| Q15 | Working title. | Nothing | |
