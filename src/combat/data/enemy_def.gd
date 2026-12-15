class_name EnemyDef
extends Resource
## An enemy (docs/content/enemies/). JSON in data/enemies/<id>.json (Q19), read by
## load_id() and parse(); the attack and guard become ActionSpec and GuardSpec, the
## same types the classes use.
##
## Times are in seconds, distances in metres, speeds in metres per second. `color` is
## sRGB "#rrggbb". The attack has one effect, `melee` or `projectile`. `xp_multiplier`
## (default 1) scales the XP it gives at its level (Q40): bosses give more. `loot` is
## what it drops (EnemyLoot, Q38); without it, nothing.

enum Behaviour {
	## Closes to attack range and attacks.
	CHASE,
	## Holds about preferred_range from its target, backing off inside retreat_range.
	KEEP_DISTANCE,
}

const ROOT: String = "res://data/enemies"
const FORMAT_VERSION: int = 1
const FIELDS: Array[String] = [
	"format_version", "name", "color", "hp", "resistance", "tag_resistances", "speed", "radius", "height",
	"size_class", "behaviour", "attack_range", "preferred_range", "retreat_range",
	"first_attack_delay_max", "stun_when_parried", "attack", "guard", "xp_multiplier", "loot",
]
const REQUIRED: Array[String] = ["format_version", "name", "color", "hp", "speed", "radius", "height", "behaviour", "attack_range", "attack"]
const BEHAVIOURS: Array[String] = ["chase", "keep_distance"]
const ATTACK_FIELDS: Array[String] = ["name", "wind_up", "active", "hit_stop", "recovery", "move_factor", "melee", "projectile"]
const MELEE_FIELDS: Array[String] = ["damage", "reach", "arc"]
const PROJECTILE_FIELDS: Array[String] = ["damage", "speed", "max_range", "radius", "target_hit_stop", "color"]
const GUARD_FIELDS: Array[String] = ["block", "arc", "move_factor"]
## Navigation size classes that exist (RegionNavigation): a gap this many pixels wide
## passes. 2 is player-sized (Q17).
const MAX_SIZE_CLASS: int = 4


class Result:
	## Null when there are errors.
	var enemy: EnemyDef = null
	var errors: PackedStringArray = PackedStringArray()


## Loaded definitions by ID, so every fighter of a kind shares one set of specs.
static var _cache: Dictionary[String, EnemyDef] = {}

## The file name without its extension.
@export var id: String = ""
@export var display_name: String = ""
@export var color: Color = Color.WHITE
@export var max_hp: float = 100.0
## Inherent damage reduction, 0..1: an enemy's one layer (Q37).
@export_range(0.0, 1.0, 0.01) var resistance: float = 0.0
## Damage tag -> added to `resistance` against hits with that tag; negative is weaker.
@export var tag_resistances: Dictionary[StringName, float] = {}
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var move_speed: float = 4.0
@export_range(0.1, 3.0, 0.05, "suffix:m") var body_radius: float = 0.4
@export_range(0.2, 5.0, 0.05, "suffix:m") var body_height: float = 1.6
## Which navmesh it paths on: the narrowest gap, in pixels, it fits through.
@export var size_class: int = 2
@export var behaviour: Behaviour = Behaviour.CHASE
@export var attack: ActionSpec
## Starts attacking within this distance of its target.
@export_range(0.0, 50.0, 0.1, "suffix:m") var attack_range: float = 1.5
@export_range(0.0, 50.0, 0.1, "suffix:m") var preferred_range: float = 8.0
@export_range(0.0, 50.0, 0.1, "suffix:m") var retreat_range: float = 5.0
## Blocks whenever it isn't attacking.
@export var guard: GuardSpec
## Seconds stunned when a player parries its attack; 0 means parries do nothing special.
@export_range(0.0, 10.0, 0.1, "suffix:s") var stun_when_parried: float = 0.0
## The first attack after moving waits a random 0..this, so groups don't strike in lockstep.
@export_range(0.0, 5.0, 0.05, "suffix:s") var first_attack_delay_max: float = 0.6
## Scales the XP it gives (ProgressionTable.enemy_award): bosses give more.
@export_range(0.0, 1000.0, 0.1) var xp_multiplier: float = 1.0
## What it drops (Q38): never null.
var loot: EnemyLoot = EnemyLoot.new()


## The enemy with this ID from data/enemies/, or null (with an error logged).
static func load_id(enemy_id: String) -> EnemyDef:
	if _cache.has(enemy_id):
		return _cache[enemy_id]
	var loaded: Result = load_file("%s/%s.json" % [ROOT, enemy_id])
	if loaded.enemy == null:
		push_error("Enemy %s: %s" % [enemy_id, "; ".join(loaded.errors)])
		return null
	_cache[enemy_id] = loaded.enemy
	return loaded.enemy


## Every enemy ID in data/enemies/, sorted.
static func all_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for file: String in DirAccess.get_files_at(ROOT):
		if file.get_extension() == "json":
			ids.append(file.get_basename())
	ids.sort()
	return ids


static func load_file(path: String) -> Result:
	if not FileAccess.file_exists(path):
		var missing: Result = Result.new()
		missing.errors.append("%s: no such file" % path)
		return missing
	return parse(path.get_file().get_basename(), FileAccess.get_file_as_string(path))


## Builds an enemy from its JSON text. Errors start with "<id>.json:".
static func parse(enemy_id: String, text: String) -> Result:
	var result: Result = Result.new()
	var file: String = enemy_id + ".json"
	var fail: Callable = func(message: String) -> void:
		result.errors.append("%s: %s" % [file, message])
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		fail.call("isn't valid JSON: %s, line %d" % [json.get_error_message(), json.get_error_line()])
		return result
	if not json.data is Dictionary:
		fail.call("isn't a JSON object")
		return result
	var data: Dictionary = json.data
	for key: String in JsonCheck.unknown_keys(data, FIELDS):
		fail.call("unknown field \"%s\"" % key)
	for key: String in REQUIRED:
		if not data.has(key):
			fail.call("\"%s\" is required" % key)
	if not result.errors.is_empty():
		return result
	var enemy: EnemyDef = EnemyDef.new()
	enemy.id = enemy_id
	if not JsonCheck.is_int(data.format_version, FORMAT_VERSION):
		fail.call("format_version must be %d" % FORMAT_VERSION)
	if data.name is String and not (data.name as String).is_empty():
		enemy.display_name = data.name
	else:
		fail.call("\"name\" must be a non-empty string")
	if JsonCheck.is_color(data.color):
		enemy.color = Color.html(data.color)
	else:
		fail.call("\"color\" must be \"#rrggbb\" in lowercase")
	enemy.max_hp = _number(data, "hp", 1.0, 1e6, enemy.max_hp, "", fail)
	enemy.resistance = _number(data, "resistance", 0.0, 1.0, 0.0, "", fail)
	var tag_resistances: Variant = data.get("tag_resistances", {})
	if tag_resistances is Dictionary:
		for tag: Variant in tag_resistances:
			var value: Variant = tag_resistances[tag]
			if value is float and float(value) >= -1.0 and float(value) <= 1.0:
				enemy.tag_resistances[StringName(str(tag))] = float(value)
			else:
				fail.call("tag_resistances.%s must be a number from -1 to 1" % tag)
	else:
		fail.call("\"tag_resistances\" must be an object")
	enemy.move_speed = _number(data, "speed", 0.0, 50.0, enemy.move_speed, "", fail)
	enemy.body_radius = _number(data, "radius", 0.1, 3.0, enemy.body_radius, "", fail)
	enemy.body_height = _number(data, "height", 0.2, 5.0, enemy.body_height, "", fail)
	var size: Variant = data.get("size_class", 2)
	if JsonCheck.is_int(size) and int(size) >= 1 and int(size) <= MAX_SIZE_CLASS:
		enemy.size_class = int(size)
	else:
		fail.call("\"size_class\" must be an integer from 1 to %d" % MAX_SIZE_CLASS)
	var behaviour: Variant = data.behaviour
	if behaviour is String and behaviour in BEHAVIOURS:
		enemy.behaviour = BEHAVIOURS.find(behaviour) as Behaviour
	else:
		fail.call("\"behaviour\" must be one of %s" % [BEHAVIOURS])
	enemy.attack_range = _number(data, "attack_range", 0.0, 50.0, enemy.attack_range, "", fail)
	enemy.preferred_range = _number(data, "preferred_range", 0.0, 50.0, enemy.preferred_range, "", fail)
	enemy.retreat_range = _number(data, "retreat_range", 0.0, 50.0, enemy.retreat_range, "", fail)
	enemy.first_attack_delay_max = _number(data, "first_attack_delay_max", 0.0, 5.0, enemy.first_attack_delay_max, "", fail)
	enemy.stun_when_parried = _number(data, "stun_when_parried", 0.0, 10.0, 0.0, "", fail)
	enemy.xp_multiplier = _number(data, "xp_multiplier", 0.0, 1000.0, 1.0, "", fail)
	enemy.attack = _read_attack(data.attack, fail)
	if data.has("guard"):
		enemy.guard = _read_guard(data.guard, fail)
	if data.has("loot"):
		enemy.loot = EnemyLoot.parse(data.loot, fail)
	if result.errors.is_empty():
		result.enemy = enemy
	return result


static func _read_attack(data: Variant, fail: Callable) -> ActionSpec:
	if not data is Dictionary:
		fail.call("\"attack\" must be an object")
		return null
	var entry: Dictionary = data
	for key: String in JsonCheck.unknown_keys(entry, ATTACK_FIELDS):
		fail.call("attack: unknown field \"%s\"" % key)
	var spec: ActionSpec = ActionSpec.new()
	if entry.get("name") is String:
		spec.display_name = entry.name
	else:
		fail.call("attack: \"name\" must be a string")
	spec.wind_up = _number(entry, "wind_up", 0.0, 10.0, spec.wind_up, "attack: ", fail)
	spec.active = _number(entry, "active", 0.0, 10.0, spec.active, "attack: ", fail)
	spec.hit_stop = _number(entry, "hit_stop", 0.0, 1.0, spec.hit_stop, "attack: ", fail)
	spec.recovery = _number(entry, "recovery", 0.0, 10.0, spec.recovery, "attack: ", fail)
	spec.move_factor = _number(entry, "move_factor", 0.0, 1.0, spec.move_factor, "attack: ", fail)
	if entry.has("melee") == entry.has("projectile"):
		fail.call("attack: needs exactly one of \"melee\" and \"projectile\"")
	elif entry.has("melee"):
		spec.effect = _read_melee(entry.melee, fail)
	else:
		spec.effect = _read_projectile(entry.projectile, fail)
	return spec


static func _read_melee(data: Variant, fail: Callable) -> MeleeEffect:
	if not data is Dictionary:
		fail.call("attack: \"melee\" must be an object")
		return null
	var entry: Dictionary = data
	for key: String in JsonCheck.unknown_keys(entry, MELEE_FIELDS):
		fail.call("attack.melee: unknown field \"%s\"" % key)
	var melee: MeleeEffect = MeleeEffect.new()
	melee.base_crit_rate = 0.0  # Enemies don't crit.
	melee.damage = _number(entry, "damage", 0.0, 1e6, melee.damage, "attack.melee: ", fail)
	melee.reach = _number(entry, "reach", 0.1, 10.0, melee.reach, "attack.melee: ", fail)
	melee.arc_degrees = _number(entry, "arc", 1.0, 360.0, melee.arc_degrees, "attack.melee: ", fail)
	return melee


static func _read_projectile(data: Variant, fail: Callable) -> ProjectileEffect:
	if not data is Dictionary:
		fail.call("attack: \"projectile\" must be an object")
		return null
	var entry: Dictionary = data
	for key: String in JsonCheck.unknown_keys(entry, PROJECTILE_FIELDS):
		fail.call("attack.projectile: unknown field \"%s\"" % key)
	var projectile: ProjectileEffect = ProjectileEffect.new()
	projectile.base_crit_rate = 0.0
	projectile.damage = _number(entry, "damage", 0.0, 1e6, projectile.damage, "attack.projectile: ", fail)
	projectile.speed = _number(entry, "speed", 1.0, 100.0, projectile.speed, "attack.projectile: ", fail)
	projectile.max_range = _number(entry, "max_range", 1.0, 100.0, projectile.max_range, "attack.projectile: ", fail)
	projectile.radius = _number(entry, "radius", 0.05, 2.0, projectile.radius, "attack.projectile: ", fail)
	projectile.target_hit_stop = _number(entry, "target_hit_stop", 0.0, 1.0, projectile.target_hit_stop, "attack.projectile: ", fail)
	if entry.has("color"):
		if JsonCheck.is_color(entry.color):
			projectile.color = Color.html(entry.color)
		else:
			fail.call("attack.projectile: \"color\" must be \"#rrggbb\" in lowercase")
	return projectile


## Enemy guards can't parry and only block: one reduction for both.
static func _read_guard(data: Variant, fail: Callable) -> GuardSpec:
	if not data is Dictionary:
		fail.call("\"guard\" must be an object")
		return null
	var entry: Dictionary = data
	for key: String in JsonCheck.unknown_keys(entry, GUARD_FIELDS):
		fail.call("guard: unknown field \"%s\"" % key)
	var guard_spec: GuardSpec = GuardSpec.new()
	guard_spec.block_reduction = _number(entry, "block", 0.0, 1.0, guard_spec.block_reduction, "guard: ", fail)
	guard_spec.parry_reduction = guard_spec.block_reduction
	guard_spec.parry_window = 0.0
	guard_spec.arc_degrees = _number(entry, "arc", 0.0, 360.0, guard_spec.arc_degrees, "guard: ", fail)
	guard_spec.move_factor = _number(entry, "move_factor", 0.0, 1.0, 1.0, "guard: ", fail)
	return guard_spec


## `data[key]` as a float within [low, high], or `fallback` if absent.
static func _number(data: Dictionary, key: String, low: float, high: float, fallback: float, where: String, fail: Callable) -> float:
	if not data.has(key):
		return fallback
	var value: Variant = data[key]
	if JsonCheck.is_number(value) and float(value) >= low and float(value) <= high:
		return float(value)
	fail.call("%s\"%s\" must be a number from %s to %s" % [where, key, low, high])
	return fallback
