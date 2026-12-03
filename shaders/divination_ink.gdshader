// Brushes text (rendered white-on-transparent into a viewport) onto paper as
// sumi ink. Each character is written in turn, its strokes appearing roughly
// top to bottom and left to right behind a ragged wet front. Edges bleed into
// the paper fibres; the brush runs dry in streaks toward the edges of a stroke;
// fresh ink is glossy black and settles to a softer, matte black.
shader_type canvas_item;

uniform float progress = 0.0;
uniform float chars = 3.0;
// Text block inside the texture, in UV: x0, y0, x1, y1.
uniform vec4 text_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 ink : source_color = vec4(0.05, 0.045, 0.06, 1.0);
uniform float fade = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	vec2 px = TEXTURE_PIXEL_SIZE;
	float n1 = noise2(uv * vec2(70.0, 40.0));
	float n2 = noise2(uv * vec2(260.0, 170.0));
	// Fibre-ragged edge: sample around a noisy offset and re-threshold.
	vec2 jitter = (vec2(n1, n2) - 0.5) * px * 7.0;
	float a = texture(TEXTURE, uv + jitter).a;
	float spread = 0.0;
	spread += texture(TEXTURE, uv + vec2(px.x * 4.0, 0.0)).a;
	spread += texture(TEXTURE, uv - vec2(px.x * 4.0, 0.0)).a;
	spread += texture(TEXTURE, uv + vec2(0.0, px.y * 4.0)).a;
	spread += texture(TEXTURE, uv - vec2(0.0, px.y * 4.0)).a;
	spread *= 0.25;
	float body = smoothstep(0.25, 0.65, a * 0.55 + spread * 0.45 + (n2 - 0.5) * 0.3);

	// Which character this is, and how far its writing has got.
	vec2 tuv = (uv - text_rect.xy) / max(text_rect.zw - text_rect.xy, vec2(0.0001));
	float cx = clamp(tuv.x, 0.0, 0.9999) * chars;
	float ci = floor(cx);
	vec2 local = vec2(fract(cx), clamp(tuv.y, 0.0, 1.0));
	float p = clamp(progress - ci, 0.0, 1.0);
	float order = local.y * 0.72 + local.x * 0.28 + (n1 - 0.5) * 0.22;
	float front = p * 1.3 - 0.12;
	float written = smoothstep(order, order + 0.05, front);
	float wet = 1.0 - smoothstep(0.0, 0.35, front - order);

	// Dry-brush streaks where a stroke thins out at its edge.
	float streak = noise2(vec2(uv.x * 9.0 + uv.y * 3.0, uv.y * 190.0 - uv.x * 40.0));
	float edge = 1.0 - smoothstep(0.55, 0.95, spread);
	float dry = smoothstep(0.55, 0.85, streak) * edge;
	float alpha = body * written * (1.0 - dry * 0.85);
	// Ink pools darker in the middle of a stroke; fresh ink has a slight sheen.
	vec3 col = mix(ink.rgb * 1.6 + 0.04, ink.rgb, smoothstep(0.3, 0.9, spread));
	col = mix(col, ink.rgb * 0.6, wet * 0.7);
	COLOR = vec4(col, alpha * fade * ink.a);
}
