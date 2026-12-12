class_name SoundSynth
extends RefCounted
## Synthesizes M1's placeholder sounds from small recipes (Q30, docs/systems/audio.md):
## parts of filtered noise or swept tones, each with an attack and an exponential decay,
## summed into one mono 16-bit clip. Pure: (recipe, seed) -> samples. Each variant of a
## layer has its own seed, which changes the noise and nudges pitch and decay, so
## variants differ the way takes of one recorded sound do.
##
## A recipe (validated by SoundBank):
##   {"length": 0.3, "parts": [
##     {"kind": "noise", "gain": 0.7, "attack": 0.002, "decay": 0.05, "lowpass": 2500, "highpass": 300, "brown": false},
##     {"kind": "tone", "wave": "sine", "gain": 0.5, "attack": 0.001, "decay": 0.12, "from": 160, "to": 60}]}
## Times are seconds, frequencies hertz. `lowpass` and `highpass` are optional (0 for
## none); a tone sweeps exponentially from `from` to `to` over the clip.

const RATE: int = 22050
## A variant's tone frequencies and decays vary by up to these fractions.
const VARY_PITCH: float = 0.06
const VARY_DECAY: float = 0.15
## The last few milliseconds fade out, so a clip never ends on a click.
const FADE_OUT: float = 0.005
const WAVES: Array[String] = ["sine", "triangle", "square", "saw"]


## The clip's samples, from -1 to 1.
static func render(recipe: Dictionary, seed_value: int) -> PackedFloat32Array:
	var rng: RandomNumberGenerator = Seeds.make_rng(seed_value)
	var count: int = maxi(1, ceili(float(recipe.length) * RATE))
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(count)
	for part: Dictionary in recipe.parts:
		var gain: float = float(part.gain)
		var attack: float = maxf(float(part.get("attack", 0.0)), 1.0 / RATE)
		var decay: float = float(part.decay) * (1.0 + rng.randf_range(-VARY_DECAY, VARY_DECAY))
		if part.kind == "noise":
			_add_noise(out, part, gain, attack, decay, rng)
		else:
			_add_tone(out, part, gain, attack, decay, float(recipe.length), rng)
	var fade: int = mini(count, ceili(FADE_OUT * RATE))
	for i: int in fade:
		out[count - 1 - i] *= float(i) / fade
	return out


## The clip as a stream Godot can play.
static func stream(recipe: Dictionary, seed_value: int) -> AudioStreamWAV:
	var samples: PackedFloat32Array = render(recipe, seed_value)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i: int in samples.size():
		bytes.encode_s16(i * 2, clampi(roundi(samples[i] * 32767.0), -32768, 32767))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	return wav


static func _envelope(t: float, attack: float, decay: float) -> float:
	return t / attack if t < attack else exp(-(t - attack) / decay)


## One-pole filter coefficient for a cutoff in hertz (0: pass everything).
static func _coefficient(cutoff: float) -> float:
	return 1.0 - exp(-TAU * cutoff / RATE) if cutoff > 0.0 else 1.0


static func _add_noise(out: PackedFloat32Array, part: Dictionary, gain: float, attack: float, decay: float, rng: RandomNumberGenerator) -> void:
	var low: float = _coefficient(float(part.get("lowpass", 0.0)))
	var high_cutoff: float = float(part.get("highpass", 0.0))
	var high: float = _coefficient(high_cutoff)
	var brown: bool = part.get("brown", false)
	var walk: float = 0.0
	var low_state: float = 0.0
	var high_state: float = 0.0
	for i: int in out.size():
		var x: float = rng.randf() * 2.0 - 1.0
		if brown:
			# A leaky random walk: deep, rumbling noise.
			# Scaled to about the loudness of white noise.
			walk = walk * 0.97 + x * 0.25
			x = walk * 0.35
		low_state += low * (x - low_state)
		var y: float = low_state
		if high_cutoff > 0.0:
			high_state += high * (y - high_state)
			y -= high_state
		out[i] += y * gain * _envelope(float(i) / RATE, attack, decay)


static func _add_tone(out: PackedFloat32Array, part: Dictionary, gain: float, attack: float, decay: float, length: float, rng: RandomNumberGenerator) -> void:
	var detune: float = 1.0 + rng.randf_range(-VARY_PITCH, VARY_PITCH)
	var from: float = float(part.from) * detune
	var to: float = float(part.get("to", part.from)) * detune
	var wave: String = part.get("wave", "sine")
	var phase: float = 0.0
	for i: int in out.size():
		var t: float = float(i) / RATE
		phase = fmod(phase + from * pow(to / from, t / length) / RATE, 1.0)
		var y: float
		match wave:
			"triangle":
				y = 4.0 * absf(phase - 0.5) - 1.0
			"square":
				y = 1.0 if phase < 0.5 else -1.0
			"saw":
				y = 2.0 * phase - 1.0
			_:
				y = sin(TAU * phase)
		out[i] += y * gain * _envelope(t, attack, decay)
