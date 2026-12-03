// En contact marker: a camera-facing quad drawn on top of everything (no depth
// test), so anything felt inside the sphere shows through walls.
// - `ping` 0..1: a ring racing outward when the object is first felt.
// - `presence` 0..1: the faint marker kept while the object stays inside.
// - `kind` 0 = object, 1 = a Nen user: brighter, a double ring that beats,
//   and four notches, so a living aura reads differently from a crate.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.92, 0.96, 1.0);
uniform float energy = 1.6;

instance uniform float ping = 1.0;
instance uniform float presence = 0.0;
instance uniform float kind = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

float ring(float r, float at, float width) {
	return exp(-pow((r - at) / width, 2.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);

	// First contact: a ring expanding from the object, fading as it goes.
	float t = clamp(ping, 0.0, 1.0);
	float eased = 1.0 - pow(1.0 - t, 2.2);
	float burst = ring(r, mix(0.12, 0.95, eased), mix(0.05, 0.11, t)) * pow(1.0 - t, 1.4);
	burst += exp(-r * r / 0.02) * pow(1.0 - t, 3.0) * 0.8;

	// Held marker: a thin ring and a dim centre.
	float beat = kind * pow(0.5 + 0.5 * sin(TIME * 5.0), 6.0);
	float held = ring(r, 0.3, 0.03) * 0.4 + exp(-r * r / 0.004) * 0.45;
	held += kind * (ring(r, 0.5 + 0.04 * beat, 0.03) * (0.35 + 0.65 * beat));
	// Notches on the four diagonals for a Nen user.
	vec2 d = abs(p);
	float notch = smoothstep(0.06, 0.0, abs(d.x - d.y)) * smoothstep(0.58, 0.64, r) * smoothstep(0.8, 0.72, r);
	held += kind * notch * 0.9;

	float strength = mix(1.0, 1.8, kind);
	ALBEDO = color * energy * strength * (burst * (1.0 + kind) + held * presence * 0.5);
}
