// A small fresh leaf: green deepening toward the base, a pale midrib with
// lateral veins sweeping toward the tip, edges touched with yellow, and light
// glowing through it from behind. UV.x runs base to tip, UV.y across.
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.13, 0.30, 0.07);
uniform vec3 fresh : source_color = vec3(0.36, 0.55, 0.13);
uniform vec3 vein : source_color = vec3(0.62, 0.72, 0.36);
uniform vec3 edge_tint : source_color = vec3(0.62, 0.58, 0.18);
uniform float wet = 0.6;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = UV;
	float across = abs(uv.y - 0.5) * 2.0;
	vec3 col = mix(deep, fresh, smoothstep(0.0, 0.9, uv.x) * 0.7 + across * 0.3);
	// Mottling.
	float mottle = hash21(floor(uv * vec2(40.0, 16.0)));
	col *= 0.93 + 0.1 * mottle;
	// Veins: the midrib, then laterals angled toward the tip.
	float mid = 1.0 - smoothstep(0.025, 0.07, across);
	float lat_line = abs(fract((uv.x - across * 0.3) * 7.0) - 0.5);
	float lateral = (1.0 - smoothstep(0.03, 0.08, lat_line)) * smoothstep(0.08, 0.2, uv.x) * (1.0 - smoothstep(0.55, 0.95, across));
	float veins = max(mid * (1.0 - uv.x * 0.6), lateral * 0.45);
	col = mix(col, vein, veins);
	// Yellowing at the rim.
	col = mix(col, edge_tint, smoothstep(0.75, 1.0, across) * 0.45);
	ALBEDO = col;
	ROUGHNESS = mix(0.55, 0.18, wet);
	SPECULAR = 0.45;
	BACKLIGHT = col * 0.6;
}
