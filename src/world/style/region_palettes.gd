class_name RegionPalettes
extends RefCounted
## Which dither palettes a realized region uses, and which one each tile code draws in
## (Q5, art-direction.md). The kit's palette is number 0; palettes single tiles name
## (water) follow in name order. RegionView's materials write a pixel's number to the
## stencil buffer, and WorldStyle dithers each number to its own palette. Pure data.

## The most palettes one region can use: stencil values are one byte.
const MAX_PALETTES: int = 256

## Palette names by number; empty when the kit names no palette (no dithering).
var names: PackedStringArray = PackedStringArray()
## Per tile code (index 0 is void): its palette number.
var by_code: PackedInt32Array = PackedInt32Array([0])


static func build(map: RegionMap, kit: FeatureKit) -> RegionPalettes:
	var out: RegionPalettes = RegionPalettes.new()
	var tile_palettes: PackedStringArray = PackedStringArray()
	for id: String in map.tile_ids:
		var dress: FeatureKit.TileDress = kit.tiles.get(id) if kit != null else null
		tile_palettes.append(dress.palette if dress != null else "")
	if kit == null or kit.palette == "":
		out.by_code.resize(map.tile_ids.size() + 1)
		return out
	out.names.append(kit.palette)
	var others: PackedStringArray = PackedStringArray()
	for palette: String in tile_palettes:
		if palette != "" and palette != kit.palette and not others.has(palette):
			others.append(palette)
	others.sort()
	out.names.append_array(others.slice(0, MAX_PALETTES - 1))
	for palette: String in tile_palettes:
		out.by_code.append(maxi(0, out.names.find(palette)))
	return out


## The palette number the pixel at world (x, z) draws in.
func at_point(map: RegionMap, x: float, z: float) -> int:
	var code: int = map.code_at(Vector2i(floori(x), floori(z)))
	return by_code[code] if code >= 0 and code < by_code.size() else 0
