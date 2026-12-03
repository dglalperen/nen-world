// A sheet of washi for the type reveal: warm off-white with long fibres and
// a little mottling, deckled (torn) edges, aged slightly toward the border.
// `open` unrolls it from the centre outward, along a ragged line.
shader_type canvas_item;

uniform vec2 size = vec2(820.0, 330.0);
uniform float open = 1.0;
uniform float fade = 1.0;
uniform vec4 paper : source_color = vec4(0.94, 0.915, 0.85, 1.0);
uniform vec4 aged : source_color = vec4(0.83, 0.77, 0.66, 1.0);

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
	vec2 p = uv * size;
	float edge_noise = noise2(p * 0.09) * 0.65 + noise2(p * 0.35) * 0.35;
	float to_edge = min(min(p.x, size.x - p.x), min(p.y, size.y - p.y));
	float deckle = smoothstep(1.0, 5.0, to_edge - (edge_noise - 0.5) * 14.0);
	// Unroll from the centre.
	float half_open = open * 0.5 + (noise2(vec2(uv.y * 30.0, 3.0)) - 0.5) * 0.015 * open;
	float opened = 1.0 - smoothstep(half_open - 0.012, half_open, abs(uv.x - 0.5));
	// Fibres and mottling.
	float fibres = noise2(vec2(p.x * 0.6, p.y * 0.05)) * 0.5 + noise2(vec2(p.x * 0.05, p.y * 0.8)) * 0.5;
	float mottle = noise2(p * 0.02);
	vec3 col = paper.rgb * (0.95 + 0.07 * fibres) - 0.03 * mottle;
	float border = 1.0 - smoothstep(0.0, 60.0, to_edge);
	col = mix(col, aged.rgb, border * 0.55 + (1.0 - deckle) * 0.3);
	COLOR = vec4(col, deckle * opened * fade);
}
