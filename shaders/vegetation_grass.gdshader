// Grass tufts placed on the GPU. Every chunk of a layer shares one MultiMesh
// (a grid of patches, each a grid of tufts; UV2 is the tuft's spot in its
// patch); the chunk nodes follow the camera. Here each
// tuft finds its world spot, its ground height and its density (from the
// baked vegetation field, the gameplay footprints and the paths), shrinks
// away with distance, and leans with wind, the player and Ren.
shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

#include "res://shaders/vegetation_common.gdshaderinc"

// R: ground height, G: grass density, B: meadow tallness, A: flowers.
uniform sampler2D field_tex : filter_linear, repeat_disable;
uniform vec4 field_rect = vec4(-160.0, -160.0, 320.0, 320.0);
uniform float spacing = 0.3;
// This layer appears between fade_in.x and fade_in.y metres from the camera
// and fades out between fade_out.x and fade_out.y.
uniform vec2 fade_in = vec2(-2.0, -1.0);
uniform vec2 fade_out = vec2(18.0, 24.0);
uniform float density_scale = 1.0;
uniform float width_scale = 1.0;
uniform vec2 short_height = vec2(0.11, 0.22);
uniform vec2 tall_height = vec2(0.4, 0.8);
// 1: flowers, which read the field's A channel instead of G.
uniform float flower_layer = 0.0;
uniform vec3 color_root : source_color = vec3(0.06, 0.09, 0.02);
uniform vec3 color_tip : source_color = vec3(0.38, 0.45, 0.11);
uniform vec3 color_dry : source_color = vec3(0.52, 0.47, 0.2);
uniform vec3 color_lush : source_color = vec3(0.22, 0.36, 0.07);
// Ground colour the far tufts melt into.
uniform vec3 color_far : source_color = vec3(0.22, 0.25, 0.05);

uniform vec4 footprints[16];
uniform int footprint_count = 0;
uniform float footprint_margin = 0.3;
uniform vec2 path_ends[12];
uniform int path_count = 0;
uniform float landmark_ring = 45.0;
uniform float landmark_radius = 1.2;
// The same footprints and pillars (R, 1 = no grass) and the paths (G, the
// path amount) baked into a texture over `clear_rect` (x, z, w, h) by
// vegetation.gd: one fetch instead of the loops for every blade vertex.
// Outside the rect there is nothing to keep clear. w = 0: use the loops.
uniform sampler2D clear_tex : filter_linear, repeat_disable;
uniform vec4 clear_rect = vec4(0.0);

varying vec3 v_normal;
varying float v_t;
varying vec3 v_color;
varying float v_far;

bool blocked(vec2 p) {
	for (int i = 0; i < footprint_count; i++) {
		vec4 r = footprints[i];
		if (p.x > r.x - footprint_margin && p.x < r.x + r.z + footprint_margin
				&& p.y > r.y - footprint_margin && p.y < r.y + r.w + footprint_margin) {
			return true;
		}
	}
	float rr = length(p);
	if (abs(rr - landmark_ring) < landmark_radius + footprint_margin) {
		float step_a = 6.2831853 / 12.0;
		float a = round(atan(p.y, p.x) / step_a) * step_a;
		if (distance(vec2(cos(a), sin(a)) * rr, p) < landmark_radius + footprint_margin) {
			return true;
		}
	}
	return false;
}

float path_amount(vec2 p) {
	float best = 1e6;
	for (int i = 0; i < path_count; i++) {
		vec2 b = path_ends[i];
		float t = clamp(dot(p, b) / dot(b, b), 0.0, 1.0);
		best = min(best, distance(p, b * t));
	}
	return 1.0 - smoothstep(0.8, 2.6, best);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz + vec3(UV2.x, 0.0, UV2.y);
	vec3 local = VERTEX - origin;
	vec2 cell = origin.xz;
	float rank = veg_hash_f(cell, 3.0);
	float d = distance(cell, CAMERA_POSITION_WORLD.xz);
	float layer = smoothstep(fade_in.x, fade_in.y, d) * (1.0 - smoothstep(fade_out.x, fade_out.y, d));
	// Cheap rejection first: most far tufts stop here.
	float grow = clamp((layer * density_scale - rank) * 8.0, 0.0, 1.0);
	float h1 = 0.0, h4 = 0.0, h5 = 0.0, path = 0.0;
	vec2 base = cell;
	vec4 field = vec4(0.0);
	if (grow > 0.0) {
		h1 = veg_hash_f(cell, 1.0);
		float h2 = veg_hash_f(cell, 2.0);
		h4 = veg_hash_f(cell, 4.0);
		h5 = veg_hash_f(cell, 5.0);
		base = cell + (vec2(h1, h2) - 0.5) * spacing * 0.95;
		field = textureLod(field_tex, (base - field_rect.xy) / field_rect.zw, 0.0);
		bool baked = clear_rect.z > 0.0;
		vec2 clear = vec2(0.0);
		if (baked) {
			vec2 cuv = (base - clear_rect.xy) / clear_rect.zw;
			if (cuv.x > 0.0 && cuv.y > 0.0 && cuv.x < 1.0 && cuv.y < 1.0) {
				clear = textureLod(clear_tex, cuv, 0.0).rg;
			}
			path = clear.g;
		} else {
			path = path_count > 0 ? path_amount(base) : 0.0;
		}
		float density = mix(field.g, field.a, flower_layer) * density_scale;
		density *= 1.0 - mix(0.82, 1.0, flower_layer) * path;
		grow = clamp((layer * density - rank) * 8.0, 0.0, 1.0);
		if (grow > 0.0 && (baked ? clear.r > 0.5 : blocked(base))) {
			grow = 0.0;
		}
	}
	float ground = field.r;
	if (grow <= 0.0) {
		VERTEX = vec3(0.0, -10000.0, 0.0);
		v_normal = vec3(0.0, 1.0, 0.0);
		v_t = 0.0;
		v_color = vec3(0.0);
		v_far = 0.0;
	} else {
		float tall = field.b * (1.0 - path);
		float height = mix(mix(short_height.x, short_height.y, h4), mix(tall_height.x, tall_height.y, h4), tall);
		height *= (1.0 - 0.45 * path) * mix(0.55, 1.0, grow);
		float wscale = width_scale * mix(1.0, 1.7, tall) * mix(0.6, 1.0, grow);
		float yaw = h5 * 6.2831853;
		mat2 rot = mat2(vec2(cos(yaw), sin(yaw)), vec2(-sin(yaw), cos(yaw)));
		vec2 lxz = rot * local.xz * wscale;
		float ly = local.y;

		vec2 lean = veg_wind_lean(base, TIME, h4 + COLOR.r * 0.2) * mix(1.0, 1.6, tall);
		lean += veg_interaction_lean(base, ground, TIME, h4);
		// The blade's own lean, turned with the tuft.
		lean += rot * (COLOR.gb * 2.0 - 1.0) * (1.0 - flower_layer * 0.7);
		vec3 arc = veg_arc(lean, ly, height);
		VERTEX = vec3(base.x + lxz.x, ground - 0.02, base.y + lxz.y) + arc;

		// Mostly-up normals (soft, field-like lighting), tilted with the lean.
		vec3 n = NORMAL;
		n.xz = rot * n.xz;
		vec3 up = normalize(vec3(lean.x * 0.6, 1.0, lean.y * 0.6));
		v_normal = normalize(mix(up, n, 0.25));
		v_t = UV.y;

		// Colour: patchy lush / dry areas, per-tuft variation.
		float patch = veg_vnoise(base * 0.11) * 0.6 + veg_vnoise(base * 0.37 + 3.0) * 0.4;
		vec3 tip = mix(color_lush, color_tip, smoothstep(0.25, 0.75, patch));
		tip = mix(tip, color_dry, smoothstep(0.62, 0.95, patch) * 0.6 + tall * 0.25 + path * 0.3);
		tip *= 0.85 + 0.3 * h1;
		vec3 petal = h1 < 0.4 ? vec3(0.92, 0.9, 0.84) : (h1 < 0.72 ? vec3(0.95, 0.74, 0.16) : (h1 < 0.88 ? vec3(0.56, 0.42, 0.85) : vec3(0.9, 0.5, 0.62)));
		v_color = mix(tip, petal, flower_layer * COLOR.a);
		v_far = smoothstep(fade_out.x * 0.4, fade_out.y, d);
	}
}

void fragment() {
	float t = v_t;
	vec3 col = mix(color_root, v_color, max(smoothstep(0.0, 0.85, t), step(0.5, flower_layer) * step(0.9, t)));
	col = mix(col, color_far, v_far * 0.45 * (1.0 - flower_layer));
	ALBEDO = col;
	AO = mix(0.35, 1.0, smoothstep(0.0, 0.7, t));
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = 0.82;
	SPECULAR = 0.28;
	BACKLIGHT = col * 0.55 * t;
	NORMAL = normalize((VIEW_MATRIX * vec4(v_normal, 0.0)).xyz);
}
