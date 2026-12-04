shader_type spatial;
// A candle flame: a soft teardrop that turns about Y to face the camera,
// flickering on its own and leaning (per instance) when an aura presses on
// it; `out` 1 puts it out (a last ember at the wick).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

instance uniform float lean = 0.0;
instance uniform float flicker = 0.0;
instance uniform float out_amount = 0.0;
instance uniform float seed = 0.0;

varying vec2 v_uv;

void vertex() {
	v_uv = UV;
	// Face the camera about the vertical axis.
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - centre;
	to_cam.y = 0.0;
	to_cam = normalize(to_cam + vec3(1e-5));
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam));
	float h = 1.0 - UV.y;
	float wob = sin(TIME * 13.0 + seed * 7.0) * 0.5 + sin(TIME * 23.0 + seed * 3.0) * 0.3;
	float sway = (lean + wob * (0.04 + flicker * 0.5)) * h * h;
	float shrink = (1.0 - out_amount) * (1.0 - 0.25 * flicker * (0.5 + 0.5 * wob));
	vec3 world = centre + side * VERTEX.x * shrink + vec3(0.0, 1.0, 0.0) * (VERTEX.y + 0.5) * 0.09 * shrink;
	world += side * sway * 0.05;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 p = v_uv * 2.0 - 1.0;
	float h = 1.0 - v_uv.y;
	// Teardrop: wide at the base, a point at the top.
	float width = mix(0.85, 0.05, pow(h, 0.8));
	float body = 1.0 - smoothstep(width * 0.55, width, abs(p.x));
	body *= smoothstep(0.0, 0.12, h) * (1.0 - smoothstep(0.75, 1.0, h));
	vec3 core = vec3(1.0, 0.95, 0.8);
	vec3 rim = vec3(1.0, 0.55, 0.18);
	float inner = 1.0 - smoothstep(0.0, width * 0.6, abs(p.x));
	vec3 col = mix(rim, core, inner * (1.0 - h * 0.6));
	col += vec3(0.1, 0.2, 0.6) * (1.0 - smoothstep(0.0, 0.2, h)) * 0.6;
	ALBEDO = col * body * 2.2;
	ALPHA = body;
}
