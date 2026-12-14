class_name PlayerHudPanel
extends PanelContainer
## One player's HUD panel (Q31): the class icon in a circle framed in the player's
## colour, with their level; their name and HP, MP and XP bars (the same length for
## everyone); and, for this machine's players, two + shapes below: the D-pad's items
## and the face buttons' skills and actions. While the modifier (L1) is held both
## change colour and show the modified set: items 5-8 and skills 3-6. Skill icons are
## white and go grey on cooldown, filling back with a sweep. Reads state only.
##
## Icons are placeholders (initials) until there's art. A dim line underneath keeps
## the prototype's text: weapon set, being down, and buffs (Q31 leaves their place
## open).

const ICON_SIZE: float = 60.0
const BAR_WIDTH: float = 190.0
const NOTICE_TIME: float = 0.7
const HP_COLOR: Color = Color(0.78, 0.06, 0.12)
const MP_COLOR: Color = Color(0.12, 0.3, 0.95)
const XP_COLOR: Color = Color(0.98, 0.93, 0.62)
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.45)

var fighter: PlayerFighter
## This machine's player: shown with their buttons.
var local: bool = true
var modifier_held: bool = false

var _icon: ClassIcon
var _name: Label
var _hp: ProgressBar
var _mp: ProgressBar
var _xp: ProgressBar
var _items: PlusPad
var _actions: PlusPad
var _status: Label
var _notice: String = ""
var _notice_left: float = 0.0


func setup(target: PlayerFighter, is_local: bool) -> void:
	fighter = target
	local = is_local
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = PANEL_COLOR
	box.set_corner_radius_all(6)
	box.set_content_margin_all(8.0)
	add_theme_stylebox_override("panel", box)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	add_child(rows)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	rows.add_child(top)
	_icon = ClassIcon.new()
	_icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	top.add_child(_icon)
	var bars: VBoxContainer = VBoxContainer.new()
	bars.add_theme_constant_override("separation", 3)
	bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(bars)
	_name = Label.new()
	_name.add_theme_font_size_override("font_size", 16)
	_name.add_theme_color_override("font_outline_color", Color.BLACK)
	_name.add_theme_constant_override("outline_size", 4)
	_name.custom_minimum_size = Vector2(BAR_WIDTH, 0.0)
	_name.clip_text = true
	bars.add_child(_name)
	_hp = _bar(bars, HP_COLOR, 13.0)
	_mp = _bar(bars, MP_COLOR, 11.0)
	_xp = _bar(bars, XP_COLOR, 5.0)
	if local:
		var pads: HBoxContainer = HBoxContainer.new()
		pads.add_theme_constant_override("separation", 14)
		rows.add_child(pads)
		_items = PlusPad.new()
		pads.add_child(_items)
		_actions = PlusPad.new()
		pads.add_child(_actions)
		_status = Label.new()
		_status.add_theme_font_size_override("font_size", 12)
		_status.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.7))
		_status.custom_minimum_size = Vector2(ICON_SIZE + BAR_WIDTH + 10.0, 0.0)
		_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(_status)
	target.hit_taken.connect(_on_hit_taken)


func _process(delta: float) -> void:
	if fighter == null or not is_instance_valid(fighter):
		return
	_notice_left -= delta
	var color: Color = PlayerColors.of(fighter.color_index)
	_icon.set_look(fighter.class_def.display_name.left(1), color, fighter.level, fighter.dead or fighter.downed)
	_name.text = fighter.player_name if not fighter.player_name.is_empty() else fighter.class_def.display_name
	_hp.max_value = maxf(fighter.max_hp, 1.0)
	_hp.value = fighter.hp
	_mp.max_value = maxf(fighter.max_mp, 1.0)
	_mp.value = fighter.mp
	_xp.value = ProgressionTable.shared().level_fraction(fighter.level, fighter.xp)
	if not local:
		return
	_items.set_cells(_item_cells(), modifier_held)
	_actions.set_cells(_action_cells(), modifier_held)
	_status.text = _status_text()


## The D-pad's items: up, left, down, right.
func _item_cells() -> Array[PlusPad.Cell]:
	var cells: Array[PlusPad.Cell] = []
	var first: int = 5 if modifier_held else 1
	for i: int in 4:
		var cell: PlusPad.Cell = PlusPad.Cell.new()
		var consumable: ConsumableDef = fighter.item(first + i)
		if consumable != null:
			cell.label = PlusPad.initials(consumable.display_name)
			cell.count = fighter.item_uses[first + i - 1]
			cell.ready = cell.count > 0
		cells.append(cell)
	return cells


## The face buttons in the same order (Y, X, A, B): skills 1-2 on X and Y with
## interact and the map on A and B, or skills 3-6 with the modifier.
func _action_cells() -> Array[PlusPad.Cell]:
	var cells: Array[PlusPad.Cell] = []
	var slots: PackedInt32Array = PackedInt32Array([4, 3, 5, 6] if modifier_held else [2, 1, 0, 0])
	var plain: PackedStringArray = ["", "", "Use", "Map"]
	for i: int in 4:
		var cell: PlusPad.Cell = PlusPad.Cell.new()
		if slots[i] == 0:
			cell.label = plain[i]
		else:
			var spec: ActionSpec = fighter.skill(slots[i])
			if spec != null:
				cell.label = PlusPad.initials(spec.display_name)
				var left: float = fighter.cooldown_left(spec)
				cell.cooldown = left / spec.cooldown if spec.cooldown > 0.0 else 0.0
				cell.ready = left <= 0.0 and fighter.mp >= spec.mp_cost
		cells.append(cell)
	return cells


func _status_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	if _notice_left > 0.0:
		parts.append(_notice)
	if fighter.dead:
		parts.append("Dead: back at the next town or checkpoint")
	elif fighter.downed:
		var down: String = "DOWN %d%%" % roundi(fighter.death_bar * 100.0)
		if fighter.revive_bar > 0.0:
			down += ", revived %d%%" % roundi(fighter.revive_bar * 100.0)
		parts.append(down)
	elif fighter.reviving_id != 0:
		parts.append("Reviving")
	var weapon: WeaponSet = fighter.current_weapon()
	var text: String = "Set %d: %s" % [fighter.weapon_set_index + 1, weapon.display_name]
	if weapon.primary != null and weapon.primary.effect is ProjectileEffect and (weapon.primary.effect as ProjectileEffect).uses_load:
		text += " (%s)" % ("loaded" if fighter.is_loaded() else "empty")
	parts.append(text)
	if fighter.aim_locked:
		parts.append("Aim locked")
	for buff: Buff in fighter.buffs:
		if buff.remaining == Buff.UNTIL_SPENT:
			parts.append("%s x%d" % [buff.label, buff.poison_charges])
		else:
			parts.append("%s %.0fs" % [buff.label, ceilf(buff.remaining)])
	return "  ·  ".join(parts)


func _on_hit_taken(result: HitResult) -> void:
	if result.parried:
		_notice = "PARRY"
	elif result.blocked:
		_notice = "Blocked"
	else:
		return
	_notice_left = NOTICE_TIME


static func _bar(parent: Control, color: Color, height: float) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(BAR_WIDTH, height)
	bar.max_value = 1.0
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = color
	var back: StyleBoxFlat = StyleBoxFlat.new()
	back.bg_color = Color.BLACK
	back.border_color = Color(1.0, 1.0, 1.0, 0.15)
	back.set_border_width_all(1)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	parent.add_child(bar)
	return bar


## The class icon: a circle framed in the player's colour, the class's initial in white
## (a placeholder icon), and the level at its bottom right.
class ClassIcon:
	extends Control

	var _letter: String = ""
	var _color: Color = Color.WHITE
	var _level: int = 1
	var _down: bool = false

	func set_look(letter: String, color: Color, level: int, down: bool) -> void:
		if letter == _letter and color == _color and level == _level and down == _down:
			return
		_letter = letter
		_color = color
		_level = level
		_down = down
		queue_redraw()

	func _draw() -> void:
		var centre: Vector2 = size / 2.0
		var radius: float = minf(size.x, size.y) / 2.0 - 2.0
		draw_circle(centre, radius, Color(0.08, 0.08, 0.1, 0.95))
		draw_arc(centre, radius, 0.0, TAU, 48, _color, 4.0, true)
		var font: Font = get_theme_default_font()
		var white: Color = Color(1.0, 1.0, 1.0, 0.35 if _down else 1.0)
		draw_string(font, Vector2(0.0, centre.y + 11.0), _letter, HORIZONTAL_ALIGNMENT_CENTER, size.x, 30, white)
		var level: String = str(_level)
		draw_string_outline(font, Vector2(size.x - 24.0, size.y - 1.0), level, HORIZONTAL_ALIGNMENT_RIGHT, 24.0, 17, 5, Color.BLACK)
		draw_string(font, Vector2(size.x - 24.0, size.y - 1.0), level, HORIZONTAL_ALIGNMENT_RIGHT, 24.0, 17, Color.WHITE)
