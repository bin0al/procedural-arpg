// Flat cues on the ground under a fighter (the player ring, the aim-lock line, the guard
// arc, the melee swing) that lie on the terrain instead of cutting into slopes.
// GroundOverlay samples the floor's height at a few points of the mesh each frame and
// passes them in `heights`, relative to the node; each vertex's UV.x names its sample.
// UV.y is how far along the mesh a vertex lies (0 to 1), for the aim line's fade.
//
// Every vertex is pulled `depth_bias` metres toward the camera along its view ray, which
// moves nothing on screen but keeps the floor's triangles (which don't match the sampled
// heights exactly between samples) from covering the cue. Compatibility-safe.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

const int MAX_SAMPLES = 64;

uniform vec4 color : source_color = vec4(1.0);
uniform float heights[MAX_SAMPLES];
// Metres above the floor.
uniform float lift = 0.03;
uniform float depth_bias = 0.15;
// The aim line's fade along its length, in metres; off by default.
uniform float length_m = 1.0;
uniform float fade_start = 1000000.0;
uniform float fade_end = 2000000.0;

varying float along;

void vertex() {
	along = UV.y;
	VERTEX.y = heights[clamp(int(UV.x + 0.5), 0, MAX_SAMPLES - 1)] + lift;
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.xyz -= normalize(view.xyz) * depth_bias;
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a * (1.0 - smoothstep(fade_start, fade_end, along * length_m));
}
