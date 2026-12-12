// Scattered plants (PlantGen: grass, flowers): vertex colour, swaying in a gentle wind
// and bending away from players walking through them. Vertices are moved in world space
// by how high they stand above their instance's origin, so roots stay put. Double-sided
// and never faded: plants are below the players' knees to waists, so they hide nothing.
// WallFade sets `players` (and `player_count`) each frame, as for the fading materials.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled, world_vertex_coords;

const int MAX_PLAYERS = 8;

uniform vec3 players[MAX_PLAYERS];
uniform int player_count = 0;
// Metres of sway at a metre above the root.
uniform float sway = 0.06;
// Players part the plants within this many metres.
uniform float trample_radius = 1.1;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float up = max(VERTEX.y - root.y, 0.0);
	float t = TIME * 1.4 + dot(root.xz, vec2(0.31, 0.17));
	vec2 bend = vec2(sin(t) + 0.4 * sin(t * 2.3 + 1.7), 0.6 * sin(t * 0.8 + 0.6)) * sway * up;
	float flatten = 0.0;
	for (int i = 0; i < MAX_PLAYERS; i++) {
		if (i >= player_count) {
			break;
		}
		vec2 away = root.xz - players[i].xz;
		float distance = length(away);
		float k = 1.0 - smoothstep(0.25, trample_radius, distance);
		if (k > 0.0) {
			bend += away / max(distance, 0.05) * k * up * 0.9;
			flatten = max(flatten, k);
		}
	}
	VERTEX.xz += bend;
	VERTEX.y -= up * flatten * 0.45;
}

void fragment() {
	// Double-sided faces get their normal flipped on the back; plant normals already
	// point up (PlantGen), so undo that or half of every clump would face the ground.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
