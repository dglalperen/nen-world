// Cling: the film of adhesive aura left where a palm or sole touches a surface.
// Drawn on small quads lying on the surface (ImmediateMesh). A faint, soft
// smear with a slightly brighter pressed-out rim and a frayed, smoky edge that
// creeps and thins as the film evaporates.
// COLOR.a = strength; UV2.x = seed, UV2.y = age (0 fresh .. 1 gone).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0, 0.97, 0.9);
uniform float energy = 1.15;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float seed = UV2.x;
	float age = UV2.y;
	// Squash a little so it reads as a print, not a disc.
	p.x *= 1.2;
	float r = length(p);
	float a = atan(p.y, p.x);
	float wobble = in_fbm(vec2(cos(a), sin(a)) * 1.3 + vec2(seed * 7.0, TIME * 0.25));
	float radius = mix(0.55, 0.85, wobble) * mix(1.0, 0.75, age);
	float body = 1.0 - smoothstep(radius * 0.45, radius, r);
	float rim = smoothstep(radius * 0.55, radius * 0.85, r) * (1.0 - smoothstep(radius * 0.85, radius, r));
	// Smoky breakup that eats the film as it evaporates.
	float haze = in_fbm(p * 2.5 + vec2(seed * 3.0, -TIME * 0.4));
	float evaporate = in_condense(haze, 1.0 - age * 0.9);
	float alpha = (body * (0.16 + 0.2 * haze) + rim * 0.22) * evaporate;
	ALBEDO = tint * energy;
	ALPHA *= clamp(alpha * COLOR.a, 0.0, 1.0);
}
