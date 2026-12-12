shader_type spatial;
// The game's look (Q5: dither), on quads in front of each camera (WorldStyle), one per
// dither palette in use. Each draws among the first transparent objects, only where the
// stencil holds its palette's number (WorldStyle adds the stencil test to a copy of this
// shader), and reads the opaque frame, which works on the Compatibility renderer.
//
// The frame becomes a few palette colours, mixed by ordered dithering on a pixel grid
// sized from the screen's height: each pixel takes its nearest palette colour or the next
// nearest, in proportion to how close they are. Closeness weighs hue and chroma (OKLab a,
// b) above lightness, so a change of light dithers along a colour's own ramp rather than
// flipping grass to path.
//
// Colours: while dithering, the environment's tonemapper is linear at exposure 1, so the
// frame holds the scene as lit and whatever this pass writes shows unchanged: palettes
// list colours exactly as they appear. Before matching, each sample goes through the
// look's tone curve: the filmic curve at the scene's exposure, twice. The first is what
// the engine would have shown; the second is the look's extra contrast (bright mid-tones,
// crushed shadows), which the approved look got by accident from tonemapping twice.
// Characters draw after the pass (WorldStyle.exclude), so they keep their own colours.

render_mode unshaded, fog_disabled, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled;

#include "res://src/gen/color/oklab.gdshaderinc"

const int MAX_COLORS = 16;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;

// Screen rows per dither pixel row: 1080p gets 1-pixel cells, 1440p 2, 4K 3.
uniform float rows_per_cell = 700.0;
// How much more hue and chroma count than lightness when matching palette colours.
uniform float hue_weight = 2.5;
// The tone curve's exposure and filmic white point (WorldStyle.EXPOSURE, WHITE).
uniform float exposure = 1.0;
uniform float white = 1.0;
// sRGB colours as shown, and the same in OKLab.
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

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// Godot's filmic tonemapper (Environment.TONE_MAPPER_FILMIC), on linear colour.
vec3 filmic_curve(vec3 x) {
	const float FA = 0.22 * 4.0;
	const float FB = 0.30 * 2.0;
	const float FC = 0.10;
	const float FD = 0.20;
	const float FE = 0.01;
	const float FF = 0.30;
	return ((x * (FA * x + FC * FB) + FD * FE) / (x * (FA * x + FB) + FD * FF)) - FE / FF;
}

vec3 filmic(vec3 x) {
	return clamp(filmic_curve(x) / filmic_curve(vec3(white)).x, 0.0, 1.0);
}

// Linear scene colour to the look's linear colour (see the top).
vec3 tone(vec3 x) {
	return filmic(filmic(x * exposure) * exposure);
}

void fragment() {
	ALPHA = 1.0;
	float pixel_size = max(1.0, floor(VIEWPORT_SIZE.y / rows_per_cell));
	vec2 cell = floor(FRAGCOORD.xy / pixel_size);
	vec3 frame_colour = texture(screen_texture, (cell + 0.5) * pixel_size / VIEWPORT_SIZE).rgb;
	vec3 lab = oklab_from_linear(tone(srgb_to_linear(max(frame_colour, vec3(0.0)))));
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
	ALBEDO = bayer4(cell) < ratio ? palette[other] : palette[nearest];
}
