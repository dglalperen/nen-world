shader_type spatial;
// Twisted hemp or straw rope on a tube. Mesh UVs: U around the tube (one
// turn = 0..1 is not required; any metres work), V along it in metres.
// Three strands spiral along, each with fine fibres; the grooves between
// them are shaded and bent in the normal.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 fibre_color : source_color = vec3(0.62, 0.52, 0.36);
uniform float twist = 9.0;      // strand repeats per metre along the rope
uniform float around = 3.0;     // strands around per circumference metre ratio
uniform float radius = 0.02;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	// Strand phase: diagonal bands.
	float circ = 6.2831853 * radius;
	float phase = UV.y * twist + UV.x / circ * 3.0;
	float f = fract(phase);
	float profile = sin(f * 3.14159265);
	float groove = 1.0 - smoothstep(0.0, 0.35, profile);
	// Fibres along the strand direction.
	float fib = vnoise(vec2(phase * 2.0, (UV.x / circ - UV.y * 2.0) * 60.0));
	vec3 alb = fibre_color * (0.75 + 0.45 * fib);
	alb *= 1.0 - groove * 0.55;
	float slope = cos(f * 3.14159265);
	NORMAL_MAP = vec3(0.5 + slope * 0.35, 0.5 - slope * 0.2, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	ALBEDO = alb;
	ROUGHNESS = 0.92;
	SPECULAR = 0.3;
	AO = 1.0 - groove * 0.4;
}
