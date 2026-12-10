// The aim-lock line: a flat strip along -Z, scaled to `length_m` in Z, that fades out
// between `fade_start` and `fade_end` metres. Compatibility-safe.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform vec4 color : source_color = vec4(1.0);
uniform float length_m = 10.0;
uniform float fade_start = 8.0;
uniform float fade_end = 14.0;

varying float along;

void vertex() {
	along = -VERTEX.z;
}

void fragment() {
	float distance = along * length_m;
	ALBEDO = color.rgb;
	ALPHA = color.a * (1.0 - smoothstep(fade_start, fade_end, distance));
}
