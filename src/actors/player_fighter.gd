class_name PlayerFighter
extends Fighter
## A player's character, driven by one CombatInput per tick. Its test class is a flat
## PlayerClassDef (stats, weapons, skills and items in one), so the real item and class
## systems can replace it without changes here (docs/systems/combat.md, Technical).
##
## Rules from the D1 brief: holding a weapon button repeats its action, skipping the
## wind-up after the first; tapping pays the wind-up every time. Recovery delays every
## other action, so presses made during it wait in a short buffer. Blocking stops
## attacks and skills. The character faces where it moves unless the right stick (or the
## mouse, while acting) aims, or aim lock holds its aim. Stick aim, locked or not, gets
## AimAssist; the mouse is precise enough without it.
##
## At 0 HP a player goes down (Q39, DownRules): they can't move or act, enemies mostly
## lose interest, and a death bar drains, faster while they're being hit. A teammate
## who holds Interact beside them fills a revive bar (several add up) and stops the
## death bar meanwhile; a full revive bar gets them up with a little HP. An empty death
## bar kills them: `dead`, and `died` is emitted. Bringing the dead back is the
## session's (GameSession).

## Went down at 0 HP (host only, from the simulation).
signal went_down(fighter: PlayerFighter)
## Got up from being down, revived by teammates (host only).
signal got_up(fighter: PlayerFighter)
## Its gear changed (set_equipment): presentation shows it on the body (E10).
signal equipment_changed(fighter: PlayerFighter)

## Metres per second for the average character.
const BASE_MOVE_SPEED: float = 6.0
## How long a press waits for the character to be free.
const COMMAND_BUFFER_TIME: float = 0.4
const PRIMARY_BUTTON: StringName = &"primary"
const SECONDARY_BUTTON: StringName = &"secondary"

var class_def: PlayerClassDef
## The machine this player plays on (its MultiplayerAPI peer id) and its local slot
## there: together they identify the player (docs/systems/multiplayer.md).
var owner_peer: int = 1
var player_slot: int = 0
## Who plays it, for the HUD (Q31): the character's name and the player colour the
## host gave it (PlayerColors).
var player_name: String = ""
var color_index: int = 0
## Its character's progression (E17, Q40), mirrored from the host's CharacterSave:
## the level, XP into it, and the attribute points spent ({attribute: points}). Set
## them with set_progress(); max HP and the attribute bonuses follow from them.
var level: int = 1
var xp: int = 0
var attribute_points: Dictionary[StringName, int] = {}
## The gear it wears (E11, Q38), mirrored on every machine from the host's
## CharacterSave: set it with set_equipment(). Stats, armour and `weapon` follow from it.
var equipment: Equipment = Equipment.new()
## The mainhand weapon's numbers (GearStats), or null: they scale the class's weapon
## actions (a placeholder until weapon classes give their own moves).
var weapon: GearStats.WeaponProfile = null
var weapon_set_index: int = 0
var spawn_point: Vector3 = Vector3.ZERO
var item_uses: Array[int] = []
## Down at 0 HP, waiting for a revive or death (Q39). Not `dead`: enemies can still hit
## a downed player, which speeds their death bar.
var downed: bool = false
## While down: the death bar (1 full, empties to death) and the revive bar (fills to 1).
var death_bar: float = 1.0
var revive_bar: float = 0.0
## Host: the downed teammate this player is reviving, or null. Clients know only its
## net id (reviving_id).
var reviving: PlayerFighter = null
var reviving_id: int = 0
## World time this player was last hit while down.
var _last_hurt_at: float = -INF
## A hit stopped this player's revive: they must let go of Interact before starting again.
var _revive_needs_release: bool = false
## The newest input sequence number the host has applied to this character: a client
## replays its own inputs after this one on top of each snapshot (GameSession).
## Flag in replicated state: the owner-only fields follow.
const OWNER_FIELDS: int = 0x80

var input_ack: int = 0
## A client's own character: moved by its local input ahead of the host, and corrected
## by each snapshot.
var predicted: bool = false

var _input: CombatInput = CombatInput.new()
var _buffered: StringName = &""
var _buffer_left: float = 0.0
var _loaded: Array[bool] = []
## The button that started the current action, and whether it stayed held since.
var _action_button: StringName = &""
var _held_since_start: bool = false
## Aim lock (R3): the character keeps aiming at `locked_aim` while it moves, for
## kiting. The right stick still re-aims it; R3 again or L3 ends it.
var aim_locked: bool = false
## The locked aim before assist: where the stick last pointed, or the facing when the
## lock began.
var locked_aim: Vector3 = Vector3.FORWARD
## The direction most recently wanted before assist, so locking doesn't bake the
## assist's bend into the locked aim.
var _raw_facing: Vector3 = Vector3.ZERO
var _assist_angles: PackedFloat64Array = PackedFloat64Array()
var _assist_windows: PackedFloat64Array = PackedFloat64Array()


func setup(def: PlayerClassDef, slot: int) -> void:
	player_slot = slot
	team = Fighter.Team.PLAYERS
	if get_child_count() == 0:
		setup_body(0.4, 1.8, Fighter.LAYER_PLAYERS, Fighter.LAYER_WORLD | Fighter.LAYER_BARRIER | Fighter.LAYER_ENEMIES)
	apply_class(def)


## Swaps to another test class and resets the character.
func apply_class(def: PlayerClassDef) -> void:
	class_def = def
	display_name = def.display_name
	_apply_attributes()
	weapon_set_index = 0
	cancel_action()
	guard = null
	revive(position)


## A new level, XP or attribute points: the stats that follow from them change, while
## HP and MP stay (clamped to the new maximums).
func set_progress(new_level: int, new_xp: int, spent: Dictionary[StringName, int]) -> void:
	level = maxi(new_level, 1)
	xp = maxi(new_xp, 0)
	attribute_points = spent.duplicate()
	if class_def != null:
		_apply_attributes()


## The class's starting spread plus the points spent ({attribute: points}).
func attribute_totals() -> Dictionary[StringName, int]:
	var spread: Dictionary = StatTable.shared().spread_for(CharacterSave.class_id_of(class_def.resource_path))
	var totals: Dictionary[StringName, int] = {}
	for attribute: StringName in Stat.ATTRIBUTES:
		totals[attribute] = int(spread.get(attribute, 0)) + attribute_points.get(attribute, 0)
	return totals


## New gear: stats, armour and the weapon change, while HP and MP stay (clamped).
func set_equipment(worn: Equipment) -> void:
	equipment = worn.copy()
	if class_def != null:
		_apply_attributes()
	equipment_changed.emit(self)


## Attributes and gear, through GearStats: the stat sheet, the armour layers (the
## class's defense as one, a placeholder until starting gear, then one per piece) and
## the weapon.
func _apply_attributes() -> void:
	var gear: GearStats = GearStats.compute(attribute_totals(), equipment, ItemCatalog.shared(), StatTable.shared())
	armour = [ReductionLayer.new(class_def.defense)]
	armour.append_array(gear.layers)
	weapon = gear.weapon
	apply_stats(gear.sheet)


## Sets the stat bonuses from attributes and gear and the values that follow from
## them. The class's own move speed bonus is added here, and max HP grows with the
## level (Q40).
func apply_stats(sheet: StatSheet) -> void:
	stats = sheet.copy()
	stats.add(Stat.MOVE_SPEED, class_def.move_speed_bonus)
	max_hp = class_def.max_hp * ProgressionTable.shared().hp_factor(level) * stats.multiplier(Stat.MAX_HP)
	max_mp = class_def.max_mp * stats.multiplier(Stat.MAX_MP)
	move_speed = BASE_MOVE_SPEED * stats.multiplier(Stat.MOVE_SPEED)
	hp = minf(hp, max_hp)
	mp = minf(mp, max_mp)


func revive(at: Vector3) -> void:
	super.revive(at)
	_clear_down()
	item_uses.clear()
	for item: ConsumableDef in class_def.items:
		item_uses.append(item.uses if item != null else 0)
	_loaded.clear()
	for weapon_set: WeaponSet in class_def.weapon_sets:
		_loaded.append(weapon_set.starts_loaded)
	_buffered = &""
	aim_locked = false
	_raw_facing = Vector3.ZERO


## Turns this replica into the client's own predicted character: unlike other replicas
## it collides with walls and enemies, as on the host.
func make_predicted() -> void:
	make_replica()
	predicted = true
	_alive_mask = Fighter.LAYER_WORLD | Fighter.LAYER_BARRIER | Fighter.LAYER_ENEMIES
	collision_mask = _alive_mask


## One tick of movement and turning from `input`, as the host would simulate it, for a
## predicted character. Actions, guarding and everything else stay the host's: their
## effect on speed comes from the newest snapshot. Leaps, hit-stop and death aren't
## predicted; the character holds where the host put it.
func predict_step(input: CombatInput, dt: float) -> void:
	if dead or downed or reviving_id != 0 or hit_stop_left > 0.0 or is_leaping():
		return
	_input = input
	_desired_move = Vector3(input.move.x, 0.0, input.move.y)
	_desired_facing = _wanted_facing()
	_turn(dt)
	_move(dt)


func apply_input(input: CombatInput) -> void:
	_input = input
	for command: StringName in input.commands:
		if command == CombatInput.AIM_LOCK:
			set_aim_locked(not aim_locked)
		elif command == CombatInput.AIM_UNLOCK:
			set_aim_locked(false)
		elif command == CombatInput.SWAP_WEAPON or CombatInput.skill_slot(command) > 0 or CombatInput.item_slot(command) > 0:
			_buffered = command
			_buffer_left = COMMAND_BUFFER_TIME


func set_aim_locked(locked: bool) -> void:
	if locked and not aim_locked:
		locked_aim = _raw_facing if _raw_facing != Vector3.ZERO else facing
	aim_locked = locked and not dead and not downed


func action_specs() -> Array[ActionSpec]:
	var specs: Array[ActionSpec] = []
	for weapon_set: WeaponSet in class_def.weapon_sets:
		specs.append(weapon_set.primary)
		specs.append(weapon_set.secondary)
	specs.append_array(class_def.skills)
	return specs


func guard_specs() -> Array[GuardSpec]:
	var guards: Array[GuardSpec] = []
	for weapon_set: WeaponSet in class_def.weapon_sets:
		guards.append(weapon_set.guard)
	return guards


## Adds what the HUD shows for a player: weapon set, aim lock, loaded weapons, being
## down (its bars) or reviving, item uses, skill cooldowns and buffs.
## `for_owner` adds what only the owning machine needs: its input ack (prediction) and
## its HUD (item uses, cooldowns, buffs). Other machines don't get them.
func write_state(out: StreamPeerBuffer, for_owner: bool = true) -> void:
	super.write_state(out, for_owner)
	out.put_u8(weapon_set_index)
	var flags: int = 1 if aim_locked else 0
	for i: int in mini(_loaded.size(), 6):
		if _loaded[i]:
			flags |= 2 << i
	if for_owner:
		flags |= OWNER_FIELDS
	out.put_u8(flags)
	var status: int = (1 if downed else 0) | (2 if reviving != null else 0)
	out.put_u8(status)
	if downed:
		out.put_u8(roundi(clampf(death_bar, 0.0, 1.0) * 255.0))
		out.put_u8(roundi(clampf(revive_bar, 0.0, 1.0) * 255.0))
	if reviving != null:
		out.put_u32(reviving.net_id)
	if aim_locked:
		NetCodec.put_direction(out, locked_aim)
	if not for_owner:
		return
	out.put_u32(input_ack)
	out.put_u8(item_uses.size())
	for uses: int in item_uses:
		out.put_u8(clampi(uses, 0, 255))
	out.put_u8(class_def.skills.size())
	for spec: ActionSpec in class_def.skills:
		NetCodec.put_half(out, cooldown_left(spec))
	out.put_u8(buffs.size())
	for buff: Buff in buffs:
		out.put_utf8_string(buff.label)
		NetCodec.put_half(out, buff.remaining)
		out.put_u8(clampi(buff.poison_charges, 0, 255))


func read_state(data: StreamPeerBuffer) -> void:
	super.read_state(data)
	weapon_set_index = clampi(data.get_u8(), 0, maxi(class_def.weapon_sets.size() - 1, 0))
	var flags: int = data.get_u8()
	aim_locked = (flags & 1) != 0
	for i: int in mini(_loaded.size(), 6):
		_loaded[i] = (flags & (2 << i)) != 0
	var status: int = data.get_u8()
	downed = (status & 1) != 0
	death_bar = data.get_u8() / 255.0 if downed else 1.0
	revive_bar = data.get_u8() / 255.0 if downed else 0.0
	reviving_id = data.get_u32() if (status & 2) != 0 else 0
	if aim_locked:
		locked_aim = NetCodec.get_direction(data)
	if (flags & OWNER_FIELDS) == 0:
		return
	input_ack = data.get_u32()
	var item_count: int = data.get_u8()
	item_uses.resize(item_count)
	for i: int in item_count:
		item_uses[i] = data.get_u8()
	var skill_count: int = data.get_u8()
	_cooldowns.clear()
	for i: int in skill_count:
		var left: float = NetCodec.get_half(data)
		if left > 0.0 and i < class_def.skills.size():
			_cooldowns[class_def.skills[i]] = left
	var buff_count: int = data.get_u8()
	buffs.clear()
	for i: int in buff_count:
		var buff: Buff = Buff.new(null, data.get_utf8_string(), 0.0)
		buff.remaining = NetCodec.get_half(data)
		buff.poison_charges = data.get_u8()
		buffs.append(buff)


func current_weapon() -> WeaponSet:
	return class_def.weapon_sets[weapon_set_index]


func threat() -> float:
	var multiplier: float = 1.0
	for buff: Buff in buffs:
		multiplier *= buff.threat_multiplier
	if downed:
		multiplier *= DownRules.shared().downed_threat
	return class_def.base_threat * stats.multiplier(Stat.BASE_THREAT) * multiplier


func is_loaded() -> bool:
	return _loaded[weapon_set_index]


func set_loaded(loaded: bool) -> void:
	_loaded[weapon_set_index] = loaded


func skill(slot: int) -> ActionSpec:
	return class_def.skills[slot - 1] if slot >= 1 and slot <= class_def.skills.size() else null


func item(slot: int) -> ConsumableDef:
	return class_def.items[slot - 1] if slot >= 1 and slot <= class_def.items.size() else null


func on_hit_landed(_result: HitResult) -> void:
	_gain_mp(class_def.mp_per_hit)


func on_kill(_victim: Fighter) -> void:
	_gain_mp(class_def.mp_per_kill)


func _on_hit_taken(_hit: Hit, result: HitResult) -> void:
	if reviving != null:
		# A hit stops a revive (poison and other effects don't, Q39).
		_stop_reviving()
		_revive_needs_release = true
	if result.parried:
		_gain_mp(result.guard.mp_on_parry)
	elif result.blocked:
		_gain_mp(result.guard.mp_on_block)


## MP from the class's own way of regaining it, scaled by MP regen (Q37).
func _gain_mp(amount: float) -> void:
	mp = minf(mp + amount * stats.multiplier(Stat.MP_REGEN), max_mp)


## Weapon actions run at attack speed for their damage tags, and at the equipped
## weapon's speed against its class's baseline.
func _attack_rate(spec: ActionSpec) -> float:
	if not is_weapon_action(spec):
		return 1.0
	return stats.attack_speed(_tags_of(spec)) * (weapon.speed_factor if weapon != null else 1.0)


## One of the class's weapon functions (not a skill or an item).
func is_weapon_action(spec: ActionSpec) -> bool:
	if spec == null:
		return false
	for weapon_set: WeaponSet in class_def.weapon_sets:
		if spec == weapon_set.primary or spec == weapon_set.secondary:
			return true
	return false


## A weapon function's hit is scaled by the equipped weapon's damage against its
## class's baseline, and uses its base crit rate and crit damage (GearStats).
func make_hit(base_damage: float, tags: Array[StringName], base_crit_rate: float, source: Vector3, stop: float) -> Hit:
	if weapon != null and not timeline.is_idle() and is_weapon_action(timeline.spec):
		return _make_hit(base_damage * weapon.damage_factor, tags, weapon.crit_rate, source, stop, weapon.crit_damage)
	return super.make_hit(base_damage, tags, base_crit_rate, source, stop)


## Skills wind up faster with SKILL_WIND_UP.
func _wind_up_rate(spec: ActionSpec) -> float:
	if not class_def.skills.has(spec):
		return 1.0
	return 1.0 / maxf(stats.wind_up_factor(), 0.001)


static func _tags_of(spec: ActionSpec) -> Array[StringName]:
	if spec.effect is MeleeEffect:
		return (spec.effect as MeleeEffect).tags
	if spec.effect is ProjectileEffect:
		return (spec.effect as ProjectileEffect).tags
	return []


## What this player was looking at when they gave the current input.
func view_time() -> float:
	if _input.view_time >= 0.0:
		return _input.view_time
	return super.view_time()


## At 0 HP a player goes down rather than dying.
func _die() -> void:
	if downed or dead:
		return
	_fall()
	_stop_reviving()
	downed = true
	death_bar = 1.0
	revive_bar = 0.0
	_last_hurt_at = -INF
	aim_locked = false
	_buffered = &""
	went_down.emit(self)


## A hit on a downed player hurts nothing (they're at 0 HP) but speeds their death bar.
## It shows as a hit, with the damage it would have done.
func receive_hit(hit: Hit, landed_at: float = -1.0) -> HitResult:
	if not downed:
		return super.receive_hit(hit, landed_at)
	if dead or invulnerable:
		return null
	var result: HitResult = HitResult.new()
	result.target = self
	result.crit_tier = hit.crit_tier
	result.damage = DamageRules.reduce(hit.damage, reduction_layers(), hit.tags)
	_last_hurt_at = landed_at if landed_at >= 0.0 else world.time
	hit_taken.emit(result)
	return result


func receive_periodic_damage(amount: float) -> HitResult:
	return null if downed else super.receive_periodic_damage(amount)


## Healing doesn't reach the down or the dead: only a revive gets them up.
func restore(hp_amount: float, mp_amount: float) -> void:
	if not downed and not dead:
		super.restore(hp_amount, mp_amount)


func is_down_or_dead() -> bool:
	return downed or dead


## Whether a revive could start on this player now: down, and not hit for
## DownRules.recent_hit_seconds.
func can_start_revive() -> bool:
	return downed and not dead and world != null \
			and world.time - _last_hurt_at > DownRules.shared().recent_hit_seconds


## One tick down: the death bar drains (faster after a hit) unless someone is reviving,
## whose progress fills the revive bar instead. Cooldowns still run.
func _downed_step(dt: float) -> void:
	_tick_effects(dt)
	velocity = Vector3.ZERO
	var rules: DownRules = DownRules.shared()
	var revivers: int = 0
	for player: PlayerFighter in world.players():
		if player.reviving == self:
			revivers += 1
	if revivers > 0:
		revive_bar += dt * revivers / rules.revive_seconds
		if revive_bar >= 1.0:
			_get_up()
		return
	var rate: float = rules.death_rate(world.time - _last_hurt_at)
	revive_bar = maxf(revive_bar - dt * rate, 0.0)
	death_bar -= dt * rate
	if death_bar <= 0.0:
		_expire()


## Revived: up with DownRules.revive_hp of max HP, and every enemy forgets them.
func _get_up() -> void:
	_clear_down()
	hp = max_hp * DownRules.shared().revive_hp
	collision_layer = _alive_layer
	collision_mask = _alive_mask
	for fighter: Fighter in world.fighters:
		var enemy: EnemyFighter = fighter as EnemyFighter
		if enemy != null:
			enemy.forget(self)
	got_up.emit(self)


## The death bar ran out.
func _expire() -> void:
	_clear_down()
	death_bar = 0.0
	dead = true
	died.emit(self)


func _clear_down() -> void:
	downed = false
	death_bar = 1.0
	revive_bar = 0.0
	_last_hurt_at = -INF
	_stop_reviving()


func _stop_reviving() -> void:
	reviving = null
	reviving_id = 0


func sim_step(dt: float) -> void:
	if downed:
		_downed_step(dt)
		return
	super.sim_step(dt)


## Holding Interact beside a downed teammate revives them: the reviver stands still and
## can't attack. Letting go, the teammate getting up or dying, or a hit on the reviver
## ends it; after a hit, Interact must be let go before trying again.
func _update_revive() -> void:
	if not _input.interact:
		_revive_needs_release = false
		_stop_reviving()
		return
	if reviving != null:
		if not is_instance_valid(reviving) or not reviving.downed or reviving.dead \
				or flat_distance_to(reviving) > DownRules.shared().revive_reach + 0.5:
			_stop_reviving()
		return
	if _revive_needs_release or not timeline.is_idle():
		return
	var best: PlayerFighter = null
	var best_distance: float = DownRules.shared().revive_reach
	for player: PlayerFighter in world.players():
		if player == self or not player.can_start_revive():
			continue
		var distance: float = flat_distance_to(player)
		if distance <= best_distance:
			best = player
			best_distance = distance
	if best != null:
		reviving = best
		reviving_id = best.net_id
		guard = null
		_buffered = &""


## What a player keeps while away from the session (E4, Q21), so leaving and rejoining
## never helps: health, mana, being down, cooldowns, potions, the weapon set and a
## poison. Buffs are dropped, since a buff paused while away would last longer.
class Held:
	var class_path: String = ""
	var position: Vector3 = Vector3.ZERO
	var spawn_point: Vector3 = Vector3.ZERO
	var facing: Vector3 = Vector3.FORWARD
	var hp: float = 0.0
	var mp: float = 0.0
	var dead: bool = false
	var downed: bool = false
	var death_bar: float = 1.0
	var revive_bar: float = 0.0
	var weapon_set_index: int = 0
	var item_uses: Array[int] = []
	var loaded: Array[bool] = []
	var cooldowns: Dictionary[ActionSpec, float] = {}
	var poison_dps: float = 0.0
	var poison_left: float = 0.0


func hold() -> Held:
	var held: Held = Held.new()
	held.class_path = class_def.resource_path
	held.position = position
	held.spawn_point = spawn_point
	held.facing = facing
	held.hp = hp
	held.mp = mp
	held.dead = dead
	held.downed = downed
	held.death_bar = death_bar
	held.revive_bar = revive_bar
	held.weapon_set_index = weapon_set_index
	held.item_uses = item_uses.duplicate()
	held.loaded = _loaded.duplicate()
	held.cooldowns = _cooldowns.duplicate()
	held.poison_dps = _poison_dps
	held.poison_left = _poison_left
	return held


## Puts back what `held` kept, before the player is added to the world. Returns false
## (changing nothing) if they now play another class.
func restore_held(held: Held) -> bool:
	if held.class_path != class_def.resource_path:
		return false
	facing = held.facing
	hp = clampf(held.hp, 0.0, max_hp)
	mp = clampf(held.mp, 0.0, max_mp)
	weapon_set_index = clampi(held.weapon_set_index, 0, maxi(class_def.weapon_sets.size() - 1, 0))
	if held.item_uses.size() == item_uses.size():
		item_uses = held.item_uses.duplicate()
	if held.loaded.size() == _loaded.size():
		_loaded = held.loaded.duplicate()
	_cooldowns = held.cooldowns.duplicate()
	_poison_dps = held.poison_dps
	_poison_left = held.poison_left
	_poisoner = null
	if held.dead or held.downed:
		# Down or dead, as they left, without announcing it again.
		_fall()
		dead = held.dead
		downed = held.downed and not held.dead
		death_bar = held.death_bar
		revive_bar = held.revive_bar
	return true


func _think(dt: float) -> void:
	_regenerate_mp(dt)
	_buffer_left -= dt
	if _buffer_left <= 0.0:
		_buffered = &""
	_update_revive()
	if reviving != null:
		_desired_move = Vector3.ZERO
		var toward: Vector3 = reviving.global_position - global_position
		toward.y = 0.0
		_desired_facing = toward.normalized() if toward.length_squared() > 0.01 else Vector3.ZERO
		guard = null
		_buffered = &""
		return
	if _action_button != &"" and not _is_held(_action_button):
		_held_since_start = false
	_desired_move = Vector3(_input.move.x, 0.0, _input.move.y)
	_desired_facing = _wanted_facing()
	_update_guard()
	if timeline.is_idle() and guard == null:
		_start_next(false)


func _on_action_finished() -> void:
	if _wants_guard():
		return  # The guard goes up next tick.
	_start_next(true)


func _wants_guard() -> bool:
	return _input.secondary and current_weapon().guard != null


func _update_guard() -> void:
	if _wants_guard() and timeline.is_idle():
		if guard == null:
			guard = current_weapon().guard
			guard_started_at = world.time
			_action_button = &""
	else:
		guard = null


## Starts whatever the player asks for next. `chaining` means the previous action just
## finished this tick, so a button held since it started skips the next wind-up.
func _start_next(chaining: bool) -> void:
	if _buffered != &"":
		var command: StringName = _buffered
		_buffered = &""
		if _run_command(command):
			return
	var current: WeaponSet = current_weapon()
	var repeat: bool = chaining and _held_since_start
	if _input.primary:
		_start(current.primary, PRIMARY_BUTTON, repeat and _action_button == PRIMARY_BUTTON)
	elif _input.secondary and current.guard == null and current.secondary != null:
		_start(current.secondary, SECONDARY_BUTTON, repeat and _action_button == SECONDARY_BUTTON)
	elif repeat and _is_held(_action_button) and CombatInput.skill_slot(_action_button) > 0:
		_start(skill(CombatInput.skill_slot(_action_button)), _action_button, true)


func _start(spec: ActionSpec, button: StringName, skip_wind_up: bool) -> bool:
	if not start_action(spec, skip_wind_up):
		return false
	_action_button = button
	_held_since_start = true
	return true


func _run_command(command: StringName) -> bool:
	if command == CombatInput.SWAP_WEAPON:
		if class_def.weapon_sets.size() < 2:
			return false
		weapon_set_index = (weapon_set_index + 1) % class_def.weapon_sets.size()
		return true
	var slot: int = CombatInput.skill_slot(command)
	if slot > 0:
		return _start(skill(slot), command, false)
	slot = CombatInput.item_slot(command)
	if slot > 0:
		return _use_item(slot)
	return false


func _use_item(slot: int) -> bool:
	var consumable: ConsumableDef = item(slot)
	if consumable == null or item_uses[slot - 1] <= 0 or consumable.effect == null:
		return false
	item_uses[slot - 1] -= 1
	consumable.effect.release(self, null)
	return true


func _is_held(button: StringName) -> bool:
	if button == PRIMARY_BUTTON:
		return _input.primary
	if button == SECONDARY_BUTTON:
		return _input.secondary
	var slot: int = CombatInput.skill_slot(button)
	return slot > 0 and _input.held_skills.has(slot)


func _wanted_facing() -> Vector3:
	if _input.aim != Vector2.ZERO:
		var stick: Vector3 = Vector3(_input.aim.x, 0.0, _input.aim.y).normalized()
		_raw_facing = stick
		if aim_locked:
			locked_aim = stick
		return _assisted(stick)
	if aim_locked:
		return _assisted(locked_aim)
	var acting: bool = _input.primary or _input.secondary or not timeline.is_idle() or not _input.held_skills.is_empty()
	if _input.has_aim_point and acting:
		var to_point: Vector3 = _input.aim_point - global_position
		to_point.y = 0.0
		if to_point.length() > 0.2:
			_raw_facing = to_point.normalized()
			return _raw_facing
	if _input.move != Vector2.ZERO:
		_raw_facing = Vector3(_input.move.x, 0.0, _input.move.y).normalized()
		return _raw_facing
	return Vector3.ZERO


## `aim` bent by AimAssist towards visible opponents in range.
func _assisted(aim: Vector3) -> Vector3:
	if world == null:
		return aim
	var raw: float = atan2(aim.x, aim.z)
	_assist_angles.clear()
	_assist_windows.clear()
	var eye: Vector3 = global_position + Vector3(0.0, Fighter.AIM_HEIGHT, 0.0)
	for target: Fighter in world.fighters:
		if target.team == team or target.dead:
			continue
		var offset: Vector3 = target.global_position - global_position
		offset.y = 0.0
		var distance: float = offset.length()
		if distance < 0.5 or distance > AimAssist.RANGE:
			continue
		var angle: float = atan2(offset.x, offset.z)
		# Only windows that could hold the stick's angle, and the neighbours that split them.
		if absf(angle_difference(raw, angle)) > AimAssist.MAX_WINDOW * 3.0:
			continue
		if world.wall_between(eye, eye + offset):
			continue
		_assist_angles.append(angle)
		_assist_windows.append(AimAssist.window(distance))
	var assisted: float = AimAssist.remap(raw, _assist_angles, _assist_windows)
	return Vector3(sin(assisted), 0.0, cos(assisted))


func _regenerate_mp(dt: float) -> void:
	var rate: float = 0.0
	for buff: Buff in buffs:
		rate += buff.mp_per_second
	if mp < max_mp * 0.5:
		rate += class_def.mp_regen_below_half * stats.multiplier(Stat.MP_REGEN)
	mp = minf(mp + rate * dt, max_mp)
