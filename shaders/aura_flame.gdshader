// The aura's silhouette flame: one camera-facing sheet behind the body that
// draws a smooth, continuous outline of rising white flame around it, the way
// the anime draws aura: a bright, dense layer hugging the skin, a softer
// flame around it whose tongues rise, bend and thin away to nothing.
//
// The body is a set of capsules (bone segments, world space, from the CPU)
// projected onto the sheet along the camera's rays. Their 2D distance field
// is the silhouette. Flame = each capsule swept along the rising direction
// (world up plus the drift of motion, as this camera sees it) by a length
// that only depends on the column across that direction: ridged noise gives
// pointed tongues, and since every column is covered in one unbroken run up
// from the body, a tongue can never break off into a floating island. A
// sideways bend that travels up with the flow (zero at the skin, growing with
// height) makes the tongues lick and sway; the hugging layer's width breathes
// with ripples running up the sides. Tongues thin and fade to nothing at
// their tips. Everything is smooth (no thresholds), so it never pops.
//
// Ryu: each capsule carries the relative density of where it sits (1 = a
// steady Ten share). A drained capsule fades out; a concentrated one is
// thicker, brighter and churns faster.
//
// In / technique fades: the final alpha multiplies the instance's own
// (GeometryInstance3D.transparency), so fading the node fades the flame.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

const int MAX_CAPSULES = 20;

// Capsule ends in world space; a.w = radius (m), b.w = relative density.
uniform vec4 cap_a[MAX_CAPSULES];
uniform vec4 cap_b[MAX_CAPSULES];
uniform int cap_count = 0;

// 0 = none, 1 = Ten, `ren_ceiling` = full Ren (as the shells).
uniform float intensity = 1.0;
uniform float ren_ceiling = 3.5;
// Overall opacity (sight, In, ...).
uniform float opacity = 1.0;
// Width of the hugging layer outside the skin (m), at Ten and at full Ren.
uniform float ten_thickness = 0.035;
uniform float ren_thickness = 0.11;
// How far tongues reach above the body (m), at Ten and at full Ren.
uniform float ten_reach = 0.07;
uniform float ren_reach = 0.75;
uniform float ten_alpha = 0.32;
uniform float ren_alpha = 0.6;
// Upward flow speed (m/s of the noise pattern) and sway.
uniform float rise_speed = 1.0;
uniform float sway = 0.12;
// 0 = a soft outer edge, 1 = a crisper contour (Ken's held shroud).
uniform float edge_hardness = 0.0;
// How much the hugging layer's width breathes along the sides (0 = even).
uniform float ripple = 1.0;
// Extra fade of the whole sheet over the body itself (the shells cover it).
uniform float inner_fade = 0.75;
// 0..1: a Ren burst just went off: the flame swells outward and settles.
uniform float burst = 0.0;
// World-space drift of the flames (wind of motion, m), added to "up".
uniform vec3 drift = vec3(0.0);
uniform vec3 aura_color : source_color = vec3(0.92, 0.96, 1.0);
// A Hatsu being gathered or out (HatsuTint.activity): its colour flows up
// through the outer smoke in rising bands, the core at the skin stays light.
// 0 = the plain white aura (the branch below is skipped).
uniform vec3 hatsu_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float hatsu_mix = 0.0;
uniform float energy = 1.7;
uniform float noise_scale = 1.15;
uniform float focus_full = 11.0;
uniform sampler3D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

varying vec3 v_drawn;
varying vec3 v_right;
varying vec3 v_up;
varying vec3 v_normal;
varying vec3 v_center;

void vertex() {
	// Billboard around the node's origin, facing the camera, with "up" as
	// close to world up as the view allows.
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - center;
	vec3 n = normalize(to_cam);
	vec3 right = cross(vec3(0.0, 1.0, 0.0), n);
	right = length(right) < 0.001 ? vec3(1.0, 0.0, 0.0) : normalize(right);
	vec3 up = cross(n, right);
	// Pushed a little behind the body so the body draws over it.
	vec3 plane_center = center - n * 0.32;
	vec3 world = plane_center + right * VERTEX.x + up * VERTEX.y;
	v_right = right;
	v_up = up;
	v_normal = n;
	v_center = plane_center;
	// The bottom edge is drawn forward to the body's own depth, along the
	// camera's rays (so nothing moves on screen): a sheet that far behind
	// the feet would have the ground cut the flame off above them. The
	// fragment finds its point on the sheet's plane again by ray.
	vec3 cam = CAMERA_POSITION_WORLD;
	float behind = dot(cam - world, n);
	float forward = VERTEX.y < 0.0 ? 0.32 : 0.0;
	vec3 drawn = cam + (world - cam) * (max(behind - forward, 0.05) / max(behind, 0.05));
	v_drawn = drawn;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(drawn, 1.0);
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
	return length(pa - ba * h);
}

// Distance from p to the parallelogram a, b, b + u, a + u (0 inside).
float sweep_dist(vec2 p, vec2 a, vec2 b, vec2 u) {
	vec2 e = b - a;
	float c = e.x * u.y - e.y * u.x;
	if (abs(c) > 1e-5) {
		vec2 pa = p - a;
		float s = (pa.x * u.y - pa.y * u.x) / c;
		float t = (e.x * pa.y - e.y * pa.x) / c;
		if (s > 0.0 && s < 1.0 && t > 0.0 && t < 1.0) {
			return 0.0;
		}
	}
	return min(min(seg_dist(p, a, b), seg_dist(p, a + u, b + u)), min(seg_dist(p, a, a + u), seg_dist(p, b, b + u)));
}


// A capsule's ends and radius on the sheet, projected along the camera's
// rays (`dp`: the sheet's signed distance from the camera along its normal).
void project(vec4 a4, vec4 b4, vec3 cam, float dp, out vec2 a, out vec2 b, out float r) {
	float da = dot(a4.xyz - cam, v_normal);
	float db = dot(b4.xyz - cam, v_normal);
	vec3 pa = cam + (a4.xyz - cam) * (dp / min(da, -0.05));
	vec3 pb = cam + (b4.xyz - cam) * (dp / min(db, -0.05));
	a = vec2(dot(pa - v_center, v_right), dot(pa - v_center, v_up));
	b = vec2(dot(pb - v_center, v_right), dot(pb - v_center, v_up));
	r = a4.w * dp / min(0.5 * (da + db), -0.05);
}

// Drained limbs thin faster than their share (as the shells do).
float presence_of(float dens) {
	return clamp(pow(clamp(dens, 0.0, 1.0), 1.6) * max(dens, 1.0), 0.0, 1.0);
}

float focus_of(float dens) {
	return clamp(log(max(dens, 1.0)) / log(focus_full), 0.0, 1.0);
}


void fragment() {
	vec3 cam = CAMERA_POSITION_WORLD;
	float ren = clamp((intensity - 1.0) / max(ren_ceiling - 1.0, 0.001), 0.0, 1.0);
	float base = clamp(intensity, 0.0, 1.0);
	float thick = mix(ten_thickness, ren_thickness, ren) * (1.0 + 2.2 * burst);
	float reach = mix(ten_reach, ren_reach, ren) * (1.0 + 0.5 * burst);
	// This fragment's point on the sheet's plane (the drawn quad is tilted).
	vec3 ray = v_drawn - cam;
	vec3 on_plane = cam + ray * (dot(v_center - cam, v_normal) / min(dot(ray, v_normal), -1e-4));
	vec2 q = vec2(dot(on_plane - v_center, v_right), dot(on_plane - v_center, v_up));
	float t = TIME * rise_speed;

	// The direction flames rise on the sheet: world up plus the wind of
	// motion, as this camera sees it (short from high above, never zero).
	vec3 rise_w = vec3(0.0, 1.0, 0.0) + drift;
	vec2 rise = vec2(dot(rise_w, v_right), dot(rise_w, v_up));
	float rise_len = length(rise);
	vec2 dir = rise_len > 1e-4 ? rise / rise_len : vec2(0.0, 1.0);
	vec2 perp = vec2(dir.y, -dir.x);
	float rise_scale = clamp(rise_len, 0.45, 1.6);
	float h = dot(q, dir);
	float c = dot(q, perp);

	// Pass 1: the distance to the body (the bend below needs it first).
	// The capsules are projected again in pass 2 rather than kept in local
	// arrays: recomputing is cheaper on the GPU than holding them.
	float dp = dot(v_center - cam, v_normal);
	float dmin = 1e3;
	float dall = 1e3;
	float inside = 0.0;
	float glow = 0.0;
	for (int i = 0; i < MAX_CAPSULES; i++) {
		if (i >= cap_count) {
			break;
		}
		vec2 a;
		vec2 b;
		float r;
		project(cap_a[i], cap_b[i], cam, dp, a, b, r);
		float dens = cap_b[i].w;
		float presence = presence_of(dens);
		float d0 = seg_dist(q, a, b) - r;
		dall = min(dall, d0);
		if (presence > 0.05) {
			dmin = min(dmin, d0);
		}
		// Only deep inside a capsule (along the bone, where the body surely
		// is): near the capsule's edge the body may be slimmer than it.
		inside = max(inside, 1.0 - smoothstep(-0.6 * r, -0.3 * r, d0));
		float focus = focus_of(dens);
		glow = max(glow, focus * (1.0 - smoothstep(-0.01, thick * (1.0 + 1.6 * focus) * 2.0 * presence, d0)));
	}

	// Sideways bend: travels up with the flow, nothing at the skin, growing
	// with height above the body, so tongues lick and sway while the outline
	// at the body stays put.
	float full = max(reach * rise_scale, 0.03);
	// Most of the sheet is far from the body: nothing reaches there (the
	// tongues at most `full`, the hugging layer and glow a few `thick`).
	if (dall > max(full * 1.05, thick * 5.5) + 0.01) {
		discard;
	}
	float above = smoothstep(0.0, full, dmin);
	float sw = texture(noise_tex, vec3(c * 0.45 + 0.21, (h - t * 0.5) * 0.42, 0.13 + t * 0.025)).r - 0.5;
	float bend = sw * sway * (0.6 + 1.6 * ren) * 2.0 * above;
	vec2 qw = q + perp * bend;
	float cw = c + bend;

	// Tongue length per column: ridged noise has sharp peaks, so tongues
	// come to a point; a second, finer layer varies their heights. It never
	// drops to zero, so there's always a little lift above the body.
	float na = texture(noise_tex, vec3(cw * noise_scale * 0.5 + 0.4, t * 0.15, 0.37)).r;
	float nb = texture(noise_tex, vec3(cw * noise_scale * 1.2 + 3.1, t * 0.26, 0.71)).r;
	float ridge = clamp(1.0 - abs(na - 0.5) * 2.4, 0.0, 1.0);
	float tongue = mix(0.12, 1.0, ridge * ridge * mix(0.6, 1.15, nb));
	vec2 off = dir * full * tongue;
	float off_len = max(length(off), 1e-4);

	// Ripples running up the sides: the hugging layer's width breathes.
	float rn = texture(noise_tex, vec3(c * 0.3 + 0.6, (h - t * 0.65) * 1.2, 0.52)).r;
	float breathe = 1.0 + ripple * (smoothstep(0.2, 0.8, rn) - 0.5) * 0.6;
	float soft_from = mix(-0.01, 0.5, edge_hardness);

	// Pass 2: the hugging layer and the swept tongues (soft union).
	float hug = 0.0;
	float lift = 0.0;
	for (int i = 0; i < MAX_CAPSULES; i++) {
		if (i >= cap_count) {
			break;
		}
		float dens = cap_b[i].w;
		float presence = presence_of(dens);
		if (presence < 0.002) {
			continue;
		}
		vec2 a;
		vec2 b;
		float r;
		project(cap_a[i], cap_b[i], cam, dp, a, b, r);
		float focus = focus_of(dens);
		float k = presence * (1.0 + 0.8 * focus);
		float wh = thick * (1.0 + 1.6 * focus) * presence * breathe;
		float d0 = seg_dist(q, a, b) - r;
		// Past both this capsule's hugging layer and its tongue's tip: it
		// adds nothing here (a tongue fades out by the time it has climbed
		// off_len, and the sweep stays within off_len of the capsule).
		if (d0 > max(off_len, wh)) {
			continue;
		}
		hug = 1.0 - (1.0 - hug) * (1.0 - k * (1.0 - smoothstep(soft_from * wh, wh, d0)));
		// How far up this tongue has climbed: thinner and fainter with
		// height, gone at the tip.
		float climb = clamp(d0 / off_len, 0.0, 1.0);
		float ds = sweep_dist(qw, a, b, off) - r;
		float ws = wh * mix(1.0, 0.3, climb);
		float tongue_k = k * 0.8 * pow(1.0 - climb, 1.4);
		lift = 1.0 - (1.0 - lift) * (1.0 - tongue_k * (1.0 - smoothstep(-0.01, ws, ds)));
	}
	hug = clamp(hug, 0.0, 1.0);
	lift = clamp(lift, 0.0, 1.0);
	float flame = max(hug, lift * 0.85);
	// Soft density bands rising through the flame (never a hard carve).
	float n2 = texture(noise_tex, vec3(q.x * noise_scale * 1.7 + 0.5, (q.y - t * 0.55) * noise_scale * 0.8, 0.2 + t * 0.04)).r;
	flame *= mix(0.78, 1.0, smoothstep(0.15, 0.85, n2));
	// Over the body itself the shells do the work.
	flame *= 1.0 - inner_fade * inside;

	float alpha = flame * mix(ten_alpha, ren_alpha, ren) * base * opacity * (1.0 + 0.6 * glow);
	// Soft contact with whatever stands just behind the sheet (the ground).
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view_scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene_z = -view_scene.z / view_scene.w;
	float frag_z = -(VIEW_MATRIX * vec4(v_drawn, 1.0)).z;
	alpha *= smoothstep(0.0, 0.45, scene_z - frag_z);
	// Never a hard cut at the sheet's border.
	alpha *= smoothstep(0.0, 0.07, UV.x) * smoothstep(1.0, 0.93, UV.x) * smoothstep(0.0, 0.07, UV.y) * smoothstep(1.0, 0.95, UV.y);

	// A bright, dense core at the skin; the outer flame cools to a soft
	// blue-white where it thins, which also keeps its edge readable against
	// a bright sky.
	float core = smoothstep(0.3, 0.95, hug);
	vec3 tint = mix(aura_color * vec3(0.78, 0.88, 1.0), vec3(1.0), core);
	if (hatsu_mix > 0.002) {
		// Coloured smoke, not a recolour: rising noise bands carry the colour
		// up the tongues (more of it where the flame thins), a soft remainder
		// everywhere; the dense core keeps most of its white.
		float hb = texture(noise_tex, vec3(q.x * noise_scale * 0.9 + 2.3, (q.y - t * 0.8) * noise_scale * 0.55, 0.61 + t * 0.03)).r;
		float bands = mix(0.5, 1.0, smoothstep(0.3, 0.72, hb));
		float thin = mix(1.0, 0.4, core);
		vec3 hot = mix(hatsu_color, vec3(1.0), core * 0.55);
		tint = mix(tint, hot, clamp(hatsu_mix * bands * thin, 0.0, 1.0));
	}
	ALBEDO = tint * energy * (mix(0.88, 1.3, core) + 0.5 * ren * core + 1.6 * glow);
	ALPHA *= clamp(alpha, 0.0, 1.0);
}
