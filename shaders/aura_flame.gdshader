// The aura's silhouette flame: one camera-facing sheet behind the body that
// draws a smooth, continuous outline of rising white flame around it, the way
// the anime draws aura (a soft luminous layer hugging the skin, thinning
// outward, with tongues that rise and sway).
//
// The body is a set of capsules (bone segments, world space, from the CPU)
// projected onto the sheet along the camera's rays. Their 2D distance field
// is the silhouette. Flame = each capsule swept upward (and along the drift of
// motion) by a length set by upward-scrolling, domain-warped noise: where the
// noise is strong the outline is pulled up into a tall tongue, where it's
// weak it stays close to the skin. The swept shape is exact (distance to a
// parallelogram), so tongues are continuous, and they thin and fade with
// height. Everything is smooth (no thresholds), so it never pops.
//
// Ryu: each capsule carries the relative density of where it sits (1 = a
// steady Ten share). A drained capsule fades out; a concentrated one is
// thicker, brighter and churns faster.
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
// Extra fade of the whole sheet over the body itself (the shells cover it).
uniform float inner_fade = 0.75;
// 0..1: a Ren burst just went off: the flame swells outward and settles.
uniform float burst = 0.0;
// World-space drift of the flames (wind of motion, m), added to "up".
uniform vec3 drift = vec3(0.0);
uniform vec3 aura_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float energy = 1.7;
uniform float noise_scale = 1.15;
uniform float focus_full = 11.0;
uniform sampler3D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

varying vec3 v_world;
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
	v_world = world;
	v_right = right;
	v_up = up;
	v_normal = n;
	v_center = plane_center;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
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


void fragment() {
	vec3 cam = CAMERA_POSITION_WORLD;
	float ren = clamp((intensity - 1.0) / max(ren_ceiling - 1.0, 0.001), 0.0, 1.0);
	float base = clamp(intensity, 0.0, 1.0);
	float thick = mix(ten_thickness, ren_thickness, ren) * (1.0 + 2.2 * burst);
	float reach = mix(ten_reach, ren_reach, ren) * (1.0 + 0.5 * burst);
	vec2 q = vec2(dot(v_world - v_center, v_right), dot(v_world - v_center, v_up));

	// Flow noise: scrolls upward, evolves slowly in its third axis, warped by
	// a second, broader sample so tongues bend and sway instead of sliding.
	float t = TIME * rise_speed;
	vec3 np = vec3(q.x * noise_scale, q.y * noise_scale * 0.42 - t * 0.42, t * 0.06);
	vec2 warp = vec2(texture(noise_tex, np * 0.6 + vec3(0.31, 0.0, 0.53)).r,
		texture(noise_tex, np * 0.6 + vec3(0.77, 0.19, 0.11)).r) - 0.5;
	float n = texture(noise_tex, np + vec3(warp * 0.35, 0.0)).r;
	float n2 = texture(noise_tex, np * 1.7 + vec3(0.5, -t * 0.3, 0.2)).r;
	// Tongue length: strong where the noise peaks, near nothing in its troughs.
	float tongue = smoothstep(0.32, 0.8, n);
	vec2 up2 = vec2(dot(drift, v_right), 1.0 + dot(drift, v_up));
	vec2 side = vec2(warp.x * sway * (0.4 + ren), 0.0);
	vec2 off = (up2 * reach * tongue + side);

	// Body field: the hugging layer at the skin and the swept tongues.
	float hug = 0.0;
	float lift = 0.0;
	float inside = 0.0;
	float glow = 0.0;
	float off_len = max(length(off), 1e-4);
	for (int i = 0; i < MAX_CAPSULES; i++) {
		if (i >= cap_count) {
			break;
		}
		vec4 a4 = cap_a[i];
		vec4 b4 = cap_b[i];
		// Project the ends onto the sheet along the camera's rays.
		float da = dot(a4.xyz - cam, v_normal);
		float db = dot(b4.xyz - cam, v_normal);
		float dp = dot(v_center - cam, v_normal);
		vec3 pa = cam + (a4.xyz - cam) * (dp / min(da, -0.05));
		vec3 pb = cam + (b4.xyz - cam) * (dp / min(db, -0.05));
		vec2 a = vec2(dot(pa - v_center, v_right), dot(pa - v_center, v_up));
		vec2 b = vec2(dot(pb - v_center, v_right), dot(pb - v_center, v_up));
		float r = a4.w * dp / min(0.5 * (da + db), -0.05);
		float dens = b4.w;
		// Drained limbs thin faster than their share (as the shells do).
		float presence = clamp(pow(clamp(dens, 0.0, 1.0), 1.6) * max(dens, 1.0), 0.0, 1.0);
		float focus = clamp(log(max(dens, 1.0)) / log(focus_full), 0.0, 1.0);
		float w = thick * (1.0 + 1.6 * focus) * max(presence, 0.0001);
		float d0 = seg_dist(q, a, b) - r;
		float k = presence * (1.0 + 0.8 * focus);
		// How far up this tongue has climbed: thinner and fainter with height.
		float climb = clamp(d0 / off_len, 0.0, 1.0);
		float ds = sweep_dist(q, a, b, off) - r;
		float ws = w * mix(1.0, 0.25, climb);
		float tongue_k = k * mix(0.8, 0.0, climb * climb);
		// Soft union: 1 - prod(1 - x).
		hug = 1.0 - (1.0 - hug) * (1.0 - k * (1.0 - smoothstep(-0.01, w, d0)));
		lift = 1.0 - (1.0 - lift) * (1.0 - tongue_k * (1.0 - smoothstep(-0.01, ws, ds)));
		// Only deep inside a capsule (along the bone, where the body surely
		// is): near the capsule's edge the body may be slimmer than it.
		inside = max(inside, 1.0 - smoothstep(-0.6 * r, -0.3 * r, d0));
		glow = max(glow, focus * (1.0 - smoothstep(-0.01, w * 2.0, d0)));
	}
	hug = clamp(hug, 0.0, 1.0);
	float flame = max(hug, clamp(lift, 0.0, 1.0));
	// Soft density variation inside the flame (never a hard carve).
	flame *= mix(0.72, 1.0, smoothstep(0.15, 0.85, n2));
	// Over the body itself the shells do the work.
	flame *= 1.0 - inner_fade * inside;

	float alpha = flame * mix(ten_alpha, ren_alpha, ren) * base * opacity * (1.0 + 0.6 * glow);
	// Soft contact with whatever stands just behind the sheet (the ground).
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view_scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene_z = -view_scene.z / view_scene.w;
	float frag_z = -VERTEX.z;
	alpha *= smoothstep(0.0, 0.25, scene_z - frag_z);

	// White core at the skin, a faint cool tint where it thins.
	float core = smoothstep(0.35, 1.0, flame);
	vec3 tint = mix(aura_color * vec3(0.86, 0.93, 1.0), vec3(1.0), core);
	ALBEDO = tint * energy * (1.0 + 0.5 * ren + 1.6 * glow);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
