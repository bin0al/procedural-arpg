class_name MemoryStorage
extends SaveStorage
## Saves kept in memory: for tests, and for sessions that shouldn't touch the disk.

var files: Dictionary[String, PackedByteArray] = {}


func read(path: String) -> PackedByteArray:
	return files.get(path, PackedByteArray())


func write(path: String, bytes: PackedByteArray) -> Error:
	if not is_valid_path(path):
		return ERR_INVALID_PARAMETER
	files[path] = bytes.duplicate()
	return OK


func list(folder: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for path: String in files:
		if path.get_base_dir() == folder:
			out.append(path.get_file())
	out.sort()
	return out


func remove(path: String) -> Error:
	return OK if files.erase(path) else ERR_FILE_NOT_FOUND
