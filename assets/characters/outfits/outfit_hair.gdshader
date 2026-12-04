// Hair as a shell: a copy of the skinned body (same rest-space CUSTOM0 as
// outfit_body) of which only the scalp is kept, pushed out along the skinned
// normal into a cap of hair that fits any head shape exactly and follows the
// head through every pose. Volume tapers to nothing at the hairline, the
// fringe is cut into points, and fine strands run back from the crown.
shader_type spatial;
render_mode cull_back;

uniform vec3 hair_color : source_color = vec3(0.04, 0.04, 0.05);
// Thickness at the hairline side of the cap, and extra on the crown (m).
uniform float volume = 0.008;
uniform float crown = 0.008;
// How far the hair comes down: the front hairline, the nape.
uniform float front_line = 1.735;
uniform float nape_line = 1.6;
// Fringe: 0 swept clean, 1 pointed bangs over the brow.
uniform float bangs = 0.0;
// Lumpy, upswept tufts (spiked styles).
uniform float tufts = 0.0;

varying vec3 v_rest;
varying float v_mask;

float hair_line(vec3 r) {
	float back = smoothstep(0.07, -0.05, r.z);
	float line = mix(front_line, nape_line, back);
	// Points of the fringe come down over the forehead.
	float front = smoothstep(0.03, 0.08, r.z);
	float points = 0.5 + 0.5 * cos(r.x * 140.0);
	line -= bangs * front * (0.018 + 0.03 * points * points) * (1.0 - smoothstep(0.05, 0.08, abs(r.x)));
	// Clear of the ears' place at the sides.
	float side = smoothstep(0.062, 0.075, abs(r.x)) * smoothstep(-0.05, -0.01, r.z) * (1.0 - smoothstep(0.045, 0.075, r.z));
	return mix(line, max(line, 1.69), side * (1.0 - bangs * 0.3));
}

float scalp(vec3 r, float e) {
	float head = smoothstep(1.49, 1.52, r.y) * (1.0 - smoothstep(0.155, 0.185, abs(r.x)));
	float line = hair_line(r);
	return head * smoothstep(line - e, line + e, r.y);
}

void vertex() {
	v_rest = CUSTOM0.xyz;
	float m = scalp(v_rest, 0.02);
	v_mask = m;
	float top = smoothstep(1.66, 1.8, v_rest.y);
	float lump = 0.0;
	if (tufts > 0.0) {
		float a = atan(v_rest.x, v_rest.z);
		lump = tufts * pow(0.5 + 0.5 * sin(a * 7.0 + v_rest.y * 40.0), 3.0) * smoothstep(1.62, 1.75, v_rest.y);
	}
	float push = m * (volume + crown * top + lump);
	float scale = length(MODEL_MATRIX[0].xyz);
	// A little lift upward too, so the crown reads as hair, not a cap.
	VERTEX += NORMAL * push / max(scale, 1e-6);
}

void fragment() {
	vec3 r = v_rest;
	if (scalp(r, 0.0015) < 0.5) {
		discard;
	}
	// Strands: fine streaks running back from the crown.
	float a = atan(r.x, r.z + 0.02);
	float phase = a * 60.0 + sin(r.y * 70.0) * 2.0;
	// Fade the streaks where they would alias (seen edge-on at the sides).
	float clarity = clamp(1.0 - fwidth(phase) * 0.6, 0.0, 1.0);
	float streak = 0.5 + 0.5 * sin(phase) * clarity;
	float coarse = 0.5 + 0.5 * sin(a * 17.0 + 1.3) * clamp(1.0 - fwidth(a * 17.0), 0.0, 1.0);
	vec3 col = hair_color * (0.78 + 0.22 * streak) * (0.88 + 0.2 * coarse);
	ALBEDO = col;
	ROUGHNESS = 0.55 + 0.2 * streak;
	SPECULAR = 0.3;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	EMISSION = col * rim * 0.15;
}
