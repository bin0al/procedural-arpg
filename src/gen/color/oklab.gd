class_name OkLab
extends RefCounted
## OKLab / OKLCh colour math (Björn Ottosson's matrices) and the dye rule.
##
## Dye rule: a dye sets hue and chroma; lightness always comes from the baked
## grayscale. dye() keeps the requested lightness and hue and reduces chroma until
## the colour fits in sRGB.
##
## Vectors are (L, a, b) or (L, C, h) with h in radians. "linear" means linear sRGB;
## Color values are sRGB-encoded, as Godot uses them in the UI and material colours.
## oklab.gdshaderinc mirrors these functions for shaders; keep the two in step.

const _CLIP_ITERATIONS: int = 16


static func from_linear(rgb: Vector3) -> Vector3:
	var l: float = _cbrt(0.4122214708 * rgb.x + 0.5363325363 * rgb.y + 0.0514459929 * rgb.z)
	var m: float = _cbrt(0.2119034982 * rgb.x + 0.6806995451 * rgb.y + 0.1073969566 * rgb.z)
	var s: float = _cbrt(0.0883024619 * rgb.x + 0.2817188376 * rgb.y + 0.6299787005 * rgb.z)
	return Vector3(
		0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


static func to_linear(lab: Vector3) -> Vector3:
	var l: float = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z
	var m: float = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z
	var s: float = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z
	l = l * l * l
	m = m * m * m
	s = s * s * s
	return Vector3(
		4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
		-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
		-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)


## sRGB-encoded Color to OKLab.
static func from_color(color: Color) -> Vector3:
	var linear: Color = color.srgb_to_linear()
	return from_linear(Vector3(linear.r, linear.g, linear.b))


## OKLab to an sRGB-encoded Color, chroma-clipped into gamut.
static func to_color(lab: Vector3, alpha: float = 1.0) -> Color:
	var rgb: Vector3 = to_linear(clip_chroma(lab)).clamp(Vector3.ZERO, Vector3.ONE)
	return Color(rgb.x, rgb.y, rgb.z, alpha).linear_to_srgb()


static func to_lch(lab: Vector3) -> Vector3:
	return Vector3(lab.x, Vector2(lab.y, lab.z).length(), atan2(lab.z, lab.y))


static func from_lch(lch: Vector3) -> Vector3:
	return Vector3(lch.x, lch.y * cos(lch.z), lch.y * sin(lch.z))


## OKLab lightness of a neutral grey with the given linear value (exactly its cube root).
static func lightness_from_gray(gray_linear: float) -> float:
	return _cbrt(gray_linear)


static func in_gamut(lab: Vector3, tolerance: float = 1e-6) -> bool:
	var rgb: Vector3 = to_linear(lab)
	return (rgb.x >= -tolerance and rgb.y >= -tolerance and rgb.z >= -tolerance
		and rgb.x <= 1.0 + tolerance and rgb.y <= 1.0 + tolerance and rgb.z <= 1.0 + tolerance)


## Keeps lightness (clamped to 0..1) and hue; reduces chroma until the colour is in sRGB.
static func clip_chroma(lab: Vector3) -> Vector3:
	var lightness: float = clampf(lab.x, 0.0, 1.0)
	var clipped: Vector3 = Vector3(lightness, lab.y, lab.z)
	if in_gamut(clipped):
		return clipped
	var low: float = 0.0
	var high: float = 1.0
	for i: int in _CLIP_ITERATIONS:
		var mid: float = (low + high) * 0.5
		if in_gamut(Vector3(lightness, lab.y * mid, lab.z * mid)):
			low = mid
		else:
			high = mid
	return Vector3(lightness, lab.y * low, lab.z * low)


## The dye rule: lightness from the baked grayscale, chroma and hue from the dye.
## Returns an sRGB-encoded Color.
static func dye(lightness: float, chroma: float, hue: float, alpha: float = 1.0) -> Color:
	return to_color(from_lch(Vector3(lightness, chroma, hue)), alpha)


static func _cbrt(x: float) -> float:
	return signf(x) * pow(absf(x), 1.0 / 3.0)
