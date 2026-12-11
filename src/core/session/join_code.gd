class_name JoinCode
extends RefCounted
## What a friend types to join a session (E4): how to reach the host and the session's
## password, as a short code in Crockford base32 (no I, L, O or U; case and dashes
## don't matter), e.g. "2052-C5A6-XR7B-1ZZP". Format *Proposed* (multiplayer.md).
##
## Bytes: a header (format version, address kind, whether a non-default port follows),
## the address, the port if non-default, the password, then a check byte that catches
## typos. An IPv4 code is 16 characters, 20 with a custom port.

const VERSION: int = 1
const DEFAULT_PORT: int = 24500
const PASSWORD_BYTES: int = 4
const ALPHABET: String = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const GROUP: int = 4

enum Kind {ENET_IPV4 = 0}

const _CUSTOM_PORT: int = 1

var kind: Kind = Kind.ENET_IPV4
var address: String = ""
var port: int = DEFAULT_PORT
var password: PackedByteArray = PackedByteArray()


static func make(host_address: String, host_port: int, session_password: PackedByteArray) -> JoinCode:
	var code: JoinCode = JoinCode.new()
	code.address = host_address
	code.port = host_port
	code.password = session_password
	return code


## A fresh random password. Not generation: this needs real randomness, not a seed.
static func new_password() -> PackedByteArray:
	return Crypto.new().generate_random_bytes(PASSWORD_BYTES)


## The code as text, or "" if the address isn't one a code can carry (IPv4 only so far).
func encode() -> String:
	var octets: PackedStringArray = address.split(".")
	if octets.size() != 4 or password.size() != PASSWORD_BYTES or port < 1 or port > 65535:
		return ""
	var bytes: PackedByteArray = PackedByteArray()
	var custom: bool = port != DEFAULT_PORT
	bytes.append((VERSION << 4) | (kind << 1) | (_CUSTOM_PORT if custom else 0))
	for octet: String in octets:
		if not octet.is_valid_int() or int(octet) < 0 or int(octet) > 255:
			return ""
		bytes.append(int(octet))
	if custom:
		bytes.append(port >> 8)
		bytes.append(port & 0xFF)
	bytes.append_array(password)
	bytes.append(_check(bytes))
	return _group(_to_base32(bytes))


## Reads a typed or pasted code; null if it isn't a valid one.
static func decode(text: String) -> JoinCode:
	var bytes: PackedByteArray = _from_base32(text)
	if bytes.size() < 1 + 4 + PASSWORD_BYTES + 1:
		return null
	var header: int = bytes[0]
	if header >> 4 != VERSION or (header >> 1) & 0x7 != Kind.ENET_IPV4:
		return null
	var custom: bool = (header & _CUSTOM_PORT) != 0
	var size: int = 1 + 4 + (2 if custom else 0) + PASSWORD_BYTES
	# Base32 pads to whole characters, so a trailing zero byte can appear; ignore it.
	if bytes.size() < size + 1 or bytes.size() > size + 2:
		return null
	if bytes[size] != _check(bytes.slice(0, size)):
		return null
	var code: JoinCode = JoinCode.new()
	code.address = "%d.%d.%d.%d" % [bytes[1], bytes[2], bytes[3], bytes[4]]
	var at: int = 5
	if custom:
		code.port = (bytes[5] << 8) | bytes[6]
		at = 7
	code.password = bytes.slice(at, at + PASSWORD_BYTES)
	return code


static func _check(bytes: PackedByteArray) -> int:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish()[0]


static func _to_base32(bytes: PackedByteArray) -> String:
	var text: String = ""
	var buffer: int = 0
	var bits: int = 0
	for byte: int in bytes:
		buffer = (buffer << 8) | byte
		bits += 8
		while bits >= 5:
			bits -= 5
			text += ALPHABET[(buffer >> bits) & 31]
	if bits > 0:
		text += ALPHABET[(buffer << (5 - bits)) & 31]
	return text


static func _from_base32(text: String) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	var buffer: int = 0
	var bits: int = 0
	for character: String in text.to_upper():
		if character == "-" or character == " ":
			continue
		if character == "O":
			character = "0"
		elif character == "I" or character == "L":
			character = "1"
		var value: int = ALPHABET.find(character)
		if value < 0:
			return PackedByteArray()
		buffer = ((buffer << 5) | value) & 0xFFFF
		bits += 5
		if bits >= 8:
			bits -= 8
			bytes.append((buffer >> bits) & 0xFF)
	return bytes


static func _group(text: String) -> String:
	var groups: PackedStringArray = PackedStringArray()
	for start: int in range(0, text.length(), GROUP):
		groups.append(text.substr(start, GROUP))
	return "-".join(groups)
