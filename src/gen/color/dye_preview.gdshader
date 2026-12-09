shader_type canvas_item;
// Dye-rule preview for the dye contact sheet: lightness runs left to right (0..1),
// chroma top to bottom (max_chroma..0), at a fixed hue.

#include "res://src/gen/color/oklab.gdshaderinc"

uniform float hue = 0.0;
uniform float max_chroma = 0.32;

void fragment() {
	vec3 rgb = oklab_dye_linear(UV.x, max_chroma * (1.0 - UV.y), hue);
	// 2D draws in sRGB space.
	COLOR = vec4(oklab_linear_to_srgb(rgb), 1.0);
}
