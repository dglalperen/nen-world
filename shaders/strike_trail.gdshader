// Strike trail (StrikeTrail): a brief smear of white aura left behind a fast
// limb. A ribbon in world space: UV.x runs along the trail (0 = at the limb,
// 1 = the oldest end), UV.y across it. Vertex alpha carries the age fade.
// The edges are soft and broken by drifting noise so it reads as smoke torn
// off the limb, not a solid blade; it thins toward the tail.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.95, 0.97, 1.0);
uniform float opacity = 0.75;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	float along = UV.x;
	float across = abs(UV.y * 2.0 - 1.0);
	// The smear narrows toward its tail.
	float half_width = mix(1.0, 0.25, along);
	float edge = 1.0 - smoothstep(half_width * 0.35, half_width, across);
	// Smoke: two octaves drifting back along the trail.
	float n = noise(vec2(along * 6.0 - TIME * 2.3, UV.y * 3.0 + TIME * 0.7)) * 0.65
		+ noise(vec2(along * 13.0 - TIME * 4.1, UV.y * 7.0)) * 0.35;
	float wisp = smoothstep(0.18, 0.8, n + 0.35 * (1.0 - along));
	ALBEDO = color;
	ALPHA = clamp(COLOR.a * edge * wisp * opacity * (1.0 - along * 0.6), 0.0, 1.0);
}
