class_name SessionItems
extends Node
## Loot and inventory in a session (E11, Q33, Q38): a child of the GameSession, named
## "Items" on every machine so its RPCs find it. The host owns every item: drops,
## pickups, equipping, affixes and dropping things on purpose are commands it checks
## and applies to the host's copy of the character, which goes home as a new revision
## (GameSession.commit_character). Presentation listens to the signals here and never
## changes anything.
##
## Drops (Q33): when an enemy dies, the host rolls a drop for every player who isn't
## dead (the downed get theirs) from that player's own two streams, items and gold
## (DropRoll), seeded from the world seed, the region and the character, so each
## player's drops replay. Drop bonuses (drop rarity, gold find) are summed across the
## party for everyone; `world_bonuses` count once. A player's drop is sent only to the
## machine they play on. Their gold is collected by walking over it; an item is picked
## up with Interact (pick_up()). A drop made on purpose (drop_item(), drop_gold()) goes
## to every machine and anyone may pick it up.
##
## Failing toward duplication (CLAUDE.md): the host gives a remote player an item (a
## pickup) the moment it changes their character, but keeps the grant until their
## machine confirms the revision. If that machine is lost first, a public drop comes
## back to the ground where it was (this region visit only), and the grant is given
## again if the character rejoins this session with an older revision. Either may
## duplicate the item; neither deletes it. Dropping on purpose fails the same way: a
## character that never heard it lost the item still has it, and the drop exists.
##
## Equipping, unequipping and applying affixes work only in safe areas (Q32): where
## the player stands. Dropping items works anywhere.

## A drop became visible on this machine, or went away.
signal drop_added(drop: GroundDrop)
signal drop_removed(drop: GroundDrop)
## A player's equipment changed (on every machine): show it (E10's hook).
signal gear_changed(fighter: PlayerFighter)

## How near an item must be to pick it up, and what the host allows past that for lag.
const PICKUP_REACH: float = 1.8
const REACH_SLACK: float = 1.0
## Gold from enemies is collected within this distance.
const GOLD_REACH: float = 1.1
## Drops scatter up to this far from where the enemy fell.
const SCATTER: float = 1.4
const REFUSED_NOT_SAFE: String = "Gear can only be changed in a town or checkpoint room"

var session: GameSession
## Host: drop bonuses from the world (an NPC service: Stat.DROP_RARITY, Stat.GOLD_FIND),
## counted once for the whole party (Q33).
var world_bonuses: StatSheet = StatSheet.new()
var catalog: ItemCatalog = null

## Drops this machine shows (its own players' and anyone's), by id.
var _visible: Dictionary[int, GroundDrop] = {}
# Host only.
var _drops: Dictionary[int, GroundDrop] = {}
var _next_drop: int = 1
## Counts region visits, so restored drops stay in the visit they belong to.
var _visit: int = 0
## Character id -> [item stream, gold stream] for this region visit.
var _streams: Dictionary[String, Array] = {}
## Character id -> Grants its machine hasn't confirmed yet.
var _unconfirmed: Dictionary[String, Array] = {}
## Character id -> Grants to give again if it rejoins with an older revision.
var _regrant: Dictionary[String, Array] = {}


## Something the host gave a remote character: what, and in which revision.
class Grant:
	var revision: int = 0
	var item: Item = null
	var gold: int = 0
	## The drop it came from, to restore if the machine is lost first.
	var drop: GroundDrop = null


func _init() -> void:
	name = "Items"


func _ready() -> void:
	if catalog == null:
		catalog = ItemCatalog.shared()


## Drops this machine shows.
func visible_drops() -> Array[GroundDrop]:
	var out: Array[GroundDrop] = []
	out.assign(_visible.values())
	return out


func visible_drop(id: int) -> GroundDrop:
	return _visible.get(id)


## The nearest drop the local player in `slot` could pick up with Interact now, or null.
func pickup_near(slot: int) -> GroundDrop:
	var fighter: PlayerFighter = session.local_player(slot)
	if fighter == null or fighter.dead or fighter.downed:
		return null
	var best: GroundDrop = null
	var best_distance: float = PICKUP_REACH
	for drop: GroundDrop in _visible.values():
		if not drop.is_public() and drop.owner_slot != slot:
			continue
		var distance: float = _flat_distance(fighter.global_position, drop.position)
		if distance <= best_distance:
			best = drop
			best_distance = distance
	return best


# --- Commands -------------------------------------------------------------------------------

## The local player in `slot` picks up drop `drop_id`.
func pick_up(slot: int, drop_id: int) -> void:
	if session.is_host():
		_apply_pick_up(session.my_peer_id(), slot, drop_id)
	elif session.connected_to_host():
		_request_pick_up.rpc_id(GameSession.HOST_PEER, slot, drop_id)


## Puts the inventory item with this seed on the ground, for anyone to take (Q33).
func drop_item(slot: int, item_seed: int) -> void:
	if session.is_host():
		_apply_drop_item(session.my_peer_id(), slot, item_seed)
	elif session.connected_to_host():
		_request_drop_item.rpc_id(GameSession.HOST_PEER, slot, item_seed)


## Puts `amount` gold on the ground, for anyone to take.
func drop_gold(slot: int, amount: int) -> void:
	if session.is_host():
		_apply_drop_gold(session.my_peer_id(), slot, amount)
	elif session.connected_to_host():
		_request_drop_gold.rpc_id(GameSession.HOST_PEER, slot, amount)


## Equips the inventory item with this seed: in its own slot, or for a light weapon in
## the offhand if `offhand` (Q32's hand switch). Safe areas only.
func equip(slot: int, item_seed: int, offhand: bool = false) -> void:
	if session.is_host():
		_apply_equip(session.my_peer_id(), slot, item_seed, offhand)
	elif session.connected_to_host():
		_request_equip.rpc_id(GameSession.HOST_PEER, slot, item_seed, offhand)


## Returns what's in `gear_slot` to the inventory. Safe areas only.
func unequip(slot: int, gear_slot: StringName) -> void:
	if session.is_host():
		_apply_unequip(session.my_peer_id(), slot, String(gear_slot))
	elif session.connected_to_host():
		_request_unequip.rpc_id(GameSession.HOST_PEER, slot, String(gear_slot))


## Applies the affix with seed `affix_seed` (in the inventory) to the item with seed
## `target_seed` (carried or worn). Safe areas only (Q38).
func apply_affix(slot: int, affix_seed: int, target_seed: int) -> void:
	if session.is_host():
		_apply_affix(session.my_peer_id(), slot, affix_seed, target_seed)
	elif session.connected_to_host():
		_request_apply_affix.rpc_id(GameSession.HOST_PEER, slot, affix_seed, target_seed)


# --- Session hooks (GameSession calls these) -------------------------------------------------

## Host, once a tick: players collect their own gold from enemies by walking over it.
func step() -> void:
	if _drops.is_empty():
		return
	for fighter: PlayerFighter in session.players():
		if fighter.dead or fighter.downed:
			continue
		var character: CharacterSave = session.character_of(fighter)
		if character == null:
			continue
		for drop: GroundDrop in _drops.values():
			if drop.item == null and not drop.dropped_by_player and drop.owner_id == character.id \
					and _flat_distance(fighter.global_position, drop.position) <= GOLD_REACH:
				_collect(fighter, character, drop)


## Host: an enemy died; every player who isn't dead gets their own drop (Q33).
func on_enemy_died(enemy: EnemyFighter) -> void:
	var loot: EnemyLoot = enemy.def.loot
	if loot == null or (loot.drop_chance <= 0.0 and loot.gold_max <= 0):
		return
	var rarity_bonus: float = world_bonuses.bonus(Stat.DROP_RARITY)
	var gold_bonus: float = world_bonuses.bonus(Stat.GOLD_FIND)
	for player: PlayerFighter in session.players():
		var sheet: StatSheet = player.current_stats()
		rarity_bonus += sheet.bonus(Stat.DROP_RARITY)
		gold_bonus += sheet.bonus(Stat.GOLD_FIND)
	for player: PlayerFighter in session.players():
		var character: CharacterSave = session.character_of(player)
		if player.dead or character == null:
			continue
		var streams: Array = _streams_for(character.id)
		var rolled: DropRoll.Drop = DropRoll.roll(loot, catalog, streams[0], streams[1], rarity_bonus, gold_bonus)
		if not rolled.item_id.is_empty():
			_add_drop(_personal(player, character, enemy.global_position, Item.make(rolled.item_id, rolled.item_seed), 0))
		if rolled.gold > 0:
			_add_drop(_personal(player, character, enemy.global_position, null, rolled.gold))


## Host: `fighter` (playing `character`, as it arrived) joined. Gives back anything a
## lost connection kept from them, and shows them their drops still on the ground.
func on_player_joined(fighter: PlayerFighter, character: CharacterSave) -> void:
	var owed: Array = _regrant.get(character.id, [])
	_regrant.erase(character.id)
	var given: Array[Grant] = []
	for grant: Grant in owed:
		if grant.revision <= character.revision:
			continue  # Their save has it.
		if grant.item != null:
			character.inventory.append(grant.item.copy())
		character.gold += grant.gold
		if grant.drop != null and _drops.has(grant.drop.id):
			_remove_drop(grant.drop)  # Restored, and nobody took it: back to them instead.
		given.append(grant)
	if not given.is_empty():
		session.commit_character(fighter)
		for grant: Grant in given:
			_remember_grant(fighter, character, grant.item, grant.gold, null)
	for drop: GroundDrop in _drops.values():
		if drop.owner_id == character.id:
			drop.owner_slot = fighter.player_slot
			_show_to(fighter.owner_peer, drop)


## Host: `peer`'s machine is gone (before its players are removed). What it never
## confirmed comes back: public drops to the ground, and grants when it rejoins.
func on_peer_lost(peer: int) -> void:
	for fighter: PlayerFighter in session.players():
		if fighter.owner_peer != peer:
			continue
		var character: CharacterSave = session.character_of(fighter)
		if character == null or not _unconfirmed.has(character.id):
			continue
		var grants: Array = _unconfirmed[character.id]
		_unconfirmed.erase(character.id)
		if not _regrant.has(character.id):
			_regrant[character.id] = []
		_regrant[character.id].append_array(grants)
		for grant: Grant in grants:
			var drop: GroundDrop = grant.drop
			if drop != null and drop.visit == _visit and drop.is_public() and not _drops.has(drop.id):
				_add_drop(drop)


## Host: `peer`'s machine has the revision `revision` of its character in `slot`.
func on_confirmed(peer: int, slot: int, revision: int) -> void:
	var fighter: PlayerFighter = session.player_at(peer, slot)
	var character: CharacterSave = session.character_of(fighter) if fighter != null else null
	if character == null or not _unconfirmed.has(character.id):
		return
	var waiting: Array = _unconfirmed[character.id]
	for grant: Grant in waiting.duplicate():
		if grant.revision <= revision:
			waiting.erase(grant)
	if waiting.is_empty():
		_unconfirmed.erase(character.id)


## A client accepted a new revision of its character in `slot`: tell the host.
func confirm_revision(slot: int, revision: int) -> void:
	if not session.is_host() and session.connected_to_host():
		_confirm.rpc_id(GameSession.HOST_PEER, slot, revision)


## Host: a machine said hello; it sees every public drop.
func on_peer_ready(peer: int) -> void:
	for drop: GroundDrop in _drops.values():
		if drop.is_public():
			_show_to(peer, drop)


## The session is moving to another region: every drop stays behind (host), and this
## machine stops showing them.
func on_region_changing() -> void:
	if session.is_host():
		_visit += 1
		_drops.clear()
		_streams.clear()
	clear_visible()


func clear_visible() -> void:
	var gone: Array[GroundDrop] = visible_drops()
	_visible.clear()
	for drop: GroundDrop in gone:
		drop_removed.emit(drop)


## Host: tells every machine `fighter` wears `fighter.equipment` now.
func announce_gear(fighter: PlayerFighter) -> void:
	gear_changed.emit(fighter)
	var data: Dictionary = fighter.equipment.to_data()
	for peer: int in session.ready_peer_ids():
		_gear_shown.rpc_id(peer, fighter.net_id, JSON.stringify(data))


# --- Host: applying commands -------------------------------------------------------------

func _apply_pick_up(peer: int, slot: int, drop_id: int) -> void:
	var fighter: PlayerFighter = session.player_at(peer, slot)
	var character: CharacterSave = session.character_of(fighter) if fighter != null else null
	var drop: GroundDrop = _drops.get(drop_id)
	if character == null or drop == null or fighter.dead or fighter.downed:
		return
	if not drop.is_public() and drop.owner_id != character.id:
		return  # Another player's (Q33).
	if _flat_distance(fighter.global_position, drop.position) > PICKUP_REACH + REACH_SLACK:
		return
	_collect(fighter, character, drop)


func _collect(fighter: PlayerFighter, character: CharacterSave, drop: GroundDrop) -> void:
	_remove_drop(drop)
	if drop.item != null:
		character.inventory.append(drop.item.copy())
	character.gold += drop.gold
	session.commit_character(fighter)
	_remember_grant(fighter, character, drop.item, drop.gold, drop)
	session.tell(fighter.owner_peer, "%s picked up %s" % [_who(fighter), drop.describe(catalog)])


func _apply_drop_item(peer: int, slot: int, item_seed: int) -> void:
	var fighter: PlayerFighter = session.player_at(peer, slot)
	var character: CharacterSave = session.character_of(fighter) if fighter != null else null
	if character == null or fighter.dead:
		return
	var item: Item = character.take_from_inventory(item_seed)
	if item == null:
		return
	_add_drop(_public(fighter, item, 0))
	session.commit_character(fighter)


func _apply_drop_gold(peer: int, slot: int, amount: int) -> void:
	var fighter: PlayerFighter = session.player_at(peer, slot)
	var character: CharacterSave = session.character_of(fighter) if fighter != null else null
	if character == null or fighter.dead or amount <= 0 or amount > character.gold:
		return
	character.gold -= amount
	_add_drop(_public(fighter, null, amount))
	session.commit_character(fighter)


func _apply_equip(peer: int, slot: int, item_seed: int, offhand: bool) -> void:
	var fighter: PlayerFighter = session.player_at(peer, slot)
	var character: CharacterSave = session.character_of(fighter) if fighter != null else null
	var item: Item = character.inventory_item(item_seed) if character != null else null
	if item == null:
		return
	if not _gear_allowed(fighter):
		session.tell(peer, REFUSED_NOT_SAFE)
		return
	var gear_slot: StringName = Equipment.slot_for(item.def(catalog), catalog, offhand)
	var refusal: String = character.equipment.equip_refusal(item, gear_slot, catalog, character.level)
	if not refusal.is_empty():
		session.tell(peer, refusal)
		return
	character.take_from_inventory(item_seed)
	character.inventory.append_array(character.equipment.equip(item, gear_slot, catalog))
	_gear_changed_on_host(fighter, character)


func _apply_unequip(peer: int, slot: int, gear_slot: String) -> void:
	var fighter: PlayerFighter = session.player_at(peer, slot)
	var character: CharacterSave = session.character_of(fighter) if fighter != null else null
	if character == null or character.equipment.item_in(StringName(gear_slot)) == null:
		return
	if not _gear_allowed(fighter):
		session.tell(peer, REFUSED_NOT_SAFE)
		return
	character.inventory.append_array(character.equipment.unequip(StringName(gear_slot), catalog))
	_gear_changed_on_host(fighter, character)


func _apply_affix(peer: int, slot: int, affix_seed: int, target_seed: int) -> void:
	var fighter: PlayerFighter = session.player_at(peer, slot)
	var character: CharacterSave = session.character_of(fighter) if fighter != null else null
	var affix_item: Item = character.inventory_item(affix_seed) if character != null else null
	if affix_item == null or affix_seed == target_seed:
		return
	var worn: StringName = character.equipment.find(target_seed)
	var target: Item = character.equipment.item_in(worn) if worn != &"" else character.inventory_item(target_seed)
	if target == null:
		return
	if not _gear_allowed(fighter):
		session.tell(peer, "Affixes can only be applied in a town or checkpoint room")
		return
	var affix: ItemDef = affix_item.def(catalog)
	var refusal: String = target.affix_refusal(affix, catalog)
	if refusal.is_empty() and affix.level > character.level:
		refusal = "%s needs level %d" % [affix.display_name, affix.level]
	if not refusal.is_empty():
		session.tell(peer, refusal)
		return
	target.apply_affix(affix, catalog)
	character.take_from_inventory(affix_seed)
	if worn != &"":
		_gear_changed_on_host(fighter, character)
	else:
		session.commit_character(fighter)


func _gear_changed_on_host(fighter: PlayerFighter, character: CharacterSave) -> void:
	fighter.set_equipment(character.equipment)
	announce_gear(fighter)
	session.commit_character(fighter)


## Where `fighter` stands is a town or checkpoint room (Q32); anywhere without a map.
func _gear_allowed(fighter: PlayerFighter) -> bool:
	var map: RegionMap = session.world.terrain if session.world != null else null
	return map == null or map.is_safe(fighter.global_position)


func _remember_grant(fighter: PlayerFighter, character: CharacterSave, item: Item, gold: int, drop: GroundDrop) -> void:
	if fighter.owner_peer == session.my_peer_id():
		return  # This machine's own: nothing in between to lose it.
	var grant: Grant = Grant.new()
	grant.revision = character.revision
	grant.item = item.copy() if item != null else null
	grant.gold = gold
	grant.drop = drop
	if not _unconfirmed.has(character.id):
		_unconfirmed[character.id] = []
	_unconfirmed[character.id].append(grant)


func _streams_for(character_id: String) -> Array:
	if not _streams.has(character_id):
		var region_seed: int = session.region.seed_value if session.region != null else 0
		var base: int = Seeds.derive(Seeds.derive(session.world.world_seed, region_seed), _visit)
		_streams[character_id] = [
			Seeds.make_rng(Seeds.derive_named(base, "loot.items." + character_id)),
			Seeds.make_rng(Seeds.derive_named(base, "loot.gold." + character_id)),
		]
	return _streams[character_id]


func _personal(player: PlayerFighter, character: CharacterSave, at: Vector3, item: Item, gold: int) -> GroundDrop:
	var drop: GroundDrop = _new_drop(at, SCATTER)
	drop.item = item
	drop.gold = gold
	drop.owner_id = character.id
	drop.owner_slot = player.player_slot
	return drop


func _public(player: PlayerFighter, item: Item, gold: int) -> GroundDrop:
	var drop: GroundDrop = _new_drop(player.global_position, 0.8)
	drop.item = item
	drop.gold = gold
	drop.dropped_by_player = true
	return drop


## A new drop near `at`, scattered by its id (the same in every run).
func _new_drop(at: Vector3, spread: float) -> GroundDrop:
	var drop: GroundDrop = GroundDrop.new()
	drop.id = _next_drop
	_next_drop += 1
	drop.visit = _visit
	var mixed: int = Seeds.mix(session.world.world_seed, drop.id)
	var angle: float = float(mixed & 0xffff) / 65536.0 * TAU
	var distance: float = (0.35 + 0.65 * float((mixed >> 16) & 0xffff) / 65536.0) * spread
	var place: Vector3 = at + Vector3(sin(angle), 0.0, cos(angle)) * distance
	place.y = session.world.ground_at(place.x, place.z)
	drop.position = place
	return drop


func _add_drop(drop: GroundDrop) -> void:
	_drops[drop.id] = drop
	if drop.is_public():
		_show_to(session.my_peer_id(), drop)
		for peer: int in session.ready_peer_ids():
			_show_to(peer, drop)
		return
	var owner_player: PlayerFighter = _player_of(drop.owner_id)
	if owner_player != null:
		_show_to(owner_player.owner_peer, drop)


func _remove_drop(drop: GroundDrop) -> void:
	_drops.erase(drop.id)
	_hide(drop.id)
	for peer: int in session.ready_peer_ids():
		_drop_hidden.rpc_id(peer, drop.id)


func _show_to(peer: int, drop: GroundDrop) -> void:
	if peer == session.my_peer_id():
		_show(drop)
	elif session.ready_peer_ids().has(peer):
		var item_json: String = JSON.stringify(drop.item.to_data()) if drop.item != null else ""
		_drop_shown.rpc_id(peer, drop.id, drop.owner_slot if not drop.is_public() else -1, drop.position, item_json, drop.gold, drop.dropped_by_player)


func _show(drop: GroundDrop) -> void:
	var shown: GroundDrop = _visible.get(drop.id)
	if shown != null:
		_visible.erase(drop.id)
		drop_removed.emit(shown)
	_visible[drop.id] = drop
	drop_added.emit(drop)


func _hide(drop_id: int) -> void:
	var drop: GroundDrop = _visible.get(drop_id)
	if drop != null:
		_visible.erase(drop_id)
		drop_removed.emit(drop)


func _player_of(character_id: String) -> PlayerFighter:
	for fighter: PlayerFighter in session.players():
		var character: CharacterSave = session.character_of(fighter)
		if character != null and character.id == character_id:
			return fighter
	return null


static func _who(fighter: PlayerFighter) -> String:
	return fighter.player_name if not fighter.player_name.is_empty() else fighter.class_def.display_name


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- RPCs ------------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _request_pick_up(slot: int, drop_id: int) -> void:
	if session.is_host():
		_apply_pick_up(multiplayer.get_remote_sender_id(), slot, drop_id)


@rpc("any_peer", "call_remote", "reliable")
func _request_drop_item(slot: int, item_seed: int) -> void:
	if session.is_host():
		_apply_drop_item(multiplayer.get_remote_sender_id(), slot, item_seed)


@rpc("any_peer", "call_remote", "reliable")
func _request_drop_gold(slot: int, amount: int) -> void:
	if session.is_host():
		_apply_drop_gold(multiplayer.get_remote_sender_id(), slot, amount)


@rpc("any_peer", "call_remote", "reliable")
func _request_equip(slot: int, item_seed: int, offhand: bool) -> void:
	if session.is_host():
		_apply_equip(multiplayer.get_remote_sender_id(), slot, item_seed, offhand)


@rpc("any_peer", "call_remote", "reliable")
func _request_unequip(slot: int, gear_slot: String) -> void:
	if session.is_host() and JsonCheck.is_snake_case(gear_slot):
		_apply_unequip(multiplayer.get_remote_sender_id(), slot, gear_slot)


@rpc("any_peer", "call_remote", "reliable")
func _request_apply_affix(slot: int, affix_seed: int, target_seed: int) -> void:
	if session.is_host():
		_apply_affix(multiplayer.get_remote_sender_id(), slot, affix_seed, target_seed)


@rpc("any_peer", "call_remote", "reliable")
func _confirm(slot: int, revision: int) -> void:
	if session.is_host():
		on_confirmed(multiplayer.get_remote_sender_id(), slot, revision)


@rpc("authority", "call_remote", "reliable")
func _drop_shown(id: int, owner_slot: int, at: Vector3, item_json: String, gold: int, by_player: bool) -> void:
	if session.is_host() or item_json.length() > 4096:
		return
	var drop: GroundDrop = GroundDrop.new()
	drop.id = id
	drop.owner_slot = clampi(owner_slot, -1, GameSession.SLOTS_PER_PEER - 1)
	drop.position = at
	drop.gold = maxi(gold, 0)
	drop.dropped_by_player = by_player
	if not item_json.is_empty():
		drop.item = Item.parse(SaveFormat.parse_json(item_json))
		if drop.item == null:
			return
	_show(drop)


@rpc("authority", "call_remote", "reliable")
func _drop_hidden(id: int) -> void:
	if not session.is_host():
		_hide(id)


@rpc("authority", "call_remote", "reliable")
func _gear_shown(net_id: int, json: String) -> void:
	var fighter: PlayerFighter = session.entity(net_id) as PlayerFighter
	if session.is_host() or fighter == null or json.length() > 65536:
		return
	var worn: Equipment = Equipment.parse(SaveFormat.parse_json(json))
	if worn != null:
		fighter.set_equipment(worn)
		gear_changed.emit(fighter)
