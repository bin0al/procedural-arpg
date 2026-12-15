extends Node3D
## The playable prototype (docs/roadmap.md): generated regions (E6) with groups of
## prototype spirits waiting at their spawn points. The party starts in Village A, a
## placeholder town (a safe area); its exit leads to the forest, and the forest's far
## exit to Village B. At an exit the host presses Interact (E, A) twice to travel; the
## whole session goes, through a load screen (E13). A player at 0 HP goes down; holding
## Interact beside them revives them. Nobody travels while a player is down, and while
## the host's player is dead anyone standing may lead. The dead come back when the party
## reaches a town or checkpoint room, and a party that wipes comes back at its last
## checkpoint, or its last town (E20, Q39). Press Start on a controller, or
## Enter on the keyboard, to join; up to four local players. `-- --arena` plays the E1
## arena instead: an open floor with a few pillars. `-- --region=forest_test` starts
## elsewhere, `-- --region-seed=N` gives the starting region another layout, and
## `-- --modifier=room_tag_weight,tag=lair,factor=4` (repeatable) steers new regions
## (Q29). Joining machines get the host's region, seed and modifiers.
##
## Select (Esc) opens the pause menu (E16): settings, opening to friends, leaving, and
## dev tools (change class, respawn every enemy group, gain a level, go down). Start (Tab) opens
## the inventory (E11, Q32): the inventory, Gear and Character pages, in half the screen
## each for two local players; its Character page leads to the attribute and skills
## screens (E17). Menus and the inventory pause the game unless another machine is
## connected (Q34). Enemies drop loot for each player (Q33): only its owner sees it, and
## picks it up with Interact; gold is collected by walking over it. Run with `-- --demo` for a bot Knight
## that walks into the nearest group and fights, for visual checks without input; it
## starts in the forest, a short walk from the group nearest the arrival.
## B (M) cycles the map: off, minimap, full map. On the full map the right stick (or the
## mouse) moves a cursor and A (E, or a click) teleports you there, and Y (2) shows the
## whole map, explored or not (host only, dev tools for finding tiles). `-- --map=off|mini|full` picks the starting mode.
## The region is dithered to its palettes (Q5, WorldStyle); `-- --no-dither` shows the
## frame as rendered. The E1 arena has no biome, so it isn't dithered.
##
## Everything runs through a GameSession (E3), so single-player is a session nobody
## joined, and SessionNetwork (E4) opens it to friends. Main starts this scene with a
## GameLaunch: the main menu's choice, or the command line's flags:
##   godot --path . -- --host            opens the session; prints a join code
##   godot --path . -- --join=CODE       joins it with that code
## `--port=N` hosts on another port, `--no-upnp` skips opening it on the router. A join
## that fails, or a host that leaves, drops back to single-player.
## A PartyView frames this machine's players (Q16): one screen while they fit, then a
## split; other machines' players show as edge arrows when off-screen.
## Saves (E12, SaveSession): `-- --campaign=NAME` plays (or starts) a saved campaign,
## which keeps the region's seed and what the players explored, and `--character=NAME`
## (repeatable) gives local players saved characters in join order, which keep their
## class. Without them nothing is saved, as before.
## From the main menu, the player who chose plays first, as the campaign's owner or
## the character they join as; later local players pick saved characters (Q21), and
## leaving goes back to the menu (`left`).

## The player left the game (or lost the session): Main shows the main menu, with
## `message` if there's one.
signal left(message: String)

const PILLARS: Array[Vector3] = [
	Vector3(-8.0, 0.0, -6.0), Vector3(9.0, 0.0, -4.0), Vector3(-14.0, 0.0, 10.0),
	Vector3(13.0, 0.0, 12.0), Vector3(0.0, 0.0, 19.0), Vector3(-19.0, 0.0, -17.0),
	Vector3(18.0, 0.0, -18.0),
]
const FLOOR_SIZE: float = 140.0
const GROUP_RADIUS: float = 3.5
## The demo bot's local slot, clear of real controllers.
const DEMO_SLOT: int = GameSession.SLOTS_PER_PEER - 1
## How far along the navmesh from the nearest group the demo bot starts (metres), so a
## short recording reaches fights: a region's groups can be minutes from its arrival.
const DEMO_APPROACH: float = 12.0
## The full map's cursor speed at full stick tilt, in screen pixels a second.
const CURSOR_SPEED: float = 520.0
## How far (pixels) a teleport looks for walkable ground around its target.
const TELEPORT_SEARCH: int = 96

@export var arena_seed: int = 20261210
@export var group_count: int = 8
## Play the E1 arena instead of a region (also `-- --arena`).
@export var use_arena: bool = false
## Where a new campaign (or an unsaved session) starts: a region, and the exit there
## toward this destination.
@export var start_region: String = "village_a"
@export var start_arrival: String = "forest_test"
## How this game started; null reads the command line.
var launch: GameLaunch = null
## How close to an exit's arrival point (metres) the host can travel through it.
const EXIT_RADIUS: float = 4.0
## The second press confirms travel within this long.
const CONFIRM_SECONDS: float = 4.0
## A player hit this recently is in a fight and can't travel (Q22).
const FIGHT_SECONDS: float = 5.0
const MESSAGE_SECONDS: float = 4.0

var _classes: Array[PlayerClassDef] = [
	preload("res://data/combat/classes/knight.tres"),
	preload("res://data/combat/classes/barbarian.tres"),
	preload("res://data/combat/classes/scholar.tres"),
	preload("res://data/combat/classes/ranger.tres"),
]
## The E1 arena's mob pool: the D1 brief's spawn mix.
var _arena_pool: Dictionary[String, int] = {"thoughtful_soul": 60, "furious_soul": 35, "stoic_soul": 5}
## The region being played, or null in the E1 arena.
var _region: RegionDef = null
## The modifiers the region was generated with (Q29).
var _modifiers: GenModifiers = GenModifiers.new()
var _sounds: CombatSounds

var _router: LocalInputRouter
var _session: GameSession
var _network: SessionNetwork
var _saves: SaveSession
var _stage: RegionStage
var _load_screen: LoadScreen
var _menus: GameMenus
var _inventory: InventoryScreens
var _drops: DropViews
## The character the next local player to join plays, chosen in a menu (or null).
var _next_character: CharacterSave = null
## Why the game is going back to the main menu, when a refusal is the reason.
var _leave_reason: String = ""
## Travel the host asked for and must confirm: the destination, and time left.
var _travel_to: String = ""
var _confirm_left: float = 0.0
## Player -> msec when they were last hit.
var _last_hit: Dictionary[PlayerFighter, int] = {}
var _message_text: String = ""
var _message_left: float = 0.0
## Host: the party reached a checkpoint room in the region it's in, this visit (Q39).
var _checkpoint_this_visit: bool = false
## Host: the travel in progress brings a wiped party back: revive it on arrival.
var _wipe_travel: bool = false
var _schemes: Dictionary[int, ControlScheme] = {}
var _class_index: Dictionary[int, int] = {}
var _wave: int = 0
var _number_count: int = 0
var _demo: bool = false
var _demo_placed: bool = false
## The generated region, or null in the E1 arena.
var _map: RegionMap = null
## The dev map (null in the E1 arena) and what this machine's players have seen.
var _map_overlay: MapOverlay = null
var _explored: ExploredMap = null
var _pointer_was_down: Dictionary[int, bool] = {}

@onready var _world: CombatWorld = $World
var _view: PartyView
var _style: WorldStyle
@onready var _hud: CombatHud = $HUD


func _ready() -> void:
	if launch == null:
		launch = GameLaunch.from_args(OS.get_cmdline_user_args())
	GameActions.install()
	_world.world_seed = arena_seed
	_view = PartyView.new()
	_view.name = "View"
	_view.follows = func(target: Node3D) -> bool: return not (target as Fighter).dead
	add_child(_view)
	_style = WorldStyle.new()
	_style.environment = ($WorldEnvironment as WorldEnvironment).environment
	_style.sun = $Sun
	_style.world = _world
	add_child(_style)
	for camera: Camera3D in _view.cameras():
		_style.attach(camera)
	_router = LocalInputRouter.new(LocalPlayers.new(GameActions.all(), 4))
	add_child(_router)
	_router.unclaimed_input.connect(_on_unclaimed_input)
	_router.players.player_joined.connect(_on_player_joined)
	_session = GameSession.new()
	_session.name = "Session"
	add_child(_session)
	_session.attach(_world)
	_session.player_added.connect(_on_player_added)
	_session.player_removed.connect(_on_player_removed)
	_session.fighter_changed.connect(_on_fighter_changed)
	_session.hit_landed.connect(_on_hit_landed)
	_session.exploded.connect(_on_exploded)
	_world.fighter_added.connect(_on_fighter_added)
	_saves = SaveSession.new(launch.store)
	_saves.name = "Saves"
	add_child(_saves)
	var first_region: String = start_region
	var first_arrival: String = start_arrival
	if launch.has("--demo"):
		first_region = "forest_test"
		first_arrival = "village_a"
	if launch.campaign != null:
		_saves.use_campaign(launch.campaign)
	else:
		for error: String in _saves.configure(launch.args, first_region, first_arrival):
			push_warning("Saves: %s" % error)
	_session.character_changed.connect(_saves.on_character_changed)
	_session.region_changing.connect(_on_region_changing)
	_session.progress_changed.connect(_on_progress_changed)
	_session.join_refused.connect(_on_join_refused)
	_session.join_attempt_refused.connect(func(who: String) -> void:
		_message("%s tried to join: go to a town or checkpoint room to let them in" % who))
	_session.hit_landed.connect(func(result: HitResult) -> void:
		var hurt: PlayerFighter = result.target as PlayerFighter
		if hurt != null:
			_last_hit[hurt] = Time.get_ticks_msec())
	_session.player_downed.connect(func(fighter: PlayerFighter) -> void:
		_message("%s is down: hold Interact (E / A) beside them to revive" % _who(fighter)))
	_session.player_revived.connect(func(fighter: PlayerFighter) -> void:
		_message("%s is back on their feet" % _who(fighter)))
	_session.player_died.connect(func(fighter: PlayerFighter, xp_lost: int, gold_lost: int) -> void:
		_message("%s died (lost %d XP and %d gold): back at the next town or checkpoint" % [_who(fighter), xp_lost, gold_lost]))
	_session.party_fell.connect(func() -> void: _message("The party has fallen"))
	_session.party_wiped.connect(_respawn_party)
	_session.travel_requested.connect(_on_travel_requested)
	_session.told.connect(_message)
	_load_screen = LoadScreen.new()
	add_child(_load_screen)
	_menus = GameMenus.new()
	_menus.router = _router
	add_child(_menus)
	_menus.closed.connect(_on_menu_closed)
	multiplayer.peer_connected.connect(func(_peer: int) -> void: _pause(_menus.is_open() or _inventory.any_open()))
	_inventory = InventoryScreens.new()
	_inventory.session = _session
	add_child(_inventory)
	_inventory.closed.connect(func(_slot: int) -> void: _on_menu_closed())
	_inventory.character_menu_requested.connect(func(slot: int) -> void:
		_inventory.close(slot)
		_open_character(slot))
	_drops = DropViews.new()
	_drops.name = "Drops"
	_world.add_child(_drops)
	_drops.attach(_session)
	_session.items.gear_changed.connect(func(fighter: PlayerFighter) -> void:
		if _session.is_local(fighter):
			Sfx.play("ui.press"))
	_network = SessionNetwork.new()
	_network.name = "Network"
	_network.process_mode = Node.PROCESS_MODE_ALWAYS
	_session.add_child(_network)
	_network.state_changed.connect(func(_state: SessionNetwork.State) -> void:
		_saves.hosting = _session.is_host()
		_update_info())
	_network.code_ready.connect(_on_code_ready)
	_network.join_failed.connect(_on_back_to_single_player.bind("Couldn't join"))
	_network.ended.connect(_on_back_to_single_player.bind("Session over"))
	_sounds = CombatSounds.new()
	_sounds.name = "Sounds"
	_sounds.world = _world
	add_child(_sounds)
	_session.hit_landed.connect(_sounds.on_hit_landed)
	_session.exploded.connect(_sounds.on_exploded)
	if use_arena or launch.has("--arena"):
		_build_floor()
		_build_pillars()
		_spawn_groups()
	else:
		_stage = RegionStage.new()
		_stage.name = "Region"
		add_child(_stage)
		if launch.from_menu and not launch.join_code.is_empty():
			_load_screen.show_for("Joining")  # The host's region comes with the welcome.
		else:
			_session.travel(_saves.start_ticket(_generation_modifiers()))
	_demo = launch.has("--demo")
	if _demo:
		_join(DEMO_SLOT, 0)
	if launch.device != LocalPlayers.NO_DEVICE:
		_next_character = launch.character
		_saves.claim(launch.character)
		_router.players.join(launch.device, _guid(launch.device))
	_open_network()
	_update_info()
	_update_prompt()


func _physics_process(delta: float) -> void:
	for slot: int in _schemes:
		if _session.local_player(slot) == null:
			continue
		var input: CombatInput = _schemes[slot].read()
		if (_menus.is_open() and _menus.owner_slot == slot) or _inventory.is_open_for(slot):
			_session.submit_input(slot, CombatInput.new())  # Stands still in its menu.
			continue
		_map_input(slot, input, delta)
		if input.has_command(CombatInput.PAUSE):
			_open_pause(slot)
			_session.submit_input(slot, CombatInput.new())
			continue
		if input.has_command(CombatInput.INVENTORY):
			_open_inventory(slot)
			_session.submit_input(slot, CombatInput.new())
			continue
		if input.has_command(CombatInput.INTERACT):
			_pickup_input(slot, input)
		if input.has_command(CombatInput.INTERACT):
			_travel_input(slot, input)
		if input.uses_pointer:
			_aim_at_pointer(_session.local_player(slot), input)
		_session.submit_input(slot, input)
		_hud.set_modifier_held(slot, input.modifier)
	if _explored != null and Engine.get_physics_frames() % 4 == 0:
		for fighter: PlayerFighter in _session.players():
			_explored.reveal(Vector2(fighter.global_position.x, fighter.global_position.z))
	if Engine.get_physics_frames() % 15 == 0:
		_track_checkpoint()
	var bot: PlayerFighter = _session.local_player(DEMO_SLOT) if _demo else null
	if bot != null:
		if not _demo_placed:
			_demo_placed = true
			_place_demo_bot(bot)
		_session.submit_input(DEMO_SLOT, _demo_input(bot))
	_session.step()


## Opens the session or joins one, as the launch asks.
func _open_network() -> void:
	if not launch.upnp:
		_network.make_port_mapper = func() -> PortMapper: return null
	var error: Error = OK
	if launch.host:
		error = _network.open_to_friends(launch.port)
	elif not launch.join_code.is_empty():
		error = _network.join(launch.join_code)
	if error != OK:
		var problem: String = "not a join code" if error == ERR_INVALID_DATA else "couldn't start (%s)" % error_string(error)
		push_warning("Network: %s" % problem)
		if launch.from_menu and not launch.join_code.is_empty():
			_leave_game.call_deferred("Couldn't join: %s" % problem)


func _on_code_ready(code: String, internet: bool) -> void:
	var reach: String = "" if internet else " (local network only: %s)" % _network.upnp_problem
	print("Join code: %s%s" % [code, reach])
	_update_info()


## A failed join or a finished session: the session is single-player again, with this
## machine's players back; the world needs its enemies.
func _on_back_to_single_player(reason: String, what: String) -> void:
	print("%s: %s" % [what, reason])
	if launch.from_menu and not launch.join_code.is_empty():
		# A guest from the menu has no world of its own to go back to.
		_leave_game("%s: %s" % [what, _leave_reason if not _leave_reason.is_empty() else reason])
		return
	_spawn_groups()
	_update_info()


func _update_info() -> void:
	var role: String = "single-player"
	match _network.state:
		SessionNetwork.State.OPENING:
			role = "opening to friends"
		SessionNetwork.State.HOSTING:
			role = "hosting, code " + _network.join_code
		SessionNetwork.State.JOINING:
			role = "joining"
		SessionNetwork.State.JOINED:
			role = "joined"
	var ticket: RegionTicket = _session.region
	var stage: String = "E1 arena" if ticket == null else "region %s, seed %d" % [ticket.region_id, ticket.seed_value]
	_hud.set_info("%s  |  build %s  |  %s  |  Select/Esc: menu" % [stage, BuildInfo.describe(), role])


func _on_unclaimed_input(device: int, event: InputEvent) -> void:
	if not LocalInputRouter.is_join_request(event) or _menus.is_open() or _inventory.any_open():
		return
	if launch.from_menu:
		_open_picker(device)
		return
	_router.players.join(device, _guid(device))


func _on_player_joined(player: PlayerInput) -> void:
	_schemes[player.slot] = ControlScheme.new(player)
	# While a paused inventory is open, physics doesn't read input: a second player's
	# Start opens theirs from here (Q32).
	player.action_pressed.connect(func(action: StringName) -> void:
		if action == GameActions.MENU and get_tree().paused and _inventory.any_open() and not _inventory.is_open_for(player.slot) and not _menus.is_open():
			_open_inventory.call_deferred(player.slot))
	_join(player.slot, player.slot % _classes.size())
	_update_prompt()
	Sfx.play("ui.join")


## Asks the session for a character (a joining client's session asks once connected).
func _join(slot: int, class_index: int) -> void:
	if slot == DEMO_SLOT:
		_class_index[slot] = class_index
		_session.join_local_player(slot, _classes[class_index])
		return
	var default_class: String = CharacterSave.class_id_of(_classes[class_index].resource_path)
	var character: CharacterSave = _next_character
	_next_character = null
	if character == null:
		character = _saves.character_for(slot, default_class)
	var index: int = _classes.find_custom(func(def: PlayerClassDef) -> bool: return CharacterSave.class_id_of(def.resource_path) == character.class_id)
	_class_index[slot] = maxi(0, index)
	_session.join_local_character(slot, character)


## Every fighter gets a look, host's and replicas alike.
func _on_fighter_added(fighter: Fighter) -> void:
	var player: PlayerFighter = fighter as PlayerFighter
	if player != null:
		_add_view(player, player.class_def.color, false, PlayerColors.of(player.color_index))
	else:
		var enemy: EnemyFighter = fighter as EnemyFighter
		_add_view(enemy, enemy.def.color, true)


func _on_player_added(fighter: PlayerFighter, local: bool) -> void:
	if not local:
		_view.add_other(fighter, PlayerColors.of(fighter.color_index))
		_hud.add_player(fighter, false)
		return
	_view.add_local(fighter, fighter.player_slot)
	_hud.add_player(fighter, true)
	_update_prompt()


func _on_player_removed(fighter: PlayerFighter) -> void:
	_view.remove_local(fighter)
	_view.remove_other(fighter)
	_hud.remove_player(fighter)


func _on_fighter_changed(fighter: Fighter) -> void:
	var player: PlayerFighter = fighter as PlayerFighter
	if player == null:
		return
	for child: Node in player.get_children():
		if child is FighterView:
			child.queue_free()
	_add_view(player, player.class_def.color, false, PlayerColors.of(player.color_index))


func _cycle_class(slot: int) -> void:
	var index: int = (_class_index[slot] + 1) % _classes.size()
	_class_index[slot] = index
	_session.change_class(slot, _classes[index])
	Sfx.play("ui.toggle")


func _add_view(fighter: Fighter, color: Color, floating: bool, marker: Color = Color.TRANSPARENT) -> void:
	var view: FighterView = FighterView.new()
	fighter.add_child(view)
	view.setup(fighter, color, floating, marker)


func _update_prompt() -> void:
	var count: int = _router.players.player_count() + (1 if _demo else 0)
	if count == 0:
		_hud.set_prompt("Press Start (controller) or Enter (keyboard) to join")
	elif count < _router.players.max_players:
		_hud.set_prompt("")
	else:
		_hud.set_prompt("")


func _aim_at_pointer(fighter: PlayerFighter, input: CombatInput) -> void:
	var ray: PackedVector3Array = _view.ray_for(fighter, input.pointer)
	if ray.is_empty():
		return
	var point: Variant = Plane(Vector3.UP, fighter.position.y).intersects_ray(ray[0], ray[1])
	if point != null:
		input.has_aim_point = true
		input.aim_point = point


func _spawn_groups() -> void:
	var index: int = 0
	if _map != null:
		var spawn_seed: int = Seeds.derive(Seeds.derive_named(_session.region.seed_value, "region.spawns"), _wave)
		for member: SpawnPlan.Member in SpawnPlan.plan(_map, _region, spawn_seed, _modifiers):
			_spawn_enemy(member.enemy_id, member.position, index)
			index += 1
		return
	var rng: RandomNumberGenerator = _world.rng_for("arena.groups.%d" % _wave)
	for group: int in group_count:
		var angle: float = TAU * float(group) / float(group_count) + rng.randf_range(-0.25, 0.25)
		var centre: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(24.0, 42.0)
		for member: int in rng.randi_range(5, 9):
			var offset: Vector3 = Vector3(rng.randf_range(-GROUP_RADIUS, GROUP_RADIUS), 0.0, rng.randf_range(-GROUP_RADIUS, GROUP_RADIUS))
			_spawn_enemy(SpawnPlan.roll(_arena_pool, rng), centre + offset, index)
			index += 1
	# A lone Stoic Soul near the start for parry practice, outside the spawn mix.
	_spawn_enemy("stoic_soul", Vector3(0.0, 0.0, -14.0), index)


func _spawn_enemy(enemy_id: String, at: Vector3, index: int) -> void:
	var def: EnemyDef = EnemyDef.load_id(enemy_id)
	if def == null:
		return
	var enemy: EnemyFighter = EnemyFighter.new()
	var level: int = _region.level if _map != null and _region != null else 1
	enemy.setup(def, _world.rng_for("arena.enemy.%d.%d" % [_wave, index]), level)
	enemy.spawn_point = at
	_world.add_fighter(enemy, at)


func _respawn_groups() -> void:
	_wave += 1
	_reset_groups()


## Every enemy group back as it started this wave: the ones killed come back (Q39).
func _reset_groups() -> void:
	for fighter: Fighter in _world.fighters.duplicate():
		if fighter.team == Fighter.Team.ENEMIES:
			_world.remove_fighter(fighter)
	for projectile: Projectile in _world.projectiles.duplicate():
		_world.remove_projectile(projectile)
	_spawn_groups()


func _on_hit_landed(result: HitResult) -> void:
	if is_instance_valid(result.target):
		for child: Node in result.target.get_children():
			if child is FighterView:
				(child as FighterView).show_hit(result)
	var number: DamageNumber = DamageNumber.new()
	var color: Color = Color.WHITE
	var text: String = str(roundi(result.damage))
	if result.parried:
		color = Color(0.4, 1.0, 1.0)
		text = "Parry" if result.damage < 0.5 else text
	elif result.blocked:
		color = Color(0.55, 0.65, 1.0)
	elif result.periodic:
		color = Color(0.5, 1.0, 0.4)
	elif result.target.team == Fighter.Team.PLAYERS:
		color = Color(1.0, 0.45, 0.4)
	elif result.crit_tier > 0:
		color = Color(1.0, 0.85, 0.3)
	if result.crit_tier > 0 and not result.parried:
		text += "!".repeat(result.crit_tier)
	number.setup(text, color)
	add_child(number)
	# Spread numbers that land together; presentation only, so no seeded stream needed.
	_number_count += 1
	var spread: Vector3 = Vector3(0.35 * sin(_number_count * 2.4), 0.15 * cos(_number_count * 1.7), 0.0)
	number.global_position = result.target.global_position + Vector3(0.0, result.target.body_height + 0.9, 0.0) + spread


func _on_exploded(center: Vector3, radius: float) -> void:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.55, 0.15, 0.45)
	mesh.material = material
	var blast: MeshInstance3D = MeshInstance3D.new()
	blast.mesh = mesh
	add_child(blast)
	blast.global_position = center
	blast.scale = Vector3.ONE * 0.2
	var tween: Tween = create_tween()
	tween.tween_property(blast, "scale", Vector3.ONE * radius, 0.15)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.25)
	tween.tween_callback(blast.queue_free)


## The modifiers steering a new region's generation (Q29): the world's, plus those
## each character in the session carries. The world's are the campaign's; a new (or
## unsaved) campaign takes them from `-- --modifier=type,key=value,...`
## (GenModifiers.from_args). The first region is made before anyone joins, so only the
## saved campaign owner's carried modifiers count there; later regions count the whole
## party's. A region keeps the set it was first made with (CampaignSave.RegionRecord).
func _generation_modifiers() -> GenModifiers:
	var campaign: CampaignSave = _saves.campaign
	if campaign.revision == 0:
		var world: GenModifiers.Result = GenModifiers.from_args(launch.args)
		if world.modifiers == null:
			push_error("Modifiers: %s" % "; ".join(world.errors))
		else:
			campaign.modifiers = world.modifiers
	var sets: Array[GenModifiers] = [campaign.modifiers]
	var players: Array[PlayerFighter] = _session.players()
	if players.is_empty() and _saves.persistent and not campaign.owner.is_empty():
		var owner_save: CharacterSave.Result = _saves.store.load_character(campaign.owner)
		if owner_save.character != null:
			sets.append(owner_save.character.modifiers)
	for player: PlayerFighter in players:
		var character: CharacterSave = _session.character_of(player)
		if character != null:
			sets.append(character.modifiers)
	return GenModifiers.combine(sets)


## The session is moving to `ticket`'s region: a load screen while it builds (but the
## first is built at once), then the region.
func _on_region_changing(ticket: RegionTicket) -> void:
	if _map != null:
		_load_screen.show_for(ticket.display_name())
		# Two frames, so the load screen is drawn before the build holds the frame.
		await get_tree().process_frame
		await get_tree().process_frame
		if _session.region != ticket:
			return  # Another region was asked for meanwhile.
	_enter_region(ticket)
	_load_screen.visible = false


## Replaces the region with `ticket`'s (the same on every machine for one ticket). The
## host clears its enemies, gathers the party at the arrival and spawns the new groups.
func _enter_region(ticket: RegionTicket) -> void:
	var started: int = Time.get_ticks_msec()
	if _session.is_host():
		for fighter: Fighter in _world.fighters.duplicate():
			if fighter.team == Fighter.Team.ENEMIES:
				_world.remove_fighter(fighter)
		for projectile: Projectile in _world.projectiles.duplicate():
			_world.remove_projectile(projectile)
	if _map_overlay != null:
		_map_overlay.queue_free()
		_map_overlay = null
	_explored = null
	_world.terrain = null
	_world.navigation = null
	_travel_to = ""
	_confirm_left = 0.0
	_checkpoint_this_visit = false
	_last_hit.clear()  # Fights stay in the region they were in.
	var errors: PackedStringArray = _stage.build(ticket, _world)
	if not errors.is_empty():
		push_error("Region %s: %s" % [ticket.region_id, "; ".join(errors)])
		_map = null
		if _wipe_travel and _session.is_host():
			_wipe_travel = false
			_session.revive_party(_session.player_spawn)
		_session.region_built()
		return
	_map = _stage.map
	_region = _stage.region
	_modifiers = ticket.modifiers
	_world.terrain = _map
	_world.navigation = _stage.navigation
	_sounds.map = _map
	_sounds.tiles = _stage.tiles
	_style.use_palettes(_stage.view.palettes.names)
	if not _modifiers.is_empty():
		print("Region modifiers: %s" % _modifiers.describe())
	_build_map()
	_saves.track_explored(ticket.region_id if _session.is_host() else "", _explored)
	if _session.is_host():
		var arrival: Vector3 = _stage.arrival_point()
		if ticket.checkpoint >= 0 and _map.checkpoint_point(ticket.checkpoint) != null:
			arrival = _map.checkpoint_point(ticket.checkpoint)
		_session.gather_players(arrival)
		if _wipe_travel:
			_wipe_travel = false
			_session.revive_party(arrival)
		if _region.safe:
			_saves.campaign.respawn.town = ticket.region_id
			_saves.campaign.respawn.town_arrival = ticket.arrival
		_wave = 0
		_spawn_groups()
		_saves.save_campaign()
	_demo_placed = false
	_session.region_built()
	_update_info()
	print("Region %s seed %d: %d rooms, built in %d ms" % [ticket.region_id, ticket.seed_value, _stage.layout.placements.size(), Time.get_ticks_msec() - started])


# --- Travel (E13, Q22) -------------------------------------------------------------------

## Interact beside a drop picks up the nearest one this player may take (Q33), unless a
## downed teammate is near: reviving comes first. The host decides; the item arrives
## with the character's next revision.
func _pickup_input(slot: int, input: CombatInput) -> void:
	var fighter: PlayerFighter = _session.local_player(slot)
	if fighter == null or _revivable_near(fighter) != null:
		return
	var drop: GroundDrop = _session.items.pickup_near(slot)
	if drop == null:
		return
	input.commands.erase(CombatInput.INTERACT)
	_session.items.pick_up(slot, drop.id)
	Sfx.play("ui.press")


## Interact at an exit: the host asks to travel, then confirms with a second press.
## Others are told only the host can, except while the host's player is dead (Q39);
## nobody can while a player is down. A guest's confirmed press asks the host, who
## checks it again.
func _travel_input(slot: int, input: CombatInput) -> void:
	var fighter: PlayerFighter = _session.local_player(slot)
	if _map == null or fighter == null or (_map_overlay != null and _map_overlay.mode == MapOverlay.Mode.FULL):
		return
	var destination: String = _map.exit_near(fighter.global_position, EXIT_RADIUS)
	if destination.is_empty():
		return
	input.commands.erase(CombatInput.INTERACT)
	var problem: String = _session.travel_refusal(fighter)
	if problem.is_empty() and not RegionStage.has_region(destination):
		problem = "Nothing lies beyond yet (%s)" % destination.capitalize()
	if problem.is_empty() and _session.is_host():
		problem = _fight_blocking_travel(fighter)
	if not problem.is_empty():
		_message(problem)
		return
	if _travel_to == destination and _confirm_left > 0.0:
		_travel_to = ""
		_confirm_left = 0.0
		Sfx.play("ui.press")
		_session.request_travel(slot, destination)
		return
	_travel_to = destination
	_confirm_left = CONFIRM_SECONDS
	Sfx.play("ui.toggle")


## Host: `fighter` confirmed travel toward `destination`: checked again here, since a
## guest's request left their machine a moment ago.
func _on_travel_requested(fighter: PlayerFighter, destination: String) -> void:
	var problem: String = _session.travel_refusal(fighter)
	if _map == null or _map.exit_near(fighter.global_position, EXIT_RADIUS + 1.0) != destination:
		problem = "Too far from the way to %s" % destination.capitalize()
	elif problem.is_empty() and not RegionStage.has_region(destination):
		problem = "Nothing lies beyond yet (%s)" % destination.capitalize()
	elif problem.is_empty():
		problem = _fight_blocking_travel(fighter)
	if not problem.is_empty():
		_session.tell(fighter.owner_peer, problem)
		return
	_session.travel(_saves.travel_ticket(destination, _session.region.region_id, _generation_modifiers()))


# --- Down, death and wipes (E20, Q39) ----------------------------------------------------

## A player's name for messages.
static func _who(fighter: PlayerFighter) -> String:
	if fighter == null:
		return "Someone"
	return fighter.player_name if not fighter.player_name.is_empty() else fighter.class_def.display_name


## Host: a standing player in a checkpoint room makes it where a wiped party comes back.
func _track_checkpoint() -> void:
	if not _session.is_host() or _map == null or _session.region == null:
		return
	for fighter: PlayerFighter in _session.players():
		if fighter.dead or fighter.downed:
			continue
		var room: int = _map.checkpoint_at(fighter.global_position)
		if room >= 0:
			_saves.campaign.respawn.checkpoint_region = _session.region.region_id
			_saves.campaign.respawn.checkpoint = room
			_checkpoint_this_visit = true
			return


## Host: the whole party died. It comes back at the checkpoint reached in this region;
## failing that, at the last town it visited; failing that, at the last checkpoint in an
## earlier region; and if it has reached none of those, where it arrived in this
## region. The region's killed enemies come back; travelling regenerates them anyway.
func _respawn_party() -> void:
	var here: RegionTicket = _session.region
	if _map == null or here == null:
		_session.revive_party(_session.player_spawn)  # The E1 arena.
		_reset_groups()
		return
	var respawn: CampaignSave.Respawn = _saves.campaign.respawn
	if _checkpoint_this_visit and respawn.checkpoint_region == here.region_id:
		var point: Variant = _map.checkpoint_point(respawn.checkpoint)
		if point != null:
			_session.revive_party(point)
			_reset_groups()
			return
	if not respawn.town.is_empty() and RegionStage.has_region(respawn.town):
		_wipe_travel = true
		_session.travel(_saves.travel_ticket(respawn.town, respawn.town_arrival, _generation_modifiers()))
		return
	if not respawn.checkpoint_region.is_empty() and RegionStage.has_region(respawn.checkpoint_region):
		_wipe_travel = true
		var ticket: RegionTicket = _saves.travel_ticket(respawn.checkpoint_region, "", _generation_modifiers())
		ticket.checkpoint = respawn.checkpoint
		_session.travel(ticket)
		return
	_session.revive_party(_stage.arrival_point())
	_reset_groups()


## The downed teammate `fighter` could start reviving now, or null.
func _revivable_near(fighter: PlayerFighter) -> PlayerFighter:
	if fighter.dead or fighter.downed or fighter.reviving_id != 0:
		return null
	for other: PlayerFighter in _session.players():
		if other != fighter and other.downed and not other.dead \
				and fighter.flat_distance_to(other) <= DownRules.shared().revive_reach:
			return other
	return null


## Why `fighter` can't travel now, or "": an enemy is fighting them, or they were hit
## in the last FIGHT_SECONDS (Q22's proposed "in combat").
func _fight_blocking_travel(fighter: PlayerFighter) -> String:
	if Time.get_ticks_msec() - _last_hit.get(fighter, -100000) < int(FIGHT_SECONDS * 1000.0):
		return "You can't leave in the middle of a fight"
	for enemy: Fighter in _world.living(Fighter.Team.ENEMIES):
		var spirit: EnemyFighter = enemy as EnemyFighter
		if spirit != null and spirit.target == fighter:
			return "You can't leave in the middle of a fight"
	return ""


## The prompt under the info line: a message, a travel confirmation, an exit's
## offer, or the join prompt.
func _refresh_prompt(delta: float) -> void:
	_message_left = maxf(0.0, _message_left - delta)
	_confirm_left = maxf(0.0, _confirm_left - delta)
	var text: String = ""
	if _message_left > 0.0:
		text = _message_text
	elif _confirm_left > 0.0:
		text = "Travel to %s? Press Interact (E / A) again to go" % _travel_to.capitalize()
	else:
		for slot: int in _schemes:
			var fighter: PlayerFighter = _session.local_player(slot)
			if fighter == null:
				continue
			var downed: PlayerFighter = _revivable_near(fighter)
			if downed != null:
				text = "Hold Interact (E / A) to revive %s" % _who(downed)
				break
			var drop: GroundDrop = _session.items.pickup_near(slot)
			if drop != null:
				text = "Interact (E / A): pick up %s" % drop.describe()
				break
			if _map != null and _session.travel_refusal(fighter).is_empty():
				var destination: String = _map.exit_near(fighter.global_position, EXIT_RADIUS)
				if not destination.is_empty():
					text = "Interact (E / A): travel to %s" % destination.capitalize()
					break
	if text.is_empty():
		_update_prompt()
	else:
		_hud.set_prompt(text)


func _message(text: String) -> void:
	_message_text = text
	_message_left = MESSAGE_SECONDS


## A local player wasn't let in (Q21): they're told why and their slot is freed. A
## joined machine left with nobody in the game goes back to single-player.
func _on_join_refused(slot: int, reason: String) -> void:
	_message("Can't join: %s" % reason)
	_leave_reason = "can't join: %s" % reason
	_schemes.erase(slot)
	for player: PlayerInput in _router.players.players():
		if player.slot == slot:
			_router.players.leave(player)
	if not _session.is_host():
		for other: int in _schemes:
			if _session.local_player(other) != null:
				return
		_network.leave()


## The map over the region.
func _build_map() -> void:
	_explored = ExploredMap.new(_map.size)
	_map_overlay = MapOverlay.new()
	_map_overlay.setup(_map, _explored)
	_hud.add_child(_map_overlay)
	for arg: String in launch.args:
		if arg.begins_with("--map="):
			_map_overlay.mode = maxi(0, ["off", "mini", "full"].find(arg.trim_prefix("--map="))) as MapOverlay.Mode


## The map's controls, taken out of the player's input while they act on the map:
## B cycles the map; on the full map the aim stick or the pointer moves the cursor
## (instead of aiming), and interact or a click teleports the player there.
func _map_input(slot: int, input: CombatInput, delta: float) -> void:
	if _map_overlay == null:
		return
	if input.has_command(CombatInput.MAP):
		_map_overlay.cycle()
		Sfx.play("ui.toggle")
	if _map_overlay.mode != MapOverlay.Mode.FULL:
		_pointer_was_down[slot] = input.primary
		return
	var fighter: PlayerFighter = _session.local_player(slot)
	var go: bool = false
	if input.uses_pointer:
		var at: Variant = _map_overlay.world_at(input.pointer)
		if at != null:
			_map_overlay.cursor = at
			_map_overlay.cursor_visible = true
			go = input.primary and not _pointer_was_down.get(slot, false)
			_pointer_was_down[slot] = input.primary
			input.primary = false
			input.uses_pointer = false
		else:
			_pointer_was_down[slot] = input.primary
	elif input.aim != Vector2.ZERO:
		if not _map_overlay.cursor_visible:
			_map_overlay.cursor = Vector2(fighter.global_position.x, fighter.global_position.z)
		_map_overlay.move_cursor(input.aim * CURSOR_SPEED * delta)
		input.aim = Vector2.ZERO
	input.held_skills.erase(2)
	if input.has_command(CombatInput.skill_command(2)):
		input.commands.erase(CombatInput.skill_command(2))
		_map_overlay.show_all = not _map_overlay.show_all
	input.interact = false
	if input.has_command(CombatInput.INTERACT) and _map_overlay.cursor_visible:
		input.commands.erase(CombatInput.INTERACT)
		go = true
	if go:
		_teleport(fighter, _map_overlay.cursor)


## Dev teleport to the walkable pixel nearest `target` (world x, z). Host only: a
## joined client's position comes from the host.
func _teleport(fighter: PlayerFighter, target: Vector2) -> void:
	if not _session.is_host() or fighter == null:
		return
	var centre: Vector2i = Vector2i(floori(target.x), floori(target.y))
	var found: Variant = _map.nearest_walkable(centre, TELEPORT_SEARCH)
	if found == null:
		return
	var at: Vector2i = found
	var x: float = target.x if at == centre else at.x + 0.5
	var z: float = target.y if at == centre else at.y + 0.5
	fighter.global_position = Vector3(x, _map.ground_height(x, z), z)
	fighter.velocity = Vector3.ZERO


func _process(delta: float) -> void:
	_refresh_prompt(delta)
	if _map_overlay == null or not _map_overlay.visible:
		return
	var markers: Array[MapOverlay.Marker] = []
	var sum: Vector2 = Vector2.ZERO
	var screen_sum: Vector2 = Vector2.ZERO
	var on_screen: int = 0
	var locals: int = 0
	for fighter: PlayerFighter in _session.players():
		var marker: MapOverlay.Marker = MapOverlay.Marker.new()
		marker.at = Vector2(fighter.global_position.x, fighter.global_position.z)
		marker.facing = Vector2(fighter.facing.x, fighter.facing.z)
		marker.color = PlayerColors.of(fighter.color_index)
		markers.append(marker)
		if _session.is_local(fighter):
			sum += marker.at
			locals += 1
			var shown: Variant = _view.screen_point_of(fighter)
			if shown != null:
				screen_sum += shown
				on_screen += 1
	_map_overlay.markers = markers
	if locals > 0:
		_map_overlay.focus = sum / locals
	elif not markers.is_empty():
		_map_overlay.focus = markers[0].at
	# The full map sits the local players' marker on them; with several, on average.
	_map_overlay.anchor = screen_sum / on_screen if on_screen == locals and locals > 0 else null


func _build_floor() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(FLOOR_SIZE, FLOOR_SIZE)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = preload("res://src/combat/arena/arena_floor.gdshader")
	plane.material = material
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.mesh = plane
	add_child(ground)


func _build_pillars() -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(2.0, 3.0, 2.0)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.4, 0.38, 0.36)
	box.material = material
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = box.size
	for at: Vector3 in PILLARS:
		var body: StaticBody3D = StaticBody3D.new()
		body.collision_layer = Fighter.LAYER_WORLD
		body.collision_mask = 0
		var collider: CollisionShape3D = CollisionShape3D.new()
		collider.shape = shape
		collider.position.y = 1.5
		body.add_child(collider)
		var visual: MeshInstance3D = MeshInstance3D.new()
		visual.mesh = box
		visual.position.y = 1.5
		body.add_child(visual)
		add_child(body)
		body.position = at


## Moves the demo bot DEMO_APPROACH metres short of the spawn group it can reach in the
## fewest metres (in a region; the E1 arena's groups are close already).
func _place_demo_bot(bot: PlayerFighter) -> void:
	if _map == null or _world.navigation == null:
		return
	var best: PackedVector3Array = PackedVector3Array()
	var best_length: float = INF
	for spawn: RegionMap.Spawn in _map.spawns:
		var path: PackedVector3Array = _world.navigation.path(2, bot.global_position, spawn.position)
		if path.is_empty() or _flat(path[path.size() - 1] - spawn.position).length() > maxf(GROUP_RADIUS, spawn.radius):
			continue
		var length: float = _path_length(path)
		if length < best_length:
			best_length = length
			best = path
	if best.is_empty() or best_length <= DEMO_APPROACH:
		return
	# Walk back from the group along the path.
	var left: float = DEMO_APPROACH
	for i: int in range(best.size() - 1, 0, -1):
		var leg: Vector2 = _flat(best[i - 1] - best[i])
		if leg.length() >= left:
			_teleport(bot, _flat(best[i]) + leg.normalized() * left)
			return
		left -= leg.length()


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


static func _path_length(path: PackedVector3Array) -> float:
	var length: float = 0.0
	for i: int in range(1, path.size()):
		length += _flat(path[i] - path[i - 1]).length()
	return length


## The demo bot: walk to the nearest enemy (along a navigation path in a region) and
## hold attack; block a Stoic Soul's swing. It keeps aim lock on, so the aim line shows.
func _demo_input(fighter: PlayerFighter) -> CombatInput:
	var input: CombatInput = CombatInput.new()
	if not fighter.aim_locked and not fighter.dead:
		input.commands.append(CombatInput.AIM_LOCK)
	var target: Fighter = _world.closest_opponent(fighter, 80.0 if _map == null else 2000.0)
	if target == null or fighter.dead or fighter.downed:
		return input
	var offset: Vector3 = target.global_position - fighter.global_position
	var toward: Vector2 = Vector2(offset.x, offset.z).normalized()
	if fighter.flat_distance_to(target) > 1.9:
		input.move = toward
		if _world.navigation != null:
			var path: PackedVector3Array = _world.navigation.path(2, fighter.global_position, target.global_position)
			for point: Vector3 in path:
				var step: Vector2 = Vector2(point.x - fighter.global_position.x, point.z - fighter.global_position.z)
				if step.length() > 0.75:
					input.move = step.normalized()
					break
	else:
		input.aim = toward
		input.primary = true
	for enemy: Fighter in _world.living(Fighter.Team.ENEMIES):
		var spirit: EnemyFighter = enemy as EnemyFighter
		if spirit != null and spirit.def.guard != null and spirit.timeline.phase == ActionTimeline.Phase.WIND_UP \
				and spirit.timeline.progress() > 0.6 and spirit.flat_distance_to(fighter) < 3.5:
			var to_spirit: Vector3 = spirit.global_position - fighter.global_position
			input.aim = Vector2(to_spirit.x, to_spirit.z).normalized()
			input.primary = false
			input.secondary = true
	return input


# --- Menus (E16) -------------------------------------------------------------------------

## Pauses the game while a menu is open, unless another machine is connected (Q34).
func _pause(menu_open: bool) -> void:
	get_tree().paused = menu_open and not _online()


func _online() -> bool:
	return not multiplayer.get_peers().is_empty()


func _on_menu_closed() -> void:
	_pause(_menus.is_open() or _inventory.any_open())
	for scheme: ControlScheme in _schemes.values():
		scheme.read()  # Presses made in the menu don't act once it's gone.
	_update_info()


## A controller's GUID (how a reconnecting controller finds its slot), or "".
static func _guid(device: int) -> String:
	return Input.get_joy_guid(device) if Input.get_connected_joypads().has(device) else ""


func _player_input(slot: int) -> PlayerInput:
	for player: PlayerInput in _router.players.players():
		if player.slot == slot:
			return player
	return null


## The pause menu for the player in `slot`.
func _open_pause(slot: int) -> void:
	var player: PlayerInput = _player_input(slot)
	if _menus.is_open() or player == null:
		return
	_menus.open(_pause_page(slot), slot, player.device)
	_pause(true)


func _pause_page(slot: int) -> MenuPage:
	var character: CharacterSave = _session.local_character(slot)
	var who: String = character.name if character != null else "Player %d" % (slot + 1)
	var page: MenuPage = MenuPage.new("Paused" if not _online() else "Menu", "" if not _online() else "The game goes on while friends are connected.")
	page.add_button("Resume", _menus.close)
	if _session.is_host() and MainMenu.can_network():
		match _network.state:
			SessionNetwork.State.OFFLINE:
				var safe: bool = _session.host_in_safe_area()
				page.add_button("Open to multiplayer" if safe else "Open to multiplayer (only in a town or checkpoint)", func() -> void:
					var error: Error = _network.open_to_friends(launch.port)
					if error != OK:
						page.set_note("Couldn't open the game: %s" % error_string(error))
						return
					_refresh_pause(slot), safe)
			SessionNetwork.State.OPENING:
				page.add_label("Opening to friends...")
				get_tree().create_timer(0.5, true).timeout.connect(_refresh_pause.bind(slot))
			SessionNetwork.State.HOSTING:
				var reach: String = "" if _network.upnp_problem.is_empty() else " (local network only)"
				page.add_label("Join code%s:\n%s" % [reach, _network.join_code])
				if not OS.has_feature("web"):
					page.add_button("Copy the code", func() -> void: DisplayServer.clipboard_set(_network.join_code))
	page.add_button("Settings", func() -> void: _menus.push(SettingsPage.make(_menus.stack, Settings)))
	var dev: Label = page.add_label("Dev")
	dev.add_theme_font_size_override("font_size", 15)
	page.add_button("Change class", func() -> void:
		_cycle_class(slot)
		_menus.close())
	if _session.is_host():
		page.add_button("Respawn enemies", func() -> void:
			_respawn_groups()
			_menus.close())
		page.add_button("Gain a level", func() -> void:
			var fighter: PlayerFighter = _session.local_player(slot)
			if fighter != null:
				_session.grant_xp(fighter, ProgressionTable.shared().xp_to_next(fighter.level) - fighter.xp)
			_menus.close())
		page.add_button("Go down", func() -> void:
			var fighter: PlayerFighter = _session.local_player(slot)
			if fighter != null and not fighter.downed and not fighter.dead:
				fighter.receive_periodic_damage(fighter.hp + fighter.max_hp)
			_menus.close())
	if _session.is_host() and slot == _host_slot():
		page.add_button("Leave Game and End Session", func() -> void: _menus.push(_confirm_end_page()))
	else:
		page.add_button("Leave Game (\"%s\")" % who, _leave_player.bind(slot))
	return page


## The inventory (Start) for the player in `slot` (E11, Q32): half the screen each for
## two local players; a third is told to wait. With attribute points to spend, the
## attribute screen comes first (Q40), as before.
func _open_inventory(slot: int) -> void:
	var player: PlayerInput = _player_input(slot)
	var fighter: PlayerFighter = _session.local_player(slot)
	if _menus.is_open() or player == null or fighter == null or _inventory.is_open_for(slot):
		return
	if not _inventory.any_open() and ProgressionTable.shared().unspent_attribute_points(fighter.level, fighter.attribute_points) > 0:
		_open_character(slot)
		return
	var refusal: String = _inventory.open_refusal(slot)
	if not refusal.is_empty():
		_message(refusal)
		return
	if _inventory.open(slot, player):
		_pause(true)


## The attribute and skills screens for the player in `slot` (E17, Q40), from the
## inventory's Character page.
func _open_character(slot: int) -> void:
	var player: PlayerInput = _player_input(slot)
	if _menus.is_open() or player == null:
		return
	var page: MenuPage = CharacterMenus.open_page(_menus.stack, _session, slot, _menus.close)
	if page != null:
		_menus.open(page, slot, player.device)
		_pause(true)


## A level-up is announced; this machine's players are told how to spend the points.
func _on_progress_changed(fighter: PlayerFighter, levels_gained: int) -> void:
	if levels_gained <= 0:
		return
	var who: String = fighter.player_name if not fighter.player_name.is_empty() else fighter.class_def.display_name
	var hint: String = ": Start (Tab) to spend points" if _session.is_local(fighter) else ""
	_message("%s reached level %d%s" % [who, fighter.level, hint])
	Sfx.play("ui.join")


## Shows the pause page again for a changed network state.
func _refresh_pause(slot: int) -> void:
	if _menus.is_open() and _menus.owner_slot == slot and _menus.stack.depth() == 1:
		_menus.stack.replace(_pause_page(slot))


func _confirm_end_page() -> MenuPage:
	var page: MenuPage = MenuPage.new("End the session?", "Everyone leaves, and the campaign is saved." if _online() else "The campaign is saved.")
	page.add_button("Keep playing", _menus.stack.pop)
	page.add_button("End the session", func() -> void: _leave_game(""))
	return page


## The host's own player: the first local player on the host's machine (the campaign's
## character, Q21).
func _host_slot() -> int:
	var slots: Array[int] = []
	for slot: int in _schemes:
		if _session.local_player(slot) != null:
			slots.append(slot)
	slots.sort()
	return slots[0] if not slots.is_empty() else -1


## One local player leaves; the session goes on. A guest machine left with nobody in
## the game leaves the session (ui.md's proposed rule) and goes back to the menu.
func _leave_player(slot: int) -> void:
	_menus.close()
	_inventory.close(slot)
	_session.leave_local_player(slot)
	_schemes.erase(slot)
	var player: PlayerInput = _player_input(slot)
	if player != null:
		_router.players.leave(player)
	_update_prompt()
	if not _session.is_host() and _session.players().filter(func(f: PlayerFighter) -> bool: return _session.is_local(f)).is_empty():
		_network.leave()
		if launch.from_menu:
			_leave_game("")


## Ends this machine's game: saves, closes the session and goes back to the main menu.
func _leave_game(message: String) -> void:
	if not is_inside_tree():
		return
	_menus.close()
	_inventory.close_all()
	_saves.save_campaign()
	_network.close_to_friends()
	if _network.state == SessionNetwork.State.JOINING or _network.state == SessionNetwork.State.JOINED:
		_network.leave()
	get_tree().paused = false
	if left.get_connections().is_empty():
		get_tree().change_scene_to_file.call_deferred("res://src/main.tscn")
	else:
		left.emit(message)


## A local player pressed Start to join (Q21): they choose a saved character that isn't
## in the session, or make one; then they join with it.
func _open_picker(device: int) -> void:
	var taken: PackedStringArray = PackedStringArray()
	for fighter: PlayerFighter in _session.players():
		var character: CharacterSave = _session.character_of(fighter)
		if character != null:
			taken.append(character.id)
	var page: MenuPage = SaveMenus.character_page(_menus.stack, _saves.store, "Join as", taken, device == LocalPlayers.KEYBOARD_MOUSE, func(character: CharacterSave) -> void:
		_menus.close()
		_next_character = character
		_router.players.join(device, _guid(device)))
	_menus.open(page, -1, device)
	_pause(true)
