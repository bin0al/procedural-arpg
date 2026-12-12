extends GutTest
## Basic audio (E15, Q30): synthesized clips, the sound bank's definitions, and which
## event a hit plays.

const RECIPE: Dictionary = {"length": 0.2, "parts": [
	{"kind": "noise", "gain": 0.6, "attack": 0.002, "decay": 0.05, "lowpass": 2000, "highpass": 200},
	{"kind": "tone", "wave": "sine", "gain": 0.5, "attack": 0.001, "decay": 0.08, "from": 160, "to": 60},
]}


static func _peak(samples: PackedFloat32Array) -> float:
	var peak: float = 0.0
	for s: float in samples:
		peak = maxf(peak, absf(s))
	return peak


func test_synth_is_deterministic_and_variants_differ() -> void:
	var a: PackedFloat32Array = SoundSynth.render(RECIPE, 1)
	assert_eq(a, SoundSynth.render(RECIPE, 1), "same seed, same clip")
	assert_ne(a, SoundSynth.render(RECIPE, 2), "another variant differs")
	assert_eq(a.size(), ceili(0.2 * SoundSynth.RATE))


func test_synth_clips_are_audible_and_end_silent() -> void:
	var samples: PackedFloat32Array = SoundSynth.render(RECIPE, 3)
	assert_gt(_peak(samples), 0.1)
	assert_almost_eq(samples[samples.size() - 1], 0.0, 0.0001, "fades out without a click")


func test_streams_are_16_bit_mono() -> void:
	var wav: AudioStreamWAV = SoundSynth.stream(RECIPE, 1)
	assert_eq(wav.format, AudioStreamWAV.FORMAT_16_BITS)
	assert_false(wav.stereo)
	assert_eq(wav.mix_rate, SoundSynth.RATE)
	assert_eq(wav.data.size(), ceili(0.2 * SoundSynth.RATE) * 2)
	assert_almost_eq(wav.get_length(), 0.2, 0.001)


func test_the_shipped_bank_loads_and_covers_every_hook() -> void:
	var loaded: SoundBank.Result = SoundBank.load_file()
	assert_eq(loaded.errors, PackedStringArray())
	if loaded.bank == null:
		return
	var needed: Array[String] = ["hit.spirit", "hit.player", "hit.block", "hit.parry", "death.spirit", "death.player", "explosion", "ui.focus", "ui.press", "ui.join", "ui.toggle"]
	for material: String in TileRegistry.MATERIALS:
		needed.append("step." + material)
	needed.append("step." + CombatSounds.DEFAULT_MATERIAL)
	for event_name: String in needed:
		assert_true(loaded.bank.events.has(event_name), "has %s" % event_name)
	for event: SoundBank.Event in loaded.bank.events.values():
		for l: int in event.layers.size():
			for v: int in event.layers[l].variants:
				var samples: PackedFloat32Array = SoundSynth.render(event.layers[l].recipe, SoundBank.variant_seed(event.name, l, v))
				assert_gt(_peak(samples), 0.02, "%s layer %d variant %d is audible" % [event.name, l, v])
				assert_lte(_peak(samples), 1.0, "%s layer %d variant %d doesn't clip" % [event.name, l, v])


func test_the_bank_rejects_bad_definitions() -> void:
	var cases: Dictionary[String, Dictionary] = {
		"unknown field \"layer\"": {"bus": "SFX", "layer": [], "layers": [{"synth": RECIPE}]},
		"\"layers\" must be a non-empty list": {"layers": []},
		"\"bus\" must be one of": {"bus": "Music", "layers": [{"synth": RECIPE}]},
		"\"pitch\" must be [least, most]": {"layers": [{"pitch": [1.2, 0.8], "synth": RECIPE}]},
		"\"synth\" must be a recipe object": {"layers": [{"variants": 2}]},
		"\"decay\" is required": {"layers": [{"synth": {"length": 0.1, "parts": [{"kind": "tone", "gain": 0.5, "from": 200}]}}]},
		"\"wave\" must be one of": {"layers": [{"synth": {"length": 0.1, "parts": [{"kind": "tone", "gain": 0.5, "decay": 0.1, "from": 200, "wave": "pulse"}]}}]},
		"must be an object with \"kind\"": {"layers": [{"synth": {"length": 0.1, "parts": [{"kind": "click"}]}}]},
	}
	for expected: String in cases:
		var text: String = JSON.stringify({"format_version": 1, "events": {"test": cases[expected]}})
		var result: SoundBank.Result = SoundBank.parse(text, "test.json")
		assert_null(result.bank, expected)
		assert_eq(result.errors.size(), 1, "%s: %s" % [expected, result.errors])
		if result.errors.size() == 1:
			assert_string_contains(result.errors[0], expected)


func test_bank_streams_are_cached() -> void:
	var bank: SoundBank = SoundBank.parse(JSON.stringify({"format_version": 1, "events": {"test": {"layers": [{"variants": 2, "synth": RECIPE}]}}}), "test.json").bank
	var event: SoundBank.Event = bank.events["test"]
	assert_same(bank.stream(event, 0, 1), bank.stream(event, 0, 1))
	assert_ne(bank.stream(event, 0, 0).data, bank.stream(event, 0, 1).data)


func test_hits_pick_their_event() -> void:
	var spirit: Fighter = autofree(Fighter.new())
	spirit.team = Fighter.Team.ENEMIES
	var player: Fighter = autofree(Fighter.new())
	player.team = Fighter.Team.PLAYERS
	var result: HitResult = HitResult.new()
	result.target = spirit
	assert_eq(CombatSounds.hit_event(result), "hit.spirit")
	result.target = player
	assert_eq(CombatSounds.hit_event(result), "hit.player")
	result.blocked = true
	assert_eq(CombatSounds.hit_event(result), "hit.block")
	result.parried = true
	assert_eq(CombatSounds.hit_event(result), "hit.parry")
	result.periodic = true
	assert_eq(CombatSounds.hit_event(result), "", "damage over time is silent")
