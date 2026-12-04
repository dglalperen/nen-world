// Surge (Enhancement): aura driven into the body itself. A shell hugging the
// skin, lit from within: a warm-white glow that is strongest at the
// silhouette, with slow currents of light running up the limbs like heat
// rising through tensed muscle. `surge` 0..1 fades it in; `flash` is a short
// spike when the surge starts or the body lands hard.
// Lengths are in metres; the vertex code undoes the model's scale.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float surge = 0.0;
uniform float flash = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.93, 0.8);
uniform float push = 0.006;
uniform float energy = 1.6;
uniform sampler3D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_world;

void vertex() {
	float scale = length(MODEL_MATRIX[0].xyz);
	vec3 world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 offset = world_normal * push * (1.0 + 0.8 * flash);
	VERTEX += transpose(mat3(MODEL_MATRIX)) * offset / (scale * scale);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	// Currents: stretched noise scrolling upward, sharpened into threads.
	vec3 p = v_world * vec3(2.2, 0.7, 2.2) - vec3(0.0, TIME * 0.55, 0.0);
	float n = texture(noise_tex, p * 0.5).r;
	float threads = pow(1.0 - abs(n - 0.5) * 2.0, 6.0);
	float shimmer = texture(noise_tex, v_world * 1.6 + vec3(0.0, -TIME * 1.3, TIME * 0.4)).r;
	// Mostly a hot outline; the currents show faintly across the body.
	float soft_rim = pow(1.0 - facing, 1.2);
	float glow = rim * (0.6 + 0.6 * shimmer) + threads * 0.1 * soft_rim;
	ALBEDO = tint * energy * glow * (surge + 1.6 * flash);
	ALPHA *= 1.0;
}
