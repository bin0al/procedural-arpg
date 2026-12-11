shader_type spatial;
// The full-screen pass of the style test's candidate looks (E8, Q5), on a quad in front
// of each camera (WorldStyle). It draws last and reads the frame and its depth, which
// works on the Compatibility renderer. Modes:
// 0. lit: the frame as rendered, with a vignette.
// 1. dither: the frame in a few palette colours, mixed by ordered dithering on a pixel
//    grid sized from the screen's height: each pixel takes its nearest palette colour or
//    the next nearest, in proportion to how close they are. Closeness weighs hue and
//    chroma (OKLab a, b) above lightness, so a change of light dithers along a colour's
//    own ramp rather than flipping grass to path.
// 2. engraved: the lit scene with its shading part flattened and redrawn in ink:
//    hatching that thickens and crosses as the frame darkens, solid ink in deep shadow,
//    and outlines where depth jumps. Lines are fixed to the world (positions rebuilt
//    from depth), so they don't swim as the camera moves, drawn in the plane each
//    surface faces most so their spacing holds on steep faces, and wobble a little like
//    a hand-drawn line.
// Characters still go through every mode; leaving them out (so dyes show true) needs a
// mask, which waits for Q5's answer.

render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;

#include "res://src/gen/color/oklab.gdshaderinc"

const int MAX_COLORS = 16;

uniform int mode = 0;
uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float vignette = 0.35;

// Screen rows per dither pixel row: 1080p gets 1-pixel cells, 1440p 2, 4K 3.
uniform float rows_per_cell = 700.0;
// How much more hue and chroma count than lightness when matching palette colours.
uniform float hue_weight = 2.5;
// Linear colours and the same in OKLab.
uniform vec3 palette[MAX_COLORS];
uniform vec3 palette_lab[MAX_COLORS];
uniform int palette_size = 0;

uniform vec3 ink : source_color = vec3(0.035, 0.038, 0.045);
// Metres between hatching lines.
uniform float line_spacing = 0.15;
// The linear luminance that needs no ink: inside a light pool.
uniform float white_level = 0.22;
// How far the scene's own shading is flattened toward white_level (0 keeps it).
uniform float flatten = 0.8;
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

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Value noise in [0, 1].
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Ink coverage of one set of hatching lines across `coordinate` (in line spacings), for
// a width from 0 to 1 of the spacing.
float hatch(float coordinate, float width) {
	// 0 on a line's centre, 1 halfway between lines.
	float across = abs(fract(coordinate) - 0.5) * 2.0;
	float soft = fwidth(coordinate) * 1.5;
	return 1.0 - smoothstep(width - soft, width + soft, across);
}

// A set of lines that starts below tone `start`: it fades in at a drawable width, then
// thickens as the tone falls, so faint lines never thin into moire.
float ink_lines(float coordinate, float tone, float start) {
	float depth = clamp((start - tone) / start, 0.0, 1.0);
	return hatch(coordinate, mix(0.14, 0.5, depth)) * smoothstep(0.0, 0.18, depth);
}

void fragment() {
	ALPHA = 1.0;
	if (mode == 1) {
		float pixel_size = max(1.0, floor(VIEWPORT_SIZE.y / rows_per_cell));
		vec2 cell = floor(FRAGCOORD.xy / pixel_size);
		vec3 colour = texture(screen_texture, (cell + 0.5) * pixel_size / VIEWPORT_SIZE).rgb;
		vec3 lab = oklab_from_linear(max(colour, vec3(0.0)));
		// The nearest colour by hue first, then the nearest on the other side of this
		// pixel's lightness; the mix between them follows lightness, so gradients
		// dither smoothly along a ramp.
		float best = 1e9;
		int nearest = 0;
		for (int i = 0; i < MAX_COLORS; i++) {
			if (i >= palette_size) {
				break;
			}
			vec3 d = lab - palette_lab[i];
			d.yz *= hue_weight;
			float distance = dot(d, d);
			if (distance < best) {
				best = distance;
				nearest = i;
			}
		}
		float side = sign(lab.x - palette_lab[nearest].x);
		float other_best = 1e9;
		int other = nearest;
		for (int i = 0; i < MAX_COLORS; i++) {
			if (i >= palette_size) {
				break;
			}
			if ((palette_lab[i].x - palette_lab[nearest].x) * side <= 0.0) {
				continue;
			}
			vec3 d = lab - palette_lab[i];
			d.yz *= hue_weight;
			float distance = dot(d, d);
			if (distance < other_best) {
				other_best = distance;
				other = i;
			}
		}
		float span = palette_lab[other].x - palette_lab[nearest].x;
		float ratio = other == nearest ? 0.0 : clamp((lab.x - palette_lab[nearest].x) / span, 0.0, 1.0);
		vec3 best_colour = palette[nearest];
		vec3 second_colour = palette[other];
		ALBEDO = bayer4(cell) < ratio ? second_colour : best_colour;
	} else if (mode == 2) {
		vec3 colour = texture(screen_texture, SCREEN_UV).rgb;
		vec3 view = view_position(SCREEN_UV, INV_PROJECTION_MATRIX);
		vec3 world = (INV_VIEW_MATRIX * vec4(view, 1.0)).xyz;
		float distance = -view.z;
		vec2 texel = 1.0 / VIEWPORT_SIZE;
		// Tone from a 3x3 average, so the wall fade's dither reads as an even half-tone
		// rather than hatching every other pixel.
		float luminance = 0.0;
		for (int k = 0; k < 9; k++) {
			vec2 offset = vec2(float(k % 3) - 1.0, float(k / 3) - 1.0) * texel;
			luminance += dot(texture(screen_texture, SCREEN_UV + offset).rgb, vec3(0.2126, 0.7152, 0.0722));
		}
		luminance /= 9.0;
		float tone = sqrt(luminance / white_level);
		// Lines are drawn in the plane the surface faces most (its normal rebuilt from
		// depth), so their spacing holds on steep faces as on the ground.
		vec3 normal = normalize(cross(dFdx(world), dFdy(world)));
		vec3 facing = abs(normal);
		vec2 plane = facing.y >= max(facing.x, facing.z) ? world.xz : (facing.x >= facing.z ? world.zy : world.xy);
		// Hand-drawn wobble: lines bend a little across the surface.
		float wobble = (noise(plane * 0.45) - 0.5) * 0.7;
		float coverage = 0.0;
		coverage = max(coverage, ink_lines(dot(plane, vec2(0.86, 0.51)) / line_spacing + wobble, tone, 0.9));
		coverage = max(coverage, ink_lines(dot(plane, vec2(-0.53, 0.85)) / line_spacing - wobble, tone, 0.6));
		coverage = max(coverage, ink_lines(dot(plane, vec2(0.97, -0.24)) / (line_spacing * 0.75) + wobble, tone, 0.34));
		coverage = max(coverage, 1.0 - smoothstep(0.08, 0.16, tone));
		float jump = 0.0;
		for (int k = 0; k < 4; k++) {
			vec2 offset = vec2(k == 0 ? 1.0 : (k == 1 ? -1.0 : 0.0), k == 2 ? 1.0 : (k == 3 ? -1.0 : 0.0)) * texel * 1.5;
			jump = max(jump, distance - (-view_position(SCREEN_UV + offset, INV_PROJECTION_MATRIX).z));
		}
		coverage = max(coverage, smoothstep(edge_ratio, edge_ratio * 2.0, jump / max(distance, 0.001)) * 0.9);
		if (distance > 500.0) {
			coverage = 0.0;
		}
		// Flatten the scene's own shading part way, so the ink does the shading.
		float own = max(dot(colour, vec3(0.2126, 0.7152, 0.0722)), 0.0001);
		vec3 flattened = colour * (mix(own, min(own * 4.0, white_level * 0.8), flatten) / own);
		flattened = mix(vec3(dot(flattened, vec3(0.2126, 0.7152, 0.0722))), flattened, 0.75);
		float edge = length(SCREEN_UV - 0.5) * 1.4;
		ALBEDO = mix(flattened, ink, coverage) * (1.0 - vignette * smoothstep(0.35, 1.0, edge));
	} else {
		vec3 colour = texture(screen_texture, SCREEN_UV).rgb;
		float edge = length(SCREEN_UV - 0.5) * 1.4;
		ALBEDO = colour * (1.0 - vignette * smoothstep(0.35, 1.0, edge));
	}
}
