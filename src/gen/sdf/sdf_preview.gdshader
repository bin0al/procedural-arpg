shader_type canvas_item;
// Draws a PixelSdf field: anti-aliased fill plus an optional outline, crisp at any
// magnification. Field encoding: value = 0.5 - distance / (2 * spread), distance in
// art pixels (negative inside).

uniform sampler2D field : filter_linear, repeat_disable;
uniform float spread = 2.0;
uniform vec4 fill_color : source_color = vec4(0.86, 0.74, 0.52, 1.0);
uniform vec4 outline_color : source_color = vec4(0.1, 0.08, 0.06, 1.0);
// Outline thickness in art pixels; 0 disables it.
uniform float outline_width = 0.35;
uniform vec4 background : source_color = vec4(0.16, 0.17, 0.2, 1.0);

void fragment() {
	float distance = (0.5 - texture(field, UV).r) * 2.0 * spread;
	float aa = max(fwidth(distance), 1e-4);
	float fill = 1.0 - smoothstep(-aa, aa, distance);
	float outer = 1.0 - smoothstep(outline_width - aa, outline_width + aa, distance);
	vec4 color = mix(background, outline_color, outline_width > 0.0 ? outer : 0.0);
	COLOR = mix(color, fill_color, fill);
}
