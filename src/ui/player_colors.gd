class_name PlayerColors
extends RefCounted
## Each player's own colour (Q31): their identity on the HUD, the ring under their
## character, their aim line, edge arrow and map dot. OKHSL hues in an order where each
## new player halves the largest gap left, so earlier players never change colour.
## Lightness and saturation are placeholders, chosen to read on grass and on the HUD.

const HUES: PackedFloat32Array = [0.0, 180.0, 270.0, 90.0, 45.0, 225.0, 135.0, 315.0]
const SATURATION: float = 0.85
const LIGHTNESS: float = 0.68


## The colour of the player given `index` (the session hands them out). Past eight the
## colours repeat: no session size is set yet (Q31's open detail).
static func of(index: int) -> Color:
	return Color.from_ok_hsl(HUES[posmod(index, HUES.size())] / 360.0, SATURATION, LIGHTNESS)
