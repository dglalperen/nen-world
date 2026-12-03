// Thin streak particle stretched along its direction of travel (Ko crackle,
// aura shreds flung by a Ko release). Needs `particle_flag_align_y` on the
// process material: the particle's Y axis is then its velocity. The quad
// turns around that axis to face the camera. Colour and fade come from the
// particle's vertex colour.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float energy = 3.0;
// Length multiplier on the quad's height.
uniform float stretch = 1.0;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 axis = MODEL_MATRIX[1].xyz;
	float len = length(axis);
	vec3 dir = axis / max(len, 0.00001);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - origin);
	vec3 side = cross(dir, to_cam);
	side = side / max(length(side), 0.00001) * length(MODEL_MATRIX[0].xyz);
	mat4 world = mat4(vec4(side, 0.0), vec4(dir * len * stretch, 0.0), vec4(to_cam, 0.0), vec4(origin, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * world;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float across = pow(1.0 - abs(UV.x * 2.0 - 1.0), 2.0);
	// UV.y = 0 is the leading end: a soft tip, then a tail that fades out.
	float along = smoothstep(0.0, 0.12, UV.y) * pow(1.0 - UV.y, 1.5);
	ALBEDO = COLOR.rgb * energy * across * along * COLOR.a;
}
