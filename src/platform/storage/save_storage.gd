class_name SaveStorage
extends RefCounted
## Where saves live (docs/systems/persistence.md): a platform service, so a Steam Cloud
## or console implementation can replace the default (UserDirStorage, under user://).
## Files are named by a relative path of [a-z0-9_-] parts separated by "/", such as
## "characters/3f9a51c07d2e8b14.sav". Implementations write atomically: a crash
## mid-write leaves the old file readable.


## The file's bytes, or empty if there's no such file.
func read(_path: String) -> PackedByteArray:
	return PackedByteArray()


## The copy `path` had before its last write, if the storage keeps one, else empty.
func read_previous(_path: String) -> PackedByteArray:
	return PackedByteArray()


func write(_path: String, _bytes: PackedByteArray) -> Error:
	return ERR_UNAVAILABLE


## The file names (not paths) in `folder`, sorted.
func list(_folder: String) -> PackedStringArray:
	return PackedStringArray()


func remove(_path: String) -> Error:
	return ERR_UNAVAILABLE


## Whether `path` is a valid storage path.
static func is_valid_path(path: String) -> bool:
	if path.is_empty():
		return false
	for part: String in path.split("/"):
		if part.is_empty() or part == "." or part == "..":
			return false
		for c: String in part:
			if not (c >= "a" and c <= "z") and not (c >= "0" and c <= "9") and c != "_" and c != "-" and c != ".":
				return false
	return true
