// Conjuration: the shape being held in mind before it is made solid. A ghost
// of the slab: thin glowing edges, a faint fill of drifting smoke and a slow
// band of light sweeping through it as the aura is gathered. Drawn on a unit
// box scaled to the slab (`size` gives its real dimensions).
// `grow` (0..1) fades it in while V is held; `valid` = 0 dims it and makes it
// stutter (no room there).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform vec3 size = vec3(1.0);
uniform float grow : hint_range(0.0, 1.0) = 1.0;
uniform float valid : hint_range(0.0, 1.0) = 1.0;
uniform vec3 tint : source_color = vec3(0.88, 0.93, 1.0);
uniform float energy = 1.6;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX * size;
}

void fragment() {
	vec3 d = size * 0.5 - abs(local_pos);
	float lo = min(d.x, min(d.y, d.z));
	float hi = max(d.x, max(d.y, d.z));
	float mid = d.x + d.y + d.z - lo - hi;
	float edge = 1.0 - smoothstep(0.0, 0.025, mid);
	float soft_edge = 1.0 - smoothstep(0.0, 0.12, mid);
	float smoke = in_fbm(local_pos.xz * 2.0 + vec2(local_pos.y * 1.5 - TIME * 0.5, TIME * 0.1));
	float wisps = smoothstep(0.45, 0.8, smoke);
	// A band of light rising through the shape, then starting over.
	float band_y = fract(TIME * 0.6) * (size.y + 0.4) - size.y * 0.5 - 0.2;
	float band = exp(-pow((local_pos.y - band_y) / 0.06, 2.0)) * 0.35;
	float stutter = mix(0.35 + 0.35 * step(0.5, fract(TIME * 7.0)), 1.0, valid);
	float a = (edge * 0.75 + soft_edge * 0.12 + wisps * 0.16 + 0.04 + band) * grow * stutter;
	ALBEDO = tint * energy;
	ALPHA *= clamp(a, 0.0, 1.0);
}
