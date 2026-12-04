// Manipulation: the aura a controlled object is wrapped in. A copy of the
// object's mesh pushed out along its normals: a soft smoky skin, denser at the
// silhouette, rising off the object as it would off a body.
// `strength` (0..1) follows the charge; `pulse` brightens it on the throw.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float push = 0.03;
uniform vec3 tint : source_color = vec3(0.93, 0.92, 1.0);
uniform float energy = 1.15;

varying vec3 world_pos;

void vertex() {
	VERTEX += NORMAL * push;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float rise = TIME * 0.8;
	float a = in_fbm(world_pos.xz * 4.0 + vec2(world_pos.y * 3.0 - rise, 0.0));
	float b = in_fbm(world_pos.zy * 5.0 + vec2(TIME * 0.3, -rise));
	// Patchy smoke with gaps, not a solid shell: the object shows through.
	float smoke = smoothstep(0.35, 0.85, a * 0.6 + b * 0.4);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float body = 0.05 + 0.4 * rim;
	ALBEDO = tint * energy * (1.0 + pulse);
	ALPHA *= clamp((body * (0.25 + 0.75 * smoke) + pulse * 0.3 * smoke) * strength, 0.0, 0.7);
}
