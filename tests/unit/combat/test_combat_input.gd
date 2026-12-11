extends GutTest
## CombatInput's wire format: what a client sends the host every tick.


func test_held_state_round_trips() -> void:
	var input: CombatInput = CombatInput.new()
	input.move = Vector2(0.6, -0.8)
	input.aim = Vector2(0.0, 1.0)
	input.primary = true
	input.modifier = true
	input.held_skills = [2, 6] as Array[int]
	var bytes: PackedByteArray = input.encode_state()
	assert_eq(bytes.size(), CombatInput.STATE_BYTES)
	var decoded: CombatInput = CombatInput.decode_state(bytes)
	assert_almost_eq(decoded.move, input.move, Vector2(0.0001, 0.0001))
	assert_eq(decoded.aim, input.aim)
	assert_true(decoded.primary)
	assert_false(decoded.secondary)
	assert_true(decoded.modifier)
	assert_eq(decoded.held_skills, [2, 6] as Array[int])
	assert_false(decoded.has_aim_point)


func test_aim_point_round_trips() -> void:
	var input: CombatInput = CombatInput.new()
	input.uses_pointer = true
	input.has_aim_point = true
	input.aim_point = Vector3(12.5, 0.0, -3.25)
	var decoded: CombatInput = CombatInput.decode_state(input.encode_state())
	assert_true(decoded.uses_pointer)
	assert_true(decoded.has_aim_point)
	assert_eq(decoded.aim_point, input.aim_point)


func test_commands_are_not_in_the_held_state() -> void:
	var input: CombatInput = CombatInput.new()
	input.commands.append(CombatInput.SWAP_WEAPON)
	assert_true(CombatInput.decode_state(input.encode_state()).commands.is_empty())
	assert_true(input.copy_state().commands.is_empty())


func test_out_of_range_values_are_clamped() -> void:
	var input: CombatInput = CombatInput.new()
	input.move = Vector2(5.0, 0.0)
	input.aim = Vector2(0.0, 3.0)
	var decoded: CombatInput = CombatInput.decode_state(input.encode_state())
	assert_almost_eq(decoded.move.length(), 1.0, 0.0001)
	assert_almost_eq(decoded.aim.length(), 1.0, 0.0001)


func test_malformed_bytes_are_rejected() -> void:
	assert_null(CombatInput.decode_state(PackedByteArray()))
	assert_null(CombatInput.decode_state(PackedByteArray([1, 2, 3])))
	var input: CombatInput = CombatInput.new()
	input.has_aim_point = true
	var truncated: PackedByteArray = input.encode_state().slice(0, CombatInput.STATE_BYTES)
	assert_null(CombatInput.decode_state(truncated), "flagged an aim point it doesn't carry")


func test_every_slot_command_is_known() -> void:
	var known: Array[StringName] = CombatInput.known_commands()
	assert_true(known.has(CombatInput.skill_command(6)))
	assert_true(known.has(CombatInput.item_command(8)))
	assert_false(known.has(&"skill_7"))
