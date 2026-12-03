shader_type spatial;
// Smoked clay roof tiles (dark silver-grey). The corrugation is geometry;
// this adds the courses (each tile's lower lip shading the next), a shade per
// tile, a faint metallic sheen, lichen and grime in the channels.
// Mesh UVs: U across the slope, V down it, both in metres.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 tile_color : source_color = vec3(0.21, 0.22, 0.24);
uniform vec3 lichen_color : source_color = vec3(0.55, 0.56, 0.42);
uniform float course = 0.3;
uniform float pitch = 0.28;
uniform bool courses = true;
uniform float lichen = 0.15;

varying vec3 w_pos;
varying vec3 w_nrm;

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

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 alb = tile_color;
	float rough = 0.5;
	float ao = 1.0;
	float n1 = vnoise(w_pos.xz * 3.0 + w_pos.y);
	float n2 = vnoise(w_pos.xz * 0.6 - w_pos.y * 0.3);
	if (courses) {
		float ci = floor(UV.y / course);
		float fs = fract(UV.y / course);
		float col = floor(UV.x / pitch + 0.5);
		float r = hash12(vec2(col, ci));
		alb *= 0.82 + 0.36 * r;
		rough = 0.38 + 0.25 * hash12(vec2(ci, col + 3.0));
		// Shadow under each lip, and the lip's own lit edge.
		float lip = 1.0 - smoothstep(0.0, 0.07, fs);
		alb *= 1.0 - 0.5 * lip;
		ao *= 1.0 - 0.4 * lip;
		float edge = smoothstep(0.94, 0.99, fs);
		alb *= 1.0 + 0.25 * edge;
		alb *= 1.0 - 0.15 * n1;
	} else {
		alb *= 0.9 + 0.2 * n1;
	}
	// Lichen on upward faces.
	float up = clamp(w_nrm.y, 0.0, 1.0);
	float l = smoothstep(0.72, 0.86, n2 * 0.7 + n1 * 0.4) * up * lichen;
	alb = mix(alb, lichen_color * (0.7 + 0.5 * n1), l);
	rough = mix(rough, 0.9, l);
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = 0.25 * (1.0 - l);
	SPECULAR = 0.5;
	AO = ao;
}
