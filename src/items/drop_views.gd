class_name DropViews
extends Node3D
## Shows the drops this machine sees (E11): presentation only, from SessionItems'
## signals. An item is a small tile in its rarity's colour with its name above; gold is
## a little stack of coins. A drop that belongs to one player sits on a ring in their
## colour, so local players sharing a screen can tell whose is whose (Q33). Placeholder
## looks until item art (E10).

const BOB_HEIGHT: float = 0.08
const SPIN_RATE: float = 1.2
const GOLD_COLOR: Color = Color(1.0, 0.8, 0.25)

var session: GameSession
var _views: Dictionary[int, Node3D] = {}
var _time: float = 0.0


func attach(game_session: GameSession) -> void:
	session = game_session
	session.items.drop_added.connect(_on_drop_added)
	session.items.drop_removed.connect(_on_drop_removed)
	for drop: GroundDrop in session.items.visible_drops():
		_on_drop_added(drop)


func view_count() -> int:
	return _views.size()


func _on_drop_added(drop: GroundDrop) -> void:
	_on_drop_removed(drop)
	var root: Node3D = Node3D.new()
	root.name = "Drop%d" % drop.id
	add_child(root)
	root.position = drop.position
	var color: Color = GOLD_COLOR
	var label_text: String = drop.describe()
	if drop.item != null:
		var def: ItemDef = drop.item.def()
		var rarity: ItemCatalog.Rarity = ItemCatalog.shared().rarity(def.rarity) if def != null else null
		color = rarity.color if rarity != null else Color.WHITE
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "Body"
	if drop.item != null:
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(0.34, 0.1, 0.34)
		body.mesh = box
	else:
		var coins: CylinderMesh = CylinderMesh.new()
		coins.top_radius = 0.14
		coins.bottom_radius = 0.14
		coins.height = 0.08 + minf(drop.gold, 100) * 0.002
		body.mesh = coins
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color * 0.45
	body.material_override = material
	body.position.y = 0.25
	root.add_child(body)
	var owner_player: PlayerFighter = session.local_player(drop.owner_slot) if drop.owner_slot >= 0 else null
	if owner_player != null:
		var ring: MeshInstance3D = MeshInstance3D.new()
		var torus: TorusMesh = TorusMesh.new()
		torus.inner_radius = 0.26
		torus.outer_radius = 0.32
		ring.mesh = torus
		var ring_material: StandardMaterial3D = StandardMaterial3D.new()
		ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_material.albedo_color = PlayerColors.of(owner_player.color_index)
		ring.material_override = ring_material
		ring.position.y = 0.03
		root.add_child(ring)
	if drop.item != null:
		var label: Label3D = Label3D.new()
		label.text = label_text
		label.modulate = color
		label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
		label.outline_size = 8
		label.font_size = 28
		label.pixel_size = 0.006
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position.y = 0.75
		root.add_child(label)
	_views[drop.id] = root


func _on_drop_removed(drop: GroundDrop) -> void:
	var view: Node3D = _views.get(drop.id)
	if view != null:
		_views.erase(drop.id)
		view.queue_free()


func _process(delta: float) -> void:
	_time += delta
	for id: int in _views:
		var body: Node3D = _views[id].get_node_or_null(^"Body")
		if body != null:
			body.position.y = 0.25 + sin(_time * 2.0 + id) * BOB_HEIGHT
			body.rotation.y = _time * SPIN_RATE + id
