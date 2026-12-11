shader_type canvas_item;
// Two full-screen pane views cut by a line (PartyView's turning split, Q16). Space is
// scaled so x runs 0..aspect and y 0..1: pixels with dot(p - split_point, split_normal)
// > 0 show view_a. The line itself fades in as the split opens.

uniform sampler2D view_a : filter_linear, repeat_disable;
uniform sampler2D view_b : filter_linear, repeat_disable;
uniform vec2 split_point = vec2(0.5, 0.5);
uniform vec2 split_normal = vec2(-1.0, 0.0);
uniform float aspect = 1.7778;
// In screen heights; 0 hides the line.
uniform float line_width = 0.0;
uniform vec4 line_color : source_color = vec4(0.05, 0.05, 0.07, 0.9);

void fragment() {
	vec2 p = vec2(UV.x * aspect, UV.y);
	float side = dot(p - split_point, split_normal);
	vec4 colour = side > 0.0 ? texture(view_a, UV) : texture(view_b, UV);
	float half_width = line_width * 0.5;
	float edge = line_width > 0.0 ? 1.0 - smoothstep(half_width, half_width + 0.0015, abs(side)) : 0.0;
	COLOR = vec4(mix(colour.rgb, line_color.rgb, edge * line_color.a), 1.0);
}
