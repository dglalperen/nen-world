// Foresight's vision of a training dummy's coming guard: a translucent echo of
// the figure, posed the way it is about to stand. The body is only a faint
// rim of pale violet smoke; the region it will reinforce glows from inside,
// with slow horizontal bands sliding up through it like a picture that hasn't
// quite settled yet. `pulse_rate` quickens as the moment approaches.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.86, 0.8, 1.0);
uniform float alpha = 0.0;
// 1 on the region the dummy will guard next.
uniform float focus = 0.0;
uniform float pulse_rate = 1.5;
uniform float seed = 0.0;

varying vec3 v_world;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	// A breath outward on the foreseen part, so it reads as swelling with aura.
	VERTEX += NORMAL * 0.012 * focus * (0.6 + 0.4 * sin(TIME * pulse_rate * 6.2831));
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.8);
	float smoke = vnoise(v_world * 7.0 + vec3(seed, -TIME * 0.9, seed * 0.5));
	// Bands drifting upward: an image still forming.
	float bands = 0.55 + 0.45 * sin(v_world.y * 46.0 - TIME * 3.0 + smoke * 3.0);
	float pulse = 0.65 + 0.35 * sin(TIME * pulse_rate * 6.2831);
	float body = (0.07 + fres * 0.6) * (0.4 + 0.6 * smoke) * bands;
	float lit = focus * (0.55 + 1.2 * fres) * (0.55 + 0.45 * smoke) * pulse;
	ALBEDO = tint * (1.0 + 2.2 * focus);
	ALPHA *= clamp((body + lit) * alpha, 0.0, 1.0);
}
