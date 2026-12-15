class_name CharacterPreview
extends SubViewportContainer
## A full-height view of one player's character beside their inventory (Q32): a
## camera in front of the fighter, looking at them in the game's own world. Presentation
## only. Once gear shows on the body (E10), it shows here with no extra work.

const DISTANCE: float = 3.4
const HEIGHT: float = 1.1

var fighter: Fighter = null
var _viewport: SubViewport
var _camera: Camera3D


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_viewport = SubViewport.new()
	_viewport.transparent_bg = false
	_viewport.handle_input_locally = false
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_viewport.add_child(_camera)


func follow(target: Fighter) -> void:
	fighter = target
	if fighter != null and fighter.is_inside_tree():
		_viewport.world_3d = fighter.get_world_3d()
		_place()


func _process(_delta: float) -> void:
	if fighter != null and is_instance_valid(fighter) and fighter.is_inside_tree():
		_place()


## In front of the fighter, at chest height, a little above.
func _place() -> void:
	var at: Vector3 = fighter.global_position
	var forward: Vector3 = fighter.facing
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.BACK
	_camera.global_position = at + forward * DISTANCE + Vector3.UP * (HEIGHT + 0.5)
	_camera.look_at(at + Vector3.UP * HEIGHT, Vector3.UP)
