// Soft billboard puff for wisps peeling off hidden aura. Fade and size come
// from the particle's colour and scale; `reveal` dims the whole emitter.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform float reveal : hint_range(0.0, 1.0) = 0.0;
uniform float energy = 1.4;

varying float puff_seed;

void vertex() {
	// Face the camera, keep the particle's scale.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	puff_seed = fract(MODEL_MATRIX[3].x * 3.17 + MODEL_MATRIX[3].z * 5.31);
}

void fragment() {
	vec2 p = UV - 0.5;
	float d = length(p) * 2.0;
	float soft = pow(clamp(1.0 - d, 0.0, 1.0), 1.8);
	float n = in_fbm(p * 3.0 + puff_seed * 10.0 + vec2(0.0, -TIME * 0.3));
	ALBEDO = COLOR.rgb * energy;
	ALPHA = soft * smoothstep(0.2, 0.7, n) * COLOR.a * reveal;
}
