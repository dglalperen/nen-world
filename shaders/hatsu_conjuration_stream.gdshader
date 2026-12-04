// Conjuration: thin streams of aura running from the palms into the shape
// being held. Camera-facing ribbons (ImmediateMesh): UV.x across, UV.y from
// the palm (0) to the shape (1). Smoky pulses travel along it toward the shape
// and it frays to nothing just before it arrives.
// COLOR.a = strength; UV2.x = which hand (offsets the pulses).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.88, 0.93, 1.0);
uniform float energy = 1.5;

void fragment() {
	float along = UV.y;
	float across = abs(UV.x - 0.5) * 2.0;
	float drift = in_fbm(vec2(along * 6.0 - TIME * 2.2, UV2.x * 5.0));
	float wobble = (drift - 0.5) * 0.6;
	float core = exp(-pow((across + wobble * 0.3) / 0.45, 2.0));
	float pulses = 0.45 + 0.55 * smoothstep(0.35, 0.75, in_fbm(vec2(along * 4.0 - TIME * 3.0, UV2.x * 3.0 + 1.0)));
	float ends = smoothstep(0.0, 0.08, along) * (1.0 - smoothstep(0.75, 1.0, along));
	ALBEDO = tint * energy;
	ALPHA *= clamp(core * pulses * ends * 0.5 * COLOR.a, 0.0, 1.0);
}
