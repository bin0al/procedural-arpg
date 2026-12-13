class_name CombatHud
extends CanvasLayer
## The HUD (Q31): one panel per player down the left edge, never moving. This
## machine's players stack down from the top, in full; other machines' players stack up
## from the bottom, without their buttons. Also a prompt at the top (joining, travel,
## messages) and a small dev line with the region and build at the bottom right. The
## minimap (MapOverlay) is added beside it, top right.

const MARGIN: float = 12.0

var _info: Label
var _prompt: Label
var _locals: VBoxContainer
var _others: VBoxContainer
## Fighter instance id -> its panel.
var _panels: Dictionary[int, PlayerHudPanel] = {}


func _ready() -> void:
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_locals = _column(root, Control.PRESET_TOP_LEFT)
	_locals.offset_left = MARGIN
	_locals.offset_top = MARGIN
	_others = _column(root, Control.PRESET_BOTTOM_LEFT)
	_others.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_others.offset_left = MARGIN
	_others.offset_bottom = -MARGIN
	_others.offset_top = -MARGIN

	_prompt = Label.new()
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_prompt.offset_left = -300.0
	_prompt.offset_right = 300.0
	_prompt.offset_top = 24.0
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.add_theme_font_size_override("font_size", 20)
	_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	_prompt.add_theme_constant_override("outline_size", 6)
	root.add_child(_prompt)

	_info = Label.new()
	_info.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_info.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_info.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_info.offset_right = -MARGIN
	_info.offset_bottom = -6.0
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_info.add_theme_font_size_override("font_size", 12)
	_info.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.55))
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 4)
	root.add_child(_info)


static func _column(root: Control, preset: Control.LayoutPreset) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.set_anchors_and_offsets_preset(preset)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	root.add_child(column)
	return column


func set_info(text: String) -> void:
	_info.text = text


func set_prompt(text: String) -> void:
	_prompt.text = text


## A panel for `fighter`: in full for this machine's players (`local`), without the
## buttons for other machines'. Local panels stay in slot order.
func add_player(fighter: PlayerFighter, local: bool = true) -> void:
	remove_player(fighter)
	var panel: PlayerHudPanel = PlayerHudPanel.new()
	panel.setup(fighter, local)
	var column: VBoxContainer = _locals if local else _others
	column.add_child(panel)
	if local:
		var index: int = 0
		for other: Node in column.get_children():
			if other != panel and (other as PlayerHudPanel).fighter.player_slot < fighter.player_slot:
				index += 1
		column.move_child(panel, index)
	_panels[fighter.get_instance_id()] = panel


func remove_player(fighter: PlayerFighter) -> void:
	var panel: PlayerHudPanel = _panels.get(fighter.get_instance_id())
	if panel != null:
		panel.queue_free()
		_panels.erase(fighter.get_instance_id())


func set_modifier_held(slot: int, held: bool) -> void:
	for panel: PlayerHudPanel in _panels.values():
		if panel.local and panel.fighter.player_slot == slot:
			panel.modifier_held = held
