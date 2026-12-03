// Conjuration: a slab of condensed aura. Lit and opaque once solid (it casts
// shadows and you stand on it), pale and faintly glowing: frozen smoke under
// a smooth skin, brighter along its edges.
// `condense` builds it out of nothing in noisy patches (with a bright front
// where aura is turning solid) and takes it back the same way to dissolve it.
// `wear` (0..1) near the end of its life: the glow falters and pits open.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/in_noise.gdshaderinc"

uniform vec3 size = vec3(1.0);
uniform float condense : hint_range(0.0, 1.0) = 1.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float wear : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(0.88, 0.93, 1.0);
uniform float glow = 0.55;
uniform float seed = 0.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 d = size * 0.5 - abs(local_pos);
	float lo = min(d.x, min(d.y, d.z));
	float hi = max(d.x, max(d.y, d.z));
	float mid = d.x + d.y + d.z - lo - hi;
	// Distance to the nearest edge of the box: a soft bevel of light.
	float edge = 1.0 - smoothstep(0.0, 0.09, mid);
	float edge_line = 1.0 - smoothstep(0.0, 0.018, mid);

	vec3 p = local_pos + vec3(seed * 3.1, seed * 1.7, seed * 2.3);
	float swirl = in_fbm(p.xz * 1.6 + vec2(p.y * 1.1, -TIME * 0.04));
	float veins = in_fbm(p.zy * 2.4 + vec2(TIME * 0.03, p.x * 0.8));
	float smoke = mix(swirl, veins, 0.45);

	// Condensing: noisy patches turn solid; edges first so the form shows early.
	float n = in_fbm(p.xy * 2.1 + p.zy * 1.4) * 0.85 + 0.15 * (1.0 - edge);
	float flicker = wear * (0.15 + 0.1 * sin(TIME * 23.0 + seed * 9.0));
	float threshold = condense * 1.25 - 0.12 - flicker;
	if (n > threshold) {
		discard;
	}
	// A soft glow fading in from the condensing edge (not a hard bright rim).
	float front = pow(1.0 - smoothstep(0.0, 0.24, threshold - n), 2.0);
	front *= 1.0 - smoothstep(0.85, 1.0, condense);

	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	// Seen through a hole while forming: the inside glows like packed smoke.
	float inside = FRONT_FACING ? 0.0 : 1.0;
	ALBEDO = tint * mix(0.42, 0.66, smoke);
	ROUGHNESS = mix(0.25, 0.45, smoke);
	SPECULAR = 0.55;
	float steady = glow * (1.0 - wear * 0.6 * (0.5 + 0.5 * sin(TIME * 17.0 + seed * 5.0)));
	EMISSION = tint * (steady * (0.1 + 0.3 * smoke * smoke + 0.6 * edge + 0.9 * edge_line + 0.35 * rim)
		+ front * 1.3 + flash * 1.0 + inside * (0.6 + 0.8 * smoke));
}
