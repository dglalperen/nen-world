// Surge (Enhancement): heat shimmer. A shell a few centimetres off the body
// that shows the scene behind it slightly displaced by rising noise, so the
// air around a reinforced body wavers like air over hot stone. Strongest at
// the silhouette, where the bend is most visible; invisible at `surge` 0.
// Drawn before the aura shells (lower render priority) so the shroud stays on top.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler3D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float surge = 0.0;
uniform float push = 0.035;
uniform float strength = 0.006;

varying vec3 v_world;

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz);
	vec3 world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 offset = world_normal * push + vec3(0.0, push * 0.6, 0.0);
	VERTEX += transpose(mat3(MODEL_MATRIX)) * offset / (scale * scale);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 1.5);
	vec3 p = v_world * vec3(3.0, 1.2, 3.0) - vec3(0.0, TIME * 1.6, 0.0);
	vec2 wobble = vec2(texture(noise_tex, p * 0.5).r, texture(noise_tex, p * 0.5 + vec3(9.0, 3.0, 5.0)).r) - 0.5;
	vec2 uv = SCREEN_UV + wobble * strength * surge * (0.4 + 0.6 * rim) * 2.0;
	ALBEDO = textureLod(screen_tex, uv, 0.0).rgb;
	ALPHA *= clamp(surge * (0.35 + 0.65 * rim), 0.0, 1.0) * smoothstep(0.0, 0.25, 1.0 - facing * 0.8);
}
