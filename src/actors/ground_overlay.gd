class_name GroundOverlay
extends MeshInstance3D
## A flat cue that lies on the terrain (ground_overlay.gdshader): the player ring, the
## aim-lock line, the guard arc and the melee swing. Its mesh is flat at y = 0; each
## vertex names a sample point in UV.x, and conform() sets every sample's height from the
## floor under it, so the cue follows slopes instead of sinking into them. Presentation
## only. The node may yaw and scale, but must not tilt or scale in y.

const SHADER: Shader = preload("res://src/actors/ground_overlay.gdshader")
const MAX_SAMPLES: int = 64

## Per sample, its point on the flat mesh (y = 0).
var samples: PackedVector3Array = PackedVector3Array()
var material: ShaderMaterial

var _heights: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	material = ShaderMaterial.new()
	material.shader = SHADER
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heights.resize(MAX_SAMPLES)
	material.set_shader_parameter("heights", _heights)


func set_color(color: Color) -> void:
	material.set_shader_parameter("color", color)


## Uses a mesh from ring(), strip() or sector() (a [mesh, samples] pair).
func use(mesh_and_samples: Array) -> void:
	mesh = mesh_and_samples[0]
	samples = mesh_and_samples[1]


## Lays the cue on `world`'s floor (flat ground without one). Call each frame it shows.
func conform(world: CombatWorld) -> void:
	var to_world: Transform3D = global_transform
	var base: float = to_world.origin.y
	for k: int in samples.size():
		var at: Vector3 = to_world * samples[k]
		_heights[k] = (world.ground_at(at.x, at.z) if world != null else 0.0) - base
	material.set_shader_parameter("heights", _heights)


## A flat ring around the origin, one sample per segment at its middle radius.
static func ring(inner: float, outer: float, segments: int = 24) -> Array:
	var vertices: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var samples_out: PackedVector3Array = PackedVector3Array()
	var middle: float = (inner + outer) * 0.5
	for k: int in segments:
		var angle: float = TAU * k / segments
		var direction: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		vertices.append_array(PackedVector3Array([direction * inner, direction * outer]))
		uvs.append_array(PackedVector2Array([Vector2(k, 0.0), Vector2(k, 0.0)]))
		samples_out.append(direction * middle)
		var next: int = (k + 1) % segments
		indices.append_array(PackedInt32Array([2 * k, 2 * k + 1, 2 * next + 1, 2 * k, 2 * next + 1, 2 * next]))
	return [_mesh(vertices, uvs, indices), samples_out]


## A strip `width` wide from the origin to z = -1 (scale the node in z for its length),
## sampled `segments` + 1 times along its middle. UV.y runs 0 to 1 along it.
static func strip(width: float, segments: int = 32) -> Array:
	var vertices: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var samples_out: PackedVector3Array = PackedVector3Array()
	for k: int in segments + 1:
		var along: float = float(k) / segments
		vertices.append_array(PackedVector3Array([Vector3(-width * 0.5, 0.0, -along), Vector3(width * 0.5, 0.0, -along)]))
		uvs.append_array(PackedVector2Array([Vector2(k, along), Vector2(k, along)]))
		samples_out.append(Vector3(0.0, 0.0, -along))
		if k < segments:
			indices.append_array(PackedInt32Array([2 * k, 2 * k + 1, 2 * k + 3, 2 * k, 2 * k + 3, 2 * k + 2]))
	return [_mesh(vertices, uvs, indices), samples_out]


## A circular sector centred on -Z (the facing direction), sampled at its centre, its
## middle radius and its rim, so a wide swing bends over a ridge too.
static func sector(radius: float, arc_degrees: float) -> Array:
	# Two samples per segment plus the centre must fit MAX_SAMPLES.
	var segments: int = clampi(ceili(arc_degrees / 6.0), 8, (MAX_SAMPLES - 3) / 2)
	var half: float = deg_to_rad(arc_degrees) * 0.5
	var vertices: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
	var uvs: PackedVector2Array = PackedVector2Array([Vector2.ZERO])
	var indices: PackedInt32Array = PackedInt32Array()
	for k: int in segments + 1:
		var angle: float = -half + 2.0 * half * float(k) / segments
		var direction: Vector3 = Vector3(sin(angle), 0.0, -cos(angle))
		vertices.append_array(PackedVector3Array([direction * radius * 0.5, direction * radius]))
		uvs.append_array(PackedVector2Array([Vector2(1 + 2 * k, 0.0), Vector2(2 + 2 * k, 0.0)]))
		if k < segments:
			var mid: int = 1 + 2 * k
			indices.append_array(PackedInt32Array([0, mid, mid + 2, mid, mid + 1, mid + 3, mid, mid + 3, mid + 2]))
	return [_mesh(vertices, uvs, indices), vertices.duplicate()]


static func _mesh(vertices: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var out: ArrayMesh = ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# The shader moves vertices up and down to the floor: keep the mesh from being culled
	# while it does.
	out.custom_aabb = out.get_aabb().grow(8.0)
	return out
