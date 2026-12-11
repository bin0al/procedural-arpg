class_name JsonCheck
extends RefCounted
## Small checks for hand-written JSON (Q19). Godot reads every JSON number as a float,
## so "an integer" means a whole number.


## Whether `value` is a whole number, and equal to `exactly` if given.
static func is_int(value: Variant, exactly: Variant = null) -> bool:
	if not (value is int or value is float):
		return false
	var number: float = float(value)
	if number != floorf(number) or absf(number) > 1e15:
		return false
	return exactly == null or int(number) == int(exactly)


static func is_number(value: Variant) -> bool:
	return value is int or value is float


## `"#rrggbb"` in lowercase.
static func is_color(value: Variant) -> bool:
	if not value is String:
		return false
	var text: String = value
	return text.length() == 7 and text[0] == "#" and text.substr(1).is_valid_hex_number() and text == text.to_lower()


## Lowercase letters, digits and underscores, starting with a letter.
static func is_snake_case(text: String) -> bool:
	if text.is_empty() or not (text[0] >= "a" and text[0] <= "z"):
		return false
	for character: String in text:
		if not ((character >= "a" and character <= "z") or (character >= "0" and character <= "9") or character == "_"):
			return false
	return true


## The keys of `data` that aren't in `allowed`, sorted.
static func unknown_keys(data: Dictionary, allowed: Array[String]) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for key: Variant in data:
		if str(key) not in allowed:
			out.append(str(key))
	out.sort()
	return out
