shader_type spatial;
// Arena floor with a 2 m grid and a stronger 10 m grid, for judging speed and reach.

uniform vec3 base_color : source_color = vec3(0.21, 0.23, 0.2);
uniform vec3 minor_color : source_color = vec3(0.26, 0.28, 0.25);
uniform vec3 major_color : source_color = vec3(0.33, 0.36, 0.32);
uniform float minor_cell = 2.0;
uniform float major_cell = 10.0;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid_line(vec2 coord) {
	vec2 cell = abs(fract(coord - 0.5) - 0.5) / fwidth(coord);
	return 1.0 - clamp(min(cell.x, cell.y), 0.0, 1.0);
}

void fragment() {
	vec2 ground = world_position.xz;
	vec3 color = mix(base_color, minor_color, grid_line(ground / minor_cell));
	color = mix(color, major_color, grid_line(ground / major_cell));
	ALBEDO = color;
	ROUGHNESS = 0.95;
}
