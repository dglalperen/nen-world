shader_type spatial;
// Open water: the waterfall's pool, the stream and the pond. Clear and dark
// with the sky reflected in it, small ripples drifting downstream (UV.x runs
// along the flow in metres, UV.y across, 0..1), soft edges where it meets
// the bank, white water where the falls strike and over the stones. Rain
// adds rings. Transparent: what lies under it shows through, darkened.
render_mode blend_mix, cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.02, 0.06, 0.07);
uniform vec3 shallow_color : source_color = vec3(0.09, 0.16, 0.14);
uniform float clarity = 0.72;
uniform float flow_speed = 0.45;
// 1 for a pool (UV is planar x, z in metres, no flow); 0 for the stream.
uniform float still = 0.0;
// The falls' impact (x, z, radius): churned white water spreading rings.
uniform vec3 impact = vec3(0.0, 0.0, 0.0);
uniform float edge_soft = 0.12;
global uniform float world_wet;

varying vec3 v_world;
varying float v_edge;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_edge = COLOR.r;
}

void fragment() {
	vec2 flow_uv = still > 0.5 ? v_world.xz * 0.35 : vec2(UV.x * 0.5, UV.y * 0.6);
	float t = TIME * flow_speed;
	vec2 a = flow_uv + (still > 0.5 ? vec2(t * 0.05, t * 0.03) : vec2(-t, 0.0));
	vec2 b = flow_uv * 1.7 + (still > 0.5 ? vec2(-t * 0.04, t * 0.06) : vec2(-t * 1.6, 0.13));
	vec3 n1 = texture(ripple_normal, a).rgb;
	vec3 n2 = texture(ripple_normal, b).rgb;
	vec3 n = normalize(mix(n1, n2, 0.5) * 2.0 - 1.0);

	// White water where the falls hit, rings spreading from it.
	float foam = 0.0;
	if (impact.z > 0.0) {
		float d = distance(v_world.xz, impact.xy);
		float churn = 1.0 - smoothstep(impact.z * 0.4, impact.z * 1.6, d);
		float rings = sin(d * 9.0 - TIME * 6.0) * 0.5 + 0.5;
		foam = churn * (0.55 + 0.45 * rings) * (0.6 + 0.4 * texture(ripple_normal, v_world.xz * 0.8 + vec2(TIME * 0.3, 0.0)).r);
		n = normalize(mix(n, vec3(rings - 0.5, 1.0, 0.5 - rings), churn * 0.25));
	}
	// Rain: little rings all over.
	if (world_wet > 0.05) {
		vec2 cell = floor(v_world.xz * 3.0);
		vec2 f = fract(v_world.xz * 3.0) - 0.5;
		float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
		float age = fract(TIME * 1.3 + h);
		float r = length(f);
		float ring = smoothstep(0.06, 0.0, abs(r - age * 0.45)) * (1.0 - age);
		n = normalize(n + vec3(f.x, 0.0, f.y) * ring * 3.0 * world_wet);
	}
	// Foam along the stream's edges where it runs over stones.
	float edge = still > 0.5 ? v_edge : 1.0 - abs(UV.y * 2.0 - 1.0);
	float bank_foam = (1.0 - smoothstep(0.0, 0.22, edge)) * (0.35 + 0.65 * texture(ripple_normal, a * 2.3).g) * (1.0 - still) * 0.35;
	foam = max(foam, bank_foam);

	float depth_tone = smoothstep(0.0, 0.5, edge);
	vec3 water = mix(shallow_color, deep_color, depth_tone);
	ALBEDO = mix(water, vec3(0.82, 0.86, 0.88), foam);
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = mix(0.04, 0.5, foam);
	METALLIC = 0.0;
	SPECULAR = 0.6;
	float alpha = mix(clarity * 0.6, clarity, depth_tone);
	alpha = mix(alpha, 0.95, foam);
	ALPHA = alpha * smoothstep(0.0, edge_soft, edge);
}
