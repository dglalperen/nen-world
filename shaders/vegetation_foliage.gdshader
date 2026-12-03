// Alpha-cut foliage (conifer branch cards, ferns, shrubs, flowers) with wind
// sway, soft back-lighting and lighting from both sides of a card.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/vegetation_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal_map = true;
uniform float normal_depth = 0.6;
uniform float alpha_cut = 0.45;
uniform vec3 tint : source_color = vec3(1.0);
uniform float ao_amount = 1.0;
uniform float backlight = 0.45;
uniform float roughness = 0.82;
// Plant height in object space (m) and how loose its tips are.
uniform float plant_height = 16.0;
uniform float flex = 1.0;
// 1: flex comes from COLOR.g (procedural trees), 0: from height.
uniform float flex_from_color = 1.0;
// Ground plants also bend away from the player.
uniform float interact = 0.0;
// Distant cards: alpha cut eases so thin needles don't vanish.
uniform float far_alpha_cut = 0.3;

varying float v_ao;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float phase = veg_hash12(root.xz * 0.37 + 0.5);
	float scale = length(MODEL_MATRIX[0].xyz);
	float h = VERTEX.y * scale;
	float k = clamp(VERTEX.y / plant_height, 0.0, 1.0);
	float loose = mix(k * k, COLOR.g, flex_from_color) * flex;
	vec3 offset = veg_tree_sway(root, h, plant_height * scale, loose, phase + COLOR.r * 0.3, TIME);
	if (interact > 0.0) {
		vec2 lean = veg_interaction_lean(root.xz, root.y, TIME, phase) * interact;
		offset.xz += lean * h * 0.8;
		offset.y -= length(lean) * h * 0.35;
	}
	VERTEX += veg_to_object(MODEL_MATRIX, offset);
	v_ao = mix(1.0, COLOR.b, ao_amount * step(0.001, COLOR.a));
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	float dist = length(VERTEX);
	ALBEDO = a.rgb * tint * v_ao;
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = mix(alpha_cut, far_alpha_cut, smoothstep(20.0, 120.0, dist));
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	if (use_normal_map) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	}
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
	AO = v_ao;
	AO_LIGHT_AFFECT = 0.4;
	BACKLIGHT = a.rgb * tint * backlight;
}
