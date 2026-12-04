shader_type spatial;
// Fireflies: tiny glowing points that blink on and off in their own rhythm,
// faced to the camera, drawn additively (bloom picks them up at night).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float brightness = 1.0;
varying float v_blink;

void vertex() {
	float seed = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float t = TIME * mix(0.35, 0.7, seed) + seed * 10.0;
	float cycle = fract(t);
	v_blink = smoothstep(0.0, 0.08, cycle) * (1.0 - smoothstep(0.12, 0.4, cycle));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float glow = exp(-d * d * 9.0) + 0.25 * exp(-d * d * 2.0);
	vec3 c = vec3(0.75, 1.0, 0.35) * glow * v_blink * brightness * 3.0;
	ALBEDO = c;
	ALPHA = clamp(glow * v_blink * brightness, 0.0, 1.0);
}
