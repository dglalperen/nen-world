// Manipulation: the line of aura from the guiding hand to a controlled object.
// A camera-facing ribbon (ImmediateMesh): UV.x across, UV.y from the hand (0)
// to the object (1). A thin, taut, bright core with a soft smoky halo; beads of
// aura travel down it into the object (fast while charging, a slow pulse while
// holding). The far end frays into the object's shroud.
// COLOR.a = strength; UV2.x = flow speed, UV2.y = flash (throw).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.93, 0.92, 1.0);
uniform float energy = 1.9;

void fragment() {
	float along = UV.y;
	float across = abs(UV.x - 0.5) * 2.0;
	float flow = UV2.x;
	float flash = UV2.y;
	float t = TIME;
	float core = exp(-pow(across / 0.16, 2.0));
	float halo_noise = in_fbm(vec2(along * 7.0 - t * (1.0 + flow), across * 2.0 + t * 0.3));
	float halo = exp(-pow(across / 0.75, 2.0)) * (0.05 + 0.17 * halo_noise);
	float beads = pow(0.5 + 0.5 * sin(along * 38.0 - t * (4.0 + flow * 14.0)), 6.0);
	float shimmer = 0.75 + 0.25 * sin(t * 13.0 + along * 5.0);
	float ends = smoothstep(0.0, 0.04, along) * (1.0 - smoothstep(0.9, 1.0, along) * 0.6);
	float a = (core * (0.55 + 0.45 * beads) * shimmer + halo + flash * core) * ends;
	ALBEDO = tint * energy * (1.0 + flash);
	ALPHA *= clamp(a * COLOR.a, 0.0, 1.0);
}
