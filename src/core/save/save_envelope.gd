class_name SaveEnvelope
extends RefCounted
## How a save's JSON is stored on disk (Q35): compressed and encrypted, so a text editor
## shows nothing readable and a hand-edited file fails its checksum. It's obfuscation,
## not protection: the key is in the game. It keeps casual edits out; anyone with the
## source can still read saves, and `tools/save-tool/` does, for debugging.
##
## Layout (little-endian):
##   "PSAV"        magic
##   u8            envelope version (1)
##   16 bytes      AES IV, fresh per write
##   the rest      AES-256-CBC of: u32 JSON size, u32 deflated size,
##                 32-byte SHA-256 of the deflated JSON, the deflated JSON, zero
##                 padding to 16
## The JSON is UTF-8 with sorted keys. Deflate is zlib-wrapped (Godot's DEFLATE).

const MAGIC: PackedByteArray = [0x50, 0x53, 0x41, 0x56]
const VERSION: int = 1
## Hashed (SHA-256) into the AES key. Changing it makes every save unreadable.
const KEY_TEXT: String = "procedural-arpg/save-envelope/1"
const IV_SIZE: int = 16
const HEADER_SIZE: int = 4 + 1 + IV_SIZE
## A save's JSON can't be larger than this (a sanity limit on what a file claims).
const MAX_JSON_SIZE: int = 16 * 1024 * 1024

class Result:
	## Null when there are errors.
	var data: Dictionary = {}
	var ok: bool = false
	var error: String = ""


## Seals `data` (JSON-ready: Dictionary, Array, String, bool, int, float). `iv` is for
## tests; leave it empty for a fresh random one.
static func seal(data: Dictionary, iv: PackedByteArray = PackedByteArray()) -> PackedByteArray:
	if iv.is_empty():
		iv = Crypto.new().generate_random_bytes(IV_SIZE)
	assert(iv.size() == IV_SIZE)
	var json: PackedByteArray = JSON.stringify(data, "", true).to_utf8_buffer()
	var packed: PackedByteArray = json.compress(FileAccess.COMPRESSION_DEFLATE)
	var body: StreamPeerBuffer = StreamPeerBuffer.new()
	body.big_endian = false
	body.put_u32(json.size())
	body.put_u32(packed.size())
	body.put_data(_sha256(packed))
	body.put_data(packed)
	var plain: PackedByteArray = body.data_array
	plain.resize(ceili(plain.size() / 16.0) * 16)
	var aes: AESContext = AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, key(), iv)
	var cipher: PackedByteArray = aes.update(plain)
	aes.finish()
	var out: PackedByteArray = MAGIC.duplicate()
	out.append(VERSION)
	out.append_array(iv)
	out.append_array(cipher)
	return out


## Opens a sealed save. Fails, with a reason, on anything damaged or edited.
static func open(bytes: PackedByteArray) -> Result:
	var result: Result = Result.new()
	if bytes.size() < HEADER_SIZE + 48 or bytes.slice(0, 4) != MAGIC:
		result.error = "not a save file"
		return result
	if bytes[4] != VERSION:
		result.error = "save envelope version %d is not supported" % bytes[4]
		return result
	var cipher: PackedByteArray = bytes.slice(HEADER_SIZE)
	if cipher.size() % 16 != 0:
		result.error = "save file is damaged (truncated)"
		return result
	var aes: AESContext = AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, key(), bytes.slice(5, HEADER_SIZE))
	var plain: PackedByteArray = aes.update(cipher)
	aes.finish()
	var body: StreamPeerBuffer = StreamPeerBuffer.new()
	body.big_endian = false
	body.data_array = plain
	var json_size: int = body.get_u32()
	var packed_size: int = body.get_u32()
	var checksum: PackedByteArray = plain.slice(8, 40)
	if json_size > MAX_JSON_SIZE or packed_size > plain.size() - 40:
		result.error = "save file is damaged (bad sizes)"
		return result
	# Checked before inflating, so damaged bytes never reach the decompressor.
	var packed: PackedByteArray = plain.slice(40, 40 + packed_size)
	if _sha256(packed) != checksum:
		result.error = "save file is damaged (checksum)"
		return result
	# The sizes aren't under the checksum: inflating into a buffer of the stated size
	# would log an engine error when an edited size is too small.
	var json: PackedByteArray = packed.decompress_dynamic(MAX_JSON_SIZE, FileAccess.COMPRESSION_DEFLATE)
	if json.size() != json_size:
		result.error = "save file is damaged (size)"
		return result
	var parsed: Variant = SaveFormat.parse_json(json.get_string_from_utf8())
	if not parsed is Dictionary:
		result.error = "save file is damaged (not an object)"
		return result
	result.data = parsed
	result.ok = true
	return result


static func key() -> PackedByteArray:
	return _sha256(KEY_TEXT.to_utf8_buffer())


static func _sha256(bytes: PackedByteArray) -> PackedByteArray:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish()
