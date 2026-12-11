shader_type spatial;
// The full-screen pass of the style test's candidate looks (E8, Q5), on a quad in front
// of each camera (WorldStyle). It draws last and reads the frame and its depth, which
// works on the Compatibility renderer. Modes:
// 0. lit: the frame as rendered, with a vignette.
// 1. dither: the frame in a few palette colours, mixed by ordered dithering on a coarse
//    pixel grid: each pixel takes its nearest palette colour or the next nearest, in
//    proportion to how close they are (in OKLab).
// 2. engraved: paper washed with the scene's hue, and ink hatching where the frame is
//    dark: lines fixed to the world (positions rebuilt from depth), so they don't swim as
//    the camera moves, thicker and crossed in shade, plus outlines where depth jumps.
// Characters still go through every mode; leaving them out (so dyes show true) needs a
// mask, which waits for Q5's answer.

render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;

#include "res://src/gen/color/oklab.gdshaderinc"

const int MAX_COLORS = 16;

uniform int mode = 0;
uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float vignette = 0.35;

uniform float pixel_size = 2.0;
// Linear colours and the same in OKLab.
uniform vec3 palette[MAX_COLORS];
uniform vec3 palette_lab[MAX_COLORS];
uniform int palette_size = 0;

uniform vec3 paper : source_color = vec3(0.92, 0.88, 0.79);
uniform vec3 ink : source_color = vec3(0.11, 0.1, 0.09);
// How much of the scene's hue tints the paper.
uniform float wash = 0.25;
// Metres between hatching lines, and the brightness that counts as white paper.
uniform float line_spacing = 0.2;
uniform float exposure = 5.0;
// A depth jump this many times the distance draws an outline.
uniform float edge_ratio = 0.04;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float bayer2(vec2 a) {
	a = floor(a);
	return fract(dot(a, vec2(0.5, a.y * 0.75)));
}

float bayer4(vec2 a) {
	return bayer2(0.5 * a) * 0.25 + bayer2(a);
}

vec3 view_position(vec2 uv, mat4 inverse_projection) {
	float depth = texture(depth_texture, uv).r;
	vec4 view = inverse_projection * vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
	return view.xyz / view.w;
}

// Ink coverage of one set of hatching lines across `coordinate` (in line spacings), for
// a width from 0 to 1 of the spacing.
float hatch(float coordinate, float width) {
	// 0 on a line's centre, 1 halfway between lines.
	float across = abs(fract(coordinate) - 0.5) * 2.0;
	float soft = fwidth(coordinate) * 1.5;
	return 1.0 - smoothstep(width - soft, width + soft, across);
}

void fragment() {
	ALPHA = 1.0;
	if (mode == 1) {
		vec2 cell = floor(FRAGCOORD.xy / pixel_size);
		vec3 colour = texture(screen_texture, (cell + 0.5) * pixel_size / VIEWPORT_SIZE).rgb;
		vec3 lab = oklab_from_linear(max(colour, vec3(0.0)));
		float best = 1e9;
		float second = 1e9;
		vec3 best_colour = vec3(0.0);
		vec3 second_colour = vec3(0.0);
		for (int i = 0; i < MAX_COLORS; i++) {
			if (i >= palette_size) {
				break;
			}
			vec3 d = lab - palette_lab[i];
			d.x *= 1.4;
			float distance = dot(d, d);
			if (distance < best) {
				second = best;
				second_colour = best_colour;
				best = distance;
				best_colour = palette[i];
			} else if (distance < second) {
				second = distance;
				second_colour = palette[i];
			}
		}
		float ratio = sqrt(best) / (sqrt(best) + sqrt(second) + 1e-5);
		ALBEDO = bayer4(cell) < ratio ? second_colour : best_colour;
	} else if (mode == 2) {
		vec3 colour = texture(screen_texture, SCREEN_UV).rgb;
		vec3 view = view_position(SCREEN_UV, INV_PROJECTION_MATRIX);
		vec3 world = (INV_VIEW_MATRIX * vec4(view, 1.0)).xyz;
		float distance = -view.z;
		float luminance = dot(colour, vec3(0.2126, 0.7152, 0.0722));
		float tone = clamp(sqrt(luminance * exposure), 0.0, 1.0);
		float coverage = 0.0;
		coverage = max(coverage, hatch(dot(world, vec3(0.8, 0.3, 0.5)) / line_spacing, clamp((0.72 - tone) / 0.72, 0.0, 1.0) * 0.55));
		coverage = max(coverage, hatch(dot(world, vec3(-0.5, 0.3, 0.8)) / line_spacing, clamp((0.42 - tone) / 0.42, 0.0, 1.0) * 0.55));
		coverage = max(coverage, hatch(dot(world, vec3(0.95, 0.2, -0.25)) / (line_spacing * 0.7), clamp((0.2 - tone) / 0.2, 0.0, 1.0) * 0.6));
		vec2 texel = 1.0 / VIEWPORT_SIZE;
		float jump = 0.0;
		for (int k = 0; k < 4; k++) {
			vec2 offset = vec2(k == 0 ? 1.0 : (k == 1 ? -1.0 : 0.0), k == 2 ? 1.0 : (k == 3 ? -1.0 : 0.0)) * texel;
			jump = max(jump, distance - (-view_position(SCREEN_UV + offset, INV_PROJECTION_MATRIX).z));
		}
		coverage = max(coverage, smoothstep(edge_ratio, edge_ratio * 2.0, jump / max(distance, 0.001)));
		vec3 tint = colour / max(max(colour.r, max(colour.g, colour.b)), 0.0001);
		tint = mix(vec3(dot(tint, vec3(0.333))), tint, 0.6);
		vec3 washed = paper * mix(vec3(1.0), tint, wash);
		if (distance > 500.0) {
			coverage = 0.0;
		}
		ALBEDO = mix(washed, ink, coverage);
	} else {
		vec3 colour = texture(screen_texture, SCREEN_UV).rgb;
		float edge = length(SCREEN_UV - 0.5) * 1.4;
		ALBEDO = colour * (1.0 - vignette * smoothstep(0.35, 1.0, edge));
	}
}
