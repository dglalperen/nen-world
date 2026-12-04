// A ball of gathered aura (Emission's Aura Shot), drawn on a unit sphere.
// Two shells: the core (layer 0) is dense and bright toward the middle; the
// haze (layer 1) is wispy smoke carved by noise. Both churn: the surface
// boils outward and inward with 3D noise that rolls over the ball, faster as
// the charge builds (`churn`). `fray` (0..1) loosens it in flight as the aura
// comes apart away from the body.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.88, 0.95, 1.0);
uniform float energy = 2.2;
// 0 = dense core, 1 = outer haze.
uniform float layer = 0.0;
uniform float churn = 1.0;
uniform float alpha = 1.0;
uniform float fray = 0.0;
uniform sampler3D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_local;

void vertex() {
	float t = TIME * churn;
	vec3 p = VERTEX;
	float n = textureLod(noise_tex, p * 0.45 + vec3(0.0, -t * 0.35, t * 0.22), 0.0).r;
	float n2 = textureLod(noise_tex, p * 1.1 + vec3(t * 0.3, 5.0, -t * 0.4), 0.0).r;
	float boil = (n - 0.5) * (0.22 + 0.4 * layer + 0.5 * fray) + (n2 - 0.5) * 0.12;
	VERTEX += NORMAL * boil;
	v_local = p;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float t = TIME * churn;
	vec3 q = v_local * 1.2 + vec3(0.0, -t * 0.6, t * 0.3);
	float n = texture(noise_tex, q * 0.5).r * 0.6 + texture(noise_tex, q * 1.4 + vec3(7.0, t * 0.2, 3.0)).r * 0.4;
	// Dense in the middle, soft at the silhouette: a ball of smoke, not a marble.
	float body = pow(facing, mix(0.7, 1.5, layer));
	float lo = mix(0.22, 0.42, layer) + 0.18 * fray;
	float wisps = smoothstep(lo, lo + mix(0.3, 0.22, layer), n);
	float a = body * mix(0.85, 0.5, layer) * mix(1.0, wisps, 0.45 + 0.55 * layer) * alpha;
	float hot = (1.0 - layer) * facing * facing * (1.0 - 0.6 * fray);
	ALBEDO = color * energy * (1.0 + 1.3 * hot + 0.25 * n);
	ALPHA *= clamp(a, 0.0, 1.0);
}
