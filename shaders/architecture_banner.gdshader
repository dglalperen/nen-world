shader_type spatial;
// A hanging cloth banner with brushed characters. `ink` is a mask (text in
// white on transparent) rendered once; here it is roughened into dry-brush
// strokes and bleeds faintly through to the back. The cloth sways gently,
// pinned along its top edge. UV: 0..1 across, 0 (top) .. 1 (bottom).
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform sampler2D ink : hint_default_transparent, filter_linear_mipmap;
uniform vec3 cloth_color : source_color = vec3(0.86, 0.82, 0.72);
uniform vec3 ink_color : source_color = vec3(0.05, 0.04, 0.04);
uniform vec3 band_color : source_color = vec3(0.16, 0.18, 0.28);
uniform float sway = 0.05;
uniform float phase = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	float hang = UV.y;
	float t = TIME * 1.3 + phase;
	float wave = sin(t + UV.y * 3.0) * 0.6 + sin(t * 1.7 + UV.x * 4.0 + UV.y * 5.0) * 0.4;
	VERTEX.z += wave * sway * hang * hang;
	VERTEX.x += sin(t * 0.8 + phase) * sway * 0.3 * hang * hang;
}

void fragment() {
	vec2 uv = UV;
	// Brush texture: bristle streaks along the stroke (mostly vertical) and a
	// ragged edge.
	float streak = vnoise(vec2(uv.x * 160.0, uv.y * 9.0));
	float rag = vnoise(uv * 90.0);
	vec2 wobble = vec2(vnoise(uv * 14.0) - 0.5, vnoise(uv * 14.0 + 7.0) - 0.5) * 0.006;
	float a = texture(ink, uv + wobble).a;
	float m = smoothstep(0.35 + rag * 0.3, 0.75 + rag * 0.2, a);
	m *= 0.78 + 0.22 * smoothstep(0.25, 0.7, streak);
	if (!FRONT_FACING) {
		m *= 0.3;
	}
	// Cloth weave and soiling toward the hem.
	float weave = (sin(uv.x * 900.0) * sin(uv.y * 1600.0)) * 0.04;
	vec3 cloth = cloth_color * (0.94 + weave + (vnoise(uv * 6.0) - 0.5) * 0.12);
	cloth *= 1.0 - smoothstep(0.75, 1.0, uv.y) * 0.18;
	// Dyed bands at the top and bottom.
	float band = step(uv.y, 0.06) + step(0.965, uv.y);
	cloth = mix(cloth, band_color * (0.9 + weave * 2.0), band);
	vec3 alb = mix(cloth, ink_color, m);
	ALBEDO = alb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	BACKLIGHT = vec3(0.25) * cloth_color;
}
