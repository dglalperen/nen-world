// Tree bark (trunks, limbs) with the same wind sway as the foliage.
shader_type spatial;

#include "res://shaders/vegetation_common.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D arm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float plant_height = 16.0;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float phase = veg_hash12(root.xz * 0.37 + 0.5);
	float scale = length(MODEL_MATRIX[0].xyz);
	vec3 offset = veg_tree_sway(root, VERTEX.y * scale, plant_height * scale, 0.0, phase, TIME);
	VERTEX += veg_to_object(MODEL_MATRIX, offset);
}

void fragment() {
	vec3 arm = texture(arm_tex, UV).rgb;
	ALBEDO = texture(albedo_tex, UV).rgb * tint;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	AO = arm.r;
	ROUGHNESS = arm.g;
	SPECULAR = 0.3;
}
