@tool
extends EditorPlugin
## Editor-only hooks for this project. For now: RoomExport, so exports carry the raw
## room files that content/'s .gdignore keeps Godot from importing.

const RoomExport: GDScript = preload("res://src/editor/room_export.gd")

var _room_export: EditorExportPlugin


func _enter_tree() -> void:
	_room_export = RoomExport.new()
	add_export_plugin(_room_export)


func _exit_tree() -> void:
	remove_export_plugin(_room_export)
	_room_export = null
