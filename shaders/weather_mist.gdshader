shader_type spatial;
// Soft banks of ground mist drifting near the camera (WeatherFx): large
// camera-facing quads, a soft noisy blob each, fading in and out over their
// life and when the camera is inside them. Lit by the scene (unshaded would
// glow at night), so the mist takes the dawn's or the moon's colour.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float density = 0.0;
uniform vec3 color : source_color = vec3(0.86, 0.88, 0.9);

varying float v_life;
varying float v_seed;

void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_seed = fract(MODEL_MATRIX[3].x * 0.13 + MODEL_MATRIX[3].z * 0.07);
	// Billboard: keep the particle's scale, face the camera.
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s * 0.45, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 uv = UV - 0.5;
	float blob = 1.0 - smoothstep(0.15, 0.5, length(uv * vec2(1.0, 1.4)));
	float n = texture(noise_tex, UV * 0.7 + vec2(v_seed * 3.0 + TIME * 0.006, v_seed)).r;
	float life = smoothstep(0.0, 0.25, v_life) * (1.0 - smoothstep(0.7, 1.0, v_life));
	float near = smoothstep(1.5, 6.0, length(VERTEX));
	ALBEDO = color;
	ROUGHNESS = 1.0;
	ALPHA = clamp(blob * (0.35 + 0.9 * n) * life * near * density, 0.0, 1.0);
}
