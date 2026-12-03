// Writing done in aura and hidden with In. `mask` holds the brushwork (white
// on transparent, rendered once in a SubViewport). The strokes are drawn as
// a bright core with a soft halo and smoke peeling upward off them; the whole
// thing breathes and shimmers slowly. `reveal` (0..1, from Gyo) condenses it
// out of nothing in noisy patches.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform sampler2D mask : filter_linear, repeat_disable;
uniform float reveal : hint_range(0.0, 1.0) = 0.0;
uniform vec3 aura_color : source_color = vec3(0.92, 0.96, 1.0);
/// Above ~1.1 the core feeds the glow pass.
uniform float core_energy = 1.9;
uniform float halo_energy = 0.9;
/// Halo blur radius in UV.
uniform float halo_radius = 0.006;
/// Aspect of the quad (width / height), so noise and blur stay round.
uniform float aspect = 2.6;
uniform float smoke_rise = 0.05;

float mask_at(vec2 uv) {
	return texture(mask, uv).a;
}

void fragment() {
	vec2 uv = UV;
	float t = TIME;
	vec2 q = vec2(uv.x * aspect, uv.y);

	// Strokes waver as if drawn in smoke.
	vec2 warp = vec2(
		in_fbm(q * vec2(7.0, 7.0) + vec2(0.0, t * 0.35)),
		in_fbm(q * vec2(7.0, 7.0) + vec2(5.3, t * 0.28))) - 0.5;
	vec2 suv = uv + warp * vec2(0.0035 / aspect, 0.0045);
	float core = mask_at(suv);

	// Halo: two rings of taps.
	float halo = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398;
		vec2 dir = vec2(cos(a) / aspect, sin(a));
		halo += mask_at(suv + dir * halo_radius);
		halo += mask_at(suv + dir * halo_radius * 2.4) * 0.6;
	}
	halo /= 12.8;

	// Smoke: the mask smeared upward (UV y grows downward), broken by noise.
	float smear = 0.0;
	for (int i = 1; i <= 5; i++) {
		float k = float(i) / 5.0;
		float sway = (in_noise(q * 3.0 + vec2(k * 2.0, -t * 0.4)) - 0.5) * 0.02 * k;
		smear += mask_at(uv + vec2(sway / aspect, smoke_rise * k)) * (1.0 - k * 0.8);
	}
	smear /= 3.0;
	float wisp = in_fbm(q * vec2(9.0, 5.0) + vec2(0.0, t * 0.55));
	float smoke = smear * smoothstep(0.45, 0.85, wisp);

	// Brush breathing and a slow shimmer that travels along the writing.
	float shimmer = 0.82 + 0.18 * sin(t * 1.7 - q.x * 4.0 + wisp * 5.0);
	float breathe = 0.92 + 0.08 * sin(t * 0.9);

	// Condense out of nothing; the core lags the haze slightly.
	float n = in_fbm(q * 3.2 + vec2(t * 0.05, 0.0));
	float haze_in = in_condense(n, reveal);
	float core_in = in_condense(n, reveal * 0.92);

	float c = core * core_in * shimmer;
	float h = (halo * 0.55 + smoke * 0.5) * haze_in * breathe;
	ALBEDO = aura_color * (c * core_energy + h * halo_energy) / max(c + h, 0.001);
	ALPHA = clamp(c * 0.95 + h, 0.0, 1.0);
}
