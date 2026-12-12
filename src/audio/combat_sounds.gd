class_name CombatSounds
extends Node
## Hangs sounds on combat (E15, docs/systems/audio.md): hits by what they hit (spirit,
## player, block, parry), deaths, explosions, and players' footsteps by the material of
## the tile underfoot. Reacts to the session's signals, which fire on every machine, and
## reads fighters' positions; never changes state. PartyView places the listener.

## Metres walked between footsteps. Capsules have no feet yet (E9), so steps follow
## distance rather than foot contact.
const STRIDE: float = 1.7
## Footsteps where there's no region map (the E1 arena).
const DEFAULT_MATERIAL: String = "earth"
## A jump in position larger than this (teleport, respawn) isn't walking.
const MAX_STEP: float = 3.0

var world: CombatWorld
## Null in the E1 arena.
var map: RegionMap = null
var tiles: TileRegistry = null

## Fighter instance ID -> metres walked since its last step, and where it was.
var _walked: Dictionary[int, float] = {}
var _last: Dictionary[int, Vector3] = {}


func _process(_delta: float) -> void:
	if world == null:
		return
	var seen: Dictionary[int, bool] = {}
	for fighter: Fighter in world.fighters:
		if not fighter is PlayerFighter or fighter.dead:
			continue
		var id: int = fighter.get_instance_id()
		seen[id] = true
		var at: Vector3 = fighter.global_position
		var before: Vector3 = _last.get(id, at)
		var moved: float = Vector2(at.x - before.x, at.z - before.z).length()
		_last[id] = at
		if moved > MAX_STEP:
			continue
		_walked[id] = _walked.get(id, 0.0) + moved
		if _walked[id] >= STRIDE:
			_walked[id] = fmod(_walked[id], STRIDE)
			Sfx.play("step." + material_at(at), at)
	for id: int in _last.keys():
		if not seen.has(id):
			_last.erase(id)
			_walked.erase(id)


## The material family of the tile under a world position (Q17's tile `material`).
func material_at(at: Vector3) -> String:
	if map == null or tiles == null:
		return DEFAULT_MATERIAL
	var tile_id: String = map.tile_at(Vector2i(floori(at.x), floori(at.z)))
	return tiles.get_tile(tile_id).material if tiles.has(tile_id) else DEFAULT_MATERIAL


## The event for a hit, or "" for none (damage over time ticks too often to sound).
static func hit_event(result: HitResult) -> String:
	if result.periodic:
		return ""
	if result.parried:
		return "hit.parry"
	if result.blocked:
		return "hit.block"
	return "hit.player" if result.target.team == Fighter.Team.PLAYERS else "hit.spirit"


func on_hit_landed(result: HitResult) -> void:
	if result.target == null:
		return
	var at: Vector3 = result.target.global_position + Vector3.UP
	var event: String = hit_event(result)
	if event != "":
		Sfx.play(event, at)
	if result.killed:
		Sfx.play("death.player" if result.target.team == Fighter.Team.PLAYERS else "death.spirit", at)


func on_exploded(center: Vector3, _radius: float) -> void:
	Sfx.play("explosion", center)
