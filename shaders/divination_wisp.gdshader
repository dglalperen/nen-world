// Soft smoky billboard for aura pouring from the hands into the glass. Like
// the body's aura wisps, but with a noisy, torn edge so the puffs read as
// smoke rather than discs. Colour and fade from the particle's vertex colour.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float energy = 1.5;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

varying float v_seed;

void vertex() {
	v_seed = float(INSTANCE_ID) * 1.7;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV - 0.5;
	float n = noise2(p * 5.0 + v_seed + TIME * 0.6) * 0.6 + noise2(p * 11.0 - v_seed) * 0.4;
	float d = length(p) * 2.0 + (n - 0.5) * 0.55;
	float soft = pow(clamp(1.0 - d, 0.0, 1.0), 1.6);
	ALBEDO = COLOR.rgb * energy;
	ALPHA = soft * COLOR.a;
}
