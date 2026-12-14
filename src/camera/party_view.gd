class_name PartyView
extends CanvasLayer
## This machine's view of the world (Q16, docs/systems/combat.md#camera): PartyFraming's
## panes, each a camera in its own SubViewport onto the shared World3D, composed to fill
## the screen. Two turning panes are blended by a shader along the moving divider;
## layouts are drawn as rects. Players from other machines who are off-screen get an
## arrow at the edge of each pane, in their colour.
##
## The scene's own viewport needs no camera: it renders no 3D, the panes do. Sits below
## the HUD (layer -1).

const MAX_PANES: int = 4
const DIVIDER_SHADER: Shader = preload("res://src/camera/split_divider.gdshader")
## The divider line, in screen heights, once fully split.
const DIVIDER_WIDTH: float = 0.006
const DIVIDER_COLOR: Color = Color(0.05, 0.05, 0.07, 0.9)
const ARROW_SIZE: float = 22.0
## Arrows sit this far inside their pane's edge.
const ARROW_MARGIN: float = 28.0
## Arrows aim along the ground towards a point at most this far out, which is always
## in front of the camera (far points behind it would project mirrored).
const ARROW_REACH: float = 20.0
## The listener's height over its players, in metres.
const LISTENER_HEIGHT: float = 2.0


## An edge arrow: in which pane, where its tip is (screen pixels) and where it points.
class Arrow:
	var pane: int = 0
	var tip: Vector2 = Vector2.ZERO
	var direction: Vector2 = Vector2.ZERO
	var color: Color = Color.WHITE

## The orientation every pane camera shares (fixed pitch, no yaw), for things that face
## the camera, such as FighterView's timing bars.
static var view_basis: Basis = Basis.IDENTITY

var framing: PartyFraming = PartyFraming.new()

var _locals: Array[Node3D] = []
var _local_ids: Array[int] = []
var _others: Array[Node3D] = []
var _other_colors: Array[Color] = []
var _viewports: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []
var _rects: Array[TextureRect] = []
var _blend: ColorRect
var _blend_material: ShaderMaterial
var _overlay: Control
var _listener: AudioListener3D
var _screen: Vector2 = Vector2(1152.0, 648.0)
## Framing is planar (y = 0); each pane's camera is raised by its players' average floor
## height, smoothed so a ledge doesn't jolt it. Keyed by the pane's anchor.
var _elevations: Dictionary[int, float] = {}
var _heights: Dictionary[int, float] = {}
var _delta: float = 0.0


func _ready() -> void:
	layer = -1
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var main: Viewport = get_viewport()
	for i: int in MAX_PANES:
		var viewport: SubViewport = SubViewport.new()
		viewport.world_3d = main.find_world_3d()
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		viewport.gui_disable_input = true
		viewport.msaa_3d = main.msaa_3d
		viewport.screen_space_aa = main.screen_space_aa
		viewport.positional_shadow_atlas_size = main.positional_shadow_atlas_size
		add_child(viewport)
		var camera: Camera3D = Camera3D.new()
		camera.fov = framing.fov_degrees
		viewport.add_child(camera)
		camera.current = true
		var rect: TextureRect = TextureRect.new()
		rect.texture = viewport.get_texture()
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_SCALE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.visible = false
		root.add_child(rect)
		_viewports.append(viewport)
		_cameras.append(camera)
		_rects.append(rect)
	# Positional sound is only heard through a viewport with a camera, so the first
	# pane, which is always shown, carries this machine's one listener (E15).
	_viewports[0].audio_listener_enable_3d = true
	_listener = AudioListener3D.new()
	_viewports[0].add_child(_listener)
	_listener.make_current()
	_blend_material = ShaderMaterial.new()
	_blend_material.shader = DIVIDER_SHADER
	_blend_material.set_shader_parameter(&"view_a", _viewports[0].get_texture())
	_blend_material.set_shader_parameter(&"view_b", _viewports[1].get_texture())
	_blend = ColorRect.new()
	_blend.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blend.material = _blend_material
	_blend.visible = false
	root.add_child(_blend)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	root.add_child(_overlay)
	view_basis = framing.camera_transform(Vector3.ZERO, 1.0).basis


## Every pane's camera, active or not.
func cameras() -> Array[Camera3D]:
	return _cameras


## Where this machine hears from (E15): one listener for every pane, at the middle of
## its local players, a little above the ground, turned like the cameras so left and
## right match the screen. At the first camera when nobody has joined.
func listener_transform() -> Transform3D:
	var middle: Vector3 = Vector3.ZERO
	var count: int = 0
	for target: Node3D in _locals:
		if is_instance_valid(target):
			middle += target.global_position
			count += 1
	if count == 0:
		return _cameras[0].global_transform
	return Transform3D(view_basis, middle / count + Vector3.UP * LISTENER_HEIGHT)


## Whether the panes follow a local player now (a dead player's body isn't followed,
## Q39), or null to follow them all. While none is followed, they all are.
var follows: Callable = Callable()


## One of this machine's players, framed by the panes. `id` must be stable (its slot).
func add_local(target: Node3D, id: int) -> void:
	remove_local(target)
	_locals.append(target)
	_local_ids.append(id)


func _followed(target: Node3D) -> bool:
	return not follows.is_valid() or follows.call(target)


func remove_local(target: Node3D) -> void:
	var index: int = _locals.find(target)
	if index >= 0:
		_locals.remove_at(index)
		_local_ids.remove_at(index)


## A player on another machine: shown by an edge arrow when no pane shows them.
func add_other(target: Node3D, color: Color) -> void:
	remove_other(target)
	_others.append(target)
	_other_colors.append(color)


func remove_other(target: Node3D) -> void:
	var index: int = _others.find(target)
	if index >= 0:
		_others.remove_at(index)
		_other_colors.remove_at(index)


## A ray from the camera through `screen_point` in the pane that shows `target` (for
## pointer aiming): [origin, direction], or [] if no pane shows them.
func ray_for(target: Node3D, screen_point: Vector2) -> PackedVector3Array:
	var id: int = _local_ids[_locals.find(target)] if _locals.has(target) else -1
	for i: int in framing.panes.size():
		if framing.panes[i].ids.has(id):
			# Through the full projection: Camera3D.project_ray_normal ignores a frustum
			# offset, which a finished vertical split uses.
			var camera: Camera3D = _cameras[i]
			var size: Vector2 = Vector2(_viewports[i].size)
			var local: Vector2 = _to_viewport(i, screen_point)
			var ndc: Vector4 = Vector4(local.x / size.x * 2.0 - 1.0, 1.0 - local.y / size.y * 2.0, 0.0, 1.0)
			var point: Vector4 = camera.get_camera_projection().inverse() * ndc
			var toward: Vector3 = Vector3(point.x, point.y, point.z) / point.w
			var xform: Transform3D = camera.global_transform
			return PackedVector3Array([xform.origin, (xform.basis * toward).normalized()])
	return PackedVector3Array()



## Where `target` (a local player) appears on screen, through the pane that shows them,
## or null if none does (for the full map, which sits its marker on the player).
func screen_point_of(target: Node3D) -> Variant:
	var id: int = _local_ids[_locals.find(target)] if _locals.has(target) else -1
	for i: int in framing.panes.size():
		if framing.panes[i].ids.has(id):
			# Through the full projection, which includes a split's frustum offset.
			var camera: Camera3D = _cameras[i]
			var view: Vector3 = camera.global_transform.affine_inverse() * target.global_position
			var clip: Vector4 = camera.get_camera_projection() * Vector4(view.x, view.y, view.z, 1.0)
			if clip.w <= 0.0:
				return null
			var size: Vector2 = Vector2(_viewports[i].size)
			var local: Vector2 = Vector2((clip.x / clip.w + 1.0) * 0.5 * size.x, (1.0 - clip.y / clip.w) * 0.5 * size.y)
			return _to_screen(i, local)
	return null

func _process(delta: float) -> void:
	_screen = get_viewport().get_visible_rect().size
	var aspect: float = _screen.x / maxf(_screen.y, 1.0)
	_delta = delta
	var points: Array[Vector3] = []
	var ids: Array[int] = []
	_heights.clear()
	var any_followed: bool = false
	for target: Node3D in _locals:
		any_followed = any_followed or (is_instance_valid(target) and _followed(target))
	for i: int in _locals.size():
		if is_instance_valid(_locals[i]) and (not any_followed or _followed(_locals[i])):
			points.append(_locals[i].global_position)
			ids.append(_local_ids[i])
			_heights[_local_ids[i]] = _locals[i].global_position.y
	framing.update(ids, points, aspect, delta)
	_present(aspect)
	_listener.global_transform = listener_transform()
	_overlay.queue_redraw()


func _present(aspect: float) -> void:
	var panes: Array[PartyFraming.Pane] = framing.panes
	var turning: bool = framing.blending()
	var full: Vector2i = Vector2i(maxi(int(_screen.x), 1), maxi(int(_screen.y), 1))
	for i: int in MAX_PANES:
		var active: bool = i < panes.size()
		_viewports[i].render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
		_rects[i].visible = active and not turning
		if not active:
			continue
		var pane: PartyFraming.Pane = panes[i]
		var pixels: Rect2 = Rect2(pane.rect.position * _screen, pane.rect.size * _screen)
		_viewports[i].size = full if turning else Vector2i(maxi(roundi(pixels.size.x), 1), maxi(roundi(pixels.size.y), 1))
		_cameras[i].global_transform = framing.camera_transform(pane.focus + Vector3(0.0, _elevation(pane), 0.0), pane.distance)
		if pane.view_shift != Vector2.ZERO:
			# The off-centre part of a full view (the near plane is `size` tall).
			_cameras[i].projection = Camera3D.PROJECTION_FRUSTUM
			_cameras[i].keep_aspect = Camera3D.KEEP_HEIGHT
			_cameras[i].size = 2.0 * _cameras[i].near * tan(deg_to_rad(framing.fov_degrees) * 0.5)
			_cameras[i].frustum_offset = pane.view_shift * _cameras[i].near
		elif pane.settled_aspect > 0.0:
			_cameras[i].projection = Camera3D.PROJECTION_PERSPECTIVE
			var half: float = tan(deg_to_rad(framing.fov_degrees) * 0.5) * pane.settled_aspect
			_cameras[i].keep_aspect = Camera3D.KEEP_WIDTH
			_cameras[i].fov = rad_to_deg(2.0 * atan(half))
		else:
			_cameras[i].projection = Camera3D.PROJECTION_PERSPECTIVE
			_cameras[i].keep_aspect = Camera3D.KEEP_HEIGHT
			_cameras[i].fov = framing.fov_degrees
		_rects[i].position = pixels.position
		_rects[i].size = pixels.size
	_blend.visible = turning
	if turning:
		_blend_material.set_shader_parameter(&"split_point", framing.divider_point)
		_blend_material.set_shader_parameter(&"split_normal", framing.divider_normal)
		_blend_material.set_shader_parameter(&"aspect", aspect)
		_blend_material.set_shader_parameter(&"line_width", DIVIDER_WIDTH * smoothstep(0.0, 1.0, framing.split))


## The smoothed average floor height of the players in `pane`.
func _elevation(pane: PartyFraming.Pane) -> float:
	var total: float = 0.0
	var count: int = 0
	for id: int in pane.ids:
		if _heights.has(id):
			total += _heights[id]
			count += 1
	var wanted: float = total / count if count > 0 else _elevations.get(pane.anchor, 0.0)
	if not _elevations.has(pane.anchor):
		_elevations[pane.anchor] = wanted
	else:
		_elevations[pane.anchor] = lerpf(_elevations[pane.anchor], wanted, clampf(framing.follow_rate * _delta, 0.0, 1.0))
	return _elevations[pane.anchor]


## Screen point -> the same point in pane `index`'s viewport.
func _to_viewport(index: int, screen_point: Vector2) -> Vector2:
	var pane: PartyFraming.Pane = framing.panes[index]
	var origin: Vector2 = pane.rect.position * _screen
	var size: Vector2 = pane.rect.size * _screen
	var viewport_size: Vector2 = Vector2(_viewports[index].size)
	return (screen_point - origin) / size * viewport_size


## Viewport point in pane `index` -> screen point.
func _to_screen(index: int, viewport_point: Vector2) -> Vector2:
	var pane: PartyFraming.Pane = framing.panes[index]
	var viewport_size: Vector2 = Vector2(_viewports[index].size)
	return pane.rect.position * _screen + viewport_point / viewport_size * pane.rect.size * _screen


# --- Overlay: layout lines and edge arrows --------------------------------------------

func _draw_overlay() -> void:
	var panes: Array[PartyFraming.Pane] = framing.panes
	if not framing.blending():
		# Lines along the inner edges of the panes (the blended split draws its own).
		var width: float = DIVIDER_WIDTH * _screen.y
		for pane: PartyFraming.Pane in panes:
			var rect: Rect2 = Rect2(pane.rect.position * _screen, pane.rect.size * _screen)
			if pane.rect.position.x > 0.0:
				_overlay.draw_line(rect.position, Vector2(rect.position.x, rect.end.y), DIVIDER_COLOR, width)
			if pane.rect.position.y > 0.0 and pane.rect.size.y > 0.0:
				_overlay.draw_line(rect.position, Vector2(rect.end.x, rect.position.y), DIVIDER_COLOR, width)
	for arrow: Arrow in arrows():
		var side: Vector2 = arrow.direction.orthogonal() * ARROW_SIZE * 0.6
		var back: Vector2 = arrow.tip - arrow.direction * ARROW_SIZE
		var points: PackedVector2Array = PackedVector2Array([arrow.tip, back + side, back - side])
		_overlay.draw_colored_polygon(points, arrow.color)
		points.append(arrow.tip)
		_overlay.draw_polyline(points, Color(0.0, 0.0, 0.0, 0.7), 2.0)


## The arrows to draw now: for each other machine's player no pane shows, one in every
## pane, at its edge, pointing their way from the pane's own players.
func arrows() -> Array[Arrow]:
	var out: Array[Arrow] = []
	for o: int in _others.size():
		var other: Node3D = _others[o]
		if not is_instance_valid(other):
			continue
		var at: Vector3 = other.global_position
		var shown: bool = false
		for i: int in framing.panes.size():
			if not _cameras[i].is_position_behind(at) and _region_has(i, _to_screen(i, _cameras[i].unproject_position(at))):
				shown = true
				break
		if shown:
			continue
		for i: int in framing.panes.size():
			var arrow: Arrow = _arrow_in(i, at)
			if arrow != null:
				arrow.color = _other_colors[o]
				out.append(arrow)
	return out


func _arrow_in(index: int, at: Vector3) -> Arrow:
	var camera: Camera3D = _cameras[index]
	var centre: Vector3 = _pane_centre(index)
	var ground: Vector3 = Vector3(at.x - centre.x, 0.0, at.z - centre.z)
	if ground.length() < 0.001:
		return null
	var toward: Vector3 = centre + ground.limit_length(ARROW_REACH)
	var from: Vector2 = _to_screen(index, camera.unproject_position(centre))
	var direction: Vector2 = (_to_screen(index, camera.unproject_position(toward)) - from).normalized()
	var exit: float = _exit_distance(_region(index), from, direction)
	if direction == Vector2.ZERO or exit == INF:
		return null
	var arrow: Arrow = Arrow.new()
	arrow.pane = index
	arrow.direction = direction
	arrow.tip = from + direction * maxf(exit - ARROW_MARGIN, 0.0)
	return arrow


func _pane_centre(index: int) -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	var count: int = 0
	for i: int in _locals.size():
		if framing.panes[index].ids.has(_local_ids[i]) and is_instance_valid(_locals[i]):
			sum += _locals[i].global_position
			count += 1
	return sum / float(count) if count > 0 else framing.panes[index].focus


## The part of the screen pane `index` shows, as a convex polygon in screen pixels.
func _region(index: int) -> PackedVector2Array:
	var pane: PartyFraming.Pane = framing.panes[index]
	var rect: Rect2 = Rect2(pane.rect.position * _screen, pane.rect.size * _screen)
	var polygon: PackedVector2Array = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	if not framing.blending():
		return polygon
	# Keep the side of the divider this pane owns (divider space is pixels / height).
	var normal: Vector2 = framing.divider_normal * (1.0 if index == 0 else -1.0)
	var point: Vector2 = framing.divider_point * _screen.y
	var kept: PackedVector2Array = PackedVector2Array()
	for i: int in polygon.size():
		var a: Vector2 = polygon[i]
		var b: Vector2 = polygon[(i + 1) % polygon.size()]
		var da: float = (a - point).dot(normal)
		var db: float = (b - point).dot(normal)
		if da >= 0.0:
			kept.append(a)
		if (da >= 0.0) != (db >= 0.0):
			kept.append(a.lerp(b, da / (da - db)))
	return kept


func _region_has(index: int, screen_point: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(screen_point, _region(index))


## How far along `direction` from `from` (inside `polygon`) its edge is.
static func _exit_distance(polygon: PackedVector2Array, from: Vector2, direction: Vector2) -> float:
	var best: float = INF
	for i: int in polygon.size():
		var a: Vector2 = polygon[i]
		var b: Vector2 = polygon[(i + 1) % polygon.size()]
		var hit: Variant = Geometry2D.segment_intersects_segment(from, from + direction * 100000.0, a, b)
		if hit != null:
			best = minf(best, from.distance_to(hit as Vector2))
	return best
