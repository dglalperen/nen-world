// Water in the divination glass. The mesh only carries directions and roles
// (see DivinationMeshes.water_body); this shader builds the real shape for the
// current level: tapered to the glass, a meniscus climbing the wall, a dome
// above the rim when it overflows, trembling under Ren, rings from a dipped
// finger or a drifting leaf.
//
// Seen from the side, a cylinder of water is a lens: the scene behind appears
// mirrored left-to-right and squeezed. The side reads the screen mirrored
// around the glass axis; the surface refracts by its normal. Colour (the
// Emitter sign), the white swirl of aura poured in and the faint shimmer of a
// changed taste are layered on top.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;

// Geometry (object space, metres; the glass base sits at y = 0).
uniform float level = 0.085;
uniform float floor_y = 0.012;
uniform float r_bottom = 0.032;
uniform float r_top = 0.0405;
uniform float glass_height = 0.15;
uniform float r_rim = 0.0435;
uniform float meniscus = 0.0018;
// Overflow: the surface bulges above the rim and spreads onto it.
uniform float dome = 0.0;
uniform float rim_spread = 0.0;

// Motion.
uniform float tremble = 0.0;
// A dipped finger: x, z, seconds since, strength.
uniform vec4 dip = vec4(0.0, 0.0, 10.0, 0.0);
// A leaf moving by itself: x, z, strength of its wake.
uniform vec3 wake = vec3(0.0);

// Look.
uniform float lens = 1.25;
uniform vec3 absorb : source_color = vec3(0.90, 0.965, 0.99);
uniform float aura = 0.0;
uniform vec3 aura_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float dye = 0.0;
uniform vec3 dye_color : source_color = vec3(0.55, 0.22, 0.92);
uniform vec3 dye_left = vec3(-0.035, 0.05, 0.01);
uniform vec3 dye_right = vec3(0.035, 0.05, 0.01);
uniform float shimmer = 0.0;

varying vec3 v_obj;
varying float v_top;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x),
			mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x),
			mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

float inner_radius(float y) {
	return mix(r_bottom, r_top, clamp(y / glass_height, 0.0, 1.0));
}

float surface_radius() {
	return mix(inner_radius(min(level, glass_height)), r_rim, rim_spread);
}

// Height of the surface above `level` at object-space xz.
float surface_offset(vec2 xz, float t) {
	float rs = surface_radius();
	float r = length(xz);
	float f = clamp(r / rs, 0.0, 1.0);
	float h = meniscus * exp(-(1.0 - f) * 26.0);
	h += dome * (1.0 - f * f);
	h += tremble * (0.00045 * sin(r * 430.0 - t * 31.0)
		+ 0.0003 * sin(xz.x * 310.0 + t * 23.0) * cos(xz.y * 270.0 - t * 19.0));
	float age = dip.z;
	float from_dip = length(xz - dip.xy) - age * 0.085;
	h += dip.w * 0.0011 * exp(-age * 1.8) * sin(from_dip * 560.0) * exp(-from_dip * from_dip * 9000.0);
	float lw = length(xz - wake.xy);
	h += wake.z * 0.0004 * sin(lw * 640.0 - t * 13.0) * exp(-lw * 45.0);
	return h;
}

void vertex() {
	float role = UV2.x;
	float f = UV.x;
	vec2 dir = VERTEX.xz;
	float dl = length(dir);
	dir = dl > 1e-5 ? dir / dl : vec2(1.0, 0.0);
	float t = TIME;
	float y = mix(floor_y, level, role);
	float rr = role > 0.5 ? surface_radius() : inner_radius(floor_y);
	vec2 xz = dir * f * rr;
	if (role > 0.5) {
		y += surface_offset(xz, t);
	}
	VERTEX = vec3(xz.x, y, xz.y);
	v_top = 0.0;
	if (NORMAL.y > 0.5) {
		v_top = 1.0;
		float e = 0.0005;
		float hx = surface_offset(xz + vec2(e, 0.0), t) - surface_offset(xz - vec2(e, 0.0), t);
		float hz = surface_offset(xz + vec2(0.0, e), t) - surface_offset(xz - vec2(0.0, e), t);
		NORMAL = normalize(vec3(-hx, 2.0 * e, -hz));
	} else if (NORMAL.y < -0.5) {
		NORMAL = vec3(0.0, -1.0, 0.0);
	} else {
		float slope = (r_top - r_bottom) / glass_height;
		NORMAL = normalize(vec3(dir.x, -slope, dir.y));
	}
	v_obj = VERTEX;
}

// Dye blooming from the two palms until it fills the glass.
float dye_density(vec3 p, float t) {
	if (dye <= 0.001) {
		return 0.0;
	}
	float reach = dye * 0.11;
	vec3 warp = vec3(fbm(p * 70.0 + vec3(0.0, -t * 0.4, 0.0)), fbm(p * 70.0 + vec3(5.2, t * 0.3, 1.3)), fbm(p * 70.0 + vec3(2.1, 0.0, t * 0.35))) - 0.5;
	vec3 q = p + warp * 0.03;
	float d = min(distance(q, dye_left), distance(q, dye_right));
	float plume = smoothstep(reach, reach * 0.25, d);
	// Curling filaments inside the plume, filling in as it spreads.
	float fil = smoothstep(0.35, 0.75, fbm(q * 140.0 + vec3(0.0, t * 0.25, 0.0)));
	float dens = plume * mix(0.55 + 0.45 * fil, 1.0, smoothstep(0.5, 1.0, dye));
	return clamp(max(dens, smoothstep(0.82, 1.0, dye)), 0.0, 1.0);
}

void fragment() {
	float t = TIME;
	vec3 n = normalize(NORMAL);
	float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);

	vec2 ref_uv;
	if (v_top > 0.5) {
		ref_uv = SCREEN_UV - n.xy * 0.02;
	} else {
		vec4 axis = PROJECTION_MATRIX * (VIEW_MATRIX * (MODEL_MATRIX * vec4(0.0, v_obj.y, 0.0, 1.0)));
		vec2 c = axis.xy / axis.w * 0.5 + 0.5;
		ref_uv = vec2(c.x - (SCREEN_UV.x - c.x) * lens, SCREEN_UV.y + n.y * 0.01);
	}
	vec3 bg = textureLod(screen_tex, clamp(ref_uv, vec2(0.001), vec2(0.999)), 0.0).rgb;
	// Grazing edges of the cylinder go dark (light bends away from the eye).
	float edge = pow(1.0 - ndv, 2.0);
	vec3 col = bg * absorb * mix(1.0, 0.45, edge * (1.0 - v_top));

	float dens = dye_density(v_obj, t);
	col = mix(col, col * dye_color * 1.5 + dye_color * 0.05, dens);

	// Aura poured in: white smoke turning slowly through the water.
	if (aura > 0.001) {
		float ang = atan(v_obj.z, v_obj.x);
		vec3 sp = vec3(cos(ang + t * 0.9), v_obj.y * 30.0 - t * 0.5, sin(ang + t * 0.9)) * 2.5 + vec3(length(v_obj.xz) * 60.0);
		float smoke = smoothstep(0.42, 0.85, fbm(sp + vec3(0.0, 0.0, t * 0.3)));
		col += aura_color * aura * (0.08 + smoke * 0.5);
	}

	// A changed taste: a faint pearly glint drifting up through the water.
	if (shimmer > 0.001) {
		float band = sin(v_obj.y * 260.0 - t * 2.2 + fbm(v_obj * 90.0) * 6.0);
		float glint = pow(max(band, 0.0), 14.0);
		vec3 pearl = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + v_obj.y * 120.0 + t * 0.7);
		col += mix(vec3(1.0), pearl, 0.35) * glint * shimmer * 0.22;
	}

	// Glints of a key light on the curved side and the surface.
	vec3 r = reflect(-VIEW, n);
	col += vec3(1.0) * pow(max(dot(r, normalize(vec3(-0.45, 0.6, 0.65))), 0.0), 70.0) * 1.6;
	col += vec3(0.85, 0.9, 1.0) * edge * 0.12;

	ALBEDO = vec3(0.0);
	METALLIC = 0.0;
	ROUGHNESS = 0.035;
	SPECULAR = 0.5;
	EMISSION = col * (1.0 - fres);
	ALPHA = 1.0;
}
