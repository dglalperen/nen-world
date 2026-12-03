// Where two people's Ren meet: a wall of air that bends the view behind it,
// with a bright, ragged seam of aura boiling up along it. Drawn on a vertical
// quad facing along the line between them. `strength` 0..1 (how hard both
// push), `sight` 0..1 (aura can be seen at all).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform float strength = 0.5;
uniform float sight = 1.0;
uniform vec3 tint : source_color = vec3(0.92, 0.96, 1.0);

void fragment() {
	vec2 uv = UV;
	float t = TIME;
	// Fade at the quad's sides and top; strongest near the ground.
	float edge = smoothstep(0.0, 0.25, uv.x) * smoothstep(1.0, 0.75, uv.x);
	float height = smoothstep(0.0, 0.08, 1.0 - uv.y) * smoothstep(1.0, 0.35, 1.0 - uv.y);
	float n = texture(noise_tex, vec2(uv.x * 1.5, uv.y * 0.8 + t * 0.9)).r;
	float n2 = texture(noise_tex, vec2(uv.x * 3.1 + 0.3, uv.y * 1.6 + t * 1.7)).r;
	float seam = pow(1.0 - abs(uv.x - 0.5 - (n - 0.5) * 0.18) * 2.0, 6.0);
	float boil = smoothstep(0.45, 0.85, n2) * seam;
	vec2 bend = vec2((n - 0.5) * 0.05, (n2 - 0.5) * 0.02) * strength * edge * height;
	vec3 behind = textureLod(screen_tex, SCREEN_UV + bend, 0.0).rgb;
	vec3 glow = tint * (seam * 0.9 + boil * 1.6) * 1.8 * sight;
	ALBEDO = behind + glow * strength;
	ALPHA = clamp(edge * height * (0.55 + 0.45 * strength), 0.0, 1.0);
}
