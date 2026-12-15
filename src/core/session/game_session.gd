class_name GameSession
extends Node
## The game state core (E3): every machine in a session runs one. The host's session
## owns the simulation (a CombatWorld) and is the only place game state changes. A
## client's session holds replicas that mirror the host's entities. Single-player is a
## hosted session nobody has joined, on Godot's default OfflineMultiplayerPeer, so it
## runs this same code (Q1).
##
## Commands are the only way to change state: join_local_character() (or
## join_local_player() for a stand-in), leave_local_player(), change_class(),
## spend_attribute_points() and submit_input(). On the host they apply directly; on a client they
## go to the host, which checks them. Host-only setup (spawning enemies, building the
## level's encounters) adds to the CombatWorld directly: the session notices every
## fighter and projectile entering or leaving the world and replicates it.
##
## Replication: reliable spawn and despawn messages, an unreliable snapshot of every
## entity's state every SNAPSHOT_EVERY ticks, and reliable events for presentation
## (hits, explosions). Snapshots are compact (NetCodec) and per client: an entity whose
## state hasn't changed is sent twice (in case one is lost), then only every
## REFRESH_TICKS; a player's input ack and HUD fields go only to its owner. Clients show replicas INTERPOLATION_TICKS behind the newest
## snapshot, except their own players' characters, which they predict: each local input
## moves the character at once, and each snapshot rewinds it to the host's state and
## replays the inputs the host hadn't applied yet (its input_ack says which).
## Presentation listens to the session's and the world's signals and reads
## entities, on host and client alike; it never changes them.
##
## Characters (E12): a joining player brings their CharacterSave, which stays theirs.
## The host keeps a copy while they play and, whenever it changes one (a new class, and
## later XP and gear), sends the new revision back to the machine it belongs to, which
## emits character_changed so it can be saved there. The host never saves a guest's
## character, and a lost update only loses that change, never the character.
##
## Progression (E17, Q40): the host awards XP when an enemy dies, to every living
## player (Q39), each through their own level-difference multiplier (Q41 may change
## that). A new level, XP or attribute points change the host's copy of the character,
## which goes home as a new revision, and reach every machine with progress_changed.
##
## Regions (E13): the host's travel() moves the whole session to a region, named by a
## RegionTicket. Every machine gets region_changing, builds the region and calls
## region_built(); the host holds the simulation until all of them have (or
## LOAD_TIMEOUT_TICKS pass), so the party arrives together. A joining machine gets the
## current ticket with its welcome. New characters join only while the host is in a
## safe area (Q21); a character that was already in this session may rejoin anywhere.
##
## Down, revive and death (E20, Q39): a player at 0 HP goes down (PlayerFighter) and
## teammates revive them, or their death bar runs out and they die. The host takes a
## dead player's death loss (XP since the last level, and gold) from their character,
## which goes home as a new revision; brings the dead back when a standing player
## reaches a safe area; and, when every player is dead, says the party has wiped once
## DownRules.wipe_seconds have passed (the game brings it back at its last checkpoint,
## revive_party()). Every machine hears of each with player_downed, player_revived,
## player_died and party_fell. Nobody travels while a player is down, and while the
## host's own player is dead any standing player may lead the party on
## (travel_refusal(), request_travel()).
##
## Items (E11, Q33, Q38): `items` (SessionItems, a child named "Items") rolls each
## player's drops when an enemy dies, and holds the item commands (picking up,
## equipping, applying affixes, dropping things on purpose). It changes the host's copy
## of a character and calls commit_character(); equipment replicates to every machine,
## so each computes the same stats.
##
## The owner calls step() once per physics tick, after submitting local input. A
## session's node path must be the same on every peer, because RPCs address it by path.

## A player's character arrived (on every peer). `local` means it plays on this machine.
signal player_added(fighter: PlayerFighter, local: bool)
signal player_removed(fighter: PlayerFighter)
## A fighter's look changed (a new class): rebuild its presentation.
signal fighter_changed(fighter: Fighter)
## The host changed one of this machine's characters: save the new revision.
signal character_changed(slot: int, character: CharacterSave)
## A player's level, XP or attribute points changed (on every peer); `levels_gained`
## is how many levels it just reached.
signal progress_changed(fighter: PlayerFighter, levels_gained: int)
## The session is moving to `ticket`'s region (on every machine): build it, then call
## region_built().
signal region_changing(ticket: RegionTicket)
## This machine's player in `slot` wasn't let in: `reason` says why.
signal join_refused(slot: int, reason: String)
## Host: someone (a character called `who`) tried to join where they can't.
signal join_attempt_refused(who: String)
signal hit_landed(result: HitResult)
signal exploded(center: Vector3, radius: float)
## A player went down, got up again, or died (on every machine). A death says what it
## cost; on a client the costs are what the host took.
signal player_downed(fighter: PlayerFighter)
signal player_revived(fighter: PlayerFighter)
signal player_died(fighter: PlayerFighter, xp_lost: int, gold_lost: int)
## Every player is dead (on every machine): the party comes back after a moment.
signal party_fell
## Host: the wipe's moment has passed; bring the party back (revive_party()).
signal party_wiped
## Host: a player on another machine asks to lead the party through the exit toward
## `destination` (while the host's own player is dead, Q39).
signal travel_requested(fighter: PlayerFighter, destination: String)
## The host told this machine something (a refused request).
signal told(text: String)

const TICK_RATE: int = 60
const TICK: float = 1.0 / TICK_RATE
## 30 snapshots a second, as the E2 spike measured.
const SNAPSHOT_EVERY: int = 2
## How far behind the newest snapshot a client shows replicas: two snapshots' worth.
const INTERPOLATION_TICKS: float = 4.0
## Local player slots per machine in a player key.
const SLOTS_PER_PEER: int = 16
## Snapshots are split into messages of about this many bytes, under ENet's MTU, so a
## lost fragment never loses a whole snapshot.
const SNAPSHOT_BUDGET: int = 1100
## A client's queued inputs past this are stale (it ran ahead, or packets bunched up):
## the host drops the oldest down to INPUT_QUEUE_KEEP.
const MAX_INPUT_QUEUE: int = 8
const INPUT_QUEUE_KEEP: int = 2
## Each input message repeats this many of the newest inputs, so one lost packet
## doesn't cost the host a tick of input.
const INPUT_REDUNDANCY: int = 3
## Hits on a remote player wait their lag plus this margin, so a block they made while
## seeing the hit arrives first (CombatWorld.deliver_hit). Capped at half a second:
## past that, a very laggy player gets less protection rather than very late damage.
const HIT_DELAY_MARGIN_TICKS: float = 2.0
const MAX_HIT_DELAY_TICKS: float = 30.0
## A corrected predicted character is drawn where it was and eases to its corrected
## position at this rate (per second; 15 closes 90% in about 150 ms). Corrections past
## SNAP_DISTANCE (a respawn, a leap's landing) snap instead.
const CORRECTION_EASE_RATE: float = 15.0
const SNAP_DISTANCE: float = 2.0
## Unacknowledged inputs a client keeps for replay: two seconds.
const MAX_HISTORY: int = 120
## An unchanged entity is still sent this often, in case both its last sends were lost.
const REFRESH_TICKS: int = 30
## Commands a client may send in one message.
const MAX_COMMANDS: int = 16
## The most bytes of character JSON a join or revision may carry: room for thousands of
## items (Q32: inventories have no limit).
const MAX_CHARACTER_BYTES: int = 4 * 1024 * 1024
## The host waits this long for every machine to build a new region: a minute.
const LOAD_TIMEOUT_TICKS: int = 60 * TICK_RATE
const REFUSED_NOT_SAFE: String = "the host isn't in a town or checkpoint room"
## The host's peer id, on every machine.
const HOST_PEER: int = 1

enum Fall { DOWN, REVIVED, DIED, PARTY }

enum Kind { PLAYER, ENEMY, PROJECTILE }

## The simulation (host) or the replicas' home (client). Set before the first step.
var world: CombatWorld
## Host ticks so far. On a client, the newest snapshot's tick.
var tick: int = 0
## Where new players' characters appear, in a row from here.
var player_spawn: Vector3 = Vector3(-1.5, 0.0, 2.0)

var _entities: Dictionary[int, Node3D] = {}
var _players: Dictionary[int, PlayerFighter] = {}
var _next_id: int = 1
# Host only.
## Peers that said hello and receive spawns and snapshots.
var _ready_peers: Dictionary[int, bool] = {}
## Local slot -> the character it plays, kept through joining and leaving other
## sessions: a client asks for these once connected, and gets them back when it goes
## offline. Updated with each revision the host sends back.
var _wanted: Dictionary[int, CharacterSave] = {}
## Host: player key -> the character that player plays (a copy of theirs).
var _characters: Dictionary[int, CharacterSave] = {}
## Host: ids of every character that has played in this session, who may rejoin
## anywhere (Q21).
var _seen_characters: Dictionary[String, bool] = {}
## Character id -> its player colour this session (Q31): a returning character keeps it.
var _colors: Dictionary[String, int] = {}
## Host: character id -> how a player who left was (E4, Q21), and the region visit
## they left in. They come back as they were, where they were if the party hasn't
## travelled since, else at the party's entrance.
var _held: Dictionary[String, PlayerFighter.Held] = {}
var _held_visit: Dictionary[String, int] = {}
## Host: counts regions entered, so a held place is only kept within one visit.
var _region_visit: int = 0
## The region the session is in, or null before the first (and in the E1 arena).
var region: RegionTicket = null
## Host: machines still building the region (peer ids, this one included), and ticks
## spent waiting for them.
var _loading: Dictionary[int, bool] = {}
var _loading_ticks: int = 0
## Host: seconds until a wiped party comes back, or negative while anyone lives.
var _wipe_left: float = -1.0
## A client's connection to its host is up (connected_to_server).
var _server_ready: bool = false
## Peer -> entity id -> [state bytes last sent, times sent unchanged, tick last sent].
var _sent: Dictionary[int, Dictionary] = {}
## Peer -> bytes in the last snapshot sent to it, all parts (for tests and debugging).
var last_snapshot_size: Dictionary[int, int] = {}
var _inputs: Dictionary[int, CombatInput] = {}
## Player key -> [sequence, CombatInput] pairs from a client, applied one per tick.
var _input_queues: Dictionary[int, Array] = {}
## Player key -> newest sequence received, so repeats and stragglers are dropped.
var _input_newest: Dictionary[int, int] = {}
## Player key -> how many ticks behind the host a remote player's screen runs, as seen
## from their inputs' view times. Rises at once, falls slowly.
var _lag_ticks: Dictionary[int, float] = {}
## Player key -> Array of StringName commands waiting for the next tick.
var _pending_commands: Dictionary[int, Array] = {}
# Client only.
var _motions: Dictionary[int, ReplicaMotion] = {}
var _render_tick: float = -1.0
## Local slot -> next input sequence number.
var _next_seq: Dictionary[int, int] = {}
## Local slot -> [sequence, CombatInput] pairs sent but not yet acknowledged.
var _history: Dictionary[int, Array] = {}
## Local slot -> the newest few [view tick, input bytes], newest last, for redundancy.
var _recent_sent: Dictionary[int, Array] = {}
## How far the newest snapshot moved a predicted character from where it was predicted
## to be. Near zero while prediction holds (for tests and debugging).
var last_correction: float = 0.0
## Loot, inventory and equipment (E11).
var items: SessionItems


func _init() -> void:
	items = SessionItems.new()
	items.session = self
	add_child(items)


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


## Starts using `combat_world`. Call once, before stepping.
func attach(combat_world: CombatWorld) -> void:
	world = combat_world
	world.fighter_added.connect(_on_fighter_added)
	world.fighter_removed.connect(_on_fighter_removed)
	world.projectile_added.connect(_on_projectile_added)
	world.projectile_removed.connect(_on_projectile_removed)
	world.hit_landed.connect(_on_world_hit)
	world.exploded.connect(_on_world_exploded)
	world.fighter_died.connect(_on_world_fighter_died)


## True for the host and in single-player. A client that is still connecting, or has
## lost its host, is not the host.
func is_host() -> bool:
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return multiplayer.is_server()


## This machine's peer id, without the MultiplayerAPI's complaints while connecting.
func my_peer_id() -> int:
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return 0
	return peer.get_unique_id()


static func player_key(peer: int, slot: int) -> int:
	return peer * SLOTS_PER_PEER + slot


func players() -> Array[PlayerFighter]:
	var found: Array[PlayerFighter] = []
	found.assign(_players.values())
	return found


## This machine's character in `slot`, or null.
func local_player(slot: int) -> PlayerFighter:
	return _players.get(player_key(my_peer_id(), slot))


func is_local(fighter: PlayerFighter) -> bool:
	return fighter.owner_peer == my_peer_id()


func entity(id: int) -> Node3D:
	return _entities.get(id)


## The player of `peer`'s machine in `slot`, or null.
func player_at(peer: int, slot: int) -> PlayerFighter:
	return _players.get(player_key(peer, slot))


## Host: machines that said hello (and get spawns, snapshots and events).
func ready_peer_ids() -> Array[int]:
	var out: Array[int] = []
	out.assign(_ready_peers.keys())
	return out


## A client whose connection to its host is up.
func connected_to_host() -> bool:
	return _server_ready


## Host: `fighter`'s character changed (items, gold): a new revision goes home.
func commit_character(fighter: PlayerFighter) -> void:
	var character: CharacterSave = character_of(fighter)
	if is_host() and character != null:
		_character_changed_on_host(fighter.owner_peer, fighter.player_slot, character)


# --- Commands ---------------------------------------------------------------------------

## Joins this machine's local player in `slot` as `character`. A client still
## connecting asks the host once it is connected.
func join_local_character(slot: int, character: CharacterSave) -> void:
	_wanted[slot] = character.copy()
	if is_host():
		_apply_join(my_peer_id(), slot, character.to_data())
	elif _server_ready:
		_request_join.rpc_id(1, slot, JSON.stringify(character.to_data()))


## Joins a stand-in character of class `def` that is never saved (tests, dev runs).
func join_local_player(slot: int, def: PlayerClassDef) -> void:
	join_local_character(slot, CharacterSave.unsaved(CharacterSave.class_id_of(def.resource_path), slot))


## The character this machine's local player in `slot` plays, as of the newest
## revision the host sent back, or null.
func local_character(slot: int) -> CharacterSave:
	return _wanted.get(slot)


## Host: the character `fighter` plays, or null.
func character_of(fighter: PlayerFighter) -> CharacterSave:
	return _characters.get(player_key(fighter.owner_peer, fighter.player_slot))


func leave_local_player(slot: int) -> void:
	_wanted.erase(slot)
	if is_host():
		_apply_leave(my_peer_id(), slot)
	elif _server_ready:
		_request_leave.rpc_id(1, slot)


## Swaps a local player's test class (a dev control until there are menus).
func change_class(slot: int, def: PlayerClassDef) -> void:
	if _wanted.has(slot):
		_wanted[slot].class_id = CharacterSave.class_id_of(def.resource_path)
	if is_host():
		_apply_change_class(my_peer_id(), slot, def.resource_path)
	elif _server_ready:
		_request_change_class.rpc_id(1, slot, def.resource_path)


## Puts `points` ({attribute: points}) of the local player in `slot`'s unspent attribute
## points into those attributes (Q40). Anywhere, not only in safe areas. The host
## refuses more points than the character has.
func spend_attribute_points(slot: int, points: Dictionary[StringName, int]) -> void:
	if is_host():
		_apply_spend(my_peer_id(), slot, pack_attributes(points))
	elif _server_ready:
		_request_spend.rpc_id(1, slot, pack_attributes(points))


## Host: gives `fighter`'s character `amount` XP (enemies, and later quests through
## ProgressionTable.quest_award). Overflow carries over, several levels at once.
func grant_xp(fighter: PlayerFighter, amount: int) -> void:
	var key: int = player_key(fighter.owner_peer, fighter.player_slot)
	var character: CharacterSave = _characters.get(key)
	if not is_host() or character == null or _players.get(key) != fighter or amount <= 0:
		return
	var table: ProgressionTable = ProgressionTable.shared()
	var progress: ProgressionTable.Progress = table.add_xp(character.level, character.xp, amount)
	character.level = progress.level
	character.xp = progress.xp
	fighter.set_progress(progress.level, progress.xp, character.attributes)
	if progress.levels_gained > 0 and table.refill_on_level_up and not fighter.dead and not fighter.downed:
		fighter.hp = fighter.max_hp
		fighter.mp = fighter.max_mp
	_progress_on_host(fighter, character, progress.levels_gained)


## {attribute: points} as one whole number per attribute, in Stat.ATTRIBUTES order.
static func pack_attributes(points: Dictionary[StringName, int]) -> PackedInt32Array:
	var packed: PackedInt32Array = PackedInt32Array()
	for attribute: StringName in Stat.ATTRIBUTES:
		packed.append(points.get(attribute, 0))
	return packed


## pack_attributes() undone; anything that isn't one non-negative number per attribute
## gives no points.
static func unpack_attributes(packed: PackedInt32Array) -> Dictionary[StringName, int]:
	var points: Dictionary[StringName, int] = {}
	if packed.size() != Stat.ATTRIBUTES.size():
		return points
	for i: int in packed.size():
		if packed[i] < 0:
			return {}
		if packed[i] > 0:
			points[Stat.ATTRIBUTES[i]] = packed[i]
	return points


## Asks the host to lead the party through the exit toward `destination` with this
## machine's player in `slot` (the host's own players travel directly).
func request_travel(slot: int, destination: String) -> void:
	if is_host():
		var fighter: PlayerFighter = local_player(slot)
		if fighter != null:
			travel_requested.emit(fighter, destination)
	elif _server_ready:
		_request_travel.rpc_id(1, slot, destination)


## Host: tells `peer`'s machine `text` (told).
func tell(peer: int, text: String) -> void:
	if peer == my_peer_id():
		told.emit(text)
	elif is_host() and _ready_peers.has(peer):
		_told.rpc_id(peer, text)


## Players who are down: while there are any, nobody travels or enters a boss room
## (Q22, Q39).
func downed_players() -> Array[PlayerFighter]:
	var found: Array[PlayerFighter] = []
	for player: PlayerFighter in _players.values():
		if player.downed and not player.dead:
			found.append(player)
	return found


## The host's own player: its first local player, or null.
func host_player() -> PlayerFighter:
	var best: PlayerFighter = null
	for player: PlayerFighter in _players.values():
		if player.owner_peer == HOST_PEER and (best == null or player.player_slot < best.player_slot):
			best = player
	return best


## Why `fighter` can't lead the party to another region now, or "" if they can (Q22,
## Q39). The host's players lead; while the host's own player is dead, anyone standing
## does. Nobody leads while a player is down. Being in a fight is the game's to judge.
func travel_refusal(fighter: PlayerFighter) -> String:
	if fighter == null:
		return "Nobody to lead the party"
	if fighter.dead:
		return "The dead can't lead the party on"
	if fighter.downed:
		return "You can't lead the party on while down"
	var down: Array[PlayerFighter] = downed_players()
	if not down.is_empty():
		var who: String = down[0].player_name if not down[0].player_name.is_empty() else down[0].class_def.display_name
		return "%s is down: they must be revived (or die) before the party moves on" % who
	var lead: PlayerFighter = host_player()
	if fighter.owner_peer != HOST_PEER and lead != null and not lead.dead:
		return "Only the host can lead the party on"
	return ""


## Host: brings every dead or downed player back to life at `point` (a row from it, a
## metre apart): a wiped party at its checkpoint (Q39).
func revive_party(point: Vector3) -> void:
	if not is_host():
		return
	_wipe_left = -1.0
	var index: int = 0
	for player: PlayerFighter in players():
		if player.dead or player.downed:
			_bring_back(player, point + Vector3(float(index), 0.0, 0.0))
			index += 1


## Host: moves the whole session to `ticket`'s region. Every machine builds it; the
## simulation waits until they have.
func travel(ticket: RegionTicket) -> void:
	if not is_host():
		return
	region = ticket
	_region_visit += 1
	_loading = {my_peer_id(): true}
	_loading_ticks = 0
	for peer: int in _ready_peers:
		_loading[peer] = true
		_travel.rpc_id(peer, ticket.to_data())
	items.on_region_changing()
	region_changing.emit(ticket)


## This machine has built the region it was told to.
func region_built() -> void:
	if is_host():
		_loading.erase(my_peer_id())
	elif _server_ready and region != null:
		_region_loaded.rpc_id(1, str(region.seed_value))


## Host: some machine is still building the region, so nothing moves.
func is_loading() -> bool:
	return not _loading.is_empty()


## Host: puts every player at `point` (a row from it, a metre apart) and makes it
## where new players appear.
func gather_players(point: Vector3) -> void:
	if not is_host():
		return
	player_spawn = point
	var index: int = 0
	for player: PlayerFighter in players():
		var at: Vector3 = point + Vector3(float(index), 0.0, 0.0)
		player.spawn_point = at
		player.global_position = at
		player.velocity = Vector3.ZERO
		index += 1


## Host: whether the host is in a safe area (a town or checkpoint room, Q21): where
## its first local player stands. Without a region, or before the host has a player,
## anywhere is safe.
func host_in_safe_area() -> bool:
	var map: RegionMap = world.terrain if world != null else null
	if map == null:
		return true
	for slot: int in SLOTS_PER_PEER:
		var fighter: PlayerFighter = local_player(slot)
		if fighter != null:
			return map.is_safe(fighter.global_position)
	return true


# --- Changing sessions (SessionNetwork) ---------------------------------------------------

## Before joining another session: empties this machine's world, its own players
## included. They rejoin the host's world once connected.
func prepare_to_join() -> void:
	for fighter: Fighter in world.fighters.duplicate():
		world.remove_fighter(fighter)
	for projectile: Projectile in world.projectiles.duplicate():
		world.remove_projectile(projectile)
	_server_ready = false


## After leaving or losing a host (the MultiplayerAPI is already offline): removes the
## host's replicas and brings this machine's players back as single-player characters.
## The game repopulates the world (enemies) itself.
func go_offline() -> void:
	items.clear_visible()
	for id: int in _entities.keys():
		_remove_replica(id)
	_render_tick = -1.0
	_server_ready = false
	_ready_peers.clear()
	_sent.clear()
	last_snapshot_size.clear()
	for slot: int in _wanted:
		_seen_characters[_wanted[slot].id] = true  # They were in the game; they come back.
		_apply_join(my_peer_id(), slot, _wanted[slot].to_data())


## On closing a hosted session to friends: their characters leave.
func drop_remote_peers() -> void:
	for peer: int in _ready_peers.keys():
		_on_peer_disconnected(peer)
	for player: PlayerFighter in players():
		if not is_local(player):
			world.remove_fighter(player)


## A local player's input for this tick.
func submit_input(slot: int, input: CombatInput) -> void:
	if is_host():
		_queue_input(player_key(my_peer_id(), slot), input)
		return
	var fighter: PlayerFighter = local_player(slot)
	if fighter == null:
		return
	var seq: int = int(_next_seq.get(slot, 0)) + 1
	_next_seq[slot] = seq
	var bytes: PackedByteArray = input.encode_state()
	if not _recent_sent.has(slot):
		_recent_sent[slot] = []
	var recent: Array = _recent_sent[slot]
	recent.append([view_tick(), bytes])
	if recent.size() > INPUT_REDUNDANCY:
		recent.pop_front()
	_send_inputs.rpc_id(1, slot, seq, _encode_inputs(recent))
	# Predict from the decoded bytes, so this machine uses exactly what the host will.
	var sent: CombatInput = CombatInput.decode_state(bytes)
	if fighter.predicted:
		if not _history.has(slot):
			_history[slot] = []
		var history: Array = _history[slot]
		history.append([seq, sent])
		if history.size() > MAX_HISTORY:
			history.pop_front()
		fighter.predict_step(sent, TICK)
	if not input.commands.is_empty():
		var names: PackedStringArray = PackedStringArray()
		for command: StringName in input.commands:
			names.append(String(command))
		_send_commands.rpc_id(1, slot, names)


# --- Ticking ----------------------------------------------------------------------------

## One fixed tick. The host applies input, steps the simulation and sends snapshots.
## A client predicts in submit_input() instead, so it has nothing to do here.
func step() -> void:
	if not is_host():
		return
	if is_loading():
		_loading_ticks += 1
		if _loading_ticks < LOAD_TIMEOUT_TICKS:
			return
		_loading.clear()
	for key: int in _players:
		var queue: Array = _input_queues.get(key, [])
		if not queue.is_empty():
			var entry: Array = queue.pop_front()
			_inputs[key] = entry[1]
			_players[key].input_ack = entry[0]
			_measure_lag(key, entry[1])
		var latest: CombatInput = _inputs.get(key)
		var input: CombatInput = latest.copy_state() if latest != null else CombatInput.new()
		var waiting: Array = _pending_commands.get(key, [])
		for command: StringName in waiting:
			input.commands.append(command)
		waiting.clear()
		_players[key].apply_input(input)
	world.step(TICK)
	items.step()
	_update_fallen()
	tick += 1
	if tick % SNAPSHOT_EVERY == 0 and not _ready_peers.is_empty():
		_send_snapshots()


func _process(delta: float) -> void:
	if not is_host():
		update_replicas(delta)


## The host tick this machine is showing other entities at: the host's own tick, or a
## client's interpolation point.
func view_tick() -> float:
	if is_host():
		return float(tick)
	return _render_tick if _render_tick >= 0.0 else float(tick)


## Moves every replica to its interpolated place for this frame. Called each frame on
## clients; tests call it directly.
func update_replicas(delta: float) -> void:
	if _render_tick < 0.0:
		return
	var decay: float = exp(-CORRECTION_EASE_RATE * delta)
	for player: PlayerFighter in _players.values():
		if not player.predicted:
			continue
		if player.render_offset.length_squared() < 0.000001:
			player.render_offset = Vector3.ZERO
		else:
			player.render_offset *= decay
	var target: float = float(tick) - INTERPOLATION_TICKS
	_render_tick += delta * TICK_RATE
	if absf(target - _render_tick) > TICK_RATE * 0.5:
		_render_tick = target
	else:
		# Drift gently toward the target, so network jitter doesn't show as stutter.
		_render_tick += (target - _render_tick) * 0.1
	for id: int in _motions:
		var motion: ReplicaMotion = _motions[id]
		var node: Node3D = _entities.get(id)
		if node == null or motion.is_empty():
			continue
		motion.sample(_render_tick)
		node.position = motion.position
		var fighter: Fighter = node as Fighter
		if fighter != null:
			fighter.facing = motion.facing


# --- Host: applying commands ------------------------------------------------------------

func _apply_join(peer: int, slot: int, data: Dictionary) -> void:
	var key: int = player_key(peer, slot)
	var parsed: CharacterSave.Result = CharacterSave.parse(data)
	if parsed.character == null or slot < 0 or slot >= SLOTS_PER_PEER or _players.has(key):
		return
	for other: CharacterSave in _characters.values():
		if other.id == parsed.character.id:
			return  # Already playing, on another slot or machine.
	var def: PlayerClassDef = _load_class(parsed.character.class_path())
	if def == null:
		return
	if not _seen_characters.has(parsed.character.id) and not host_in_safe_area():
		_refuse_join(peer, slot, parsed.character.name, REFUSED_NOT_SAFE)
		return
	_seen_characters[parsed.character.id] = true
	_characters[key] = parsed.character
	# A save from an older tuning may hold more XP than its level needs: it carries over.
	var progress: ProgressionTable.Progress = ProgressionTable.shared().add_xp(parsed.character.level, parsed.character.xp, 0)
	parsed.character.level = progress.level
	parsed.character.xp = progress.xp
	var fighter: PlayerFighter = PlayerFighter.new()
	fighter.owner_peer = peer
	fighter.set_progress(progress.level, progress.xp, parsed.character.attributes)
	fighter.set_equipment(parsed.character.equipment)
	fighter.setup(def, slot)
	fighter.player_name = parsed.character.name
	fighter.color_index = _color_for(parsed.character.id)
	fighter.spawn_point = player_spawn + Vector3(float(_players.size()), 0.0, 0.0)
	var at: Vector3 = fighter.spawn_point
	var held: PlayerFighter.Held = _held.get(parsed.character.id)
	if held != null and fighter.restore_held(held) and _held_visit[parsed.character.id] == _region_visit:
		at = held.position
		fighter.spawn_point = held.spawn_point
	_held.erase(parsed.character.id)
	_held_visit.erase(parsed.character.id)
	world.add_fighter(fighter, at)
	items.on_player_joined(fighter, parsed.character)


## A character's player colour (Q31, as ui.md proposes): the one it had earlier this
## session, else the first not in use, so colours go out in join order.
func _color_for(character_id: String) -> int:
	if _colors.has(character_id):
		return _colors[character_id]
	var used: Dictionary[int, bool] = {}
	for player: PlayerFighter in _players.values():
		used[player.color_index] = true
	var index: int = 0
	while used.has(index):
		index += 1
	_colors[character_id] = index
	return index


func _apply_leave(peer: int, slot: int) -> void:
	var fighter: PlayerFighter = _players.get(player_key(peer, slot))
	if fighter != null:
		_remove_player(player_key(peer, slot), fighter)


## Host: takes a player out of the world, keeping how they were for their return.
func _remove_player(key: int, fighter: PlayerFighter) -> void:
	var character: CharacterSave = _characters.get(key)
	if character != null:
		_held[character.id] = fighter.hold()
		_held_visit[character.id] = _region_visit
	world.remove_fighter(fighter)


func _apply_change_class(peer: int, slot: int, class_path: String) -> void:
	var fighter: PlayerFighter = _players.get(player_key(peer, slot))
	var def: PlayerClassDef = _load_class(class_path)
	if fighter == null or def == null:
		return
	fighter.apply_class(def)
	fighter_changed.emit(fighter)
	for peer_id: int in _ready_peers:
		_class_changed.rpc_id(peer_id, fighter.net_id, class_path)
	var character: CharacterSave = _characters.get(player_key(peer, slot))
	if character != null:
		character.class_id = CharacterSave.class_id_of(class_path)
		_character_changed_on_host(peer, slot, character)


func _apply_spend(peer: int, slot: int, packed: PackedInt32Array) -> void:
	var key: int = player_key(peer, slot)
	var fighter: PlayerFighter = _players.get(key)
	var character: CharacterSave = _characters.get(key)
	var adding: Dictionary[StringName, int] = unpack_attributes(packed)
	var count: int = ProgressionTable.points_in(adding)
	if fighter == null or character == null or count <= 0:
		return
	if count > ProgressionTable.shared().unspent_attribute_points(character.level, character.attributes):
		return
	for attribute: StringName in adding:
		character.attributes[attribute] = character.attributes.get(attribute, 0) + adding[attribute]
	fighter.set_progress(character.level, character.xp, character.attributes)
	_progress_on_host(fighter, character, 0)


## Host: every living player gets a defeated enemy's XP (Q39), each through their own
## level difference (Q40; Q41 is open); downed players aren't dead, so they get it too.
## A player's death costs their death loss.
func _on_world_fighter_died(fighter: Fighter) -> void:
	if not is_host():
		return
	var player_died_now: PlayerFighter = fighter as PlayerFighter
	if player_died_now != null:
		_on_player_died(player_died_now)
		return
	var enemy: EnemyFighter = fighter as EnemyFighter
	if enemy == null:
		return
	var table: ProgressionTable = ProgressionTable.shared()
	for player: PlayerFighter in _players.values():
		if not player.dead:
			grant_xp(player, table.enemy_award(enemy.level, enemy.def.xp_multiplier, player.level))
	items.on_enemy_died(enemy)


## Host: dying costs a share of the XP gained since the last level (never a level) and
## of the gold carried (Q39). The character goes home with the loss.
func _on_player_died(fighter: PlayerFighter) -> void:
	var key: int = player_key(fighter.owner_peer, fighter.player_slot)
	var character: CharacterSave = _characters.get(key)
	var xp_lost: int = 0
	var gold_lost: int = 0
	if character != null and _players.get(key) == fighter:
		var rules: DownRules = DownRules.shared()
		xp_lost = rules.xp_lost(character.xp)
		gold_lost = rules.gold_lost(character.gold)
		character.xp -= xp_lost
		character.gold -= gold_lost
		fighter.set_progress(character.level, character.xp, character.attributes)
		_progress_on_host(fighter, character, 0)
	_announce_fall(fighter, Fall.DIED, xp_lost, gold_lost)


func _on_player_down(fighter: PlayerFighter) -> void:
	_announce_fall(fighter, Fall.DOWN)


func _on_player_up(fighter: PlayerFighter) -> void:
	_announce_fall(fighter, Fall.REVIVED)


## Host: once per tick, the dead come back when a standing player is in a safe area
## (beside them), and a party with every player dead wipes after a moment.
func _update_fallen() -> void:
	if _players.is_empty():
		_wipe_left = -1.0
		return
	var any_dead: bool = false
	var all_dead: bool = true
	for player: PlayerFighter in _players.values():
		any_dead = any_dead or player.dead
		all_dead = all_dead and player.dead
	if all_dead:
		if _wipe_left < 0.0:
			_wipe_left = DownRules.shared().wipe_seconds
			_announce_fall(null, Fall.PARTY)
		_wipe_left -= TICK
		if _wipe_left <= 0.0:
			_wipe_left = -1.0
			party_wiped.emit()
		return
	_wipe_left = -1.0
	var map: RegionMap = world.terrain
	if not any_dead or map == null:
		return
	for standing: PlayerFighter in _players.values():
		if standing.dead or standing.downed or not map.is_safe(standing.global_position):
			continue
		var index: int = 1
		for player: PlayerFighter in players():
			if player.dead:
				_bring_back(player, standing.global_position + Vector3(float(index), 0.0, 0.0))
				index += 1
		return


## Host: `player` lives again at `at`, with full HP and MP.
func _bring_back(player: PlayerFighter, at: Vector3) -> void:
	if world.terrain != null:
		at.y = world.ground_at(at.x, at.z)
	player.revive(at)
	_announce_fall(player, Fall.REVIVED)


## Host: every machine hears that `fighter` went down, got up or died (or, with
## Fall.PARTY, that the party fell).
func _announce_fall(fighter: PlayerFighter, kind: Fall, xp_lost: int = 0, gold_lost: int = 0) -> void:
	_on_fall(fighter, kind, xp_lost, gold_lost)
	var id: int = fighter.net_id if fighter != null else 0
	for peer: int in _ready_peers:
		_fallen.rpc_id(peer, id, kind, xp_lost, gold_lost)


func _on_fall(fighter: PlayerFighter, kind: Fall, xp_lost: int, gold_lost: int) -> void:
	match kind:
		Fall.DOWN:
			player_downed.emit(fighter)
		Fall.REVIVED:
			player_revived.emit(fighter)
		Fall.DIED:
			player_died.emit(fighter, xp_lost, gold_lost)
		Fall.PARTY:
			party_fell.emit()


@rpc("authority", "call_remote", "reliable")
func _fallen(id: int, kind: int, xp_lost: int, gold_lost: int) -> void:
	if is_host() or kind < 0 or kind > Fall.PARTY:
		return
	var fighter: PlayerFighter = _entities.get(id) as PlayerFighter
	if fighter == null and kind != Fall.PARTY:
		return
	_on_fall(fighter, kind as Fall, maxi(xp_lost, 0), maxi(gold_lost, 0))


@rpc("authority", "call_remote", "reliable")
func _told(text: String) -> void:
	if not is_host():
		told.emit(text.left(200))


@rpc("any_peer", "call_remote", "reliable")
func _request_travel(slot: int, destination: String) -> void:
	var fighter: PlayerFighter = _players.get(player_key(multiplayer.get_remote_sender_id(), slot))
	if is_host() and fighter != null and JsonCheck.is_snake_case(destination):
		travel_requested.emit(fighter, destination)


## Host: `fighter`'s character progressed: every machine hears, and the character goes
## home as a new revision.
func _progress_on_host(fighter: PlayerFighter, character: CharacterSave, levels_gained: int) -> void:
	progress_changed.emit(fighter, levels_gained)
	var packed: PackedInt32Array = pack_attributes(fighter.attribute_points)
	for peer_id: int in _ready_peers:
		_progress_changed.rpc_id(peer_id, fighter.net_id, fighter.level, fighter.xp, packed, levels_gained)
	_character_changed_on_host(fighter.owner_peer, fighter.player_slot, character)


func _refuse_join(peer: int, slot: int, who: String, reason: String) -> void:
	if peer == my_peer_id():
		_on_join_refused(slot, reason)
		return
	join_attempt_refused.emit(who)
	if _ready_peers.has(peer):
		_join_refused.rpc_id(peer, slot, reason)


func _on_join_refused(slot: int, reason: String) -> void:
	_wanted.erase(slot)
	join_refused.emit(slot, reason)


@rpc("authority", "call_remote", "reliable")
func _join_refused(slot: int, reason: String) -> void:
	if not is_host():
		_on_join_refused(slot, reason.left(200))


@rpc("authority", "call_remote", "reliable")
func _travel(data: Dictionary) -> void:
	if is_host():
		return
	var ticket: RegionTicket = RegionTicket.parse(data)
	if ticket != null:
		region = ticket
		items.on_region_changing()
		region_changing.emit(ticket)


@rpc("any_peer", "call_remote", "reliable")
func _region_loaded(seed_text: String) -> void:
	if is_host() and region != null and seed_text == str(region.seed_value):
		_loading.erase(multiplayer.get_remote_sender_id())


## Host: `character` (of `peer`'s player in `slot`) changed: a new revision goes back
## to the machine it belongs to.
func _character_changed_on_host(peer: int, slot: int, character: CharacterSave) -> void:
	character.revision += 1
	if peer == my_peer_id():
		_receive_character(slot, character.to_data())
	elif _ready_peers.has(peer):
		_character_updated.rpc_id(peer, slot, JSON.stringify(character.to_data()))


## A newer revision of this machine's character in `slot`.
func _receive_character(slot: int, data: Dictionary) -> void:
	var parsed: CharacterSave.Result = CharacterSave.parse(data)
	var mine: CharacterSave = _wanted.get(slot)
	if parsed.character == null or mine == null or parsed.character.id != mine.id or parsed.character.revision < mine.revision:
		return
	parsed.character.saved = mine.saved
	_wanted[slot] = parsed.character
	character_changed.emit(slot, parsed.character.copy())
	items.confirm_revision(slot, parsed.character.revision)


@rpc("authority", "call_remote", "reliable")
func _character_updated(slot: int, json: String) -> void:
	if is_host() or json.length() > MAX_CHARACTER_BYTES:
		return
	var data: Variant = SaveFormat.parse_json(json)
	if data is Dictionary:
		_receive_character(slot, data)


## Sets a remote player's hit_delay from how far behind the host their screen was when
## they gave `input`.
func _measure_lag(key: int, input: CombatInput) -> void:
	if input.view_time < 0.0:
		return
	var lag: float = float(tick) - input.view_time / TICK
	var current: float = _lag_ticks.get(key, 0.0)
	current = lag if lag > current else lerpf(current, lag, 0.02)
	_lag_ticks[key] = current
	_players[key].hit_delay = clampf(current + HIT_DELAY_MARGIN_TICKS, 0.0, MAX_HIT_DELAY_TICKS) * TICK


func _queue_input(key: int, input: CombatInput) -> void:
	_inputs[key] = input
	if input.commands.is_empty():
		return
	if not _pending_commands.has(key):
		_pending_commands[key] = []
	_pending_commands[key].append_array(input.commands)


static func _load_class(path: String) -> PlayerClassDef:
	if not path.begins_with("res://") or not ResourceLoader.exists(path):
		return null
	return load(path) as PlayerClassDef


@rpc("any_peer", "call_remote", "reliable")
func _request_join(slot: int, character_json: String) -> void:
	if not is_host() or character_json.length() > MAX_CHARACTER_BYTES:
		return
	var data: Variant = SaveFormat.parse_json(character_json)
	if data is Dictionary:
		_apply_join(multiplayer.get_remote_sender_id(), slot, data)


@rpc("any_peer", "call_remote", "reliable")
func _request_leave(slot: int) -> void:
	if is_host():
		_apply_leave(multiplayer.get_remote_sender_id(), slot)


@rpc("any_peer", "call_remote", "reliable")
func _request_change_class(slot: int, class_path: String) -> void:
	if is_host():
		_apply_change_class(multiplayer.get_remote_sender_id(), slot, class_path)


@rpc("any_peer", "call_remote", "reliable")
func _request_spend(slot: int, packed: PackedInt32Array) -> void:
	if is_host():
		_apply_spend(multiplayer.get_remote_sender_id(), slot, packed)


## The newest few inputs, oldest first: per input its view tick and its bytes.
static func _encode_inputs(recent: Array) -> PackedByteArray:
	var out: StreamPeerBuffer = StreamPeerBuffer.new()
	out.put_u8(recent.size())
	for entry: Array in recent:
		var bytes: PackedByteArray = entry[1]
		out.put_double(entry[0])
		out.put_u8(bytes.size())
		out.put_data(bytes)
	return out.data_array


## Takes the inputs ending at `newest_seq` that the host hasn't had yet, in order.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _send_inputs(slot: int, newest_seq: int, packed: PackedByteArray) -> void:
	var key: int = player_key(multiplayer.get_remote_sender_id(), slot)
	if not is_host() or not _players.has(key) or packed.is_empty():
		return
	var data: StreamPeerBuffer = StreamPeerBuffer.new()
	data.data_array = packed
	var count: int = data.get_u8()
	if count > INPUT_REDUNDANCY:
		return
	if not _input_queues.has(key):
		_input_queues[key] = []
	var queue: Array = _input_queues[key]
	for i: int in count:
		if data.get_available_bytes() < 9:
			return
		var seen_tick: float = data.get_double()
		var size: int = data.get_u8()
		if data.get_available_bytes() < size:
			return
		var bytes: PackedByteArray = data.get_data(size)[1]
		var seq: int = newest_seq - (count - 1 - i)
		if seq <= int(_input_newest.get(key, 0)):
			continue
		var input: CombatInput = CombatInput.decode_state(bytes)
		if input == null or not is_finite(seen_tick):
			return
		input.view_time = minf(seen_tick, float(tick)) * TICK
		_input_newest[key] = seq
		queue.append([seq, input])
	if queue.size() > MAX_INPUT_QUEUE:
		_input_queues[key] = queue.slice(queue.size() - INPUT_QUEUE_KEEP)


@rpc("any_peer", "call_remote", "reliable")
func _send_commands(slot: int, names: PackedStringArray) -> void:
	var key: int = player_key(multiplayer.get_remote_sender_id(), slot)
	if not is_host() or not _players.has(key) or names.size() > MAX_COMMANDS:
		return
	var known: Array[StringName] = CombatInput.known_commands()
	var input: CombatInput = CombatInput.new()
	for command_name: String in names:
		if known.has(StringName(command_name)):
			input.commands.append(StringName(command_name))
	if not _pending_commands.has(key):
		_pending_commands[key] = []
	_pending_commands[key].append_array(input.commands)


# --- Host: replication ------------------------------------------------------------------

func _on_fighter_added(fighter: Fighter) -> void:
	if not is_host():
		return
	var player: PlayerFighter = fighter as PlayerFighter
	if player != null:
		player.went_down.connect(_on_player_down)
		player.got_up.connect(_on_player_up)
	var id: int = _assign_id(fighter)
	for peer: int in _ready_peers:
		_send_spawn(peer, id)


func _on_projectile_added(projectile: Projectile) -> void:
	if not is_host():
		return
	var id: int = _assign_id(projectile)
	for peer: int in _ready_peers:
		_send_spawn(peer, id)


func _on_fighter_removed(fighter: Fighter) -> void:
	_forget(fighter.net_id)


func _on_projectile_removed(projectile: Projectile) -> void:
	_forget(projectile.net_id)


func _assign_id(node: Node3D) -> int:
	var id: int = _next_id
	_next_id += 1
	node.set(&"net_id", id)
	_register(id, node)
	return id


func _register(id: int, node: Node3D) -> void:
	_entities[id] = node
	var player: PlayerFighter = node as PlayerFighter
	if player != null:
		_players[player_key(player.owner_peer, player.player_slot)] = player
		player_added.emit(player, is_local(player))


## Drops an entity that left the world, and tells clients if this is the host.
func _forget(id: int) -> void:
	var node: Node3D = _entities.get(id)
	if node == null:
		return
	_entities.erase(id)
	_motions.erase(id)
	for sent: Dictionary in _sent.values():
		sent.erase(id)
	var player: PlayerFighter = node as PlayerFighter
	if player != null:
		var key: int = player_key(player.owner_peer, player.player_slot)
		_players.erase(key)
		_characters.erase(key)
		_inputs.erase(key)
		_input_queues.erase(key)
		_input_newest.erase(key)
		_lag_ticks.erase(key)
		_pending_commands.erase(key)
		if is_local(player):
			_history.erase(player.player_slot)
			_next_seq.erase(player.player_slot)
			_recent_sent.erase(player.player_slot)
		player_removed.emit(player)
	if is_host():
		for peer: int in _ready_peers:
			_despawn.rpc_id(peer, id)


func _send_spawn(peer: int, id: int) -> void:
	var node: Node3D = _entities[id]
	var state: StreamPeerBuffer = StreamPeerBuffer.new()
	var info: Array = []
	var kind: Kind
	if node is PlayerFighter:
		var player: PlayerFighter = node as PlayerFighter
		kind = Kind.PLAYER
		info = [player.class_def.resource_path, player.owner_peer, player.player_slot, player.player_name, player.level, player.color_index, player.xp, pack_attributes(player.attribute_points), JSON.stringify(player.equipment.to_data())]
		player.write_state(state, player.owner_peer == peer)
	elif node is EnemyFighter:
		var enemy: EnemyFighter = node as EnemyFighter
		kind = Kind.ENEMY
		info = [enemy.def.id, enemy.level]
		enemy.write_state(state)
	else:
		var projectile: Projectile = node as Projectile
		kind = Kind.PROJECTILE
		info = [projectile.effect.color, projectile.effect.radius]
		projectile.write_state(state)
	_spawn.rpc_id(peer, id, kind, info, state.data_array)


func _send_snapshots() -> void:
	var shared: Dictionary[int, PackedByteArray] = {}
	for id: int in _entities:
		shared[id] = _encode_entity(_entities[id], false)
	for peer: int in _ready_peers:
		var size: int = 0
		for part: PackedByteArray in _encode_snapshot(peer, shared):
			_snapshot.rpc_id(peer, part)
			size += part.size()
		last_snapshot_size[peer] = size


func _encode_entity(node: Node3D, for_owner: bool) -> PackedByteArray:
	var state: StreamPeerBuffer = StreamPeerBuffer.new()
	if node is Fighter:
		(node as Fighter).write_state(state, for_owner)
	else:
		(node as Projectile).write_state(state)
	return state.data_array


## What `peer` needs of the current state, as one or more messages: each is the tick,
## an entity count, then per entity its id, state size and state. `shared` is every
## entity's state as anyone but its owner sees it.
func _encode_snapshot(peer: int, shared: Dictionary[int, PackedByteArray]) -> Array[PackedByteArray]:
	if not _sent.has(peer):
		_sent[peer] = {}
	var sent: Dictionary = _sent[peer]
	var parts: Array[PackedByteArray] = []
	var body: StreamPeerBuffer = StreamPeerBuffer.new()
	var count: int = 0
	for id: int in _entities:
		var node: Node3D = _entities[id]
		var player: PlayerFighter = node as PlayerFighter
		var state: PackedByteArray = shared[id]
		if player != null and player.owner_peer == peer:
			state = _encode_entity(player, true)
		var last: Array = sent.get(id, [])
		if not last.is_empty() and last[0] == state:
			if int(last[1]) >= 2 and tick - int(last[2]) < REFRESH_TICKS:
				continue
			last[1] = int(last[1]) + 1
			last[2] = tick
		else:
			sent[id] = [state, 1, tick]
		if count > 0 and body.get_size() + 6 + state.size() > SNAPSHOT_BUDGET:
			parts.append(_snapshot_part(count, body))
			body.clear()
			count = 0
		body.put_u32(id)
		body.put_u16(state.size())
		body.put_data(state)
		count += 1
	# Always at least the tick: it drives the client's clock.
	if count > 0 or parts.is_empty():
		parts.append(_snapshot_part(count, body))
	return parts


func _snapshot_part(count: int, body: StreamPeerBuffer) -> PackedByteArray:
	var out: StreamPeerBuffer = StreamPeerBuffer.new()
	out.put_u32(tick)
	out.put_u16(count)
	out.put_data(body.data_array)
	return out.data_array


func _on_world_hit(result: HitResult) -> void:
	if not is_host():
		return
	hit_landed.emit(result)
	if _ready_peers.is_empty() or result.target.net_id == 0:
		return
	var flags: int = (1 if result.blocked else 0) | (2 if result.parried else 0) \
			| (4 if result.killed else 0) | (8 if result.periodic else 0) | (mini(result.crit_tier, 3) << 4)
	for peer: int in _ready_peers:
		_hit.rpc_id(peer, result.target.net_id, result.damage, flags)


func _on_world_exploded(center: Vector3, radius: float) -> void:
	if not is_host():
		return
	exploded.emit(center, radius)
	for peer: int in _ready_peers:
		_exploded.rpc_id(peer, center, radius)


@rpc("any_peer", "call_remote", "reliable")
func _hello() -> void:
	if not is_host():
		return
	var peer: int = multiplayer.get_remote_sender_id()
	_ready_peers[peer] = true
	_welcome.rpc_id(peer, tick, region.to_data() if region != null else {})
	for id: int in _entities:
		_send_spawn(peer, id)
	items.on_peer_ready(peer)


func _on_peer_disconnected(peer: int) -> void:
	if not is_host():
		return
	_ready_peers.erase(peer)
	_loading.erase(peer)
	_sent.erase(peer)
	last_snapshot_size.erase(peer)
	items.on_peer_lost(peer)
	for key: int in _players.keys():
		var player: PlayerFighter = _players.get(key)
		if player != null and player.owner_peer == peer:
			_remove_player(key, player)


# --- Client: replicas -------------------------------------------------------------------

func _on_connected_to_server() -> void:
	_server_ready = true
	_hello.rpc_id(1)
	for slot: int in _wanted:
		_request_join.rpc_id(1, slot, JSON.stringify(_wanted[slot].to_data()))


func _on_server_disconnected() -> void:
	_server_ready = false
	items.clear_visible()
	for id: int in _entities.keys():
		_remove_replica(id)
	_render_tick = -1.0


@rpc("authority", "call_remote", "reliable")
func _welcome(host_tick: int, region_data: Dictionary) -> void:
	tick = host_tick
	_render_tick = float(host_tick) - INTERPOLATION_TICKS
	var ticket: RegionTicket = RegionTicket.parse(region_data)
	if ticket != null and not ticket.same_region(region):
		region = ticket
		items.on_region_changing()
		region_changing.emit(ticket)


@rpc("authority", "call_remote", "reliable")
func _spawn(id: int, kind: int, info: Array, state_bytes: PackedByteArray) -> void:
	if is_host() or _entities.has(id):
		return
	var state: StreamPeerBuffer = StreamPeerBuffer.new()
	state.data_array = state_bytes
	var node: Node3D = null
	match kind:
		Kind.PLAYER:
			var def: PlayerClassDef = _load_class(info[0])
			if def == null:
				return
			if info.size() < 9 or not info[3] is String or not info[4] is int or not info[5] is int or not info[6] is int or not info[7] is PackedInt32Array or not info[8] is String:
				return
			var player: PlayerFighter = PlayerFighter.new()
			player.owner_peer = info[1]
			player.set_progress(info[4], info[6], unpack_attributes(info[7]))
			var worn: Equipment = Equipment.parse(SaveFormat.parse_json(info[8])) if (info[8] as String).length() <= 65536 else null
			if worn != null:
				player.set_equipment(worn)
			player.setup(def, info[2])
			player.player_name = (info[3] as String).left(CharacterSave.NAME_MAX)
			player.color_index = info[5]
			node = player
		Kind.ENEMY:
			var enemy_def: EnemyDef = EnemyDef.load_id(info[0]) if info[0] is String and JsonCheck.is_snake_case(info[0]) else null
			if enemy_def == null:
				return
			var enemy: EnemyFighter = EnemyFighter.new()
			var enemy_level: int = info[1] if info.size() > 1 and info[1] is int else 1
			enemy.setup(enemy_def, RandomNumberGenerator.new(), enemy_level)
			node = enemy
		Kind.PROJECTILE:
			var projectile: Projectile = Projectile.new()
			projectile.net_id = id
			projectile.setup_visual(info[0], info[1])
			var at: Vector3 = Projectile.read_position(state)
			_motions[id] = ReplicaMotion.new()
			_motions[id].push(tick, at, Vector3.FORWARD)
			world.add_projectile(projectile, at)
			_register(id, projectile)
			return
		_:
			return
	var fighter: Fighter = node as Fighter
	fighter.net_id = id
	var own: PlayerFighter = fighter as PlayerFighter
	if own != null and own.owner_peer == my_peer_id():
		own.make_predicted()
		_history[own.player_slot] = []
	else:
		fighter.make_replica()
	world.add_fighter(fighter, Vector3.ZERO)
	fighter.read_state(state)
	fighter.position = fighter.net_position
	fighter.facing = fighter.net_facing
	fighter.velocity = fighter.net_velocity
	if own == null or not own.predicted:
		_motions[id] = ReplicaMotion.new()
		_motions[id].push(tick, fighter.net_position, fighter.net_facing)
	_register(id, fighter)


@rpc("authority", "call_remote", "reliable")
func _despawn(id: int) -> void:
	if not is_host():
		_remove_replica(id)


func _remove_replica(id: int) -> void:
	var node: Node3D = _entities.get(id)
	if node is Fighter:
		world.remove_fighter(node as Fighter)
	elif node is Projectile:
		world.remove_projectile(node as Projectile)


@rpc("authority", "call_remote", "unreliable_ordered")
func _snapshot(bytes: PackedByteArray) -> void:
	if is_host() or bytes.size() < 6:
		return
	var data: StreamPeerBuffer = StreamPeerBuffer.new()
	data.data_array = bytes
	var snapshot_tick: int = data.get_u32()
	if snapshot_tick < tick and _render_tick >= 0.0:
		return  # Older than one already applied. (Parts of one snapshot share a tick.)
	tick = snapshot_tick
	world.time = tick * TICK
	if _render_tick < 0.0:
		_render_tick = float(tick) - INTERPOLATION_TICKS
	var count: int = data.get_u16()
	var state: StreamPeerBuffer = StreamPeerBuffer.new()
	for i: int in count:
		if data.get_available_bytes() < 6:
			return
		var id: int = data.get_u32()
		var size: int = data.get_u16()
		if data.get_available_bytes() < size:
			return
		var chunk: Array = data.get_data(size)
		var node: Node3D = _entities.get(id)
		if node == null:
			continue  # Its spawn hasn't arrived yet.
		state.data_array = chunk[1]
		var own: PlayerFighter = node as PlayerFighter
		if own != null and own.predicted:
			own.read_state(state)
			_reconcile(own)
			continue
		var motion: ReplicaMotion = _motions.get(id)
		if motion == null:
			continue
		if node is Fighter:
			var fighter: Fighter = node as Fighter
			fighter.read_state(state)
			motion.hold_until(tick - SNAPSHOT_EVERY)
			motion.push(tick, fighter.net_position, fighter.net_facing)
		else:
			motion.hold_until(tick - SNAPSHOT_EVERY)
			motion.push(tick, Projectile.read_position(state), Vector3.FORWARD)


## Rewinds a predicted character to the host's state in the newest snapshot, then
## replays the inputs the host hadn't applied yet.
func _reconcile(player: PlayerFighter) -> void:
	var predicted_at: Vector3 = player.position
	var drawn_at: Vector3 = predicted_at + player.render_offset
	var history: Array = _history.get(player.player_slot, [])
	while not history.is_empty() and int(history[0][0]) <= player.input_ack:
		history.pop_front()
	player.position = player.net_position
	player.velocity = player.net_velocity
	player.facing = player.net_facing
	for entry: Array in history:
		player.predict_step(entry[1], TICK)
	last_correction = predicted_at.distance_to(player.position)
	var offset: Vector3 = drawn_at - player.position
	offset.y = 0.0
	player.render_offset = offset if offset.length() < SNAP_DISTANCE else Vector3.ZERO


@rpc("authority", "call_remote", "reliable")
func _class_changed(id: int, class_path: String) -> void:
	var player: PlayerFighter = _entities.get(id) as PlayerFighter
	var def: PlayerClassDef = _load_class(class_path)
	if is_host() or player == null or def == null:
		return
	player.apply_class(def)
	fighter_changed.emit(player)


@rpc("authority", "call_remote", "reliable")
func _progress_changed(id: int, level: int, xp: int, packed: PackedInt32Array, levels_gained: int) -> void:
	var player: PlayerFighter = _entities.get(id) as PlayerFighter
	if is_host() or player == null or level < 1 or xp < 0:
		return
	player.set_progress(level, xp, unpack_attributes(packed))
	progress_changed.emit(player, maxi(levels_gained, 0))


@rpc("authority", "call_remote", "reliable")
func _hit(target_id: int, damage: float, flags: int) -> void:
	var target: Fighter = _entities.get(target_id) as Fighter
	if is_host() or target == null:
		return
	var result: HitResult = HitResult.new()
	result.target = target
	result.damage = damage
	result.blocked = (flags & 1) != 0
	result.parried = (flags & 2) != 0
	result.killed = (flags & 4) != 0
	result.periodic = (flags & 8) != 0
	result.crit_tier = (flags >> 4) & 3
	hit_landed.emit(result)


@rpc("authority", "call_remote", "reliable")
func _exploded(center: Vector3, radius: float) -> void:
	if not is_host():
		exploded.emit(center, radius)
