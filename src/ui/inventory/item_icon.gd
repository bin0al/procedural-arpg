class_name ItemIcon
extends Control
## A placeholder item tile (E11): a dark square framed in the item's rarity colour,
## with a short code for its slot or class ("Hm" helmet, "Dg" dagger, "Af" affix).
## Item art comes with E10. A selected tile gets the menus' focus frame.

const CODES: Dictionary[String, String] = {
	"helmet": "Hm", "chest": "Ch", "legs": "Lg", "gloves": "Gl", "boots": "Bt",
	"earrings": "Er", "ring": "Rg", "amulet": "Am", "trinket": "Tr",
	"straightsword": "Sw", "dagger": "Dg", "bow": "Bw", "shield": "Sh",
}

var item: Item = null
var selected: bool = false:
	set(value):
		selected = value
		queue_redraw()
## Greyed out: can't be chosen now (an affix target that doesn't fit).
var dimmed: bool = false:
	set(value):
		dimmed = value
		queue_redraw()
## Shown when there's no item (an empty gear slot): its slot's code, faintly.
var empty_code: String = ""
var catalog: ItemCatalog = null


func _init(size_px: float = 52.0) -> void:
	custom_minimum_size = Vector2(size_px, size_px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func code_for(def: ItemDef) -> String:
	if def == null:
		return "?"
	if def.kind == ItemDef.AFFIX:
		return "Af"
	var key: String = def.weapon_class if def.is_weapon() else String(def.slot)
	return CODES.get(key, key.left(2).capitalize())


func set_item(value: Item) -> void:
	item = value
	queue_redraw()


func _draw() -> void:
	var source: ItemCatalog = catalog if catalog != null else ItemCatalog.shared()
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	var frame: Color = Color(0.3, 0.3, 0.32)
	var code: String = empty_code
	var def: ItemDef = item.def(source) if item != null else null
	if item != null:
		frame = ItemText.title_color(item, source)
		code = code_for(def)
	var alpha: float = 0.35 if dimmed else 1.0
	draw_rect(rect, Color(0.08, 0.09, 0.1, 0.92 * alpha))
	if item != null:
		draw_rect(rect.grow(-4.0), Color(frame, 0.18 * alpha))
	draw_rect(rect.grow(-1.0), Color(frame, alpha), false, 2.0)
	var font: Font = get_theme_default_font()
	var font_size: int = int(size.y * 0.36)
	var text_color: Color = Color(1.0, 1.0, 1.0, alpha) if item != null else Color(0.5, 0.5, 0.52, 0.8)
	var text_size: Vector2 = font.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, Vector2((size.x - text_size.x) * 0.5, size.y * 0.5 + font_size * 0.35), code, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_color)
	if item != null and not item.affixes.is_empty():
		draw_circle(Vector2(size.x - 8.0, 8.0), 3.5, Color(MenuTheme.FOCUS, alpha))
	if selected:
		draw_rect(rect.grow(2.0), MenuTheme.FOCUS, false, 3.0)
