// Clear drinking glass. Nearly invisible face-on; toward the silhouette the
// walls thicken optically: more opaque, bending the scene behind them (read
// from the screen) and catching a bright fresnel rim. Lit specular gives the
// sharp highlights. DivinationVessel draws the far wall (cull_front, early)
// and the near wall (cull_back, after the water) from the same code.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(0.90, 0.97, 0.95);
uniform float face_alpha = 0.035;
uniform float edge_alpha = 0.75;
uniform float refraction = 0.03;
uniform float rim_glow = 0.16;
// Light poured into the glass (aura) brightens its edges a little.
uniform float aura = 0.0;

void fragment() {
	vec3 n = normalize(NORMAL);
	float ndv = clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float edge = pow(1.0 - ndv, 2.2);
	vec2 ref_uv = SCREEN_UV - n.xy * refraction * edge;
	vec3 bg = textureLod(screen_tex, clamp(ref_uv, vec2(0.001), vec2(0.999)), 0.0).rgb;
	ALBEDO = vec3(0.0);
	METALLIC = 0.0;
	ROUGHNESS = 0.02;
	SPECULAR = 0.6;
	EMISSION = bg * tint * 0.9 + vec3(rim_glow + aura * 0.4) * pow(edge, 3.0);
	ALPHA = clamp(mix(face_alpha, edge_alpha, edge), 0.0, 1.0);
}
