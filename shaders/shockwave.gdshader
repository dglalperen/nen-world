// Expanding pressure wave: a sphere that bends the image behind it at its rim
// and adds a faint bright edge. Animate `progress` 0 -> 1 while scaling it up.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float progress = 0.0;
uniform float strength = 0.09;
uniform vec3 tint : source_color = vec3(0.95, 0.97, 1.0);
uniform float tint_amount = 0.12;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float fade = 1.0 - progress;
	fade *= fade;
	vec2 offset = NORMAL.xy * rim * strength * fade;
	vec3 behind = textureLod(screen_tex, SCREEN_UV - offset, 0.0).rgb;
	ALBEDO = behind + tint * rim * fade * tint_amount;
	ALPHA *= clamp(rim * 2.0, 0.0, 1.0) * fade;
}
