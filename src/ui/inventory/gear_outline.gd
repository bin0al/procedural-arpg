class_name GearOutline
extends Control
## The Gear screen's figure (Q32): a minimal outline of a human body with one tile per
## gear slot around it. Every slot is unique (one glove, one ring, one earring slot).
## Where each slot sits, as a fraction of the figure's box.

const PLACES: Dictionary[StringName, Vector2] = {
	&"helmet": Vector2(0.5, 0.07),
	&"earrings": Vector2(0.2, 0.1),
	&"amulet": Vector2(0.8, 0.1),
	&"chest": Vector2(0.5, 0.33),
	&"mainhand": Vector2(0.12, 0.42),
	&"offhand": Vector2(0.88, 0.42),
	&"gloves": Vector2(0.14, 0.64),
	&"ring": Vector2(0.86, 0.64),
	&"legs": Vector2(0.5, 0.63),
	&"trinket": Vector2(0.86, 0.86),
	&"boots": Vector2(0.5, 0.9),
}

var tiles: Dictionary[StringName, ItemIcon] = {}
var _tile_size: float = 48.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_place)


## One tile per slot in `slots` (the catalog's order).
func build(slots: Array[StringName], tile_size: float) -> void:
	_tile_size = tile_size
	for slot: StringName in slots:
		var tile: ItemIcon = ItemIcon.new(tile_size)
		tile.empty_code = ItemIcon.CODES.get(String(slot), String(slot).left(2))
		add_child(tile)
		tiles[slot] = tile
	_place()


func center_of(slot: StringName) -> Vector2:
	return PLACES.get(slot, Vector2(0.5, 0.5)) * size


func _place() -> void:
	for slot: StringName in tiles:
		tiles[slot].position = center_of(slot) - Vector2(_tile_size, _tile_size) * 0.5
		tiles[slot].size = Vector2(_tile_size, _tile_size)
	queue_redraw()


func _draw() -> void:
	var line: Color = Color(0.55, 0.55, 0.58, 0.55)
	var w: float = size.x
	var h: float = size.y
	var width: float = 2.0
	draw_arc(Vector2(w * 0.5, h * 0.16), h * 0.06, 0.0, TAU, 32, line, width)
	var torso: PackedVector2Array = [
		Vector2(w * 0.36, h * 0.24), Vector2(w * 0.64, h * 0.24), Vector2(w * 0.6, h * 0.5),
		Vector2(w * 0.4, h * 0.5), Vector2(w * 0.36, h * 0.24),
	]
	draw_polyline(torso, line, width)
	draw_line(Vector2(w * 0.36, h * 0.25), Vector2(w * 0.24, h * 0.55), line, width)
	draw_line(Vector2(w * 0.64, h * 0.25), Vector2(w * 0.76, h * 0.55), line, width)
	draw_line(Vector2(w * 0.44, h * 0.5), Vector2(w * 0.42, h * 0.84), line, width)
	draw_line(Vector2(w * 0.56, h * 0.5), Vector2(w * 0.58, h * 0.84), line, width)
