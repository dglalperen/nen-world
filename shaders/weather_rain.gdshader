shader_type spatial;
// Rain streaks and their splashes (two GPUParticles3D around the camera,
// WeatherFx). Each streak is a thin quad stretched along the particle's
// velocity (its Y axis) and turned to face the camera. Under a roof
// (`shelter`: x0, z0, x1, z1 and the roof's height) nothing is drawn.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float splash = 0.0;
uniform vec4 tint : source_color = vec4(0.75, 0.8, 0.88, 0.22);
uniform float fade_near = 0.6;
uniform vec4 shelter = vec4(0.0);
uniform float shelter_top = -100.0;

varying float v_along;
varying float v_age;
varying float v_hidden;
varying vec2 v_uv;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec3 axis = MODEL_MATRIX[1].xyz;
	float len = length(axis);
	vec3 up = axis / max(len, 1e-4);
	v_age = INSTANCE_CUSTOM.y;
	v_uv = UV;
	vec3 world;
	if (splash > 0.5) {
		// A flat ring on the ground, widening over its short life.
		float r = mix(0.03, 0.16, v_age);
		world = centre + vec3(VERTEX.x, 0.0, VERTEX.y) * 2.0 * r + vec3(0.0, 0.01, 0.0);
	} else {
		vec3 to_cam = normalize(CAMERA_POSITION_WORLD - centre);
		vec3 side = normalize(cross(up, to_cam) + vec3(1e-5));
		world = centre + side * VERTEX.x * 0.012 + up * VERTEX.y * 0.55;
	}
	v_along = VERTEX.y + 0.5;
	v_hidden = (centre.x > shelter.x && centre.x < shelter.z && centre.z > shelter.y && centre.z < shelter.w && centre.y < shelter_top) ? 1.0 : 0.0;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	if (v_hidden > 0.5) {
		discard;
	}
	float a;
	if (splash > 0.5) {
		float d = length(v_uv - 0.5) * 2.0;
		float ring = smoothstep(0.55, 0.8, d) * (1.0 - smoothstep(0.8, 1.0, d));
		a = ring * (1.0 - v_age) * 1.6;
	} else {
		a = smoothstep(0.0, 0.5, v_along) * (0.4 + 0.6 * v_along);
	}
	float dist = length(VERTEX);
	a *= smoothstep(fade_near, fade_near + 1.2, dist);
	ALBEDO = tint.rgb;
	ALPHA = clamp(a * tint.a, 0.0, 1.0);
}
