// Shu: a thin skin of aura over a held or thrown object. The same look as
// the body's shroud (aura_shell.gdshader) for meshes that aren't skinned:
// several copies of the object's mesh pushed out along the normals, carved by
// rising noise, faint where they face the camera and glowing at the edge. A
// settled coat is thin, even and close (Shu is Ten, not Ren); `flare` thickens
// it for a moment on impact. Lengths are in metres (the coat undoes scale).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// 0..1 how much of the object is coated.
uniform float coat = 1.0;
// 0..1 layer in the stack (0 = against the surface).
uniform float layer = 0.0;
// Relative density of the coat (shu_density × the arm's density, ~1 at Ten).
uniform float density = 1.0;
// 0..1 brief swell after an impact.
uniform float flare = 0.0;
uniform float thickness = 0.012;
uniform float lift = 0.012;
uniform vec3 aura_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float layer_opacity = 0.42;
uniform float front_opacity = 0.05;
uniform float energy = 1.9;
uniform float noise_scale = 6.0;
uniform float rise_speed = 0.8;
uniform sampler3D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_world;

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 np = world * noise_scale * vec3(0.5, 0.25, 0.5) - vec3(0.0, TIME * rise_speed * 0.5, 0.0);
	float n = textureLod(noise_tex, np, 0.0).r;
	float dense = clamp(density, 0.0, 4.0);
	float push = thickness * layer * coat * (0.6 + 0.25 * dense) * (1.0 + 1.8 * flare);
	float up = lift * layer * layer * coat * (0.25 + n) * clamp(world_normal.y * 0.5 + 0.55, 0.0, 1.0);
	vec3 offset = world_normal * push + vec3(0.0, up, 0.0);
	VERTEX += transpose(mat3(MODEL_MATRIX)) * offset / (scale * scale);
	v_world = world + offset;
}

void fragment() {
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 1.5);
	vec3 p = v_world * noise_scale * vec3(1.0, 0.45, 1.0) - vec3(0.0, TIME * rise_speed * 1.4, 0.0);
	float n = texture(noise_tex, p * 0.5).r * 0.62
		+ texture(noise_tex, p * 1.4 + vec3(13.1, -TIME * 0.6, 7.7)).r * 0.38;
	float cutoff = mix(0.26, 0.6, layer);
	float wisps = smoothstep(cutoff, cutoff + 0.2, n);
	float dense = clamp(density, 0.0, 4.0);
	float view = mix(front_opacity * (1.0 + 0.6 * dense), 1.0, rim);
	float alpha = wisps * view * layer_opacity * coat * (1.0 - 0.45 * layer) * (0.7 + 0.25 * dense + 0.8 * flare);
	ALBEDO = aura_color * energy * (1.0 + 0.5 * (1.0 - layer) + 0.25 * dense + 1.2 * flare);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
