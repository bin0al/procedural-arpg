shader_type canvas_item;
// The map (MapOverlay): `codes` holds the region's tile codes (MapImage.codes) and
// `walkable` which codes can be walked on. Walkable ground is flat translucent white;
// everything else (walls, forest fill, void) is left out, and so is unexplored ground
// (`explored`, linear-filtered for soft edges).

uniform sampler2D codes : filter_nearest;
uniform sampler2D walkable : filter_nearest;
uniform sampler2D explored : filter_linear;
// The explored mask covers whole cells, a little past the map's edge.
uniform vec2 explored_scale = vec2(1.0);
uniform float opacity = 0.3;
// The dev "show the whole map" toggle.
uniform bool show_all = false;

void fragment() {
	float code = texture(codes, UV).r * 255.0;
	float ground = texelFetch(walkable, ivec2(int(code + 0.5), 0), 0).r;
	float seen = show_all ? 1.0 : smoothstep(0.35, 0.65, texture(explored, UV * explored_scale).r);
	COLOR = vec4(1.0, 1.0, 1.0, step(0.5, ground) * seen * opacity);
}
