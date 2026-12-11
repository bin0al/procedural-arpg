class_name FlatMesh
extends RefCounted
## Flat-shaded triangles with a colour each, for generated low-poly meshes (E8). Every
## triangle gets its own three vertices and its face normal, so facets read crisply.
## Generators fill one, then realization turns it into an ArrayMesh.

## Detail levels every parametric generator takes (CLAUDE.md): cheap for play, high
## for the inspection screen.
enum Detail { GAMEPLAY, INSPECTION }

var vertices: PackedVector3Array = PackedVector3Array()
var normals: PackedVector3Array = PackedVector3Array()
var colors: PackedColorArray = PackedColorArray()


## A triangle whose front faces `outward` (its winding is fixed to match).
func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3) -> void:
	# Godot's front faces wind clockwise, so this is the front normal of a, b, c.
	var normal: Vector3 = (c - a).cross(b - a)
	if normal.dot(outward) < 0.0:
		var swap: Vector3 = b
		b = c
		c = swap
		normal = -normal
	normal = normal.normalized()
	vertices.append_array(PackedVector3Array([a, b, c]))
	normals.append_array(PackedVector3Array([normal, normal, normal]))
	colors.append_array(PackedColorArray([color, color, color]))


func triangle_count() -> int:
	return vertices.size() / 3


func mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var out: ArrayMesh = ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


func aabb() -> AABB:
	if vertices.is_empty():
		return AABB()
	var box: AABB = AABB(vertices[0], Vector3.ZERO)
	for v: Vector3 in vertices:
		box = box.expand(v)
	return box


## Hash input for golden tests: positions and colours rounded to 1/1024, so the hash
## doesn't hinge on the last bits of float maths.
func to_bytes() -> PackedByteArray:
	var out: PackedInt32Array = PackedInt32Array()
	for i: int in vertices.size():
		var v: Vector3 = vertices[i]
		var c: Color = colors[i]
		out.append_array(PackedInt32Array([roundi(v.x * 1024.0), roundi(v.y * 1024.0), roundi(v.z * 1024.0), roundi(c.r * 1024.0), roundi(c.g * 1024.0), roundi(c.b * 1024.0)]))
	return out.to_byte_array()


## Unit icosphere: `subdivisions` 0 is the icosahedron (20 faces), each step quadruples.
## Returns [points: PackedVector3Array, faces: PackedInt32Array (3 per face)].
static func icosphere(subdivisions: int) -> Array:
	var t: float = (1.0 + sqrt(5.0)) * 0.5
	var points: PackedVector3Array = PackedVector3Array()
	for v: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		points.append(v.normalized())
	var faces: PackedInt32Array = PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for step: int in subdivisions:
		var midpoints: Dictionary[int, int] = {}
		var next: PackedInt32Array = PackedInt32Array()
		for f: int in range(0, faces.size(), 3):
			var corners: PackedInt32Array = PackedInt32Array([faces[f], faces[f + 1], faces[f + 2]])
			var mids: PackedInt32Array = PackedInt32Array([0, 0, 0])
			for k: int in 3:
				var a: int = corners[k]
				var b: int = corners[(k + 1) % 3]
				var key: int = mini(a, b) * 65536 + maxi(a, b)
				if not midpoints.has(key):
					midpoints[key] = points.size()
					points.append(((points[a] + points[b]) * 0.5).normalized())
				mids[k] = midpoints[key]
			next.append_array(PackedInt32Array([corners[0], mids[0], mids[2], corners[1], mids[1], mids[0], corners[2], mids[2], mids[1], mids[0], mids[1], mids[2]]))
		faces = next
	return [points, faces]
