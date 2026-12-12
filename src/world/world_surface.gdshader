shader_type spatial;
// Every surface of a realized region (E6, E8): floors, walls, the canopy roof and
// generated features. Albedo is the vertex colour (times a MultiMesh instance's colour),
// varied by world-space noise so large flat areas don't read as plastic.
//
// With `details` on (floors), UV carries how much of each ground detail a vertex has,
// blended between tiles like the colours (RegionView): UV.x grass (drier patches, darker
// clumps, blade streaks), UV.y pebbles (scattered stones with a contact shadow, and
// grit). Both are drawn here from world position, so they cost no geometry.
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
uniform bool details = false;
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
varying vec2 detail;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	detail = UV;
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

// Grass: drier, yellower blotches a metre or two across, darker clumps a hand wide, and
// fine streaks of blades.
vec3 grass_detail(vec3 base, vec2 p, float amount) {
	float blotch = noise(p * 0.45 + 17.0) * 0.65 + noise(p * 1.7 + 3.0) * 0.35;
	vec3 c = mix(base, base * vec3(1.22, 1.1, 0.68), smoothstep(0.6, 0.78, blotch) * 0.8);
	c *= 1.0 - smoothstep(0.62, 0.9, noise(p * 3.1 + 41.0)) * 0.12;
	c *= 0.94 + noise(vec2(p.x * 13.0, p.y * 7.0)) * 0.12;
	return mix(base, c, amount);
}

// Pebbles: at most one stone per cell of about 40 cm, lit from the north, with a soft
// shadow round it, over fine grit.
vec3 pebble_detail(vec3 base, vec2 p, float amount) {
	vec2 q = p * 2.6;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	vec3 c = base * (0.93 + noise(p * 9.0) * 0.14);
	if (hash(cell) < 0.45) {
		float r = mix(0.13, 0.26, hash(cell + 11.3));
		vec2 centre = vec2(r) + (1.0 - 2.0 * r) * vec2(hash(cell + 5.1), hash(cell + 9.7));
		vec2 d = f - centre;
		float a = hash(cell + 2.9) * 6.283;
		vec2 e = vec2(cos(a) * d.x + sin(a) * d.y, -sin(a) * d.x + cos(a) * d.y);
		e.x *= mix(1.0, 1.6, hash(cell + 4.4));
		float dist = length(e) / r;
		if (dist < 1.0) {
			float grey = dot(base, vec3(0.33));
			vec3 stone = mix(base, vec3(grey) * 1.4, 0.6) * mix(0.75, 1.3, hash(cell + 7.7));
			float lit = 1.0 - 0.3 * (d.y / r);
			c = stone * lit * (1.0 - 0.3 * smoothstep(0.65, 1.0, dist));
		} else {
			c *= 1.0 - 0.28 * (1.0 - smoothstep(1.0, 1.4, length(d - vec2(0.0, r * 0.25)) / r));
		}
	}
	return mix(base, c, amount);
}

void fragment() {
	vec2 p = world_position.xz + world_position.y * 0.37;
	float n = noise(p * 0.23) * 0.6 + noise(p * 1.3) * 0.4;
	vec3 albedo = COLOR.rgb * (1.0 + (n - 0.5) * 2.0 * variation);
	if (details) {
		if (detail.x > 0.01) {
			albedo = grass_detail(albedo, world_position.xz, detail.x);
		}
		if (detail.y > 0.01) {
			albedo = pebble_detail(albedo, world_position.xz, detail.y);
		}
	}
	ALBEDO = albedo;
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
