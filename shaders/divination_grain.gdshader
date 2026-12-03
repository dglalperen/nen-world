// Crystalline grains condensing in the water (the Conjurer sign). Pale and
// faceted; each grain glints as its faces turn through the light. Per-instance
// custom data: r = glint phase, a = presence (condensing in, dissolving out).
// Drawn after the water so they read crisply inside it.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform vec3 body : source_color = vec3(0.82, 0.86, 0.9);
uniform vec3 glint_color : source_color = vec3(1.0, 1.0, 1.0);

varying float v_phase;
varying float v_presence;

void vertex() {
	v_phase = INSTANCE_CUSTOM.r;
	v_presence = INSTANCE_CUSTOM.a;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float ndv = clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float facet = pow(1.0 - ndv, 2.0);
	float twinkle = pow(max(sin(TIME * 5.0 + v_phase * 6.2832) , 0.0), 10.0);
	ALBEDO = body * 0.6;
	ROUGHNESS = 0.08;
	METALLIC = 0.1;
	SPECULAR = 0.9;
	EMISSION = glint_color * (0.12 + facet * 0.5 + twinkle * 1.6) * v_presence;
	ALPHA = clamp(v_presence * (0.75 + facet * 0.25), 0.0, 1.0);
}
