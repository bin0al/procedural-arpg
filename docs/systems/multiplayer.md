# Multiplayer

Drop-in co-op with friends, local and online in the same session. Online-first and host-authoritative from the start (Q1); several local players per machine plus remote machines (Q8). No matchmaking and no large hosted infrastructure.

## Dependencies

- Needs: E1 (combat prototype informs the state model), E2 (transport spike), D8 (session flows), Q16 (camera).
- Unlocks: E3 (game state core), E4 (sessions and joining), and everything that syncs.

## Design

### Who can join

- Direct invites between friends only: no public servers, no matchmaking. *Settled.*
- Characters and adventures (worlds) are separate. A character travels into any friend's world. *Settled.*
- Every feature works in multiplayer, including dropping items and gold. *Settled.*
- Sessions are single-player by default; the host opens theirs to friends, who join with a code. *Settled.*
- Local players join by pressing a button on an unclaimed controller, on the host's machine or any guest's. *Settled* (Q8).
- Joining should feel the same wherever each player plays from (desktop, browser, later console). *Settled* (Q8).

### Platforms

- **Desktop:** direct links. The game opens a port automatically (UPnP), and the join code carries the host's address plus a password. NAT traversal for friends who can't connect directly comes later. *Leaning.*
- **Browser:** publicly single-player and local co-op only. Online play is behind a developer mode, using WebRTC with signaling (and a relay if needed) on a small self-hosted VPS. *Settled* (Q7).
- How desktop and browser players meet in one session is Q11.

### Balance

- Accidental imbalance from a strong friend joining a weaker host is Q3.
- Death and revive rules in co-op are part of D4.

## Technical

- **Host-authoritative.** The host owns game state. Clients send commands; the host validates and applies them and replicates the results.
- **One code path.** Single-player is a hosted session nobody has joined. *Leaning.*
- **Transport behind an interface.** Game code uses Godot's `MultiplayerAPI` and never a specific peer type. Candidates: ENet (desktop direct), WebRTC (browser), Steam, EOS, console services. Platform-specific pieces live in `src/platform/`.
- **Seeds, not content.** Generated maps are rebuilt on every peer from seed and modifiers, so determinism (golden tests) is a multiplayer guarantee, not only a testing one.
- **Item transfers** interrupted mid-way (disconnects) fail toward duplication, never deletion. Friends-only, so no anti-cheat.
- **Players.** A player is one input device plus one character, identified by (peer, local slot). No "player 1" singletons or hardcoded device IDs.
- **Input.** `LocalPlayers` (`src/input/`) owns the device-to-player slots and per-player action state. `LocalInputRouter` feeds it in-game and emits `unclaimed_input` for join prompts. A disconnected controller's player keeps their slot and gets it back when the same controller (GUID) reconnects.
- **Browser constraints.** A browser can't open ports or act as a server, and a page on HTTPS can only open secure WebSockets, so browser online play needs WebRTC and a signaling server. Desktop WebRTC needs the `webrtc-native` GDExtension (needs approval, and custom web export templates).

## Open questions

- Q3: co-op difficulty model.
- Q11: transport mix for desktop and browser.
- Q16: camera framing in mixed sessions.
