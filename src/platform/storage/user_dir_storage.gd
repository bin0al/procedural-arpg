class_name UserDirStorage
extends SaveStorage
## Saves under user:// (Godot's per-user data folder on desktop, IndexedDB on the web).
## A write goes to "<name>.tmp" first; the old file becomes "<name>.bak" and the new
## one takes its name. read() falls back to the .bak when the file is missing, so a
## crash between the renames loses nothing.

var root: String


func _init(root_dir: String = "user://saves") -> void:
	root = root_dir


func read(path: String) -> PackedByteArray:
	if not is_valid_path(path):
		return PackedByteArray()
	var full: String = root.path_join(path)
	for candidate: String in [full, full + ".bak"]:
		if FileAccess.file_exists(candidate):
			return FileAccess.get_file_as_bytes(candidate)
	return PackedByteArray()


func read_previous(path: String) -> PackedByteArray:
	if not is_valid_path(path) or not FileAccess.file_exists(root.path_join(path) + ".bak"):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(root.path_join(path) + ".bak")


func write(path: String, bytes: PackedByteArray) -> Error:
	if not is_valid_path(path):
		return ERR_INVALID_PARAMETER
	var full: String = root.path_join(path)
	var made: Error = DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	if made != OK:
		return made
	var file: FileAccess = FileAccess.open(full + ".tmp", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.close()
	if FileAccess.file_exists(full):
		if FileAccess.file_exists(full + ".bak"):
			DirAccess.remove_absolute(full + ".bak")
		var kept: Error = DirAccess.rename_absolute(full, full + ".bak")
		if kept != OK:
			return kept
	return DirAccess.rename_absolute(full + ".tmp", full)


func list(folder: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if not is_valid_path(folder):
		return out
	var dir: DirAccess = DirAccess.open(root.path_join(folder))
	if dir == null:
		return out
	for file: String in dir.get_files():
		if is_valid_path(file) and not file.ends_with(".tmp"):
			var name: String = file.trim_suffix(".bak")
			if not out.has(name):
				out.append(name)
	out.sort()
	return out


func remove(path: String) -> Error:
	if not is_valid_path(path):
		return ERR_INVALID_PARAMETER
	var full: String = root.path_join(path)
	for extra: String in [".bak", ".tmp"]:
		if FileAccess.file_exists(full + extra):
			DirAccess.remove_absolute(full + extra)
	if not FileAccess.file_exists(full):
		return ERR_FILE_NOT_FOUND
	return DirAccess.remove_absolute(full)
