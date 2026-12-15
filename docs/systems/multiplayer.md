# Multiplayer

Drop-in co-op with friends, local and online in the same session. Online-first and host-authoritative from the start (Q1); several local players per machine plus remote machines (Q8). No matchmaking and no large hosted infrastructure.

## Dependencies

- Needs: E1 (combat prototype informs the state model), E2 (transport spike, done), Q11 (transport mix, settled), D8 (session flows: Q21 and Q22 decided), Q16 (camera, settled).
- Unlocks: E3 (game state core), E4 (sessions and joining), and everything that syncs.

## Design

### Who can join

- Direct invites between friends only: no public servers, no matchmaking. *Settled.*
- Characters and adventures (worlds) are separate. A character travels into any friend's world. *Settled.*
- Every feature works in multiplayer, including dropping items and gold. *Settled.*
- Sessions are single-player by default; the host opens theirs to friends, who join with a code. *Settled.* The menus, campaigns and when joining is allowed (only while the host is in a safe area, except to reconnect) are Q21 ([ui.md](ui.md#session-flows-q21)).
- Region travel and boss rooms, where the party gathers or the host decides alone, are Q22 ([world.md](world.md#moving-through-the-world)).
- Each machine frames its own players; local players share a screen and split when far apart (Q16, [combat.md](combat.md#camera)).
- Each player has a colour of their own, used for their marker, aim line, HUD and edge arrow (Q31, [ui.md](ui.md#player-colours-q31)).
- Loot drops are per player, and drop bonuses from the party's gear and skills add up for everyone (Q33, [items-loot.md](items-loot.md#loot-in-multiplayer-q33)).
- Local players join by choosing a character saved on their machine (or creating one), under the same safe-area and rejoin rules as remote players. Each leaves from the pause menu; the host's leaving ends the session (Q21, [ui.md](ui.md#session-flows-q21)).
- Single-player and local co-op pause; a session with another machine connected never does (Q34, [ui.md](ui.md#pausing-q34)).
- Local players join by pressing a button on an unclaimed controller, on the host's machine or any guest's. *Settled* (Q8). The prototype takes Start on a controller or Enter on the keyboard, so other keys (browser focus, dev keys) don't add a player.
- Joining should feel the same wherever each player plays from (desktop, browser, later console). *Settled* (Q8).

### Platforms

- **Desktop:** direct links. The game opens a port automatically (UPnP), and the join code carries the host's address plus a password. NAT traversal for friends who can't connect directly comes later. *Leaning.*
- **Browser:** publicly single-player and local co-op only. Online play is behind a developer mode, using WebRTC with signaling (and a relay if needed) on a small self-hosted VPS. *Settled* (Q7).
- **Mixed sessions:** desktop players link over ENet and browsers over WebRTC. A desktop host can take both at once, so browser players can join a desktop-hosted session. Desktop play never needs the VPS; only browser players do. *Settled* (Q11).

### Balance

- Accidental imbalance from a strong friend joining a weaker host is Q3.
- A friend's character takes home what is its own (gear, XP, stats), never the host's campaign progress (Q4).
- **No friendly fire** (Q39): no player's damage hurts another player. Friendly fire would push some builds towards solo play. *Settled.*
- **XP** (Q39): every living player gets each enemy's full XP, whatever the party size. *Settled.* Downed players aren't dead, so they get it too. *Proposed.* Each player's XP still goes through their own level-difference multiplier (Q40); how far that should cut a high-level friend's XP in a low-level party is Q41, decided with Q3. *Open.*

### Down, death and revive (Q39)

*Settled* (D4, 2026-12-13). The same rules for the host and everyone else, and for single-player, where a death is a wipe.

- **Going down:** at 0 HP a player goes down. They can't move or use skills, and their threat drops sharply. Enemies can still attack them, but most turn to nearby teammates with more threat.
- **Death bar:** a downed player's bar drains over 20 s, twice as fast while an enemy has hit them in the past second. When it empties, they die.
- **Reviving:** another player holds Interact beside them to fill a revive bar. While holding, the reviver can't move or attack; letting go frees them. A revive takes 10 s, and several revivers add up. While someone is reviving, the death bar stops. A revive can only start if the downed player hasn't been hit in the past second, and a hit on a reviver stops their revive (hits only: poison and other effects don't). With nobody reviving, the revive bar drains at the death bar's rate.
- **Revived** players get up with 20% of max HP and their threat reset.
- **Dying** costs 30% of the player's current gold and 30% of the XP gained since their last level (never a level). Dead players get no XP and no drops; drops from before they died stay. They come back to life automatically when the party reaches a safe area.
- **Moving on:** a downed player must be revived or die before the party can travel to another region or enter a boss room (Q22). Dead players don't hold the party back. A dead host can't start travel; while the host is dead, any living player can, since reaching a safe area is the only way to revive. Dead players travel with the party, like the rest of the session. *Proposed.*
- **Party wipe:** when every player is dead, all of them come back at the last checkpoint. If the party hasn't reached one in the current region, that is the last town it visited, or, if there was no town, the last checkpoint in an earlier region. Every enemy killed in that region comes back, every item on the ground disappears (items players dropped on purpose too), and opened chests stay open and empty. The wipe costs nothing beyond each player's own death loss.
- **Nobody left standing** (Travis, 2026-12-13): when every player who isn't dead is down, the death bars still run their course, single-player included. *Settled.*
- **While dead** (Travis, 2026-12-13): the body stays where they died. The split-screen camera stops framing it and follows that machine's living players, or the body if nobody on that machine is alive. They come back to life beside whoever reaches the safe area. *Settled.*

#### Built (E20)

Done 2026-12-13. Code in `src/actors/player_fighter.gd`, `src/core/session/game_session.gd` and `src/combat/arena/combat_arena.gd`; tests in `tests/unit/combat/test_down.gd`, `tests/unit/core/test_game_session.gd` (Down, revive and death) and `tests/unit/combat/test_combat_arena.gd`. Replaces E1's three-second respawn.

- **Data:** `data/down.json` (`DownRules`, Q19) holds every number above (all placeholders), plus three of E20's own: a reviver stands within 2 m (`revive_reach`), a downed player's threat is multiplied by 0.1 (`downed_threat`), and a wiped party comes back 4 s after the last death (`wipe_seconds`).
- **Down** (`PlayerFighter.downed`) is not `dead`: enemies still target and hit a downed player, whose hits hurt nothing but run the death bar at double speed for a second. Being down clears buffs and poison, and heals and level-ups don't reach them. Their own threat and every enemy's threat toward them are multiplied by `downed_threat`, so enemies near a standing teammate turn to them; getting up erases every enemy's threat toward them.
- **Reviving** uses the held Interact button (A, E), a new bit in the input state. A free player (no action running) holding it within reach of a downed teammate who hasn't been hit for a second starts reviving the nearest one: they stand still and turn to face them, and can't attack or guard. A hit on the reviver stops the revive until they let go of Interact and hold it again. The revive bar drains at the death bar's rate as a share of the bar (both bars move at the same pace on screen). *Proposed* readings of Q39.
- **Death** (`PlayerFighter.died`, then `CombatWorld.fighter_died`): the host takes `xp_lost` (30% of the XP into the level, rounded down) and `gold_lost` from the character and sends it home as a new revision. Every machine hears `player_downed`, `player_revived` and `player_died` (with the losses) as reliable events; the state itself replicates in snapshots (a status byte, the two bars as bytes, the reviver's target id). `PROTOCOL_VERSION` 3.
- **Coming back:** each tick the host checks for a standing player in a safe area (a town, or a checkpoint room) and brings every dead player back beside them with full HP and MP. In a town that is at once.
- **Wipes:** with every player in the session dead, every machine hears `party_fell`, and after `wipe_seconds` the host's game brings the party back with full HP and MP (`GameSession.revive_party()`): at the checkpoint room reached in this region on this visit, with the region's enemy groups reset to how they started; failing that, by travelling to the last town visited (arriving where the party last arrived there); failing that, by travelling to the last checkpoint in an earlier region (`RegionTicket.checkpoint`). With none of those (a game started in the wilds), at the region's own arrival point. The campaign keeps the last town and checkpoint (`CampaignSave.respawn`). Drops on the ground (E11) stay through a wipe within a region and are gone once the party travels; chests aren't built yet.
- **Travel** (Q22): `GameSession.travel_refusal()` refuses anyone dead or down, everyone while any player is down, and players on other machines while the host's own player (its first local player) is alive. A guest's confirmed exit press asks the host (`request_travel()`), which checks it again, with the fight rule, and answers a refusal with `tell()`. Boss rooms aren't built yet; their gate asks `downed_players()`.
- **Leaving and rejoining** (Q36) keeps being down (with the bars) or dead.
- **Presentation:** a downed player lies on the ground under a crimson death bar and, while it fills, a white revive bar; the dead lie greyed out. The HUD panel's status line says "DOWN 80%, revived 40%", "Reviving" or "Dead", and the class icon dims. Messages say who went down (and how to revive them), got up or died and what it cost, and that the party fell; standing beside a downed teammate prompts "Hold Interact (E / A) to revive". The pause menu's dev tools gain "Go down" (host).

## Technical

- **Host-authoritative.** The host owns game state. Clients send commands; the host validates and applies them and replicates the results.
- **One code path.** Single-player is a hosted session nobody has joined. *Leaning.*
- **Transport behind an interface.** Game code uses Godot's `MultiplayerAPI` and never a specific peer type. ENet for desktop links and WebRTC for browsers, merged on a desktop host by `MultiplexPeer` (Q11); Steam, EOS or console services can join as more sub-peers later. Platform-specific pieces live in `src/platform/`.
- **Seeds, not content.** Generated maps are rebuilt on every peer from seed and modifiers, so determinism (golden tests) is a multiplayer guarantee, not only a testing one.
- **Item transfers** interrupted mid-way (disconnects) fail toward duplication, never deletion. Friends-only, so no anti-cheat.
- **Players.** A player is one input device plus one character, identified by (peer, local slot). No "player 1" singletons or hardcoded device IDs.
- **Input.** `LocalPlayers` (`src/input/`) owns the device-to-player slots and per-player action state. `LocalInputRouter` feeds it in-game and emits `unclaimed_input` for join prompts. A disconnected controller's player keeps their slot and gets it back when the same controller (GUID) reconnects.
- **Browser constraints.** A browser can't open ports or accept ENet, and a page on HTTPS can only open secure WebSockets (`wss://`), so browser online play needs WebRTC and a signaling server. Desktop WebRTC needs the `webrtc-native` GDExtension. It is desktop-only and needs no custom web export templates (browsers have WebRTC built in); the web presets exclude `addons/webrtc_native/`.

### Game state core (E3)

`GameSession` (`src/core/session/`) runs on every machine in a session. *Leaning* (built 2026-12-10).

- **Authority.** The host's session owns the simulation (`CombatWorld`) and is the only place state changes. A client's session holds **replicas**: the same fighter classes, never stepped, filled from snapshots. They push into nothing (collision mask 0) but keep their layer, so a predicted character bumps into them as on the host. Presentation (views, HUD, camera) reads entities and listens to signals the same way on host and client.
- **Commands** are the only way in: `join_local_player`, `leave_local_player`, `change_class`, `submit_input`. On the host they apply directly; a client sends them to the host, which checks them (slot range, known class, known commands, well-formed input). Host-only setup (spawning enemies) adds to the `CombatWorld`, and the session replicates whatever enters or leaves it.
- **Players** are keyed by (peer id, local slot). A disconnected peer's characters leave.
- **Ticks.** 60 Hz fixed ticks; the owner calls `step()` once per physics tick after submitting local input.
- **Input.** Clients send their held state every tick with a sequence number, unreliable (18 bytes, 26 with a pointer aim point, plus the tick their screen showed). Each message repeats the newest 3 inputs, so one lost packet costs nothing. One-shot commands travel separately and reliably, so a lost packet never loses a press. The host queues each client's inputs and applies one per tick, in order, skipping any it already has. If the queue passes 8 (the client ran ahead, or packets bunched up), it drops all but the newest 2. Each player's snapshot state carries the newest sequence applied (`input_ack`).
- **Replication.**
  - Spawns and despawns are reliable, naming definitions by resource path. A client that connects says hello and gets every existing entity.
  - Snapshots are unreliable at 30 Hz, one per client, split into messages of about 1.1 KB to stay under ENet's MTU. Each carries the host tick and the entities that client needs.
  - State is compact (`NetCodec`): positions to 1/256 m in 3 bytes, angles in 2, speeds, hp and timers as half floats, and fields that don't apply (no action, no guard) left out. An enemy in an action is 24 bytes (44 before) and another player's character 21 (about 80 before), plus 6 bytes of id and size.
  - An entity whose state hasn't changed is sent twice, in case one is lost, then only every 30 ticks. A client that gets an entity again after a gap holds it still until the previous snapshot, so it starts moving when it really did. A full arena of idle enemies costs almost nothing.
  - A player's input ack and HUD fields (item uses, cooldowns, buffs) go only to its owner: 34 bytes for your own character.
  - Events for presentation (hits, explosions) are reliable.
- **Interpolation.** Clients show other players and enemies 4 ticks (two snapshots) behind the newest snapshot and never extrapolate (`ReplicaMotion`). Other state (hp, action phase) applies on arrival.
- **Prediction.** A client moves its own characters at once: each input runs `PlayerFighter.predict_step()` (turning and movement, colliding with walls and enemy replicas as on the host), predicting from the same decoded bytes the host gets. Each snapshot rewinds the character to the host's position, velocity and facing, and replays the inputs after `input_ack`. Actions, guarding and their effect on speed stay the host's and come from the newest snapshot. Leaps, hit-stop and death aren't predicted: the character holds where the host put it. `last_correction` reports how far each snapshot moved it. Tests with 2–4 ticks of lag each way, with and without a wall, see no correction above 1 cm.
- **Correction smoothing.** A correction (bumping an enemy that has moved on since its interpolated position, a shove) moves the character at once but not its view: `render_offset` keeps it drawn where it was and eases to zero, 90% in about 150 ms. Corrections over 2 m (a respawn, a leap's landing) snap.
- **Blocks and parries are judged on the defender's screen** (combat.md, *Settled*). Each input carries the host tick the player's screen showed (`view_time`), and a guard counts from when the player saw it go up. Hits on a remote player are held for their measured lag plus 2 ticks, capped at half a second, so a block they made while watching the swing reaches the host first. A held hit is then judged against the guard up at the moment it landed, even one already lowered again. Until then the attacker gets a pending result that counts as landed (MP on hit and kill credit wait for the resolution). The host's own players are judged at once. The cost is that damage to a remote player shows up their lag later, which they don't notice because it matches what they saw.
- **Single-player** is a session on Godot's default `OfflineMultiplayerPeer`: the same code with no peers (Q1).
- **Tests** run a host and clients in one process over `LoopbackPeer` (`src/platform/net/`), an in-memory `MultiplayerPeer`, each with its own `SceneMultiplayer` set on its own branch of the tree.
- **Trying it:** the E1 arena runs through the session; see Sessions and joining (E4) below.

Left for later: interest management (sending each client only what is near its players) once regions are bigger than an arena, and delta encoding against acknowledged snapshots if bandwidth ever matters. Neither is needed at arena scale.

### Sessions and joining (E4)

`SessionNetwork` (`src/core/session/`), a child of the `GameSession`, opens a running session to friends and joins friends' sessions. *Leaning* (first slice built 2026-12-10). The menus it serves are Q21 (built in E16); until then the arena takes command-line flags.

- **States:** offline (single-player), opening, hosting, joining, joined. The session keeps running through every change.
- **Opening a session** (`open_to_friends`): the host's MultiplayerAPI switches from the offline peer to an ENet server, and its world, players and ids stay as they were. A fresh random password is made each time. The port is opened on the router with UPnP (`PortMapper`, `src/platform/net/`), on a thread because discovery takes a couple of seconds. The mapping has a two-hour lease, so a crashed game doesn't leave the port open; routers that only take permanent mappings get one, removed when the session closes. `close_to_friends` sends everyone home and the host plays on.
- **Join codes** (`JoinCode`) carry the host's address, its port when it isn't 24500, and the password, plus a check byte that catches typos. They are Crockford base32 in groups of four, so case, dashes and look-alike letters (O/0, I/L/1) don't matter: 16 characters for IPv4, 20 with a custom port, e.g. `2052-C5A6-XR7B-1ZZP`. The code carries the public address when UPnP worked, otherwise the local network address (`code_ready` says which). IPv4 only so far. The format is *Settled* (D8, Q21). A code stays valid for the whole session.
- **The handshake** uses SceneMultiplayer's authentication. The joiner sends `PROTOCOL_VERSION` and the password; the host answers ok, wrong password or wrong version, and a joiner that is turned away gets the reason. Bump `PROTOCOL_VERSION` whenever messages or state encodings change.
- **Joining** (`join`): a code that doesn't decode, or a host that can't be reached, fails before anything changes. Otherwise this machine's world is cleared, and once connected its local players ask the host for characters. The session remembers which local slots play which class, so players added while connecting, or later, join too.
- **Falling back:** a refused join, `leave()`, or a lost host (ENet notices a dead host in about 5 seconds) puts the session back in single-player with the same local players. `join_failed` or `ended` gives the reason, and the game repopulates the world itself; the arena respawns its enemy groups.
- **Mixed local and remote players** already work: any machine adds local players at any time.
- **The camera** (Q16) frames this machine's players: zoom out to a limit, then a split that turns vertical, up to four panes, with edge arrows for other machines' players ([combat.md](combat.md#camera)).
- **Trying it:** `godot --path . -- --host` prints a join code, and `godot --path . -- --join=CODE` joins with it. `--port=N` hosts on another port, and `--no-upnp` leaves the router alone (its code then only works on the local network). Add `--demo` on both for a bot on each machine.

Still to do in E4:

- **Joining only in safe areas** (Q21, built with E13): the host refuses a character that hasn't been in this session while its first local player isn't in a town or checkpoint room, with a message on both machines (the joiner gets the reason, the host learns who tried). It checks each character as it joins rather than the connection, so a machine with a returning character still gets in; a machine left with nobody in the game drops back to single-player. The same rule holds for the host's own local players.
- **Reconnecting** (Q21): a friend who drops, or a local player who left, can rejoin anywhere, but only as a character already in the game this session: outside a safe area the host refuses any other, so rejoining can't swap characters mid-dungeon. The host remembers every character id that has played in the session (E12's stable ids), and those rejoin anywhere. A returning player comes back as they left (Q36, built 2026-12-13): when a player leaves or their machine drops, the host keeps `PlayerFighter.hold()` (health, mana, being down, cooldowns, potions, weapon set, loaded weapons, a poison; not buffs) under their character id, with the region visit it happened in. On rejoin it's restored, at their old position if the party hasn't travelled since, else at the party's entrance (`player_spawn`). Held places last the session. A rejoining player takes whatever local slot they join in.
- **Session menus** (Q21): campaign and character pickers, "open to multiplayer", code entry, leave. Built with E16 ([ui.md](ui.md#menus-e16)); `--host` and `--join=CODE` still work from the command line.
- **Browser players in desktop-hosted sessions:** `MixedHostTransport` with WebRTC, once desktop builds ship webrtc-native (Q11's open detail: LFS or a CI fetch).
- **Friends who can't connect directly** (no UPnP, strict NAT): the serverless fallback mentioned under the E2 findings.

### Transport spike (E2)

Throwaway spike for Q11, run 2026-12-10 on localhost (Windows 11 laptop, Godot 4.7.2, webrtc-native 1.2.2, Chromium in the Claude app's browser pane). There was no second machine, so nothing was measured over a LAN or the internet.

**What was built**

- `src/platform/net/`: `NetTransport` opens a session's `MultiplayerPeer` and hides the transport; game code then uses only the `MultiplayerAPI`. `EnetTransport` makes direct links. `WebRtcTransport` goes through the signaling server. `MixedHostTransport` hosts on several transports at once, and `MultiplexPeer` merges their peers into one. Tested headless in `tests/unit/platform/`.
- `tools/signaling/`: a Node signaling server (lobby codes, peer ids, offer/answer/candidate relay in a star around the host). Depends only on `ws` 8.23.2, pinned, with install scripts off. `npm test` covers it.
- `src/dev/transport_spike/`: capsules each player moves, host-authoritative. Clients send a move intent every physics tick (60 Hz); the host simulates and broadcasts 30 Hz snapshots; both sides ping four times a second. It reports round trips and traffic.

**What works.** Every combination tried connected and replicated on the first run:

- desktop ↔ desktop over ENet;
- desktop ↔ desktop over WebRTC (webrtc-native loaded on Godot 4.7.2 unchanged);
- browser → desktop host over WebRTC;
- a mixed session: one desktop host on ENet + WebRTC at once, a desktop client on ENet and a browser on WebRTC. All three saw each other. The ENet client and the browser reached each other through the `MultiplayerAPI`'s server relay, and the browser could reload and rejoin mid-session.

No STUN server was needed on localhost.

**Numbers** (localhost; one player per machine)

| Link | Connect (join → connected) | RPC round trip at 60 fps, p50 / p95 | At ~120 fps (headless) | Transport-level round trip |
|---|---|---|---|---|
| ENet, desktop ↔ desktop | 5–62 ms | 17–33 / 33–48 ms | 16 / 31–33 ms | ENet's own stat: 8–27 ms (measured per frame) |
| WebRTC, desktop ↔ desktop | 34–134 ms | 33 / 34 ms | 17 / 35 ms | not exposed by webrtc-native |
| WebRTC, browser → desktop host | 283 ms | 31–33 / 34–35 ms | (browser runs at 60 fps) | ICE: 0–1 ms |

- **Latency is set by the frame loop, not the transport.** An RPC round trip takes one to two frames on every transport, because the `MultiplayerAPI` polls once per frame. The transport itself adds under a millisecond on localhost. E3 can try polling right after the simulation step to save a frame.
- **Connecting** over WebRTC adds the signaling round trips, ICE, DTLS and SCTP: about 0.1–0.3 s against ENet's few tens of milliseconds. That's fine for a join.
- **Bandwidth.** The application traffic is identical on both transports. Per client, uploads were about 1.15 KB/s (68 messages/s of about 17 bytes). Downloads were 1.24 KB/s with 2 players and 1.72 KB/s with 3; a snapshot grows 16 bytes per player.
  - On the wire, ENet adds about 10 bytes per message: about 1.6–2.1 KB/s each way.
  - WebRTC adds about 70 bytes per message plus SCTP acknowledgements: about 5.7–5.9 KB/s each way, roughly 3× ENet. This comes from the browser's getStats.
  - Add 28 bytes per packet of UDP/IPv4 to both. Every figure is far below what home connections carry, so bandwidth doesn't decide Q11.
- **Signaling cost** was about 1 KB each way per join (offer, answer, a few ICE candidates). Signaling load on the VPS is negligible. A TURN relay is a different matter: it would carry all game traffic for each relayed peer, about 6 KB/s each way in this spike.

**Setup friction**

- **ENet:** none. It is built into Godot, but desktop only. Over the internet the host needs a reachable port: UPnP or port forwarding (E4).
- **WebRTC in the browser:** works in the stock single-threaded web export. It needs a signaling server. Over the internet it also needs STUN, plus TURN for peers behind strict NATs. A page served over HTTPS (GitHub Pages) can only reach `wss://` signaling, so the VPS needs TLS.
- **WebRTC on desktop:** webrtc-native ships one library per OS and build type, about 4 MB each: roughly 16 MB for Windows and Linux x86_64, debug and release. The Windows export copies the DLL next to the exe automatically. For desktop exports it has to be committed (LFS) or fetched in CI; for the spike it is gitignored. To install it, take `godot-extension-webrtc_native.zip` from the 1.2.2-stable release on github.com/godotengine/webrtc-native (sha256 `98e9446921740d995bd9ca1be48798dc3c2ceed51e044a25ce18b3cff11f56e5`), copy its `addons/webrtc_native/` into the project, and re-import. There is no console build of webrtc-native.
- **Web exports:** when the addon is in the project, a web export packs its manifest, and the page logs three GDExtension errors at startup. Excluding `addons/webrtc_native/*` in the web presets fixes this.
- **Signaling for desktop sessions:** desktop sessions over WebRTC need signaling too: the VPS, or a signaling server on the LAN.
- **Godot quirks the spike hit:**
  - ENet rejects "send to everyone but peer X" when it doesn't know X; `MultiplexPeer` routes around this.
  - Polling a closed ENet peer logs an error.
  - An ENet client reports itself connected one packet before the server registers it.
- **Background tabs:** a browser tab in the background is throttled to about 1 fps. Its player sends at most once per frame, and round trips climbed to a second. The browser online branch needs to handle players who switch tabs.

**Mixing desktop and browser players.** The `MultiplayerAPI` takes one peer, so a session with both kinds of player needs a host peer that speaks both transports. `MultiplexPeer` does this in about 200 lines: it merges an ENet server and a WebRTC server (both id 1) and routes by peer id. Peer ids come from two random 31-bit spaces; on a collision it drops the newer peer. The constraints are:

- Whoever hosts a browser player must speak WebRTC, so a desktop host needs webrtc-native.
- A browser host can only take WebRTC peers, so desktop players joining it must use WebRTC too. The spike can host in a browser, but this wasn't measured.
- Join codes have to say how to reach the host on each transport: an address for ENet, a lobby code for WebRTC. The ENet format is settled (Q21); the WebRTC one comes with the browser online branch.

**Can a desktop host serve browser peers?** Yes, with webrtc-native: that was measured above. Without it, no. A browser can't speak ENet, and a WebSocket link from an HTTPS page to a home machine would need a trusted TLS certificate there.

**Options for Q11**

- **A. ENet for desktop links, WebRTC for browsers, and desktop hosts accept both through `MultiplexPeer`.** Desktop-to-desktop play needs no server. Browser players need the VPS. A session is mixed whenever a desktop hosts. webrtc-native ships on desktop builds.
- **B. WebRTC everywhere.** One transport, and STUN/TURN gives desktop NAT traversal without UPnP. But every online session depends on the signaling server, which makes the VPS critical for all multiplayer (Q7 says it shouldn't be). Desktop always needs the GDExtension, and a console port would need WebRTC too.
- **C. ENet for desktop, WebRTC for browsers, no mixing.** No GDExtension at all, but desktop and browser players can't share a session, which works against Q8.

**Decision: A** (Q11, settled 2026-12-10). It keeps desktop play serverless and the VPS limited to browser play. Mixing proved cheap, and the same interface takes Steam, EOS or console peers later as more `MultiplexPeer` sub-peers. The cost is two transports to keep tested, and webrtc-native in the desktop builds (LFS or a CI fetch, still open).

*Proposed, for E4 to weigh:* once desktop builds ship webrtc-native, E4 could use WebRTC with the VPS's STUN/TURN as its fallback for friends who can't connect directly. That would put those desktop players on the VPS, against Q11's reason, so a serverless fallback should be looked at first.

**Rerunning it**

- Signaling: `npm ci` then `node server.mjs` in `tools/signaling` (or the `signaling` config in `.claude/launch.json`).
- Desktop: `godot --path . res://src/dev/transport_spike/transport_spike.tscn -- --host=mixed --lobby=TEST --bot`, and the same with `--join=enet --bot`. The scene's header lists every option: measurement window, JSON report, screenshot.
- Browser: export the `Web (transport spike)` preset to `build/web-spike/`, serve it (the `web-spike` config, port 8061), and open `http://localhost:8061/?join=webrtc&lobby=TEST&bot`.
- Without arguments the scene shows a menu. Any key or controller button adds a local player.

## Open questions

- Q3: co-op difficulty model.
