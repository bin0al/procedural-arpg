class_name PlusPad
extends Control
## A + of four button cells on the HUD (Q31): up, left, down, right, holding an item's or
## skill's icon. White when ready; grey while it can't be used, with a sweep showing
## the cooldown left; an item's count at the bottom right. Tinted while the modifier is
## held, so the player sees the other set is showing.

const CELL: float = 30.0
const GAP: float = 2.0
const PLAIN: Color = Color(0.1, 0.1, 0.12, 0.9)
const MODIFIED: Color = Color(0.55, 0.38, 0.05, 0.95)

class Cell:
	var label: String = ""
	## Uses left, or -1 for none shown.
	var count: int = -1
	## The fraction of its cooldown left, 0 when ready.
	var cooldown: float = 0.0
	var ready: bool = true

var _cells: Array[Cell] = []
var _modified: bool = false


func _init() -> void:
	custom_minimum_size = Vector2(CELL * 3.0 + GAP * 2.0, CELL * 3.0 + GAP * 2.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_cells(cells: Array[Cell], modified: bool) -> void:
	_cells = cells
	_modified = modified
	queue_redraw()


## A placeholder icon: a name's initials ("Righteous Oath" -> "RO"), or its first two
## letters.
static func initials(text: String) -> String:
	var words: PackedStringArray = text.split(" ", false)
	if words.size() >= 2:
		return (words[0].left(1) + words[1].left(1)).to_upper()
	return text.left(2).capitalize()


func _draw() -> void:
	var step: float = CELL + GAP
	var places: Array[Vector2] = [Vector2(step, 0.0), Vector2(0.0, step), Vector2(step, step * 2.0), Vector2(step * 2.0, step)]
	var font: Font = get_theme_default_font()
	for i: int in places.size():
		var rect: Rect2 = Rect2(places[i], Vector2(CELL, CELL))
		draw_rect(rect, MODIFIED if _modified else PLAIN)
		draw_rect(rect, Color(1.0, 1.0, 1.0, 0.25), false, 1.0)
		if i >= _cells.size() or _cells[i].label.is_empty():
			continue
		var cell: Cell = _cells[i]
		if cell.cooldown > 0.0:
			_sweep(rect, cell.cooldown)
		var ink: Color = Color.WHITE if cell.ready else Color(0.6, 0.6, 0.6)
		draw_string(font, rect.position + Vector2(0.0, 20.0), cell.label, HORIZONTAL_ALIGNMENT_CENTER, CELL, 12, ink)
		if cell.count >= 0:
			var at: Vector2 = rect.position + Vector2(0.0, CELL + 1.0)
			draw_string_outline(font, at, str(cell.count), HORIZONTAL_ALIGNMENT_RIGHT, CELL - 1.0, 11, 4, Color.BLACK)
			draw_string(font, at, str(cell.count), HORIZONTAL_ALIGNMENT_RIGHT, CELL - 1.0, 11, Color.WHITE)


## Darkens the part of the cell still cooling down: a fan from the top, clockwise.
func _sweep(rect: Rect2, left: float) -> void:
	var centre: Vector2 = rect.get_center()
	var points: PackedVector2Array = [centre]
	var reach: float = CELL
	var start: float = -PI / 2.0 + TAU * (1.0 - left)
	var steps: int = maxi(2, ceili(24.0 * left))
	for s: int in steps + 1:
		var angle: float = start + TAU * left * float(s) / float(steps)
		var point: Vector2 = centre + Vector2(cos(angle), sin(angle)) * reach
		points.append(point.clamp(rect.position, rect.end))
	draw_colored_polygon(points, Color(0.0, 0.0, 0.0, 0.6))
