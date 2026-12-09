// OKLab / OKLCh colour math and the dye rule, for shaders.
// Mirrors src/gen/color/oklab.gd (the reference implementation); keep the two in step.
// "linear" means linear sRGB. Hue is in radians.

float oklab_cbrt(float x) {
	return sign(x) * pow(abs(x), 1.0 / 3.0);
}

vec3 oklab_from_linear(vec3 rgb) {
	float l = oklab_cbrt(0.4122214708 * rgb.r + 0.5363325363 * rgb.g + 0.0514459929 * rgb.b);
	float m = oklab_cbrt(0.2119034982 * rgb.r + 0.6806995451 * rgb.g + 0.1073969566 * rgb.b);
	float s = oklab_cbrt(0.0883024619 * rgb.r + 0.2817188376 * rgb.g + 0.6299787005 * rgb.b);
	return vec3(
		0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
}

vec3 oklab_to_linear(vec3 lab) {
	float l = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z;
	float m = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z;
	float s = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z;
	l = l * l * l;
	m = m * m * m;
	s = s * s * s;
	return vec3(
		4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
		-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
		-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
}

vec3 oklab_from_lch(vec3 lch) {
	return vec3(lch.x, lch.y * cos(lch.z), lch.y * sin(lch.z));
}

bool oklab_in_gamut(vec3 lab) {
	vec3 rgb = oklab_to_linear(lab);
	return all(greaterThanEqual(rgb, vec3(-1e-6))) && all(lessThanEqual(rgb, vec3(1.0 + 1e-6)));
}

// Keeps lightness (clamped to 0..1) and hue; reduces chroma until the colour is in sRGB.
vec3 oklab_clip_chroma(vec3 lab) {
	float lightness = clamp(lab.x, 0.0, 1.0);
	vec3 clipped = vec3(lightness, lab.yz);
	if (oklab_in_gamut(clipped)) {
		return clipped;
	}
	float low = 0.0;
	float high = 1.0;
	for (int i = 0; i < 16; i++) {
		float mid = (low + high) * 0.5;
		if (oklab_in_gamut(vec3(lightness, lab.yz * mid))) {
			low = mid;
		} else {
			high = mid;
		}
	}
	return vec3(lightness, lab.yz * low);
}

// The dye rule: lightness from the baked grayscale, chroma and hue from the dye.
// Returns linear sRGB (what spatial shaders write to ALBEDO).
vec3 oklab_dye_linear(float lightness, float chroma, float hue) {
	return clamp(oklab_to_linear(oklab_clip_chroma(oklab_from_lch(vec3(lightness, chroma, hue)))), 0.0, 1.0);
}

float oklab_lightness_from_gray(float gray_linear) {
	return oklab_cbrt(gray_linear);
}

vec3 oklab_linear_to_srgb(vec3 rgb) {
	return mix(rgb * 12.92, 1.055 * pow(rgb, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), rgb));
}
