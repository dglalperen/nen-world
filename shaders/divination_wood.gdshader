// Oiled dark wood for the station's top board: long grain lines along the
// board, slow growth rings bending around, a soft satin sheen. Object-space,
// so the grain doesn't swim when the board moves.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec3 dark : source_color = vec3(0.16, 0.085, 0.045);
uniform vec3 light : source_color = vec3(0.36, 0.2, 0.1);
uniform float grain_scale = 38.0;

varying vec3 v_obj;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	v_obj = VERTEX;
}

void fragment() {
	// Grain runs along x; the cross coordinate wanders a little.
	vec2 p = vec2(v_obj.x, v_obj.z + v_obj.y * 0.6);
	float wander = noise2(vec2(p.x * 4.0, p.y * 12.0)) * 0.6 + noise2(p * vec2(9.0, 30.0)) * 0.2;
	float rings = fract((p.y + wander * 0.05) * grain_scale);
	float line = smoothstep(0.0, 0.25, rings) * smoothstep(1.0, 0.6, rings);
	float fibres = noise2(vec2(p.x * 30.0, p.y * 900.0));
	vec3 col = mix(dark, light, line * 0.55 + fibres * 0.25);
	col *= 0.9 + 0.2 * noise2(p * vec2(3.0, 8.0));
	ALBEDO = col;
	ROUGHNESS = 0.42 - fibres * 0.1;
	SPECULAR = 0.4;
}
