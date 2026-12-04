// A loose lick of aura peeling off the body: a long, soft, tapering streak
// stretched along the particle's direction of travel (needs
// `particle_flag_align_y` on the process material), turned around that axis
// to face the camera. No round blob: a soft gaussian across, a long fade
// along, so it reads as a thread of flame drifting up and thinning away.
// Colour and fade come from the particle's vertex colour.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float energy = 1.6;
// Length multiplier on the quad's height.
uniform float stretch = 1.0;

varying float v_seed;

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
	v_seed = fract(dot(origin, vec3(12.9898, 78.233, 37.719)));
}

void fragment() {
	// UV.y = 0 is the leading end: a soft tip, a body, a long thinning tail.
	float y = UV.y;
	// The streak narrows toward both ends and bends a little (sway).
	float bend = sin(y * 3.14159 * 1.5 + v_seed * 6.28) * 0.08 * y;
	float x = (UV.x - 0.5 - bend) * 2.0;
	float width = mix(0.35, 1.0, smoothstep(0.0, 0.35, y)) * mix(1.0, 0.45, smoothstep(0.5, 1.0, y));
	float across = exp(-4.0 * (x * x) / max(width * width, 0.01));
	float along = smoothstep(0.0, 0.22, y) * pow(1.0 - y, 1.3);
	ALBEDO = COLOR.rgb * energy;
	ALPHA *= clamp(across * along * COLOR.a, 0.0, 1.0);
}
