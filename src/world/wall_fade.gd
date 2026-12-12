class_name WallFade
extends Node
## Feeds the fading world materials (WorldMaterials, world_surface.gdshader) the players'
## positions each frame, so walls and trees between them and the camera dither away,
## and the plants material, so grass parts around them. Presentation only.

const MAX_PLAYERS: int = 8
## Where on a player the line to the camera starts, above their feet.
const CHEST_HEIGHT: float = 1.0

var materials: WorldMaterials = WorldMaterials.new()
var world: CombatWorld

var _positions: PackedVector3Array = PackedVector3Array()


func _init() -> void:
	name = "WallFade"
	_positions.resize(MAX_PLAYERS)
	var pitch: float = deg_to_rad(PartyFraming.new().pitch_degrees)
	for material: ShaderMaterial in materials.fading():
		material.set_shader_parameter("camera_direction", Vector3(0.0, sin(pitch), cos(pitch)))


func _process(_delta: float) -> void:
	if world == null:
		return
	var count: int = 0
	for fighter: Fighter in world.fighters:
		if fighter is PlayerFighter and not fighter.dead and count < MAX_PLAYERS:
			_positions[count] = fighter.global_position + Vector3(0.0, CHEST_HEIGHT, 0.0)
			count += 1
	for material: ShaderMaterial in materials.following_players():
		material.set_shader_parameter("players", _positions)
		material.set_shader_parameter("player_count", count)
