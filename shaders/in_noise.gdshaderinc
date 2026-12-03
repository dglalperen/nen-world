// Small value-noise helpers shared by the In / Gyo shaders. Cheap enough to
// call a few times per fragment; good enough to read as drifting smoke.

float in_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float in_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = in_hash(i);
	float b = in_hash(i + vec2(1.0, 0.0));
	float c = in_hash(i + vec2(0.0, 1.0));
	float d = in_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Four octaves, 0..1, each rotated a little so the grid does not show.
float in_fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	mat2 turn = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		value += amplitude * in_noise(p);
		p = turn * p * 2.03 + vec2(1.7, 9.2);
		amplitude *= 0.5;
	}
	return value / 0.9375;
}

// Reveal mask: aura condenses out of nothing in noisy patches rather than
// fading in evenly. `n` is a 0..1 noise value, `reveal` 0..1.
float in_condense(float n, float reveal) {
	float edge = reveal * 1.35 - 0.2;
	return smoothstep(n - 0.18, n + 0.18, edge);
}
