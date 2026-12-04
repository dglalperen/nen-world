shader_type spatial;
// The falling water: a curved ribbon from the lip to the pool (UV.x across,
// 0..1; UV.y down the fall, 0 at the lip). Streaks race down it, thin at the
// lip and broken into white spray lower down. Where someone holds their aura
// in it (`part`: centre and radius), the water parts round the shell: the
// sheet's vertices are pushed out sideways and forward around the sphere, and
// a bright rim of spray shows where it meets the aura.
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D streak_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 water_color : source_color = vec3(0.78, 0.84, 0.86);
uniform float speed = 1.6;
// World centre and radius of the shell parting the water (radius 0 = none),
// and how hard the water strikes where nothing parts it.
uniform vec4 part = vec4(0.0, 0.0, 0.0, 0.0);
uniform float flow = 1.0;

varying float v_rim;
varying float v_down;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_rim = 0.0;
	v_down = UV.y;
	if (part.w > 0.01) {
		vec3 c = part.xyz;
		vec3 off = world - c;
		// Inside the shell: pushed out along the horizontal, more at the sides.
		vec2 flat_off = off.xz;
		float d = length(off);
		float r = part.w;
		if (d < r * 1.15) {
			float push = (r * 1.15 - d);
			vec3 dir = normalize(vec3(flat_off.x, off.y * 0.25, flat_off.y) + vec3(1e-4));
			world += dir * push * 1.1;
			v_rim = smoothstep(0.0, r * 0.4, push);
		} else {
			v_rim = 1.0 - smoothstep(r * 1.15, r * 1.5, d);
			v_rim *= 0.4;
		}
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	}
}

void fragment() {
	float t = TIME * speed;
	float streaks = texture(streak_noise, vec2(UV.x * 3.0, UV.y * 0.55 - t)).r;
	float fine = texture(streak_noise, vec2(UV.x * 9.0 + 0.3, UV.y * 1.4 - t * 1.7)).r;
	float lower = smoothstep(0.1, 1.0, UV.y);
	float body = smoothstep(0.25, 0.7, streaks * 0.65 + fine * 0.5);
	float sides = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	float a = mix(0.55, 0.85, body) * sides;
	// Thinner sheet at the lip, breaking into spray low down.
	a *= mix(0.85, 0.65, lower) * flow;
	a = max(a, v_rim * 0.9 * flow);
	vec3 c = water_color * mix(0.75, 1.1, body + lower * 0.3);
	c = mix(c, vec3(0.95, 0.97, 1.0), v_rim);
	ALBEDO = c;
	ROUGHNESS = 0.2;
	SPECULAR = 0.5;
	BACKLIGHT = vec3(0.25);
	ALPHA = clamp(a, 0.0, 1.0);
}
