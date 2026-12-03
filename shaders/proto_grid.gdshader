// World-space prototype grid: 1 m cells with a heavier line every 4 m,
// so speed, distance and height are readable while tuning movement.
shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.55, 0.56, 0.58);
uniform vec3 line_color : source_color = vec3(0.32, 0.33, 0.36);
uniform float cell_size = 1.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;

varying vec3 world_pos;
varying vec3 world_normal;

float grid_line(vec2 p, float width) {
	vec2 g = abs(fract(p - 0.5) - 0.5) / (fwidth(p) * width);
	return 1.0 - min(min(g.x, g.y), 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = abs(world_normal);
	vec2 uv = n.y > max(n.x, n.z) ? world_pos.xz : (n.x > n.z ? world_pos.zy : world_pos.xy);
	uv /= cell_size;
	float checker = mod(floor(uv.x) + floor(uv.y), 2.0);
	vec3 color = base_color * (0.95 + 0.05 * checker);
	float minor = grid_line(uv, 1.0) * 0.45;
	float major = grid_line(uv / 4.0, 1.6) * 0.85;
	ALBEDO = mix(color, line_color, max(minor, major));
	ROUGHNESS = roughness_value;
}
