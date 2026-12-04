shader_type spatial;
// A thread of white aura, smoke-soft, flowing from the hands to what it
// touches (the candle shrine's leaf). UV.x runs along it (0 at the hands),
// UV.y across. `strength` 0..1 how much aura is in it.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform float strength = 0.0;
uniform float visibility = 0.5;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float across = abs(UV.y * 2.0 - 1.0);
	float flow = vnoise(vec2(UV.x * 9.0 - TIME * 2.4, UV.y * 2.0)) * 0.6 + vnoise(vec2(UV.x * 23.0 - TIME * 4.0, UV.y * 4.0 + 3.0)) * 0.4;
	float core = 1.0 - smoothstep(0.0, 0.35 + 0.5 * flow, across);
	float ends = smoothstep(0.0, 0.12, UV.x) * (1.0 - smoothstep(0.85, 1.0, UV.x) * 0.6);
	float a = core * ends * (0.35 + 0.65 * flow) * strength * visibility;
	ALBEDO = vec3(0.9, 0.95, 1.0) * a;
	ALPHA *= a;
}
