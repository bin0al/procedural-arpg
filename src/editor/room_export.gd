@tool
extends EditorExportPlugin
## Ships content/rooms/ in every export, byte for byte. content/ has a .gdignore so Godot
## never imports room PNGs as textures (rooms are read as raw PNG + JSON; see
## docs/systems/room-format.md), and files Godot ignores aren't exported on their own.

const ROOT: String = "res://content/rooms"
const EXTENSIONS: Array[String] = ["png", "json"]


func _get_name() -> String:
	return "RoomExport"


func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	for path: String in files(ROOT):
		add_file(path, FileAccess.get_file_as_bytes(path), false)


## Every room file under `root`, sorted, so exports are reproducible.
static func files(root: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var dir: DirAccess = DirAccess.open(root)
	if dir == null:
		return out
	for file: String in dir.get_files():
		if file.get_extension().to_lower() in EXTENSIONS:
			out.append(root.path_join(file))
	for sub: String in dir.get_directories():
		out.append_array(files(root.path_join(sub)))
	out.sort()
	return out
