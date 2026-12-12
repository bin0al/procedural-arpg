class_name LoadScreen
extends CanvasLayer
## The screen between regions (E13): the region's name over black while it builds.
## Placeholder look until the UI shell (E16).

var _label: Label


func _ready() -> void:
	layer = 100
	visible = false
	var back: ColorRect = ColorRect.new()
	back.color = Color(0.02, 0.025, 0.03)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 40)
	add_child(_label)


func show_for(region_name: String) -> void:
	_label.text = "%s\n\n…" % region_name
	visible = true
