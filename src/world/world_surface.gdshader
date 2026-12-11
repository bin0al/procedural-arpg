shader_type spatial;
// Every surface of a realized region (E6, E8): floors, walls, the canopy roof and
// generated features. Albedo is the vertex colour (times a MultiMesh instance's colour),
// varied by world-space noise so large flat areas don't read as plastic.
//
// Surfaces with `fade` on fade where they hide a player (Q26, combat.md): fragments near
// the line from each player to the camera are discarded in an ordered-dither pattern,
// so the fade needs no transparency sorting and works on the Compatibility renderer.
// WallFade sets the uniforms each frame. The cameras never yaw and share one pitch
// (PartyFraming), so one direction toward them serves every split-screen pane; and since
// it is a uniform rather than a built-in, the shadow pass cuts the same holes (a faded
// wall casts no shadow there).

render_mode cull_back, diffuse_lambert, specular_disabled;

const int MAX_PLAYERS = 8;

uniform bool fade = true;
// How much the noise brightens or darkens the albedo, either way.
uniform float variation : hint_range(0.0, 0.5) = 0.12;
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

void fragment() {
	vec2 p = world_position.xz + world_position.y * 0.37;
	float n = noise(p * 0.23) * 0.6 + noise(p * 1.3) * 0.4;
	ALBEDO = COLOR.rgb * (1.0 + (n - 0.5) * 2.0 * variation);
	ROUGHNESS = 1.0;
	if (fade) {
		float amount = 0.0;
		for (int i = 0; i < MAX_PLAYERS; i++) {
			if (i >= player_count) {
				break;
			}
			vec3 offset = world_position - players[i];
			float along = dot(offset, camera_direction);
			if (along > 0.0 && along < reach) {
				float across = length(offset - camera_direction * along);
				amount = max(amount, 1.0 - smoothstep(inner_radius, outer_radius, across));
			}
		}
		if (amount * strength > bayer4(FRAGCOORD.xy) + 0.001) {
			discard;
		}
	}
}
