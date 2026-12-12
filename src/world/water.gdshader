// Still water (RegionView's low tiles whose material is water): an opaque surface whose
// colour is the vertex colour, with slow ripples from two layers of value noise drifting
// different ways. The ripples bend the normal (so the sun glints off them) and lighten
// their crests; the surface also bobs a centimetre or two. UV.x is 1 where a vertex
// touches the shore, for a pale rim that breathes with the ripples. Compatibility-safe:
// no screen or depth reads.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform float ripple_scale = 2.0;
uniform float ripple_speed = 0.22;
// How far the ripples bend the normal.
uniform float ripple_strength = 0.2;
uniform float bob = 0.015;

varying vec3 world_position;
varying float shore;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Ripple height in [0, 1].
float ripples(vec2 p, float t) {
	return noise(p * ripple_scale + t * vec2(0.9, 0.55)) * 0.6 + noise(p * ripple_scale * 1.9 - t * vec2(0.6, 1.0)) * 0.4;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += bob * sin(TIME * 1.1 + world_position.x * 0.7 + world_position.z * 0.5);
	shore = UV.x;
}

void fragment() {
	vec2 p = world_position.xz;
	float t = TIME * ripple_speed;
	float h = ripples(p, t);
	float e = 0.08;
	vec2 slope = vec2(ripples(p + vec2(e, 0.0), t) - ripples(p - vec2(e, 0.0), t), ripples(p + vec2(0.0, e), t) - ripples(p - vec2(0.0, e), t)) / (2.0 * e);
	vec3 normal = normalize(vec3(-slope.x * ripple_strength, 1.0, -slope.y * ripple_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	vec3 water = COLOR.rgb * (0.85 + 0.3 * h);
	water += vec3(0.03, 0.045, 0.045) * smoothstep(0.7, 0.92, h);
	float rim = shore * (0.55 + 0.45 * sin(TIME * 0.8 + (p.x + p.y) * 1.3));
	ALBEDO = mix(water, COLOR.rgb * 1.8 + vec3(0.04), clamp(rim, 0.0, 1.0) * 0.35);
	ROUGHNESS = 0.3;
	SPECULAR = 0.15;
}
