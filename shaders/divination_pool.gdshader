// A puddle of spilled water spreading over the table top around the glass:
// irregular, darker than the dry surface, glossy, with a bright meniscus line
// along its edge. `spread` grows it, `dry` shrinks it back to nothing.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, specular_schlick_ggx;

uniform float spread = 0.0;
uniform float dry = 0.0;
uniform float inner_radius = 0.034;
uniform float max_radius = 0.12;
uniform vec3 shine : source_color = vec3(0.9, 0.95, 1.0);

varying vec3 v_obj;

float hash(float n) {
	return fract(sin(n * 78.233) * 43758.5453);
}

float lobes(float a) {
	float v = 0.0;
	for (int i = 1; i <= 5; i++) {
		float fi = float(i);
		v += sin(a * (fi + 1.0) + hash(fi) * 6.28) * (0.5 / fi);
	}
	return v;
}

void vertex() {
	v_obj = VERTEX;
}

void fragment() {
	float r = length(v_obj.xz);
	float a = atan(v_obj.z, v_obj.x);
	float amount = spread * (1.0 - dry);
	float radius = inner_radius + (max_radius - inner_radius) * amount * (1.0 + 0.35 * lobes(a));
	float d = radius - r;
	if (d < 0.0 || amount < 0.001) {
		discard;
	}
	float body = smoothstep(0.0, 0.002, d);
	float rim_line = exp(-d * 380.0);
	float ndv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	// A wet film mirrors the sky: brighter the flatter it is seen.
	float sky = 0.04 + 0.4 * pow(1.0 - ndv, 3.0);
	// Broken reflections where the film is uneven.
	float ripple = 0.5 + 0.5 * sin(r * 420.0 + lobes(a * 3.0) * 4.0);
	ALBEDO = vec3(0.012, 0.01, 0.008);
	ROUGHNESS = 0.03;
	SPECULAR = 0.8;
	EMISSION = shine * (rim_line * 0.9 + sky * (0.6 + 0.4 * ripple) * 0.4);
	ALPHA = clamp(body * 0.62 + rim_line * 0.4, 0.0, 1.0);
}
