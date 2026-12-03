// One aura footprint left on the ground by someone walking in In. Drawn on a
// small plane: a shoe-shaped glow with a soft rim, faint tread and drifting
// smoke. Local -Z is the walking direction.
// Per print (instance uniforms): `side` (-1 left, 1 right) mirrors the shape,
// `order` (0 first .. 1 last) makes older prints fainter, staggers the reveal
// so the trail draws itself from its start, and times the pulse that travels
// along it.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform float reveal : hint_range(0.0, 1.0) = 0.0;
uniform vec3 aura_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float energy = 1.5;
/// Seconds for the guiding pulse to run the length of the trail.
uniform float pulse_period = 3.6;
/// How much of the reveal is spent staggering prints along the trail.
uniform float stagger = 0.45;

instance uniform float side = 1.0;
instance uniform float order = 0.0;
instance uniform float seed = 0.0;

varying vec2 local_xz;

float ellipse(vec2 p, vec2 r) {
	return (length(p / r) - 1.0) * min(r.x, r.y);
}

float smooth_min(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

void vertex() {
	local_xz = VERTEX.xz;
}

void fragment() {
	vec2 p = local_xz;
	p.x *= side;  // Mirror the left foot.
	float t = TIME;

	// Shoe sole: forefoot, heel, and a narrow waist on the inner side.
	float fore = ellipse(p - vec2(0.006, -0.055), vec2(0.048, 0.085));
	float heel = ellipse(p - vec2(-0.002, 0.098), vec2(0.037, 0.048));
	float d = smooth_min(fore, heel, 0.035);
	d += (in_noise(p * 90.0 + seed * 13.0) - 0.5) * 0.006;  // ragged aura edge

	float inside = 1.0 - smoothstep(-0.004, 0.003, d);
	float tread = 0.6 + 0.4 * smoothstep(-0.2, 0.6, sin(p.y * 210.0 + sin(p.x * 60.0)));
	float smoke = in_fbm(p * 22.0 + vec2(seed * 7.0, t * 0.5));
	float fill = inside * tread * (0.35 + 0.65 * smoke);
	float rim = exp(-abs(d) / 0.0045) * (0.7 + 0.3 * smoke);
	float halo = exp(-max(d, 0.0) / 0.028) * 0.22 * smoke;

	// Older prints have faded more; a slow pulse runs along the trail.
	float freshness = mix(0.4, 1.0, order);
	float run = fract(t / pulse_period + seed * 0.0) * 1.4 - 0.2;
	float pulse = exp(-pow((run - order) / 0.07, 2.0));
	float flicker = 0.9 + 0.1 * sin(t * 2.3 + seed * 6.0);

	// Staggered condensing: the trail appears from its start outward.
	float local_reveal = clamp((reveal * (1.0 + stagger) - order * stagger), 0.0, 1.0);
	float n = in_noise(p * 40.0 + seed * 3.0);
	float shown = in_condense(n, local_reveal);

	float a = (fill * 0.55 + rim * 0.65 + halo) * freshness * flicker * (1.0 + pulse * 0.9) * shown;
	ALBEDO = aura_color * energy * (1.0 + pulse * 0.6);
	ALPHA = clamp(a, 0.0, 1.0);
}
