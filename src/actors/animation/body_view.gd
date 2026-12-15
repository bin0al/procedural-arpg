class_name BodyView
extends Node3D
## A base body (Q42) with a skin tone, animated by an AnimationTree: directional
## locomotion underneath, and over it an action layer that shows whatever clip and time
## it is given each frame (CharacterAnimator decides which). Presentation only.
##
## The tree: a BlendSpace2D of idle, walks and jogs (local velocity in m/s; faster than
## a jog plays the jogs faster), then the action layer twice: over the upper body only
## (from the spine up), so legs keep walking while the arms act, and over the whole body
## by `full_body`, for actions taken standing still and for falling down. The action
## layer has two slots that cross-fade whenever the clip changes; each slot is seeked to
## the exact time asked for and never runs on its own. A blend tree is a tree (a node
## feeds one input), so the upper-body and whole-body blends each get their own copy
## of the slots ("upper_" and "full_"), seeked together.

const BODIES: Dictionary[StringName, String] = {
	&"m": "res://assets/characters/bodies/mannequin_m.glb",
	&"f": "res://assets/characters/bodies/mannequin_f.glb",
}
## Light, mid and deep placeholder skin tones (sRGB), as in the body lab.
const SKIN_TONES: Array[Color] = [Color("e2b9a0"), Color("b0866f"), Color("6b4636")]
const SKIN_ROUGHNESS: float = 0.62
## Seconds to cross-fade between action clips, and to bring the action layer in or out.
const CLIP_FADE: float = 0.08
const LAYER_FADE_IN: float = 0.08
const LAYER_FADE_OUT: float = 0.18
## Upper-body actions cover these bones and everything below them in the hierarchy.
const UPPER_BODY_ROOT: StringName = &"Spine"
const SLOTS: Array[String] = ["a", "b"]
const LAYERS: Array[String] = ["upper", "full"]

## The skin, over every surface (joint bands included). FighterView flashes and tints it.
var material: StandardMaterial3D
var tree: AnimationTree
var skeleton: Skeleton3D
## Slot -> "item_id#seed" of the gear show_gear() was given (E10 builds meshes from it).
var shown_gear: Dictionary[StringName, String] = {}
## The clip each action slot holds, and the slot in front (0 or 1).
var slot_clips: Array[StringName] = [&"", &""]
var front_slot: int = 0

var _table: MotionTable
var _body: Node3D
## Per slot, its clip node in each layer.
var _slot_nodes: Array[Array] = [[], []]
var _swap: float = 0.0
var _layer: float = 0.0
var _layer_target: float = 0.0
var _full: float = 0.0
var _full_target: float = 0.0


## A placeholder look for the `index`th player colour until characters choose one:
## bodies alternate, skin tones cycle every two.
static func placeholder_look(index: int) -> Array:
	var body: StringName = &"m" if posmod(index, 2) == 0 else &"f"
	return [body, SKIN_TONES[posmod(floori(index / 2.0), SKIN_TONES.size())]]


func setup(body_key: StringName, skin: Color, table: MotionTable = null) -> void:
	_table = table if table != null else MotionTable.shared()
	_body = (load(BODIES.get(body_key, BODIES[&"m"])) as PackedScene).instantiate() as Node3D
	# The bodies face +Z (glTF); characters face -Z.
	_body.rotation.y = PI
	add_child(_body)
	var own: Node = _body.get_node_or_null("AnimationPlayer")
	if own != null:
		_body.remove_child(own)
		own.free()
	skeleton = _body.find_child("GeneralSkeleton", true, false) as Skeleton3D
	material = StandardMaterial3D.new()
	material.albedo_color = skin
	material.roughness = SKIN_ROUGHNESS
	material.emission_enabled = true
	material.emission = Color.BLACK
	WorldStyle.exclude(material)
	for node: Node in _body.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		for surface: int in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(surface, material)
	_build_tree()


## **E10 hook: gear on the body.** Called with the fighter's equipment whenever it
## changes (FighterView, from PlayerFighter.equipment_changed), and once at setup. For
## now it only records which item is in each slot (`shown_gear`). E10 builds each
## piece here: a mesh generated from the item's id and seed (items-loot.md: appearance
## comes from item data + seed, never stored), attached to the skeleton with a
## BoneAttachment3D per slot (head for the helmet, hands for weapons, ...) or skinned to
## it for armour, and freed when its slot empties or changes. Presentation only: it
## reads the equipment, never changes it. The inventory's character preview
## (CharacterPreview) films this body, so gear shows there too.
func show_gear(equipment: Equipment) -> void:
	shown_gear.clear()
	if equipment == null:
		return
	for gear_slot: StringName in equipment.slots:
		var item: Item = equipment.slots[gear_slot]
		if item != null:
			shown_gear[gear_slot] = "%s#%d" % [item.item_id, item.seed_value]


## Moving at `local_velocity` (m/s; x to the right, y forward). `frozen` stops the
## feet (hit-stop).
func set_locomotion(local_velocity: Vector2, frozen: bool) -> void:
	var speed: float = local_velocity.length()
	var limit: float = _table.jog_speed
	var position_2d: Vector2 = local_velocity if speed <= limit else local_velocity * (limit / speed)
	tree.set("parameters/loco/blend_position", position_2d)
	tree.set("parameters/loco_speed/scale", 0.0 if frozen else maxf(speed / limit, 1.0))


## Shows `pose` on the action layer this frame, over the whole body when `full_body`,
## otherwise over the upper body. An empty pose fades the layer out.
func show_pose(pose: MotionTable.ClipTime, full_body: bool) -> void:
	if pose == null or pose.is_empty():
		_layer_target = 0.0
		return
	_layer_target = 1.0
	_full_target = 1.0 if full_body else 0.0
	if pose.clip != slot_clips[front_slot]:
		if _layer <= 0.001:
			# Nothing showing: no fade between clips.
			_swap = float(1 - front_slot)
		front_slot = 1 - front_slot
		slot_clips[front_slot] = pose.clip
		for node: AnimationNodeAnimation in _slot_nodes[front_slot]:
			node.animation = pose.clip
	for layer: String in LAYERS:
		tree.set("parameters/%s_seek_%s/seek_request" % [layer, SLOTS[front_slot]], pose.time)


## Whether the action layer is showing anything.
func is_acting() -> bool:
	return _layer > 0.001


func _process(delta: float) -> void:
	if tree == null:
		return
	_swap = move_toward(_swap, float(front_slot), delta / CLIP_FADE)
	var layer_rate: float = LAYER_FADE_IN if _layer_target > _layer else LAYER_FADE_OUT
	_layer = move_toward(_layer, _layer_target, delta / layer_rate)
	_full = move_toward(_full, _full_target, delta / LAYER_FADE_OUT)
	for layer: String in LAYERS:
		tree.set("parameters/%s_swap/blend_amount" % layer, _swap)
	tree.set("parameters/upper/blend_amount", _layer)
	tree.set("parameters/full/blend_amount", _layer * _full)


func _build_tree() -> void:
	var blend: AnimationNodeBlendTree = AnimationNodeBlendTree.new()
	blend.add_node(&"loco", _locomotion_space(), Vector2(0, 0))
	var loco_speed: AnimationNodeTimeScale = AnimationNodeTimeScale.new()
	blend.add_node(&"loco_speed", loco_speed, Vector2(200, 0))
	blend.connect_node(&"loco_speed", 0, &"loco")
	for layer: String in LAYERS:
		_add_action_slots(blend, layer)
	slot_clips = [_table.idle, _table.idle]
	# Legs and all: the action over locomotion, by `full_body`.
	var full: AnimationNodeBlend2 = AnimationNodeBlend2.new()
	blend.add_node(&"full", full, Vector2(800, 0))
	blend.connect_node(&"full", 0, &"loco_speed")
	blend.connect_node(&"full", 1, &"full_swap")
	# Then the upper body over that, whenever an action shows.
	var upper: AnimationNodeBlend2 = AnimationNodeBlend2.new()
	upper.filter_enabled = true
	for bone: String in _upper_body_bones():
		upper.set_filter_path(NodePath("%GeneralSkeleton:" + bone), true)
	blend.add_node(&"upper", upper, Vector2(1000, 0))
	blend.connect_node(&"upper", 0, &"full")
	blend.connect_node(&"upper", 1, &"upper_swap")
	blend.connect_node(&"output", 0, &"upper")

	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	for prefix: StringName in _table.animation_libraries():
		tree.add_animation_library(prefix, _table.animation_libraries()[prefix])
	tree.tree_root = blend
	_body.add_child(tree)
	tree.root_node = tree.get_path_to(_body)
	for layer: String in LAYERS:
		for slot: String in SLOTS:
			tree.set("parameters/%s_hold_%s/scale" % [layer, slot], 0.0)
	tree.set("parameters/loco_speed/scale", 1.0)
	tree.set("parameters/upper/blend_amount", 0.0)
	tree.set("parameters/full/blend_amount", 0.0)
	tree.active = true


## The two action slots for `layer`, cross-faded by "<layer>_swap".
func _add_action_slots(blend: AnimationNodeBlendTree, layer: String) -> void:
	for i: int in SLOTS.size():
		var slot: String = "%s_%%s_%s" % [layer, SLOTS[i]]
		var clip: AnimationNodeAnimation = _clip_node(_table.idle)
		_slot_nodes[i].append(clip)
		blend.add_node(StringName(slot % "clip"), clip)
		# Frozen: the slot moves only when seeked.
		blend.add_node(StringName(slot % "hold"), AnimationNodeTimeScale.new())
		blend.connect_node(StringName(slot % "hold"), 0, StringName(slot % "clip"))
		blend.add_node(StringName(slot % "seek"), AnimationNodeTimeSeek.new())
		blend.connect_node(StringName(slot % "seek"), 0, StringName(slot % "hold"))
	var swap: StringName = StringName(layer + "_swap")
	blend.add_node(swap, AnimationNodeBlend2.new())
	blend.connect_node(swap, 0, StringName("%s_seek_a" % layer))
	blend.connect_node(swap, 1, StringName("%s_seek_b" % layer))


func _locomotion_space() -> AnimationNodeBlendSpace2D:
	var space: AnimationNodeBlendSpace2D = AnimationNodeBlendSpace2D.new()
	var reach: float = _table.jog_speed * 1.05
	space.min_space = Vector2(-reach, -reach)
	space.max_space = Vector2(reach, reach)
	space.sync = true
	space.add_blend_point(_clip_node(_table.idle), Vector2.ZERO, -1, &"idle")
	for direction: String in MotionTable.DIRECTIONS:
		var toward: Vector2 = MotionTable.DIRECTIONS[direction]
		space.add_blend_point(_clip_node(_table.walk[direction]), toward * _table.walk_speed, -1, StringName("walk_" + direction))
		space.add_blend_point(_clip_node(_table.jog[direction]), toward * _table.jog_speed, -1, StringName("jog_" + direction))
	return space


static func _clip_node(clip: StringName) -> AnimationNodeAnimation:
	var node: AnimationNodeAnimation = AnimationNodeAnimation.new()
	node.animation = clip
	return node


## UPPER_BODY_ROOT and every bone under it.
func _upper_body_bones() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if skeleton == null:
		return out
	var root: int = skeleton.find_bone(UPPER_BODY_ROOT)
	if root < 0:
		return out
	var pending: Array[int] = [root]
	while not pending.is_empty():
		var bone: int = pending.pop_back()
		out.append(skeleton.get_bone_name(bone))
		for child: int in skeleton.get_bone_children(bone):
			pending.append(child)
	return out
