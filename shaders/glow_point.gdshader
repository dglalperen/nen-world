// A small, very bright point of aura (a Ko fist's core, a Gyo eye) drawn as a
// camera-facing quad. A hot core with a soft halo; `roil` warps the outline
// with moving noise so the point churns instead of sitting like a lamp.
// `pull` moves the quad toward the camera (metres) so the body doesn't swallow
// it. `lift` draws the halo up into a tongue of flame that sways (0 = round):
// the point burns like gathered aura instead of sitting like a lamp.
// Colour and size come from the uniforms and the node's scale.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.92, 0.96, 1.0);
uniform float energy = 4.0;
// Overall fade 0..1.
uniform float strength = 1.0;
// Radius of the hot core, as a fraction of the quad.
uniform float core = 0.2;
uniform float halo = 0.35;
uniform float roil = 0.0;
uniform float roil_speed = 1.5;
uniform float pull = 0.0;
uniform float lift = 0.0;
uniform sampler3D noise_tex : filter_linear_mipmap, repeat_enable;

void vertex() {
	mat4 world = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * world * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX[3].xyz -= normalize(MODELVIEW_MATRIX[3].xyz) * pull;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	// Up is +y.
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	if (lift > 0.0) {
		// Everything shrinks toward the centre except upward, where the halo
		// still reaches the quad's top: a tongue rising off the point.
		float grow = 1.0 + 0.6 * lift;
		p *= grow;
		float up = max(p.y, 0.0);
		float sway = texture(noise_tex, vec3(0.37, up * 0.25 - TIME * roil_speed * 0.12, 0.61)).r - 0.5;
		p.x += sway * lift * up * 0.45;
		p.x *= 1.0 + lift * up * 1.1;
		p.y = p.y > 0.0 ? p.y / grow : p.y;
	}
	float r = length(p);
	float a = atan(p.y, p.x);
	float n = texture(noise_tex, vec3(cos(a) * 0.35, sin(a) * 0.35, TIME * roil_speed * 0.1)).r;
	float n2 = texture(noise_tex, vec3(p * 0.6, TIME * roil_speed * 0.17 + 3.0)).r;
	r *= 1.0 + (n - 0.5) * roil * 1.6 + (n2 - 0.5) * roil * 0.6;
	float hot = exp(-(r * r) / (core * core));
	float soft = pow(clamp(1.0 - r, 0.0, 1.0), 2.2) * halo;
	float edge = smoothstep(1.0, 0.85, max(abs(UV.x * 2.0 - 1.0), abs(UV.y * 2.0 - 1.0)));
	ALBEDO = color * energy * (hot + soft) * strength * edge;
}
