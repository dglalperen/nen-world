// Flat expanding ring of light on the ground (Ren burst). Drawn on a plane
// mesh; `progress` 0 -> 1 grows the ring from the centre to the plane's edge.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float progress = 0.0;
uniform float width = 0.08;
uniform vec3 color : source_color = vec3(0.9, 0.95, 1.0);
uniform float energy = 2.5;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float radius = progress;
	float band = 1.0 - smoothstep(0.0, width * (1.0 + progress), abs(r - radius));
	// Faint wash inside the ring that fades as it passes.
	float wash = (1.0 - smoothstep(0.0, radius + 0.001, r)) * 0.12;
	float fade = pow(1.0 - progress, 1.5);
	ALBEDO = color * energy * (band + wash) * fade;
}
