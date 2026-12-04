// The smoke stream an Aura Shot sheds in flight, drawn on a camera-facing
// ribbon that follows the ball's recent path. UV.x runs from the ball (0) to
// the tail (1), UV.y across. Vertex alpha carries the fade with age. The
// noise is sampled in world space, so the smoke stays where it was shed and
// churns in place instead of sliding along with the ribbon.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.86, 0.94, 1.0);
uniform float energy = 1.5;
uniform sampler3D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	float soft = pow(clamp(across, 0.0, 1.0), 1.4);
	vec3 p = v_world * 1.6 + vec3(0.0, -TIME * 0.6, 0.0);
	float n = texture(noise_tex, p * 0.5).r * 0.65 + texture(noise_tex, p * 1.3 + vec3(4.0, 1.0, 9.0)).r * 0.35;
	// Dense right behind the ball, torn into wisps toward the tail.
	float cut = mix(0.15, 0.55, UV.x);
	float wisps = smoothstep(cut, cut + 0.3, n);
	float head = 1.0 - UV.x;
	ALBEDO = color * energy * (1.0 + 0.8 * head * head);
	ALPHA *= clamp(soft * wisps * COLOR.a, 0.0, 1.0);
}
