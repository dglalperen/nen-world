// Foresight (Specialization): how the world looks from inside the reflex
// state. Unlike Gyo (cool, grey, smoky periphery) this works on the whole
// frame: colour drains toward a faint violet-grey, contrast softens, and the
// edges smear inward a little as if the image were being dragged through
// slowed time. Entering sends one ripple out from the centre, like a held
// breath; as the state runs out (`remaining` -> 0) the edges close in.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// 0 = off, 1 = full Foresight.
uniform float strength = 0.0;
// 0 -> 1 across the entry ripple (1 = finished).
uniform float pulse = 1.0;
// 1 at the start, 0 when the state is about to end.
uniform float remaining = 1.0;
uniform vec3 tint : source_color = vec3(0.86, 0.8, 1.0);
uniform float desaturate = 0.55;
uniform float smear = 0.007;

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 c = uv - 0.5;
	float r = length(c * vec2(aspect, 1.0));

	// Entry ripple: a thin ring racing outward that bends the image as it passes.
	float ring_r = pulse * 1.1;
	float ring = exp(-pow((r - ring_r) / 0.035, 2.0)) * (1.0 - pulse);
	uv -= normalize(c + 1e-5) * ring * 0.012;

	// Radial smear toward the centre, only off-centre: the edges drag.
	float edge = smoothstep(0.25, 0.85, r);
	vec3 col = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		col += textureLod(screen_tex, uv - c * (float(i) * smear * edge * strength), 0.0).rgb;
	}
	col /= 6.0;

	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	// What glows keeps its colour: foreseen guards stand out of the grey.
	float keep = smoothstep(0.72, 0.98, max(col.r, max(col.g, col.b)));
	vec3 grey = mix(col, vec3(lum), desaturate * (1.0 - keep));
	// A faint violet cast in the grade, stronger in the shadows.
	grey *= mix(vec3(1.0), tint, 0.35 + 0.25 * (1.0 - lum));
	// Softer contrast: shadows lift a touch.
	grey = mix(grey, vec3(0.5 * lum + 0.08), 0.08);
	vec3 graded = mix(col, grey, strength);

	// The edges close in as the state runs out.
	float close = mix(0.95, 0.55, 1.0 - remaining);
	float vig = smoothstep(close - 0.45, close + 0.25, r);
	graded *= 1.0 - (0.22 + 0.25 * (1.0 - remaining)) * vig * strength;
	graded += tint * ring * 0.12 * strength;
	COLOR = vec4(graded, 1.0);
}
