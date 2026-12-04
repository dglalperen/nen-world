// Soft billboard particle for aura smoke (and, with `wisp` 0, dust). Colour
// and fade come from the particle's vertex colour; size from its scale.
//
// `wisp` 1 (the default): not a disc but a lick of aura smoke, the same
// language as the silhouette flame: drawn out upward into a thinning tail,
// its edge frayed by noise that flows up through it, with soft streaks
// inside. Each particle has its own shape (seeded by its index) and frays
// more as it ages. `wisp` 0: a round soft puff (dust thrown along the ground).
//
// The alpha multiplies the instance's own (GeometryInstance3D.transparency),
// so fading the node (In, HatsuTechnique.fade_tree) fades the smoke.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float energy = 1.6;
uniform float softness = 2.0;
uniform float wisp = 1.0;

varying float v_seed;
varying float v_age;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_seed = fract(sin(float(INSTANCE_ID) * 12.9898 + 4.1) * 43758.5453);
	// Particles keep their life phase in INSTANCE_CUSTOM.y (0..1).
	v_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// Up is +y.
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float d;
	float inner = 1.0;
	if (wisp > 0.001) {
		float t = TIME * 0.7 + v_seed * 17.0;
		vec2 s = vec2(v_seed * 31.0, v_seed * 13.0);
		// Fray: the outline is pushed around by noise flowing upward.
		vec2 n = vec2(vnoise(p * 1.25 + s + vec2(0.0, -t)), vnoise(p * 1.25 + s.yx + vec2(5.2, -t * 1.13))) - 0.5;
		float fray = mix(0.3, 0.5, v_age) * wisp;
		vec2 w = p * 1.3 + n * fray;
		// A fuller base low in the quad, drawn out upward into a rounded,
		// thinning tail (an ogive, never a cone).
		w.y += 0.3 * wisp;
		float up = max(w.y, 0.0);
		w.x *= 1.0 + wisp * up * up * mix(0.2, 0.35, v_age);
		w.y *= w.y > 0.0 ? mix(1.0, 0.62, wisp) : mix(1.0, 1.15, wisp);
		d = length(w);
		// The tail thins away rather than ending in a point.
		inner = 1.0 - wisp * 0.6 * smoothstep(0.1, 0.9, up * 0.62);
		// Soft streaks running up through it.
		float streak = vnoise(vec2(w.x * 2.2 + s.x, w.y * 0.8 - t * 1.2));
		inner *= mix(1.0, 0.72 + 0.4 * streak, wisp);
	} else {
		d = length(p);
	}
	float soft = pow(clamp(1.0 - d, 0.0, 1.0), softness) * inner;
	// Never a hard cut at the quad's border.
	soft *= smoothstep(1.0, 0.82, max(abs(p.x), abs(p.y)));
	ALBEDO = COLOR.rgb * energy;
	ALPHA *= clamp(soft, 0.0, 1.0) * COLOR.a;
}
