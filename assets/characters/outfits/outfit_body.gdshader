// Clothes, skin, hair line and face painted onto the X Bot body (both the
// surface and the joints mesh), driven by an Appearance (CharacterDresser).
//
// Every vertex carries its rest (T-pose) position in metres in CUSTOM0
// (CharacterDresser bakes it once per mesh). Garments are shapes in that rest
// space: a sleeve ends at a distance along the arm, trousers at a height, the
// gi's crossed collar is a V and a diagonal. So hems are crisp lines that ride
// the skinned body through every pose, and nothing can clip: the cloth IS the
// surface. Loose cloth, flared trousers and the build are a push along the
// skinned normal in vertex(), smooth across the hem so the surface never steps.
//
// Rest landmarks (m): neck base 1.50, shoulder joint |x| 0.15, elbow 0.43,
// wrist 0.71, knuckles 0.80; hips 1.04, crotch 0.75, knee 0.53, ankle 0.09.
shader_type spatial;
render_mode cull_back;

uniform vec3 skin_color : source_color = vec3(0.83, 0.63, 0.49);
uniform vec3 top_color : source_color = vec3(0.13, 0.15, 0.32);
uniform vec3 bottom_color : source_color = vec3(0.11, 0.11, 0.12);
uniform vec3 accent_color : source_color = vec3(0.84, 0.81, 0.73);
uniform vec3 hair_color : source_color = vec3(0.04, 0.04, 0.05);
uniform vec3 wrap_color : source_color = vec3(0.86, 0.83, 0.76);
uniform vec3 shoe_color : source_color = vec3(0.09, 0.08, 0.08);
uniform float joints = 0.0;
uniform sampler2D weave : filter_linear_mipmap, repeat_enable;

// Top: where the sleeve ends along the arm (|x|), the hem height, the neckline
// (0 crossed gi, 1 round, 2 standing collar, 3 open vest, 4 tank scoop).
uniform float sleeve_end = 0.56;
uniform float top_hem = 0.86;
uniform int neckline = 0;
uniform float top_loose = 0.008;
uniform float sleeve_flare = 0.012;
// Trousers: hem height, how loose, flare at the hem, gathered (wrap pants).
uniform float pants_hem = 0.08;
uniform float pants_loose = 0.006;
uniform float pants_flare = 0.02;
uniform float pants_gather = 0.0;
uniform float pleats = 0.0;
// Wraps: from this distance along the arm out to the knuckles (0 = none), and
// from the ankle up to this height on the shin (0 = none).
uniform float wrap_arm_from = 0.0;
uniform float wrap_shin_to = 0.0;
// 0 barefoot, 1 soft shoes, 2 sandals, 3 boots.
uniform int footwear = 0;
// 0 hair painted solid on the scalp, 1 stubble.
uniform int scalp = 0;
// 0 plain, 1 strong brows, 2 calm brows, 3 scarred, 4 cheek marks.
uniform int face = 1;
// Build: push along the normal on the torso and the limbs (m, may be < 0).
uniform float bulk_torso = 0.0;
uniform float bulk_limb = 0.0;

varying vec3 v_rest;

float sstep(float a, float b, float x) {
	return smoothstep(a, b, x);
}

// 1 on the arms (T-pose, out along x), 0 on the torso and legs.
float arm_mask(vec3 r) {
	return sstep(0.155, 0.185, abs(r.x)) * sstep(1.24, 1.30, r.y);
}

float head_mask(vec3 r) {
	return sstep(1.49, 1.52, r.y) * (1.0 - arm_mask(r));
}

// Top coverage (soft at the edges by `e`).
float top_mask(vec3 r, float e) {
	float arm = arm_mask(r);
	float ax = abs(r.x);
	float body = sstep(top_hem - e, top_hem + e, r.y);
	float sleeve = 1.0 - sstep(sleeve_end - e, sleeve_end + e, ax);
	// Sleeveless tops still cover the shoulder cap.
	float m = body * mix(1.0, sleeve, arm);
	float front = sstep(0.0, 0.04, r.z);
	// The collar sits at the neck; out over the shoulders the cloth carries on up.
	float neck = mix(1.5, 1.62, sstep(0.06, 0.1, ax));
	if (neckline == 2) {
		neck = 1.585;
	} else if (neckline == 1) {
		neck = mix(mix(1.49, 1.465, front), 1.62, sstep(0.07, 0.1, ax));
	} else if (neckline == 4) {
		neck = mix(1.46, 1.40, front * (1.0 - sstep(0.08, 0.11, ax)));
	}
	m *= 1.0 - sstep(neck - e, neck + e, r.y);
	if (neckline == 0) {
		// The gi's V, down to the sternum.
		float v = (r.y - 1.31) * 0.42;
		m *= 1.0 - front * sstep(-e, e, v - ax) * sstep(1.30, 1.32, r.y);
	} else if (neckline == 3) {
		// Open vest: a gap down the front that widens a little to the hem.
		float gap = 0.03 + (r.y - top_hem) * 0.07;
		m *= 1.0 - front * (1.0 - sstep(gap - e, gap + e, ax)) * (1.0 - arm);
	}
	if (neckline == 4) {
		// Tank: deep arm holes.
		float hole = sstep(0.115, 0.13, ax) * sstep(1.33, 1.36, r.y);
		m *= 1.0 - hole;
	}
	return clamp(m, 0.0, 1.0);
}

float pants_mask(vec3 r, float e) {
	float legs = 1.0 - sstep(1.12 - e, 1.12 + e, r.y);
	return legs * sstep(pants_hem - e, pants_hem + e, r.y) * (1.0 - arm_mask(r));
}

float hand_wrap_mask(vec3 r, float e) {
	if (wrap_arm_from <= 0.0) {
		return 0.0;
	}
	float ax = abs(r.x);
	return arm_mask(r) * sstep(wrap_arm_from - e, wrap_arm_from + e, ax) * (1.0 - sstep(0.80 - e, 0.80 + e, ax));
}

float shin_wrap_mask(vec3 r, float e) {
	if (wrap_shin_to <= 0.0) {
		return 0.0;
	}
	return (1.0 - sstep(wrap_shin_to - e, wrap_shin_to + e, r.y)) * sstep(0.055 - e, 0.055 + e, r.y) * (1.0 - arm_mask(r));
}

float shoe_mask(vec3 r, float e) {
	if (footwear == 1) {
		return 1.0 - sstep(0.095 - e, 0.095 + e, r.y);
	}
	if (footwear == 3) {
		return 1.0 - sstep(0.30 - e, 0.30 + e, r.y);
	}
	if (footwear == 2) {
		// Sandals: a sole and two straps.
		float sole = 1.0 - sstep(0.012 - e, 0.012 + e, r.y);
		float strap_toe = (1.0 - sstep(0.008, 0.012, abs(r.z - 0.10))) * (1.0 - sstep(0.06, 0.065, r.y));
		float strap_ankle = (1.0 - sstep(0.008, 0.012, abs(r.y - 0.075)));
		return max(sole, max(strap_toe, strap_ankle)) * (1.0 - sstep(0.11, 0.12, r.y));
	}
	return 0.0;
}

float hair_mask(vec3 r, float e) {
	float back = sstep(0.07, -0.05, r.z);
	float line = mix(1.748, 1.605, back);
	// Sideburns down in front of where ears would be.
	float side = sstep(0.064, 0.074, abs(r.x)) * sstep(-0.04, -0.01, r.z) * (1.0 - sstep(0.04, 0.07, r.z));
	line = mix(line, min(line, 1.672), side);
	return head_mask(r) * sstep(line - e, line + e, r.y);
}

// Distance-based stroke between two points in the (x, y) face plane.
float stroke(vec2 p, vec2 a, vec2 b, float w, float e) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return 1.0 - sstep(w - e, w + e, length(pa - ba * h));
}

// Face marks: rgb = colour, a = coverage.
vec4 face_paint(vec3 r, float e) {
	if (face == 0) {
		return vec4(0.0);
	}
	float front = sstep(0.085, 0.1, r.z) * head_mask(r);
	if (front <= 0.0) {
		return vec4(0.0);
	}
	vec2 p = vec2(abs(r.x), r.y);
	float k = 0.0;
	vec3 col = hair_color * 0.8;
	// Eyes: a dark upper lash line over a small dark iris.
	float eye_x = (p.x - 0.031) / 0.0155;
	float lid = 1.6655 + 0.0045 * (1.0 - eye_x * eye_x);
	float lash = (1.0 - sstep(0.85, 1.0, abs(eye_x))) * (1.0 - sstep(0.0011, 0.0018, abs(p.y - lid)));
	float iris = 1.0 - sstep(0.0036, 0.0046, length((p - vec2(0.030, 1.6635)) * vec2(1.0, 1.25)));
	k = max(lash, iris * 0.9);
	if (face == 1) {
		k = max(k, stroke(p, vec2(0.013, 1.6835), vec2(0.049, 1.6915), 0.0032, e));
	} else if (face == 2) {
		k = max(k, stroke(p, vec2(0.015, 1.689), vec2(0.047, 1.6915), 0.0018, e));
	} else if (face == 3) {
		k = max(k, stroke(p, vec2(0.014, 1.686), vec2(0.048, 1.6905), 0.0024, e));
	}
	vec4 out_c = vec4(col, k * front);
	if (face == 3 && r.x > 0.0) {
		// A pale scar down through the left brow and cheek.
		float s = stroke(vec2(r.x, r.y), vec2(0.044, 1.705), vec2(0.026, 1.632), 0.0016, e) * front;
		out_c = mix(out_c, vec4(skin_color * vec3(1.18, 1.02, 1.0) + 0.06, 1.0), s);
	}
	if (face == 4) {
		float m = 0.0;
		for (int i = 0; i < 2; i++) {
			float y = 1.636 - float(i) * 0.008;
			m = max(m, stroke(p, vec2(0.046, y), vec2(0.064, y - 0.002), 0.0016, e));
		}
		out_c = mix(out_c, vec4(accent_color, 1.0), m * front);
	}
	return out_c;
}

float push_amount(vec3 r) {
	float arm = arm_mask(r);
	float ax = abs(r.x);
	float top = top_mask(r, 0.012);
	float pants = pants_mask(r, 0.02) * (1.0 - top);
	float torso = (1.0 - arm) * sstep(0.95, 1.05, r.y) * (1.0 - head_mask(r));
	float legs = (1.0 - arm) * (1.0 - sstep(0.95, 1.05, r.y));
	float front = sstep(-0.02, 0.08, r.z);
	// Build: the torso fills out (more at the belly), the limbs a little.
	float hands = arm * sstep(0.68, 0.72, ax);
	float feet = 1.0 - sstep(0.08, 0.12, r.y);
	float push = bulk_torso * torso * (0.7 + 0.5 * front) + bulk_limb * (arm + legs) * (1.0 - hands) * (1.0 - feet);
	// Clothed, the mannequin's ball-jointed waist fills out like a body.
	float waist = exp(-pow((r.y - 1.155) / 0.045, 2.0)) * (1.0 - arm);
	push += top * waist * 0.032;
	// Cloth stands off the skin; sleeves flare toward the cuff.
	float sleeve_t = arm * sstep(0.2, max(sleeve_end, 0.21), ax);
	push += top * (top_loose + sleeve_flare * sleeve_t);
	if (neckline == 2) {
		push += top * sstep(1.49, 1.51, r.y) * 0.006;
	}
	// Trousers: loose, flaring toward the hem, or gathered just above it.
	float down = 1.0 - sstep(pants_hem, 0.8, r.y);
	float gather = pants_gather > 0.0 ? sstep(pants_hem, pants_hem + pants_gather, r.y) : 1.0;
	push += pants * (pants_loose + pants_flare * down * down * gather);
	push += hand_wrap_mask(r, 0.01) * 0.0025 * (1.0 - top) + shin_wrap_mask(r, 0.01) * 0.003 * (1.0 - pants);
	if (footwear == 3) {
		push += shoe_mask(r, 0.01) * 0.006;
	}
	return push;
}

void vertex() {
	v_rest = CUSTOM0.xyz;
	float scale = length(MODEL_MATRIX[0].xyz);
	VERTEX += NORMAL * push_amount(v_rest) / max(scale, 1e-6);
}

void fragment() {
	vec3 r = v_rest;
	float e = 0.0015;
	float slub = texture(weave, UV * vec2(9.0, 14.0)).r;
	float fine = texture(weave, UV * vec2(60.0, 90.0)).r;
	float ax = abs(r.x);
	float arm = arm_mask(r);

	float top = top_mask(r, e);
	float pants = pants_mask(r, e) * (1.0 - top);
	float hwrap = hand_wrap_mask(r, e) * (1.0 - top);
	float swrap = shin_wrap_mask(r, e) * (1.0 - pants);
	float shoe = shoe_mask(r, e) * (1.0 - pants);
	float hair = hair_mask(r, 0.004);

	// Folds: soft bands bunched at the elbows, knees and toward the hems.
	float along = mix(r.y, ax, arm);
	float bunch = arm > 0.5 ? exp(-pow((ax - 0.43) / 0.05, 2.0)) + 0.6 * sstep(sleeve_end - 0.12, sleeve_end, ax)
		: exp(-pow((r.y - 0.53) / 0.06, 2.0)) + 0.8 * (1.0 - sstep(pants_hem, pants_hem + 0.18, r.y));
	float fold = sin(along * 170.0 + slub * 5.0) * 0.5 + 0.5;
	float shade = 1.0 - 0.16 * bunch * fold;

	vec3 cloth_top = top_color * (0.84 + 0.26 * slub) * (0.93 + 0.14 * fine) * shade;
	vec3 cloth_bottom = bottom_color * (0.84 + 0.24 * slub) * (0.92 + 0.16 * fine) * shade;
	if (pleats > 0.0) {
		float pleat = 0.5 + 0.5 * sin(atan(r.z, r.x - sign(r.x) * 0.08) * 7.0);
		cloth_bottom *= mix(1.0, 0.78 + 0.3 * pleat, pleats);
	}
	// Collar: the gi's lapels and the coat's standing collar in the accent.
	float collar = 0.0;
	float front = sstep(0.0, 0.04, r.z);
	if (neckline == 0) {
		float v = (r.y - 1.31) * 0.42;
		float band = sstep(-e, e, ax - v) * (1.0 - sstep(0.026 - e, 0.026 + e, ax - v)) * sstep(1.30, 1.32, r.y);
		// One lapel carries on down across the body to the hip.
		float diag = (1.0 - sstep(0.013 - e, 0.013 + e, abs(r.x + (1.31 - r.y) * 0.5))) * (1.0 - sstep(1.30, 1.32, r.y));
		float back = (1.0 - front) * sstep(1.455 - e, 1.455 + e, r.y) * (1.0 - sstep(0.07 - e, 0.07 + e, ax));
		collar = max(max(band, diag) * front, back) * (1.0 - arm);
	} else if (neckline == 2) {
		collar = sstep(1.495 - e, 1.495 + e, r.y);
		collar = max(collar, front * (1.0 - sstep(0.008, 0.01, abs(r.x + 0.03))) * sstep(1.0, 1.02, r.y) * (1.0 - arm));
	} else if (neckline == 3) {
		float gap = 0.03 + (r.y - top_hem) * 0.07;
		collar = front * sstep(gap - e, gap + e, ax) * (1.0 - sstep(gap + 0.014 - e, gap + 0.014 + e, ax)) * (1.0 - arm);
	}
	vec3 collar_col = mix(accent_color, top_color * 0.55, 0.25) * (0.86 + 0.2 * slub);
	cloth_top = mix(cloth_top, collar_col, collar);
	// Stitch lines a shade darker just inside each hem.
	float hem_line = 0.0;
	hem_line = max(hem_line, arm * (1.0 - sstep(0.002, 0.004, abs(ax - (sleeve_end - 0.008)))));
	hem_line = max(hem_line, (1.0 - arm) * (1.0 - sstep(0.002, 0.004, abs(r.y - (top_hem + 0.008)))));
	cloth_top *= 1.0 - 0.3 * hem_line;
	cloth_bottom *= 1.0 - 0.3 * (1.0 - sstep(0.002, 0.004, abs(r.y - (pants_hem + 0.008))));

	// Wraps: linen strips wound on a slant.
	float wind = sin((along * 1.0 + (r.z + r.y * arm) * 0.6) * 260.0) * 0.5 + 0.5;
	vec3 linen = wrap_color * (0.86 + 0.14 * wind) * (0.92 + 0.12 * fine);
	vec3 shoes = shoe_color * (0.9 + 0.2 * fine);
	if (footwear == 3) {
		shoes = vec3(0.2, 0.12, 0.07) * (0.85 + 0.25 * slub);
	} else if (footwear == 2) {
		shoes = vec3(0.32, 0.22, 0.13) * (0.9 + 0.15 * fine);
	}

	vec3 skin = skin_color * (0.95 + 0.07 * slub);
	vec3 hair_col = hair_color * (0.85 + 0.3 * fine);
	if (scalp == 1) {
		hair_col = mix(skin, hair_color, 0.42 + 0.2 * fine);
	}
	vec3 col = mix(skin, hair_col, hair);
	vec4 fp = face_paint(r, 0.0006);
	col = mix(col, fp.rgb, fp.a);
	float cloth = 0.0;
	col = mix(col, cloth_bottom, pants);
	col = mix(col, cloth_top, top);
	col = mix(col, linen, max(hwrap, swrap));
	col = mix(col, shoes, shoe);
	cloth = clamp(pants + top + hwrap + swrap + shoe, 0.0, 1.0);
	if (joints > 0.5) {
		col *= 0.82;
	}
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.55, 0.42, hair * (1.0 - float(scalp))), 0.9, cloth);
	SPECULAR = mix(0.4, 0.22, cloth);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// A soft sheen across cloth at grazing angles, a warm one across the skin.
	EMISSION = (mix(skin_color * vec3(1.0, 0.6, 0.5) * 0.05, col * 0.12, cloth)) * rim;
}
