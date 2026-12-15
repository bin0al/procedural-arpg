extends GutTest
## Character animation (E9): the motion table (data/animation/motions.json), how an
## action's phases map onto its clips at any attack speed, what CharacterAnimator shows
## for each fighter state, and that BodyView's AnimationTree poses the skeleton.

const STEP: float = 1.0 / 60.0
const CLASSES: Array[PlayerClassDef] = [
	preload("res://data/combat/classes/knight.tres"),
	preload("res://data/combat/classes/ranger.tres"),
	preload("res://data/combat/classes/scholar.tres"),
	preload("res://data/combat/classes/barbarian.tres"),
]
const KNIGHT: PlayerClassDef = preload("res://data/combat/classes/knight.tres")

var table: MotionTable = MotionTable.shared()


# --- The motion table -------------------------------------------------------------------

func test_the_table_loads_and_every_clip_it_names_exists() -> void:
	var result: MotionTable.Result = MotionTable.load_file()
	assert_eq(result.errors, PackedStringArray())
	var libraries: Dictionary[StringName, AnimationLibrary] = table.animation_libraries()
	assert_eq(libraries.size(), table.libraries.size(), "every clip set loads")
	for clip: String in table.clips():
		var prefix: StringName = StringName(clip.get_slice("/", 0))
		var library: AnimationLibrary = libraries.get(prefix)
		assert_true(library != null and library.has_animation(StringName(clip.get_slice("/", 1))), "%s exists" % clip)


func test_segments_stay_inside_their_clips() -> void:
	var libraries: Dictionary[StringName, AnimationLibrary] = table.animation_libraries()
	var tracks: Array[MotionTable.Track] = [table.hit, table.down, table.revive, table.death]
	for motion: MotionTable.ActionMotion in table.actions.values():
		for variant: Dictionary in motion.variants:
			for track: MotionTable.Track in variant.values():
				tracks.append(track)
	for guard: MotionTable.GuardMotion in table.guards.values():
		tracks.append(guard.raise)
	for track: MotionTable.Track in tracks:
		for segment: MotionTable.Segment in track.segments:
			var clip: String = String(segment.clip)
			var library: AnimationLibrary = libraries[StringName(clip.get_slice("/", 0))]
			var length: float = library.get_animation(StringName(clip.get_slice("/", 1))).length
			assert_true(segment.to <= length + 0.01, "%s ends by %.3f (asks %.3f)" % [clip, length, segment.to])


func test_every_class_action_and_guard_names_a_known_motion() -> void:
	for def: PlayerClassDef in CLASSES:
		var specs: Array[ActionSpec] = []
		for weapon: WeaponSet in def.weapon_sets:
			specs.append(weapon.primary)
			specs.append(weapon.secondary)
			if weapon.guard != null:
				assert_true(table.guards.has(weapon.guard.motion), "%s's guard has a motion" % weapon.display_name)
		specs.append_array(def.skills)
		for spec: ActionSpec in specs:
			if spec != null and spec.motion != &"":
				assert_true(table.actions.has(spec.motion), "%s: %s is in the table" % [spec.display_name, spec.motion])


func test_the_m1_set_has_its_motions() -> void:
	var knight_sword: ActionSpec = KNIGHT.weapon_sets[0].primary
	assert_eq(knight_sword.motion, &"sword_1h")
	assert_eq(KNIGHT.weapon_sets[1].primary.motion, &"crossbow_fire")
	assert_eq(KNIGHT.weapon_sets[1].secondary.motion, &"crossbow_reload")
	assert_true((table.actions[&"crossbow_fire"] as MotionTable.ActionMotion).stand_in, "pistol clips stand in")
	for guard: MotionTable.GuardMotion in table.guards.values():
		assert_true(guard.parry.is_empty(), "parries wait for hand-keyed clips: the block shows")


func test_broken_tables_are_refused() -> void:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MotionTable.PATH))
	var cases: Dictionary[String, Callable] = {
		"unknown field": func(d: Dictionary) -> void: d["poses"] = {},
		"format_version": func(d: Dictionary) -> void: d["format_version"] = 2,
		"no library \"gestures\"": func(d: Dictionary) -> void: d["reactions"]["hit"] = [["gestures/Wave", 0.0, 1.0]],
		"each segment is [clip, from, to]": func(d: Dictionary) -> void: d["reactions"]["hit"] = [["reactions/Hit_Chest", 0.0]],
		"0 <= from <= to": func(d: Dictionary) -> void: d["reactions"]["hit"] = [["reactions/Hit_Chest", 0.3, 0.1]],
		"unknown phase \"charge\"": func(d: Dictionary) -> void: d["actions"]["sword_1h"]["variants"][0]["charge"] = [],
		"walk_speed must be below": func(d: Dictionary) -> void: d["locomotion"]["walk_speed"] = 9.0,
		"locomotion.jog.bwd_left": func(d: Dictionary) -> void: d["locomotion"]["jog"].erase("bwd_left"),
		"raise needs a clip": func(d: Dictionary) -> void: d["guards"]["shield_block"]["raise"] = [],
	}
	for expected: String in cases:
		var data: Dictionary = good.duplicate(true)
		cases[expected].call(data)
		var result: MotionTable.Result = MotionTable.parse(JSON.stringify(data), "motions.json")
		assert_null(result.table, expected)
		assert_string_contains("; ".join(result.errors), expected)


# --- Phases onto clips ------------------------------------------------------------------

func test_each_phase_maps_onto_its_part_of_the_clip() -> void:
	var sword: MotionTable.ActionMotion = table.actions[&"sword_1h"]
	var swing: StringName = &"melee/Sword_Regular_A"
	_assert_pose(sword.pose(0, ActionTimeline.Phase.WIND_UP, 0.0, 0.3), swing, 0.0)
	_assert_pose(sword.pose(0, ActionTimeline.Phase.WIND_UP, 1.0, 0.3), swing, 0.17)
	_assert_pose(sword.pose(0, ActionTimeline.Phase.ACTIVE, 0.0, 0.15), swing, 0.17)
	_assert_pose(sword.pose(0, ActionTimeline.Phase.ACTIVE, 1.0, 0.15), swing, 0.3)
	_assert_pose(sword.pose(0, ActionTimeline.Phase.HIT_STOP, 0.5, 0.1), swing, 0.3)
	_assert_pose(sword.pose(0, ActionTimeline.Phase.RECOVERY, 0.0, 0.4), swing, 0.3)
	_assert_pose(sword.pose(0, ActionTimeline.Phase.RECOVERY, 1.0, 0.4), &"melee/Sword_Regular_A_Rec", 0.5)
	_assert_pose(sword.pose(1, ActionTimeline.Phase.ACTIVE, 0.0, 0.15), &"melee/Sword_Regular_B", 0.18)
	_assert_pose(sword.pose(2, ActionTimeline.Phase.ACTIVE, 0.0, 0.15), swing, 0.17)


func test_the_strike_lines_up_with_the_active_phase_at_any_attack_speed() -> void:
	var spec: ActionSpec = KNIGHT.weapon_sets[0].primary
	var sword: MotionTable.ActionMotion = table.actions[spec.motion]
	var strike: MotionTable.Segment = (sword.variants[0]["active"] as MotionTable.Track).segments[0]
	var no_begin: Callable = func() -> void: pass
	var one_hit: Callable = func() -> int: return 1
	for rate: float in [0.7, 1.0, 1.3, 2.0]:
		var timeline: ActionTimeline = ActionTimeline.new()
		timeline.start(spec)
		timeline.rate = rate
		var seen_active: bool = false
		for i: int in 600:
			if timeline.is_idle():
				break
			var pose: MotionTable.ClipTime = sword.pose(0, timeline.phase, timeline.progress(), timeline.phase_length())
			match timeline.phase:
				ActionTimeline.Phase.WIND_UP:
					assert_true(pose.clip == strike.clip and pose.time <= strike.from + 0.0001, "rate %s: winding up before the strike" % rate)
				ActionTimeline.Phase.ACTIVE:
					seen_active = true
					assert_true(pose.time >= strike.from - 0.0001 and pose.time <= strike.to + 0.0001, "rate %s: striking in the active phase" % rate)
				ActionTimeline.Phase.RECOVERY:
					assert_true(pose.clip != strike.clip or pose.time >= strike.to - 0.0001, "rate %s: recovering after the strike" % rate)
			timeline.advance(STEP, no_begin, one_hit)
		assert_true(seen_active, "rate %s reached its active phase" % rate)
		assert_true(timeline.is_idle(), "rate %s finished" % rate)


func test_natural_phases_play_at_clip_speed_and_loop() -> void:
	var channel: MotionTable.ActionMotion = table.actions[&"channel"]
	var early: MotionTable.ClipTime = channel.pose(0, ActionTimeline.Phase.WIND_UP, 0.05, 5.0)
	_assert_pose(early, &"ranged_magic/Spell_Double_Enter", 0.25)
	var late: MotionTable.ClipTime = channel.pose(0, ActionTimeline.Phase.WIND_UP, 0.9, 5.0)
	assert_eq(late.clip, &"ranged_magic/Spell_Double_Idle")
	assert_almost_eq(late.time, fmod(4.5 - 0.633, 2.1), 0.001, "loops the idle")


func test_an_empty_phase_holds_the_neighbouring_pose() -> void:
	var reload: MotionTable.ActionMotion = table.actions[&"crossbow_reload"]
	_assert_pose(reload.pose(0, ActionTimeline.Phase.ACTIVE, 0.5, 0.0), &"ranged_magic/Pistol_Reload", 1.5)


# --- What the animator shows ------------------------------------------------------------

func test_actions_show_their_motion_and_alternate_variants() -> void:
	var knight: PlayerFighter = _player()
	var animator: CharacterAnimator = CharacterAnimator.new(table)
	animator.update(knight, STEP, 0.0)
	assert_true(animator.pose.is_empty(), "idle: locomotion only")
	var spec: ActionSpec = KNIGHT.weapon_sets[0].primary
	var clips: Array[StringName] = []
	for swing: int in 2:
		knight.timeline.start(spec)
		knight.timeline.phase = ActionTimeline.Phase.ACTIVE
		animator.update(knight, STEP, 0.0)
		clips.append(animator.pose.clip)
		assert_true(animator.full_body, "standing still: the whole body")
		animator.update(knight, STEP, 4.0)
		assert_false(animator.full_body, "moving: the upper body only")
		knight.timeline.phase = ActionTimeline.Phase.RECOVERY
		animator.update(knight, STEP, 0.0)
	assert_eq(clips, [&"melee/Sword_Regular_B", &"melee/Sword_Regular_A"] as Array[StringName], "swings alternate")


func test_a_raised_guard_shows_the_block() -> void:
	var knight: PlayerFighter = _player()
	var animator: CharacterAnimator = CharacterAnimator.new(table)
	knight.guard = KNIGHT.weapon_sets[0].guard
	animator.update(knight, STEP, 0.0)
	assert_eq(animator.pose.clip, &"melee/Sword_Block")


func test_down_revive_and_death() -> void:
	var knight: PlayerFighter = _player()
	var animator: CharacterAnimator = CharacterAnimator.new(table)
	animator.update(knight, STEP, 0.0)
	knight.downed = true
	animator.update(knight, STEP, 0.0)
	_assert_pose(animator.pose, &"reactions/IdleToLay", 0.0)
	assert_true(animator.full_body)
	for i: int in 240:
		animator.update(knight, STEP, 0.0)
	_assert_pose(animator.pose, &"reactions/IdleToLay", 3.0)
	knight.downed = false
	animator.update(knight, STEP, 0.0)
	assert_eq(animator.pose.clip, &"reactions/LayToIdle", "getting up")
	animator.update(knight, STEP, 4.0)
	assert_true(animator.pose.is_empty(), "moving off cuts the get-up short")

	knight.downed = true
	animator.update(knight, STEP, 0.0)
	knight.downed = false
	knight.dead = true
	animator.update(knight, STEP, 0.0)
	_assert_pose(animator.pose, &"reactions/IdleToLay", 3.0)

	var standing: PlayerFighter = _player()
	var other: CharacterAnimator = CharacterAnimator.new(table)
	other.update(standing, STEP, 0.0)
	standing.dead = true
	other.update(standing, STEP, 0.0)
	assert_eq(other.pose.clip, &"reactions/Death01", "dying on their feet")


func test_already_down_when_first_seen_lies_there() -> void:
	var knight: PlayerFighter = _player()
	knight.downed = true
	var animator: CharacterAnimator = CharacterAnimator.new(table)
	animator.update(knight, STEP, 0.0)
	_assert_pose(animator.pose, &"reactions/IdleToLay", 3.0)


func test_hits_react_unless_blocked() -> void:
	var knight: PlayerFighter = _player()
	var animator: CharacterAnimator = CharacterAnimator.new(table)
	var blocked: HitResult = HitResult.new()
	blocked.blocked = true
	animator.on_hit(blocked)
	animator.update(knight, STEP, 0.0)
	assert_true(animator.pose.is_empty(), "a block isn't a hit react")
	animator.on_hit(HitResult.new())
	animator.update(knight, STEP, 0.0)
	assert_eq(animator.pose.clip, &"reactions/Hit_Chest")
	for i: int in 30:
		animator.update(knight, STEP, 0.0)
	assert_true(animator.pose.is_empty(), "and it ends")


# --- The body ---------------------------------------------------------------------------

func test_the_body_poses_its_skeleton_from_the_tree() -> void:
	var body: BodyView = BodyView.new()
	add_child_autofree(body)
	body.setup(&"f", BodyView.SKIN_TONES[1], table)
	assert_not_null(body.skeleton)
	assert_eq(body.material.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA, "out of the dither pass")
	assert_eq(body.material.render_priority, WorldStyle.EXCLUDED_PRIORITY)
	var arm: int = body.skeleton.find_bone(&"RightUpperArm")
	assert_true(arm >= 0)
	body.show_pose(MotionTable.ClipTime.new(&"melee/Sword_Regular_A", 0.0), true)
	_settle(body)
	var before: Quaternion = body.skeleton.get_bone_pose_rotation(arm)
	body.show_pose(MotionTable.ClipTime.new(&"melee/Sword_Regular_A", 0.25), true)
	_settle(body)
	var during: Quaternion = body.skeleton.get_bone_pose_rotation(arm)
	assert_gt(before.angle_to(during), 0.1, "the swing moves the arm")
	body.show_pose(MotionTable.ClipTime.new(&"melee/Sword_Regular_A", 0.25), true)
	_settle(body)
	assert_lt(body.skeleton.get_bone_pose_rotation(arm).angle_to(during), 0.01, "a seeked slot holds its time")


func test_players_get_bodies_and_enemies_stay_spirits() -> void:
	var world: CombatWorld = CombatWorld.new()
	add_child_autofree(world)
	var knight: PlayerFighter = PlayerFighter.new()
	knight.setup(KNIGHT, 0)
	world.add_fighter(knight, Vector3.ZERO)
	var view: FighterView = FighterView.new()
	knight.add_child(view)
	view.setup(knight, KNIGHT.color, false)
	assert_not_null(view.find_child("Body", true, false) as BodyView, "a player is a body")
	var enemy: EnemyFighter = EnemyFighter.new()
	enemy.setup(EnemyDef.load_id("furious_soul"), Seeds.make_rng(1))
	world.add_fighter(enemy, Vector3(4.0, 0.0, 0.0))
	var enemy_view: FighterView = FighterView.new()
	enemy.add_child(enemy_view)
	enemy_view.setup(enemy, Color.RED, true)
	assert_null(enemy_view.find_child("Body", true, false), "an enemy is still a spirit")


## The E10 hook: the body hears of every gear change (it builds no meshes yet).
func test_the_body_is_told_what_gear_to_show() -> void:
	var world: CombatWorld = CombatWorld.new()
	add_child_autofree(world)
	var knight: PlayerFighter = PlayerFighter.new()
	knight.setup(KNIGHT, 0)
	world.add_fighter(knight, Vector3.ZERO)
	var view: FighterView = FighterView.new()
	knight.add_child(view)
	view.setup(knight, KNIGHT.color, false)
	var body: BodyView = view.find_child("Body", true, false) as BodyView
	assert_eq(body.shown_gear.size(), 0)
	var worn: Equipment = Equipment.new()
	worn.equip(Item.make("leather_cap", 5), &"helmet", ItemCatalog.shared())
	knight.set_equipment(worn)
	assert_eq(body.shown_gear, {&"helmet": "leather_cap#5"} as Dictionary[StringName, String])
	knight.set_equipment(Equipment.new())
	assert_eq(body.shown_gear.size(), 0)


func _player() -> PlayerFighter:
	var player: PlayerFighter = PlayerFighter.new()
	player.setup(KNIGHT, 0)
	autofree(player)
	return player


## Moves the cross-fades to their ends and applies the tree.
func _settle(body: BodyView) -> void:
	body._process(1.0)
	body.tree.advance(0.0)


func _assert_pose(pose: MotionTable.ClipTime, clip: StringName, time: float) -> void:
	assert_eq(pose.clip, clip)
	assert_almost_eq(pose.time, time, 0.002, String(clip))
