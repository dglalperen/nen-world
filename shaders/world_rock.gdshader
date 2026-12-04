shader_type spatial;
// Weathered granite for the outcrop over the waterfall, the meditation stone
// and the lifting boulders: triplanar rock (the mountains' own rock texture,
// so it belongs to the land), moss on the tops, dark and glossy where the
// falls keep it wet (`wet_mask`: a vertical band facing `wet_dir`), and
// wetter all over after rain.

uniform sampler2D rock_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 2.4;
uniform vec3 tint : source_color = vec3(0.78, 0.79, 0.8);
uniform vec3 moss_color : source_color = vec3(0.2, 0.27, 0.08);
uniform float moss = 0.5;
// Wet band: world x, z of the falls' line and its half width; its facing.
uniform vec4 wet_band = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec3 wet_dir = vec3(0.0, 0.0, 1.0);
// Object space mapping for rocks that move (the boulders).
uniform bool object_space = false;
global uniform float world_wet;

varying vec3 v_pos;
varying vec3 v_n;
varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_pos = object_space ? VERTEX : v_world;
	v_n = object_space ? NORMAL : normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 gn = normalize(v_n);
	vec3 bw = pow(abs(gn), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	vec3 q = v_pos / tile;
	vec4 ax = texture(rock_ah, q.zy * vec2(1.0, -1.0));
	vec4 ay = texture(rock_ah, q.xz);
	vec4 az = texture(rock_ah, q.xy * vec2(1.0, -1.0));
	vec4 nx = texture(rock_nr, q.zy * vec2(1.0, -1.0));
	vec4 ny = texture(rock_nr, q.xz);
	vec4 nz = texture(rock_nr, q.xy * vec2(1.0, -1.0));
	vec4 ah = ax * bw.x + ay * bw.y + az * bw.z;
	vec4 nr = nx * bw.x + ny * bw.y + nz * bw.z;
	vec3 albedo = mix(ah.rgb, vec3(dot(ah.rgb, vec3(0.3, 0.55, 0.15))), 0.45) * tint;
	vec2 tx = nx.rg * 2.0 - 1.0;
	vec2 ty = ny.rg * 2.0 - 1.0;
	vec2 tz = nz.rg * 2.0 - 1.0;
	vec3 n = normalize(gn + (vec3(0.0, tx.y, tx.x) * bw.x + vec3(ty.x, 0.0, ty.y) * bw.y + vec3(tz.x, tz.y, 0.0) * bw.z) * 0.8);
	float rough = nr.b;
	// Moss on what faces up, broken by the rock's height map.
	float m = smoothstep(0.55, 0.85, gn.y + (ah.a - 0.5) * 0.6) * moss;
	albedo = mix(albedo, moss_color * (0.7 + 0.6 * ah.a), m);
	rough = mix(rough, 0.95, m);
	// Kept wet by the falls, and by rain.
	float wet = world_wet * 0.8;
	if (wet_band.z > 0.0) {
		vec2 rel = v_world.xz - wet_band.xy;
		vec2 side = normalize(vec2(-wet_dir.z, wet_dir.x));
		float across = abs(dot(rel, side));
		float facing = smoothstep(-0.2, 0.4, dot(gn, wet_dir));
		wet = max(wet, (1.0 - smoothstep(wet_band.z, wet_band.z * 2.2, across)) * facing);
	}
	albedo *= mix(1.0, 0.5, wet);
	rough = mix(rough, 0.18, wet);
	ALBEDO = albedo;
	ROUGHNESS = rough;
	AO = nr.a;
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(object_space ? (MODEL_MATRIX * vec4(n, 0.0)).xyz : n, 0.0)).xyz);
}
