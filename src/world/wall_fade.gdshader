shader_type spatial;
// Walls that fade where they hide a player (E6, combat.md): fragments near the line from
// each player to the camera are discarded in an ordered-dither pattern, so the fade
// needs no transparency sorting and works on the Compatibility renderer. WallFade sets
// the uniforms each frame. The cameras never yaw and share one pitch (PartyFraming), so
// one direction toward them serves every split-screen pane; and since it is a uniform
// rather than a built-in, the shadow pass cuts the same holes (a faded wall casts no
// shadow there).

render_mode cull_back, diffuse_lambert, specular_disabled;

const int MAX_PLAYERS = 8;

uniform vec3 players[MAX_PLAYERS];
uniform int player_count = 0;
// Unit vector from a player toward the camera, and how far along it walls can hide them.
uniform vec3 camera_direction = vec3(0.0, 0.927, 0.375);
uniform float reach = 60.0;
// Metres from the player-camera line where the fade is full, and where it ends.
uniform float inner_radius = 2.0;
uniform float outer_radius = 4.0;
// The most that fades (1 hides the wall entirely near the line).
uniform float strength : hint_range(0.0, 1.0) = 0.9;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// The 4x4 Bayer threshold at a pixel, in [0, 1).
float bayer2(vec2 a) {
	a = floor(a);
	return fract(dot(a, vec2(0.5, a.y * 0.75)));
}

float bayer4(vec2 a) {
	return bayer2(0.5 * a) * 0.25 + bayer2(a);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	float fade = 0.0;
	for (int i = 0; i < MAX_PLAYERS; i++) {
		if (i >= player_count) {
			break;
		}
		vec3 offset = world_position - players[i];
		float along = dot(offset, camera_direction);
		if (along > 0.0 && along < reach) {
			float across = length(offset - camera_direction * along);
			fade = max(fade, 1.0 - smoothstep(inner_radius, outer_radius, across));
		}
	}
	if (fade * strength > bayer4(FRAGCOORD.xy) + 0.001) {
		discard;
	}
}
