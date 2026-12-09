extends Node3D
## Placeholder boot scene. Proves the pipeline end to end (editor, tests, web export, Pages).
## Replace once real game flow exists.

const SPIN_SPEED: float = 0.8

@onready var _info: Label = %Info
@onready var _marker: Node3D = %Marker


func _ready() -> void:
	print("Build: %s" % BuildInfo.describe())
	_info.text = "Procedural ARPG  |  build %s  |  Godot %s  |  %s  |  %s" % [
		BuildInfo.describe(),
		Engine.get_version_info()["string"],
		RenderingServer.get_current_rendering_method(),
		OS.get_name(),
	]


func _process(delta: float) -> void:
	_marker.rotate_y(SPIN_SPEED * delta)
