// Ribbon trail built on the CPU (Gyo eye streaks). Vertices are already in
// world space and face the camera; vertex colour alpha fades the tail and
// UV.x runs across the ribbon for a soft edge.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.92, 0.96, 1.0);
uniform float energy = 3.0;

void fragment() {
	float across = pow(1.0 - abs(UV.x * 2.0 - 1.0), 1.6);
	ALBEDO = color * energy * across * COLOR.a;
}
