shader_type spatial;
// Shared PBR surface for the training compound's stone, timber and plaster.
// Textures are either mapped by the mesh's metre UVs (ArchMesh) or projected
// along the dominant axis (world space for static pieces, so neighbouring
// blocks continue seamlessly; object space for moving or tilted ones). On top:
// per-object tone variation, large-scale mottling, grime near the ground,
// rain streaks, moss on north- and up-facing faces, worn edges, flagstone
// joints and raked-gravel rings.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 tint : source_color = vec3(1.0);
uniform float desaturate : hint_range(0.0, 1.0) = 0.0;
uniform float contrast = 1.0;
// Pulls every texel's brightness toward flatten_level (keeps hue): evens out chips.
uniform float flatten = 0.0;
uniform float flatten_level = 0.6;
uniform float ao_strength = 1.0;
// Metres covered by one repeat of the textures.
uniform float tile_size = 1.0;
// Use the mesh UVs (metres) instead of projecting.
uniform bool mesh_uv = false;
// When projecting: world space (static, seamless) or object space.
uniform bool world_mapping = true;
uniform float normal_depth = 1.0;
uniform float rough_scale = 1.0;
uniform float rough_bias = 0.0;
uniform float specular_amount = 0.5;
uniform float metal = 0.0;

uniform float variation = 0.08;
uniform float macro = 0.12;
uniform float macro_scale = 0.35;

uniform float grime = 0.4;
uniform float grime_height = 0.6;
uniform vec3 grime_color : source_color = vec3(0.20, 0.16, 0.12);

uniform float streaks = 0.0;
uniform float streak_top = 4.0;
uniform float streak_length = 2.2;

uniform float moss = 0.0;
uniform float moss_up = 0.4;
uniform float moss_height = 2.5;
uniform vec3 moss_color : source_color = vec3(0.22, 0.27, 0.10);

uniform float edge_wear = 0.0;
uniform float edge_width = 0.04;
uniform vec3 wear_color : source_color = vec3(0.70, 0.66, 0.60);

// Flagstone joints on up-facing faces (cell size in metres, 0 = off).
uniform float paving = 0.0;
uniform float joint_width = 0.008;
// Rings raked into gravel around a point (x, z), ring spacing in metres.
uniform float rake = 0.0;
uniform vec2 rake_center = vec2(0.0);
uniform float rake_inner = 0.0;

instance uniform vec3 box_half = vec3(0.0);
instance uniform float seed = 0.0;

varying vec3 w_pos;
varying vec3 w_nrm;
varying vec3 o_pos;
varying vec3 o_nrm;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x),
			mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x),
			mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.07 + 13.1) * 0.3 + vnoise(p * 4.13 + 7.7) * 0.15;
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	o_pos = VERTEX;
	o_nrm = NORMAL;
}

void fragment() {
	vec3 wn = normalize(w_nrm);
	vec3 origin = MODEL_MATRIX[3].xyz;
	float rnd = seed != 0.0 ? fract(seed * 7.137) : hash12(origin.xz * 1.37 + origin.y * 0.71);

	vec2 uv;
	vec3 proj_n;
	vec3 proj_t;
	vec3 proj_b;
	bool manual_normal = !mesh_uv;
	if (mesh_uv) {
		uv = UV / tile_size + vec2(rnd * 3.7, rnd * 5.3);
	} else {
		vec3 p = world_mapping ? w_pos : o_pos + vec3(seed * 1.7, seed * 2.3, seed * 0.9);
		vec3 n = world_mapping ? wn : normalize(o_nrm);
		vec3 an = abs(n);
		if (an.x >= an.y && an.x >= an.z) {
			uv = vec2(p.z * -sign(n.x), -p.y);
			proj_t = vec3(0.0, 0.0, -sign(n.x));
			proj_b = vec3(0.0, 1.0, 0.0);
			proj_n = vec3(sign(n.x), 0.0, 0.0);
		} else if (an.y >= an.z) {
			uv = vec2(p.x, p.z * sign(n.y));
			proj_t = vec3(1.0, 0.0, 0.0);
			proj_b = vec3(0.0, 0.0, -sign(n.y));
			proj_n = vec3(0.0, sign(n.y), 0.0);
		} else {
			uv = vec2(p.x * sign(n.z), -p.y);
			proj_t = vec3(sign(n.z), 0.0, 0.0);
			proj_b = vec3(0.0, 1.0, 0.0);
			proj_n = vec3(0.0, 0.0, sign(n.z));
		}
		uv /= tile_size;
		uv += vec2(0.37, 0.61) * rnd * 4.0 * (world_mapping ? 0.0 : 1.0);
	}

	vec3 alb = texture(albedo_tex, uv).rgb;
	vec3 arm = texture(arm_tex, uv).rgb;
	vec3 nm = vec3(texture(normal_tex, uv).xy * 2.0 - 1.0, 0.0);
	nm.z = sqrt(max(0.0, 1.0 - dot(nm.xy, nm.xy)));

	float lum = dot(alb, vec3(0.299, 0.587, 0.114));
	alb = mix(alb, vec3(lum), desaturate);
	alb = mix(alb, alb * (flatten_level / max(lum, 0.04)), flatten);
	alb = pow(alb, vec3(contrast)) * tint;
	alb *= 1.0 + (rnd - 0.5) * 2.0 * variation;
	float mac = fbm(w_pos * macro_scale);
	alb *= 1.0 + (mac - 0.5) * 2.0 * macro;

	float rough = clamp(arm.g * rough_scale + rough_bias, 0.04, 1.0);
	float ao = mix(1.0, arm.r, ao_strength);

	// Flagstone joints on top faces.
	if (paving > 0.0 && wn.y > 0.7) {
		vec2 q = w_pos.xz / vec2(paving, paving * 0.72);
		float row = floor(q.y);
		q.x += hash12(vec2(row, 3.1)) * 0.9;
		vec2 cell = floor(q);
		vec2 f = fract(q) * vec2(paving, paving * 0.72);
		vec2 edge = min(f, vec2(paving, paving * 0.72) - f);
		float d = min(edge.x, edge.y);
		float joint = 1.0 - smoothstep(joint_width * 0.5, joint_width * 1.6, d);
		float stone = hash12(cell + row * 7.3);
		alb *= 0.9 + stone * 0.2;
		alb = mix(alb, alb * 0.35, joint);
		rough = mix(rough, 1.0, joint);
		ao *= 1.0 - joint * 0.5;
	}

	// Raked rings in gravel.
	if (rake > 0.0) {
		float r = length(w_pos.xz - rake_center);
		float ring = sin((r - rake_inner) / rake * 6.2831853);
		float active = smoothstep(rake_inner, rake_inner + 0.1, r);
		nm.x += cos((r - rake_inner) / rake * 6.2831853) * 0.6 * active;
		alb *= 1.0 + ring * 0.12 * active;
	}

	// Worn edges (boxes that pass their half size).
	if (edge_wear > 0.0 && box_half.x > 0.0) {
		vec3 e = box_half - abs(o_pos);
		float a = min(e.x, min(e.y, e.z));
		float c = max(e.x, max(e.y, e.z));
		float b = e.x + e.y + e.z - a - c;
		float n = vnoise(o_pos * 23.0 + seed);
		float w = 1.0 - smoothstep(0.0, edge_width, b + (n - 0.5) * edge_width * 1.2);
		alb = mix(alb, alb * 0.55 + wear_color * 0.45, w * edge_wear);
		rough = mix(rough, min(1.0, rough + 0.15), w * edge_wear);
	}

	// Rain streaks running down from the top.
	if (streaks > 0.0) {
		float below = streak_top - w_pos.y;
		float fall = smoothstep(0.0, 0.15, below) * (1.0 - smoothstep(0.0, streak_length, below));
		float along = w_pos.x * abs(wn.z) + w_pos.z * abs(wn.x);
		float s = vnoise(vec3(along * 7.0, w_pos.y * 0.6, 3.0));
		s = smoothstep(0.45, 0.9, s) * (0.6 + 0.4 * vnoise(vec3(along * 1.3, 1.0, w_pos.y * 2.0)));
		alb *= 1.0 - streaks * s * fall * (1.0 - abs(wn.y));
	}

	// Grime near the ground.
	float gn = fbm(w_pos * vec3(2.1, 3.3, 2.1));
	float g = grime * (1.0 - smoothstep(0.0, grime_height, w_pos.y + (gn - 0.5) * grime_height * 0.8));
	alb = mix(alb, alb * grime_color * 2.4, clamp(g, 0.0, 1.0));
	rough = mix(rough, 0.95, g * 0.5);

	// Moss on north-facing and upward faces.
	if (moss > 0.0) {
		float north = dot(wn, normalize(vec3(0.0, 0.3, -1.0)));
		float facing = max(north, wn.y * moss_up);
		float mn = fbm(w_pos * 1.9 + 4.0);
		float low = 1.0 - smoothstep(0.2, moss_height, w_pos.y) * 0.6;
		float m = smoothstep(0.55, 0.8, facing * 0.55 + mn * 0.75 * low + (low - 1.0) * 0.3);
		m *= moss;
		float speck = vnoise(w_pos * 37.0);
		alb = mix(alb, moss_color * (0.6 + 0.8 * mn) * (0.85 + 0.3 * speck), m);
		rough = mix(rough, 0.95, m);
		nm.xy *= 1.0 - m * 0.6;
	}

	ALBEDO = clamp(alb, 0.0, 1.0);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = specular_amount;
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;

	nm.xy *= normal_depth;
	if (manual_normal) {
		vec3 n_local = normalize(proj_n * max(nm.z, 0.05) + proj_t * nm.x + proj_b * nm.y);
		vec3 n_world;
		if (world_mapping) {
			n_world = n_local;
			// Keep the geometric normal's tilt (chamfers, slopes).
			n_world = normalize(wn + (n_local - proj_n));
		} else {
			vec3 on = normalize(o_nrm);
			n_world = normalize((MODEL_MATRIX * vec4(normalize(on + (n_local - proj_n)), 0.0)).xyz);
		}
		NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	} else {
		NORMAL_MAP = vec3(nm.xy * 0.5 + 0.5, 1.0);
		NORMAL_MAP_DEPTH = 1.0;
	}
}
