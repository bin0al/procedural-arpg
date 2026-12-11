extends Node3D
## Dev scene for PartyView (Q16): scripted local players walk apart and back together,
## so the split, the turn to vertical, the layouts and the merges can be watched or
## recorded (--write-movie with --fixed-fps 30). A player from "another machine" walks
## a wide circle to show the edge arrows.
##
## `-- --players=N` picks 1..4 local players (default 2).

const COLORS: Array[Color] = [Color(0.9, 0.3, 0.25), Color(0.3, 0.55, 0.95), Color(0.35, 0.8, 0.4), Color(0.9, 0.75, 0.25)]
## Each local player's direction away from the middle, and the time to walk out and back.
const DIRECTIONS: Array[Vector3] = [Vector3(-1.0, 0.0, -0.4), Vector3(1.0, 0.0, 0.9), Vector3(0.6, 0.0, -1.0), Vector3(-0.7, 0.0, 1.0)]
const CYCLE: float = 12.0
const REACH: float = 45.0

var _time: float = 0.0
var _locals: Array[Node3D] = []
var _other: Node3D
var _view: PartyView


func _ready() -> void:
	var count: int = 2
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--players="):
			count = clampi(arg.get_slice("=", 1).to_int(), 1, 4)
	_build_world()
	_view = PartyView.new()
	add_child(_view)
	for i: int in count:
		var marker: Node3D = _marker(COLORS[i])
		_locals.append(marker)
		_view.add_local(marker, i)
	_other = _marker(Color(0.8, 0.4, 0.9))
	_view.add_other(_other, Color(0.8, 0.4, 0.9))
	_place()


func _process(delta: float) -> void:
	_time += delta
	_place()


func _place() -> void:
	# Out over the first half of the cycle, back over the second.
	var out: float = 0.5 - 0.5 * cos(TAU * _time / CYCLE)
	for i: int in _locals.size():
		_locals[i].position = DIRECTIONS[i].normalized() * REACH * out
	var angle: float = TAU * _time / (CYCLE * 1.5)
	_other.position = Vector3(cos(angle), 0.0, sin(angle)) * 70.0


func _marker(color: Color) -> Node3D:
	var mesh: CapsuleMesh = CapsuleMesh.new()
	mesh.radius = 0.6
	mesh.height = 2.0
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var body: MeshInstance3D = MeshInstance3D.new()
	body.mesh = mesh
	body.position.y = 1.0
	var root: Node3D = Node3D.new()
	root.add_child(body)
	add_child(root)
	return root


func _build_world() -> void:
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.09, 0.1, 0.12)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.6, 0.65, 0.75)
	environment.ambient_light_energy = 0.55
	var world_environment: WorldEnvironment = WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(240.0, 240.0)
	var floor_material: ShaderMaterial = ShaderMaterial.new()
	floor_material.shader = preload("res://src/combat/arena/arena_floor.gdshader")
	plane.material = floor_material
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.mesh = plane
	add_child(ground)
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(2.0, 4.0, 2.0)
	for x: int in range(-100, 101, 20):
		for z: int in range(-100, 101, 20):
			var pillar: MeshInstance3D = MeshInstance3D.new()
			pillar.mesh = box
			pillar.position = Vector3(x + 10.0, 2.0, z + 10.0)
			add_child(pillar)
