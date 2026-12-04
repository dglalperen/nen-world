shader_type spatial;
// The land: short grass on the valley floor and gentle slopes, trodden earth
// on the paths and around the training areas, scree and rock on steep ground,
// snow on the high peaks. Layers are blended by slope, altitude and large
// noise, sharpened by each texture's height, so tiling never lines up.
// Each layer has two packed maps:
//   *_ah: RGB albedo, A height      *_nr: RG normal (GL), B roughness, A AO

uniform sampler2D grass_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scree_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scree_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_nr : filter_linear_mipmap_anisotropic, repeat_enable;
// Seamless value noise in R, for macro variation.
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

// Metres covered by one tile of each layer.
uniform float grass_tile = 2.2;
uniform float earth_tile = 3.0;
uniform float rock_tile = 7.0;
uniform float scree_tile = 3.5;
uniform float snow_tile = 6.0;

uniform vec3 grass_tint_lush : source_color = vec3(0.78, 1.0, 0.52);
uniform vec3 grass_tint_dry : source_color = vec3(1.05, 1.02, 0.62);
uniform vec3 grass_tint_dark : source_color = vec3(0.6, 0.8, 0.5);
uniform vec3 earth_tint : source_color = vec3(0.95, 0.9, 0.84);
uniform vec3 rock_tint : source_color = vec3(0.84, 0.88, 0.96);
uniform float snow_line = 190.0;

// Trodden paths: segments (x0, z0, x1, z1) and the gameplay footprints
// (x, z, w, h), mirrored from WorldLayout by the terrain script.
uniform vec4 path_segments[8];
uniform int path_count = 0;
uniform vec4 footprints[12];
uniform int footprint_count = 0;
uniform float landmark_ring = 45.0;
uniform float valley_radius = 52.0;

// The whole land's heights (R, metres) over a square of +-height_map_half,
// for the shadows the mountains cast on each other beyond the reach of the
// Sun's shadow map.
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform float height_map_half = 1024.0;
uniform float far_shadow_start = 95.0;
uniform float far_shadow_full = 135.0;

// The training spots' worn pads and trails (R), the damp banks (G) and the
// stream bed under the water (B), from WorldSites.mask_texture().
uniform sampler2D site_mask : filter_linear, repeat_disable;
uniform vec4 site_rect = vec4(-48.0, -48.0, 96.0, 96.0);
uniform bool has_site_mask = false;
// 0..1 how wet the land is after rain (WorldWeather).
global uniform float world_wet;

varying vec3 v_world;
varying vec3 v_normal;
varying float v_distance;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_distance = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

float noise_at(vec2 p) {
	return texture(macro_noise, p).r;
}

float segment_distance(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	return length(p - (a + ab * t));
}

float rect_distance(vec2 p, vec4 r) {
	vec2 c = r.xy + r.zw * 0.5;
	vec2 d = abs(p - c) - r.zw * 0.5;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// How worn the ground is at p: 1 on the paths and the training areas.
float wear_at(vec2 p, float jitter) {
	if (length(p) > valley_radius + 6.0) {
		return 0.0;
	}
	float best = 1e5;
	for (int i = 0; i < path_count; i++) {
		best = min(best, segment_distance(p, path_segments[i].xy, path_segments[i].zw));
	}
	float path = 1.0 - smoothstep(0.35, 1.7, best + jitter * 0.9);
	float near = 1e5;
	for (int i = 0; i < footprint_count; i++) {
		near = min(near, rect_distance(p, footprints[i]));
	}
	float area = 1.0 - smoothstep(-0.6, 1.0, near + jitter * 1.3);
	// Around the ring of landmark pillars.
	float r = length(p);
	float angle = atan(p.y, p.x);
	float slot = round(angle / (TAU / 12.0)) * (TAU / 12.0);
	float pillar = length(p - vec2(cos(slot), sin(slot)) * landmark_ring);
	float ring = 1.0 - smoothstep(0.9, 1.9, pillar + jitter);
	return clamp(max(max(path, area * 0.92), ring * 0.8), 0.0, 1.0);
}

// Planar (top-down) sample, blending a near and a far scale so repeats
// do not show at a distance.
vec4 planar(sampler2D tex, vec2 uv, float far_mix) {
	vec4 near = texture(tex, uv);
	if (far_mix <= 0.001) {
		return near;
	}
	vec4 far = texture(tex, uv * 0.27 + 0.31);
	return mix(near, far, far_mix);
}

// Tangent-space normal from a packed map (RG), as a world-space offset for
// a top-down projection (U = +X, V = +Z, GL green = -V).
vec3 planar_normal_offset(vec4 nr) {
	vec2 t = nr.rg * 2.0 - 1.0;
	return vec3(t.x, 0.0, -t.y);
}

float land_height(vec2 p) {
	return texture(height_map, p / (2.0 * height_map_half) + 0.5).r;
}

// 1 where the sun reaches p, 0 where the land in between hides it.
float terrain_shadow(vec3 p, vec3 to_sun) {
	float lit = 1.0;
	float t = 10.0;
	for (int i = 0; i < 10; i++) {
		vec3 q = p + to_sun * t;
		float above = q.y - land_height(q.xz);
		lit = min(lit, clamp(above / (t * 0.06) + 0.5, 0.0, 1.0));
		if (lit <= 0.0 || q.y > 700.0) {
			break;
		}
		t *= 1.55;
	}
	return lit;
}

void fragment() {
	vec3 wp = v_world;
	vec3 gn = normalize(v_normal);
	vec2 p = wp.xz;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float far_mix = smoothstep(12.0, 55.0, dist);
	float slope = 1.0 - gn.y;
	float r = length(p);

	// Macro noise at a few scales.
	float m_big = noise_at(p * 0.0021);
	float m_mid = noise_at(p * 0.0113 + vec2(0.37, 0.11));
	float m_small = noise_at(p * 0.061 + vec2(0.71, 0.53));
	float m_tiny = noise_at(p * 0.29 + vec2(0.13, 0.87));

	// --- Layer weights ------------------------------------------------------
	float alt = wp.y;
	float rock_w = smoothstep(0.19, 0.31, slope + (m_mid - 0.5) * 0.18 + (m_small - 0.5) * 0.07);
	// Scree on moderate slopes above the valley, and everywhere high up,
	// where the alpine grass gives out.
	float high = smoothstep(115.0, 190.0, alt + (m_mid - 0.5) * 70.0);
	float scree_w = smoothstep(0.1, 0.21, slope + (m_small - 0.5) * 0.12 + (m_mid - 0.5) * 0.08) * smoothstep(5.0, 16.0, alt);
	scree_w = max(scree_w, high);
	scree_w *= 1.0 - rock_w;
	float snow_amt = smoothstep(snow_line - 15.0, snow_line + 10.0, alt + (m_mid - 0.5) * 70.0 + (m_small - 0.5) * 16.0);
	snow_amt *= 1.0 - smoothstep(0.34, 0.6, slope + (m_small - 0.5) * 0.14);
	float jitter = (m_small - 0.5) * 1.4 + (m_tiny - 0.5) * 0.9;
	float wear = wear_at(p, jitter);
	vec4 site = vec4(0.0);
	if (has_site_mask) {
		vec2 suv = (p - site_rect.xy) / site_rect.zw;
		if (suv.x > 0.0 && suv.y > 0.0 && suv.x < 1.0 && suv.y < 1.0) {
			site = texture(site_mask, suv);
			wear = max(wear, clamp(site.r * (1.0 + jitter * 0.35) + site.b, 0.0, 1.0));
		}
	}
	// Bare patches on the foothills and a few in the valley.
	float bare = smoothstep(0.7, 0.84, m_mid + (m_small - 0.5) * 0.3) * (0.12 + 0.88 * smoothstep(valley_radius, valley_radius + 25.0, r));
	float earth_w = max(wear, bare * 0.6) * (1.0 - rock_w) * (1.0 - scree_w);
	float grass_w = max(1.0 - rock_w - scree_w - earth_w, 0.0);

	// --- Samples (skipping layers that do not show) ---------------------------
	vec4 g_ah = vec4(0.0); vec4 g_nr = vec4(0.5, 0.5, 1.0, 1.0);
	vec4 e_ah = vec4(0.0); vec4 e_nr = vec4(0.5, 0.5, 1.0, 1.0);
	vec4 s_ah = vec4(0.0); vec4 s_nr = vec4(0.5, 0.5, 1.0, 1.0);
	vec4 r_ah = vec4(0.0); vec3 r_n = gn; float r_rough = 0.9; float r_ao = 1.0;
	if (grass_w > 0.001) {
		vec2 uv = p / grass_tile;
		g_ah = planar(grass_ah, uv, far_mix);
		g_nr = planar(grass_nr, uv, far_mix);
	}
	if (earth_w > 0.001) {
		vec2 uv = p / earth_tile + vec2(0.17, 0.41);
		e_ah = planar(earth_ah, uv, far_mix);
		e_nr = planar(earth_nr, uv, far_mix);
	}
	if (scree_w > 0.001) {
		vec2 uv = p / scree_tile + vec2(0.63, 0.29);
		s_ah = planar(scree_ah, uv, far_mix);
		s_nr = planar(scree_nr, uv, far_mix);
	}
	if (rock_w > 0.001) {
		// Triplanar, with whiteout-blended normals.
		vec3 bw = pow(abs(gn), vec3(4.0));
		bw /= bw.x + bw.y + bw.z;
		vec3 q = wp / rock_tile;
		float scale = mix(1.0, 0.55, smoothstep(30.0, 140.0, dist));
		q *= scale;
		// Each projection: U along u_dir, image-up along +Y (or +Z from above).
		float sx = gn.x >= 0.0 ? 1.0 : -1.0;
		float sz = gn.z >= 0.0 ? -1.0 : 1.0;
		vec4 ax = vec4(0.0); vec4 ay = vec4(0.0); vec4 az = vec4(0.0);
		vec4 nx = vec4(0.5, 0.5, 1.0, 1.0); vec4 ny = nx; vec4 nz = nx;
		if (bw.x > 0.01) { vec2 uv = vec2(q.z * sx, -q.y); ax = texture(rock_ah, uv); nx = texture(rock_nr, uv); }
		if (bw.y > 0.01) { vec2 uv = vec2(q.x, -q.z); ay = texture(rock_ah, uv); ny = texture(rock_nr, uv); }
		if (bw.z > 0.01) { vec2 uv = vec2(q.x * sz, -q.y); az = texture(rock_ah, uv); nz = texture(rock_nr, uv); }
		r_ah = ax * bw.x + ay * bw.y + az * bw.z;
		vec2 tx = nx.rg * 2.0 - 1.0;
		vec2 ty = ny.rg * 2.0 - 1.0;
		vec2 tz = nz.rg * 2.0 - 1.0;
		vec3 wx = gn + tx.x * vec3(0.0, 0.0, sx) + tx.y * vec3(0.0, 1.0, 0.0);
		vec3 wy = gn + ty.x * vec3(1.0, 0.0, 0.0) + ty.y * vec3(0.0, 0.0, 1.0);
		vec3 wz = gn + tz.x * vec3(sz, 0.0, 0.0) + tz.y * vec3(0.0, 1.0, 0.0);
		r_n = normalize(wx * bw.x + wy * bw.y + wz * bw.z);
		r_rough = nx.b * bw.x + ny.b * bw.y + nz.b * bw.z;
		r_ao = nx.a * bw.x + ny.a * bw.y + nz.a * bw.z;
	}

	// --- Height-sharpened blend -----------------------------------------------
	vec4 w = vec4(grass_w, earth_w, scree_w, rock_w);
	vec4 h = vec4(g_ah.a * 0.7 + 0.15, e_ah.a, s_ah.a, r_ah.a) * 0.55;
	vec4 hw = w + h;
	float top = max(max(hw.x, hw.y), max(hw.z, hw.w));
	vec4 bw4 = max(hw - (top - 0.16), 0.0) * step(0.001, w);
	bw4 /= max(bw4.x + bw4.y + bw4.z + bw4.w, 1e-4);

	// --- Grass colour: lush, dry and dark patches ---------------------------
	float dry = smoothstep(0.42, 0.78, m_big + (m_mid - 0.5) * 0.5) ;
	float dark = smoothstep(0.55, 0.85, m_mid + (m_small - 0.5) * 0.4) * (1.0 - dry * 0.6);
	vec3 gtint = mix(grass_tint_lush, grass_tint_dry, dry * 0.85);
	gtint = mix(gtint, grass_tint_dark, dark * 0.55);
	// Edges of worn ground: grass yellows and thins.
	gtint = mix(gtint, grass_tint_dry * 1.05, wear * 0.6);
	// Alpine grass up the mountains is drier and paler.
	gtint = mix(gtint, grass_tint_dry, smoothstep(25.0, 110.0, alt) * 0.55);
	vec3 grass_col = g_ah.rgb * gtint;
	vec3 earth_col = mix(e_ah.rgb, vec3(dot(e_ah.rgb, vec3(0.3, 0.55, 0.15))), 0.3) * earth_tint * mix(0.85, 1.1, m_small);
	vec3 scree_col = s_ah.rgb * mix(vec3(0.95, 0.93, 0.9), vec3(1.05, 1.0, 0.92), m_mid);
	// Rock: desaturated, in warm and cool bands like strata, darker in places.
	float strata = sin(alt * 0.11 + m_mid * 9.0 + m_small * 2.0) * 0.5 + 0.5;
	vec3 band = mix(vec3(0.82, 0.84, 0.88), vec3(1.05, 0.98, 0.9), strata);
	vec3 rock_col = mix(r_ah.rgb, vec3(dot(r_ah.rgb, vec3(0.3, 0.55, 0.15))), 0.5) * rock_tint * band * mix(0.68, 1.12, m_mid) * mix(0.85, 1.05, m_small);

	vec3 albedo = grass_col * bw4.x + earth_col * bw4.y + scree_col * bw4.z + rock_col * bw4.w;
	float rough = g_nr.b * bw4.x + e_nr.b * bw4.y + s_nr.b * bw4.z + r_rough * bw4.w;
	float ao = g_nr.a * bw4.x + e_nr.a * bw4.y + s_nr.a * bw4.z + r_ao * bw4.w;
	vec3 offset = planar_normal_offset(g_nr) * bw4.x * 0.9
		+ planar_normal_offset(e_nr) * bw4.y
		+ planar_normal_offset(s_nr) * bw4.z;
	vec3 n = normalize(gn + offset * (1.0 - bw4.w));
	n = normalize(mix(n, r_n, bw4.w));

	// --- Snow on top ------------------------------------------------------------
	if (snow_amt > 0.001) {
		vec2 uv = p / snow_tile;
		vec4 sn_ah = planar(snow_ah, uv, far_mix);
		vec4 sn_nr = planar(snow_nr, uv, far_mix);
		float under_h = h.x * bw4.x + h.y * bw4.y + h.z * bw4.z + h.w * bw4.w;
		float sw = clamp((snow_amt * 1.4 - 0.2) + (sn_ah.a - under_h) * 0.6, 0.0, 1.0);
		sw = smoothstep(0.1, 0.9, sw);
		albedo = mix(albedo, sn_ah.rgb * vec3(0.92, 0.95, 1.0), sw);
		rough = mix(rough, sn_nr.b, sw);
		ao = mix(ao, sn_nr.a, sw);
		n = normalize(mix(n, normalize(gn + planar_normal_offset(sn_nr) * 0.6), sw));
	}

	// Large-scale brightness and tone variation.
	albedo *= mix(0.86, 1.08, m_big) * mix(0.92, 1.06, m_small);
	rough = clamp(rough * mix(0.95, 1.05, m_mid), 0.35, 1.0);

	// Wet ground: rain darkens and glosses it; the banks stay damp; the bed
	// under the stream is dark silt and pebbles. Puddles gather on worn earth.
	float bed = site.b;
	float wet = clamp(max(world_wet * (1.0 - 0.6 * bw4.w), site.g * 0.8), 0.0, 1.0);
	wet = max(wet, bed);
	albedo = mix(albedo, albedo * vec3(0.5, 0.5, 0.46) + vec3(0.012, 0.014, 0.01), bed);
	albedo *= mix(1.0, 0.58, wet * (0.55 + 0.45 * bw4.y));
	rough = mix(rough, 0.32, wet * 0.7);
	float puddle = smoothstep(0.56, 0.72, m_small + (m_tiny - 0.5) * 0.35) * bw4.y * smoothstep(0.35, 0.9, world_wet) * (1.0 - smoothstep(valley_radius - 4.0, valley_radius, r));
	albedo *= 1.0 - 0.35 * puddle;
	rough = mix(rough, 0.06, puddle);
	n = normalize(mix(n, gn, puddle));

	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

// Lambert diffuse and GGX specular, as the default, with the far shadows.
void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float shadow = 1.0;
	if (LIGHT_IS_DIRECTIONAL && ndl > 0.0) {
		float fade = smoothstep(far_shadow_start, far_shadow_full, v_distance);
		if (fade > 0.0) {
			vec3 to_sun = normalize((INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz);
			shadow = mix(1.0, terrain_shadow(v_world, to_sun), fade);
		}
	}
	vec3 radiance = LIGHT_COLOR * ATTENUATION * shadow * ndl;
	DIFFUSE_LIGHT += radiance / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float ndv = clamp(dot(NORMAL, VIEW), 1e-3, 1.0);
	float a = ROUGHNESS * ROUGHNESS;
	float a2 = a * a;
	float dd = ndh * ndh * (a2 - 1.0) + 1.0;
	float d = a2 / (PI * dd * dd);
	float k = a * 0.5;
	float g = 1.0 / ((ndl * (1.0 - k) + k) * (ndv * (1.0 - k) + k));
	float f = 0.04 + 0.96 * pow(1.0 - clamp(dot(LIGHT, h), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += radiance * d * g * f * 0.25 * SPECULAR_AMOUNT;
}
