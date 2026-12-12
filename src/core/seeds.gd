class_name Seeds
extends RefCounted
## Stable, platform-independent seed derivation for generators.
##
## Never share one RNG across concerns. Derive a seed per concern (a named stream) and
## per retry (an attempt) from the main seed. Then adding a draw in one place doesn't
## shift every other result, and repaired layouts reproduce exactly:
##
##   var layout_seed: int = Seeds.derive_named(region_seed, "mapgen.layout")
##   var rng: RandomNumberGenerator = Seeds.make_rng(Seeds.derive(layout_seed, attempt))
##
## Built on MurmurHash3 (x86_32). All arithmetic stays far below 2^63, so no step depends
## on signed-overflow behaviour and results are identical on every platform and export.
## Derived seeds are non-negative 63-bit ints.

const MASK32: int = 0xFFFFFFFF

const _C1: int = 0xcc9e2d51
const _C2: int = 0x1b873593
const _SEED_LO: int = 0x9e3779b9
const _SEED_HI: int = 0x7f4a7c15
const _DOMAIN_SALT: int = 1
const _DOMAIN_NAME: int = 2


## Seed for retry/sub-index `salt` (attempt number, room index, ...) of `base_seed`.
static func derive(base_seed: int, salt: int) -> int:
	var bytes: PackedByteArray = PackedByteArray([_DOMAIN_SALT])
	_append_u64(bytes, base_seed)
	_append_u64(bytes, salt)
	return _hash63(bytes)


## Seed for the named stream `stream_name` (e.g. "mapgen.layout") of `base_seed`.
static func derive_named(base_seed: int, stream_name: String) -> int:
	var bytes: PackedByteArray = PackedByteArray([_DOMAIN_NAME])
	_append_u64(bytes, base_seed)
	bytes.append_array(stream_name.to_utf8_buffer())
	return _hash63(bytes)


## A cheap seed for cell `salt` (a pixel, say) of `base_seed`, for loops over thousands
## of cells where derive() would be too slow. 32 bits, well mixed, platform-independent;
## use derive() for anything else. `salt` must be in [0, 2^32).
static func mix(base_seed: int, salt: int) -> int:
	return _fmix32((base_seed ^ (base_seed >> 32) ^ _mul32(salt, 0x9E3779B1)) & MASK32)


static func make_rng(rng_seed: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = rng_seed
	return rng


## Standard MurmurHash3 x86_32 of `bytes`; returns an int in [0, 2^32).
static func murmur3_32(bytes: PackedByteArray, hash_seed: int = 0) -> int:
	var h: int = hash_seed & MASK32
	var length: int = bytes.size()
	var block_end: int = length & ~3
	var i: int = 0
	while i < block_end:
		var k: int = bytes[i] | (bytes[i + 1] << 8) | (bytes[i + 2] << 16) | (bytes[i + 3] << 24)
		h ^= _scramble(k)
		h = _rotl32(h, 13)
		h = (_mul32(h, 5) + 0xe6546b64) & MASK32
		i += 4
	var tail: int = 0
	var remaining: int = length & 3
	if remaining == 3:
		tail ^= bytes[block_end + 2] << 16
	if remaining >= 2:
		tail ^= bytes[block_end + 1] << 8
	if remaining >= 1:
		tail ^= bytes[block_end]
		h ^= _scramble(tail)
	h ^= length & MASK32
	return _fmix32(h)


static func _hash63(bytes: PackedByteArray) -> int:
	var lo: int = murmur3_32(bytes, _SEED_LO)
	var hi: int = murmur3_32(bytes, _SEED_HI) & 0x7FFFFFFF
	return (hi << 32) | lo


static func _append_u64(bytes: PackedByteArray, value: int) -> void:
	for shift: int in [0, 8, 16, 24, 32, 40, 48, 56]:
		bytes.append((value >> shift) & 0xFF)


static func _scramble(k: int) -> int:
	return _mul32(_rotl32(_mul32(k, _C1), 15), _C2)


static func _fmix32(h: int) -> int:
	h ^= h >> 16
	h = _mul32(h, 0x85ebca6b)
	h ^= h >> 13
	h = _mul32(h, 0xc2b2ae35)
	h ^= h >> 16
	return h


## (a * b) mod 2^32 for a, b in [0, 2^32). Splits a into 16-bit halves so no
## intermediate product exceeds 2^48.
static func _mul32(a: int, b: int) -> int:
	var a_lo: int = a & 0xFFFF
	var a_hi: int = (a >> 16) & 0xFFFF
	return ((((a_hi * b) & 0xFFFF) << 16) + a_lo * b) & MASK32


static func _rotl32(x: int, r: int) -> int:
	return ((x << r) | (x >> (32 - r))) & MASK32
