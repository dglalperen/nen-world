// Full-screen treatment while Gyo is held: aura gathered in the eyes sharpens
// what is in front of you and lets the rest of the world fall back. The centre
// stays clear; the periphery cools, loses colour, softens and darkens a little,
// and faint white aura smoke drifts at the very edges. `strength` (0..1) eases
// with the aura actually gathered in the eyes. `pulse` (0..1) is a one-shot
// focusing ripple when Gyo starts; 1 = finished.
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/in_noise.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 1.0;
uniform float aspect = 1.7778;
/// How much colour the world loses (centre keeps a little more).
uniform float desaturate : hint_range(0.0, 1.0) = 0.3;
/// Multiplied into the image at full strength: a cool, moonlit cast.
uniform vec3 cool_tint = vec3(0.93, 0.98, 1.06);
uniform float vignette : hint_range(0.0, 1.0) = 0.34;
/// Peripheral softening, in mip levels.
uniform float edge_blur = 1.6;
/// UV distortion of the heat-haze shimmer at the edges.
uniform float haze = 0.0045;
/// Brightness of the smoky wisps at the edges.
uniform float smoke = 0.06;
uniform vec3 smoke_color : source_color = vec3(0.88, 0.94, 1.0);

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
	float r = length(p) / (0.5 * length(vec2(aspect, 1.0)));  // 0 centre, 1 corner
	float t = TIME;
	float s = strength;

	// Edge haze: aura in the eyes makes the periphery swim slightly.
	float edge = smoothstep(0.35, 1.0, r);
	vec2 drift = vec2(
		in_fbm(uv * vec2(5.0, 3.0) + vec2(0.0, t * 0.22)),
		in_fbm(uv * vec2(5.0, 3.0) + vec2(4.7, -t * 0.18))) - 0.5;
	vec2 offset = drift * haze * edge * s;

	// Focusing ripple: one soft ring travelling out from the centre.
	if (pulse < 0.999) {
		float ring_r = pulse * 1.15;
		float ring = exp(-pow((r - ring_r) / 0.07, 2.0)) * (1.0 - pulse);
		offset += normalize(p + 1e-5) * ring * 0.006;
	}

	float lod = edge * edge * edge_blur * s;
	vec3 col = textureLod(screen_tex, uv + offset, lod).rgb;

	// Cool and desaturate, more at the edges than the centre.
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	float grey = desaturate * s * mix(0.65, 1.0, edge);
	col = mix(col, vec3(lum), grey);
	col *= mix(vec3(1.0), cool_tint, s);
	// Slight focus in the middle: a touch more contrast where you look.
	float centre = 1.0 - smoothstep(0.0, 0.55, r);
	col = mix(col, (col - 0.5) * 1.06 + 0.5, centre * s * 0.6);

	// Vignette.
	float v = smoothstep(0.3, 1.05, r);
	col *= 1.0 - vignette * s * v * v;

	// Faint smoke at the rim, rising slowly.
	float wisp = in_fbm(p * 2.6 + vec2(0.0, -t * 0.12) + drift * 1.6);
	float rim = smoothstep(0.62, 1.0, r);
	col += smoke_color * smoothstep(0.48, 0.82, wisp) * rim * smoke * s;

	COLOR = vec4(col, 1.0);
}
