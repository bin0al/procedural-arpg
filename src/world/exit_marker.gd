class_name ExitMarker
extends Node3D
## Marks a region's way out on the ground (E13): a ring that pulses slowly where the
## party arrives and leaves, so players find it. Presentation only; travel itself is
## the arena's (Interact at the exit). Unshaded, so it reads the same on every
## renderer and at night.

const RADIUS: float = 1.6
const WIDTH: float = 0.18
## Above the floor, so it never flickers into the ground.
const LIFT: float = 0.06
const COLOR: Color = Color(1.0, 0.86, 0.45)
const PULSE_SECONDS: float = 2.4

var destination: String = ""
var _ring: StandardMaterial3D
var _disc: StandardMaterial3D
var _time: float = 0.0


static func create(at: Vector3, to: String) -> ExitMarker:
	var marker: ExitMarker = ExitMarker.new()
	marker.name = "Exit_%s" % to
	marker.destination = to
	marker.position = at + Vector3(0.0, LIFT, 0.0)
	return marker


func _ready() -> void:
	_ring = _material(0.9)
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = RADIUS - WIDTH
	torus.outer_radius = RADIUS
	torus.rings = 48
	torus.ring_segments = 4
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.mesh = torus
	ring.material_override = _ring
	ring.scale = Vector3(1.0, 0.15, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_disc = _material(0.18)
	var plane: CylinderMesh = CylinderMesh.new()
	plane.top_radius = RADIUS - WIDTH
	plane.bottom_radius = RADIUS - WIDTH
	plane.height = 0.01
	plane.radial_segments = 48
	plane.rings = 1
	var disc: MeshInstance3D = MeshInstance3D.new()
	disc.mesh = plane
	disc.material_override = _disc
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)


func _process(delta: float) -> void:
	_time = fmod(_time + delta, PULSE_SECONDS)
	var pulse: float = 0.5 + 0.5 * cos(TAU * _time / PULSE_SECONDS)
	_ring.albedo_color.a = lerpf(0.55, 0.95, pulse)
	_disc.albedo_color.a = lerpf(0.08, 0.22, pulse)


static func _material(alpha: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(COLOR, alpha)
	material.no_depth_test = false
	return material
