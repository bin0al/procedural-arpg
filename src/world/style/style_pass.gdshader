shader_type spatial;
// The game's look (Q5: dither), on a quad in front of each camera (WorldStyle). It draws
// first among transparent objects and reads the opaque frame, which works on the
// Compatibility renderer. The frame becomes a few palette colours, mixed by ordered
// dithering on a pixel grid sized from the screen's height: each pixel takes its nearest
// palette colour or the next nearest, in proportion to how close they are. Closeness
// weighs hue and chroma (OKLab a, b) above lightness, so a change of light dithers along
// a colour's own ramp rather than flipping grass to path. The palette and both numbers
// come from the biome's feature kit. Characters draw after the pass (WorldStyle.exclude),
// so they keep their own colours.

render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;

#include "res://src/gen/color/oklab.gdshaderinc"

const int MAX_COLORS = 16;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;

// Screen rows per dither pixel row: 1080p gets 1-pixel cells, 1440p 2, 4K 3.
uniform float rows_per_cell = 700.0;
// How much more hue and chroma count than lightness when matching palette colours.
uniform float hue_weight = 2.5;
// Linear colours and the same in OKLab.
uniform vec3 palette[MAX_COLORS];
uniform vec3 palette_lab[MAX_COLORS];
uniform int palette_size = 0;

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

void fragment() {
	ALPHA = 1.0;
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
}
