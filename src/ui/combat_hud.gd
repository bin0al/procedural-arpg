class_name CombatHud
extends CanvasLayer
## Placeholder HUD for the combat prototype: build and help text, a join prompt, and one
## panel per local player along the bottom. The real HUD is D8.

var _info: Label
var _prompt: Label
var _panels_row: HBoxContainer
var _panels: Dictionary[int, PlayerHudPanel] = {}


func _ready() -> void:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_info = Label.new()
	_info.position = Vector2(16.0, 10.0)
	_info.add_theme_font_size_override("font_size", 13)
	root.add_child(_info)

	_prompt = Label.new()
	_prompt.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_prompt.position = Vector2(-220.0, 60.0)
	_prompt.custom_minimum_size = Vector2(440.0, 0.0)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 20)
	root.add_child(_prompt)

	_panels_row = HBoxContainer.new()
	_panels_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_panels_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panels_row.offset_left = 12.0
	_panels_row.offset_bottom = -12.0
	_panels_row.add_theme_constant_override("separation", 12)
	root.add_child(_panels_row)


func set_info(text: String) -> void:
	_info.text = text


func set_prompt(text: String) -> void:
	_prompt.text = text


func add_player(fighter: PlayerFighter) -> void:
	if _panels.has(fighter.player_slot):
		_panels[fighter.player_slot].queue_free()
	var panel: PlayerHudPanel = PlayerHudPanel.new()
	_panels_row.add_child(panel)
	panel.setup(fighter)
	_panels[fighter.player_slot] = panel


func remove_player(fighter: PlayerFighter) -> void:
	var panel: PlayerHudPanel = _panels.get(fighter.player_slot)
	if panel != null and panel.fighter == fighter:
		panel.queue_free()
		_panels.erase(fighter.player_slot)


func set_modifier_held(slot: int, held: bool) -> void:
	if _panels.has(slot):
		_panels[slot].modifier_held = held
