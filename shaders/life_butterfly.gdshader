shader_type spatial;
// Butterflies (one MultiMesh): two wings hinged at x = 0 beat about the
// body's axis; INSTANCE_CUSTOM.x is each one's phase, .y its beat rate.
render_mode cull_disabled, shadows_disabled;

varying vec3 v_col;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.2831;
	float rate = mix(9.0, 15.0, INSTANCE_CUSTOM.y);
	float beat = sin(TIME * rate + phase);
	// Bursts of beating, then a glide with the wings half up.
	float glide = smoothstep(0.6, 0.9, sin(TIME * 0.9 + phase * 1.3));
	float angle = mix(0.15 + 1.1 * (0.5 + 0.5 * beat), 0.7, glide);
	float s = sign(VERTEX.x);
	float r = abs(VERTEX.x);
	VERTEX = vec3(s * r * cos(angle), r * sin(angle), VERTEX.z);
	v_col = COLOR.rgb;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Fore and hind wing: two lobes, a dark edge.
	float fore = 1.0 - smoothstep(0.75, 0.95, length((p - vec2(0.0, -0.25)) * vec2(1.0, 1.4)));
	float hind = 1.0 - smoothstep(0.6, 0.8, length((p - vec2(0.0, 0.45)) * vec2(1.2, 1.5)));
	float wing = max(fore, hind);
	if (wing < 0.5) {
		discard;
	}
	float edge = smoothstep(0.6, 0.85, length(p * vec2(0.9, 0.8)));
	ALBEDO = mix(v_col, vec3(0.06, 0.05, 0.04), edge * 0.8);
	ROUGHNESS = 0.8;
	BACKLIGHT = v_col * 0.4;
}
