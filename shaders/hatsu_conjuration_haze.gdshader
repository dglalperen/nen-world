// Conjuration: the cloud of aura a slab condenses out of and dissolves back
// into. A slightly oversized shell around the slab: drifting, rising smoke,
// denser toward its silhouette. `haze` (0..1) is how much smoke is left.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform float haze : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(0.88, 0.93, 1.0);
uniform float energy = 1.3;
uniform float seed = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 p = world_pos + vec3(seed);
	float rise = TIME * 0.7;
	float a = in_fbm(p.xz * 2.2 + vec2(p.y * 1.8 - rise, 0.0));
	float b = in_fbm(p.zy * 2.8 + vec2(TIME * 0.2, -rise * 1.3));
	float smoke = smoothstep(0.3, 0.85, a * 0.55 + b * 0.45);
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.4);
	ALBEDO = tint * energy;
	ALPHA *= clamp(haze * smoke * (0.3 + 0.7 * rim), 0.0, 1.0);
}
