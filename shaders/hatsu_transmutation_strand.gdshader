// Cling: sticky strands of aura drawn out between a surface and a lifting
// palm or sole. Camera-facing ribbons (ImmediateMesh): UV.x runs across the
// ribbon, UV.y along it. The strand necks down in the middle as it stretches,
// with faint beads sliding back toward the ends.
// COLOR.a = strength; UV2.x = stretch (0 slack .. 1 about to snap), UV2.y = seed.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.97, 0.9);
uniform float energy = 1.5;

void fragment() {
	float stretch = UV2.x;
	float seed = UV2.y;
	float along = UV.y;
	float mid = sin(3.14159 * along);
	// Necking: the middle thins as it stretches.
	float width = mix(1.0, 0.28, stretch * mid);
	float across = abs(UV.x - 0.5) * 2.0;
	float core = exp(-pow(across / width, 2.0) * 3.0);
	float halo = exp(-pow(across / width, 2.0) * 0.8) * 0.25;
	// Beads drifting back to the ends.
	float beads = 0.75 + 0.25 * sin((abs(along - 0.5) * 30.0) + TIME * 9.0 + seed * 11.0);
	float ends = mix(1.0, 0.55, mid * stretch);
	ALBEDO = tint * energy;
	ALPHA *= clamp((core * beads + halo) * ends * COLOR.a, 0.0, 1.0);
}
