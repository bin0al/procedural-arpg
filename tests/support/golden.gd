class_name Golden
extends RefCounted
## Helpers for golden-seed tests: hash generator output for fixed seeds and compare it
## to a recorded value. A changed hash must be intentional; GUT's failure message shows
## the new value to record.


static func sha256_hex(data: PackedByteArray) -> String:
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	if not data.is_empty():
		context.update(data)
	return context.finish().hex_encode()


## Hashes an image's size, format and pixel bytes.
static func image_hex(image: Image) -> String:
	var header: PackedInt32Array = PackedInt32Array([image.get_width(), image.get_height(), image.get_format()])
	var bytes: PackedByteArray = header.to_byte_array()
	bytes.append_array(image.get_data())
	return sha256_hex(bytes)


## Recursively lists files under root whose names end with suffix, sorted.
static func find_files(root: String, suffix: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var dir: DirAccess = DirAccess.open(root)
	if dir == null:
		return found
	for file_name: String in dir.get_files():
		if file_name.ends_with(suffix):
			found.append(root.path_join(file_name))
	for sub_dir: String in dir.get_directories():
		found.append_array(find_files(root.path_join(sub_dir), suffix))
	found.sort()
	return found
