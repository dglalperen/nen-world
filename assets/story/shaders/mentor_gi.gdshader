// The mentor's clothes and skin on the X Bot body: an indigo training top
// with a woven slub, dark pleated trousers (hakama) on the legs and hips,
// warm skin on the head, neck and hands. Which is which comes from the skin
// binds: `bind_part` per bind (0 top, 1 trousers, 2 skin, 3 joints).
shader_type spatial;
render_mode cull_back;

uniform int bind_part[128];
uniform vec3 top_color : source_color = vec3(0.13, 0.15, 0.32);
uniform vec3 trouser_color : source_color = vec3(0.07, 0.075, 0.1);
uniform vec3 skin_color : source_color = vec3(0.62, 0.47, 0.38);
uniform vec3 joint_color : source_color = vec3(0.09, 0.1, 0.17);
uniform sampler2D weave : filter_linear_mipmap, repeat_enable;

varying vec4 v_part;

vec4 part_weights(uint b) {
	int p = bind_part[b];
	return vec4(p == 0 ? 1.0 : 0.0, p == 1 ? 1.0 : 0.0, p == 2 ? 1.0 : 0.0, p == 3 ? 1.0 : 0.0);
}

void vertex() {
	v_part = part_weights(BONE_INDICES.x) * BONE_WEIGHTS.x
		+ part_weights(BONE_INDICES.y) * BONE_WEIGHTS.y
		+ part_weights(BONE_INDICES.z) * BONE_WEIGHTS.z
		+ part_weights(BONE_INDICES.w) * BONE_WEIGHTS.w;
}

void fragment() {
	vec2 uv = UV;
	float slub = texture(weave, uv * vec2(9.0, 14.0)).r;
	float fine = texture(weave, uv * vec2(60.0, 90.0)).r;
	// Pleats: soft vertical folds on the trousers.
	float pleat = 0.5 + 0.5 * sin(uv.x * 220.0 + slub * 3.0);
	vec4 w = v_part / max(v_part.x + v_part.y + v_part.z + v_part.w, 0.0001);
	vec3 top = top_color * (0.82 + 0.3 * slub) * (0.92 + 0.16 * fine);
	vec3 trousers = trouser_color * (0.8 + 0.25 * pleat) * (0.9 + 0.2 * fine);
	vec3 skin = skin_color * (0.94 + 0.08 * slub);
	vec3 joints = joint_color;
	ALBEDO = top * w.x + trousers * w.y + skin * w.z + joints * w.w;
	ROUGHNESS = 0.92 * (w.x + w.y + w.w) + 0.55 * w.z;
	SPECULAR = 0.25 + 0.2 * w.z;
	// A little sheen across the cloth at grazing angles.
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = vec3(0.35, 0.4, 0.7) * rim * 0.06 * (w.x + w.y);
}
