class_name PixelSdf
extends RefCounted
## Converts pixel-art masks (motifs, emblems) into signed distance field textures, so a
## decal stays crisp at any scale. The shape is the union of the art's pixel squares.
##
## Pure, and integer-only up to a final sqrt (exact Euclidean distance transform,
## Meijster et al. 2000), so output is identical on every platform and golden-testable.
## `scale` is the detail level: output texels per art pixel (low for gameplay, high for
## the inspection screen).
##
## Output: Image.FORMAT_L8, size ((width + 2 * padding) * scale, (height + 2 * padding) * scale).
## Texel value = 0.5 - distance / (2 * spread), where distance is in art pixels and
## negative inside. So 0.5 is the edge, values above 0.5 are inside, and the field
## saturates `spread` art pixels from the edge.


## 1 where the art pixel is part of the shape (alpha above the threshold), else 0.
static func mask_from_image(image: Image, alpha_threshold: float = 0.5) -> PackedByteArray:
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(image.get_width() * image.get_height())
	for y: int in image.get_height():
		for x: int in image.get_width():
			mask[y * image.get_width() + x] = 1 if image.get_pixel(x, y).a > alpha_threshold else 0
	return mask


static func generate(mask: PackedByteArray, width: int, height: int, scale: int = 8,
		spread: float = 2.0, padding: int = 2) -> Image:
	assert(mask.size() == width * height, "mask size must be width * height")
	assert(scale >= 1 and spread > 0.0 and padding >= 0)
	var out_width: int = (width + 2 * padding) * scale
	var out_height: int = (height + 2 * padding) * scale
	var count: int = out_width * out_height

	var inside: PackedByteArray = PackedByteArray()
	inside.resize(count)
	for art_y: int in height:
		for art_x: int in width:
			if mask[art_y * width + art_x] == 0:
				continue
			var origin_x: int = (art_x + padding) * scale
			var origin_y: int = (art_y + padding) * scale
			for dy: int in scale:
				var row: int = (origin_y + dy) * out_width + origin_x
				for dx: int in scale:
					inside[row + dx] = 1
	var outside: PackedByteArray = PackedByteArray()
	outside.resize(count)
	for i: int in count:
		outside[i] = 1 - inside[i]

	var to_inside: PackedInt32Array = squared_distances(inside, out_width, out_height)
	var to_outside: PackedInt32Array = squared_distances(outside, out_width, out_height)
	# Texel centres sit half a texel from the pixel-square edge between them.
	var texels_per_unit: float = 2.0 * spread * scale
	var values: PackedByteArray = PackedByteArray()
	values.resize(count)
	for i: int in count:
		var distance: float
		if inside[i] == 1:
			distance = 0.5 - sqrt(float(to_outside[i]))
		else:
			distance = sqrt(float(to_inside[i])) - 0.5
		values[i] = clampi(roundi((0.5 - distance / texels_per_unit) * 255.0), 0, 255)
	return Image.create_from_data(out_width, out_height, false, Image.FORMAT_L8, values)


## Exact squared Euclidean distance from each cell to the nearest cell where
## `features` is non-zero. Without any feature, values are at least (width + height)^2.
static func squared_distances(features: PackedByteArray, width: int, height: int) -> PackedInt32Array:
	var infinity: int = width + height
	# Phase 1: per column, distance to the nearest feature in that column.
	var column_distance: PackedInt32Array = PackedInt32Array()
	column_distance.resize(width * height)
	for x: int in width:
		column_distance[x] = 0 if features[x] != 0 else infinity
		for y: int in range(1, height):
			var i: int = y * width + x
			column_distance[i] = 0 if features[i] != 0 else 1 + column_distance[i - width]
		for y: int in range(height - 2, -1, -1):
			var i: int = y * width + x
			if column_distance[i + width] < column_distance[i]:
				column_distance[i] = 1 + column_distance[i + width]

	# Phase 2: per row, lower envelope of the parabolas (x - i)^2 + g(i)^2.
	var result: PackedInt32Array = PackedInt32Array()
	result.resize(width * height)
	var starts: PackedInt32Array = PackedInt32Array()
	starts.resize(width)
	var bounds: PackedInt32Array = PackedInt32Array()
	bounds.resize(width)
	for y: int in height:
		var row: int = y * width
		var q: int = 0
		starts[0] = 0
		bounds[0] = 0
		for u: int in range(1, width):
			var g_u: int = column_distance[row + u]
			while q >= 0:
				var s: int = starts[q]
				var t: int = bounds[q]
				var g_s: int = column_distance[row + s]
				if (t - s) * (t - s) + g_s * g_s <= (t - u) * (t - u) + g_u * g_u:
					break
				q -= 1
			if q < 0:
				q = 0
				starts[0] = u
			else:
				var s: int = starts[q]
				var g_s: int = column_distance[row + s]
				var separation: int = 1 + _floor_div(u * u - s * s + g_u * g_u - g_s * g_s, 2 * (u - s))
				if separation < width:
					q += 1
					starts[q] = u
					bounds[q] = separation
		for u: int in range(width - 1, -1, -1):
			var s: int = starts[q]
			var g_s: int = column_distance[row + s]
			result[row + u] = (u - s) * (u - s) + g_s * g_s
			if u == bounds[q]:
				q -= 1
	return result


## Floor division for a positive divisor.
static func _floor_div(numerator: int, divisor: int) -> int:
	@warning_ignore("integer_division")
	var quotient: int = numerator / divisor
	if numerator % divisor != 0 and numerator < 0:
		quotient -= 1
	return quotient
