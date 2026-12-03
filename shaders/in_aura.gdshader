// Aura clinging to an object hidden with In (a concealed stone's shell, the
// body and haze of an aura needle, the glow where the needle went in).
// Modes, picked by uniforms:
// - `volume` 0: smoky rim, densest at grazing angles (a shell around a solid).
// - `volume` 1: soft glowing body, densest face-on (thin objects, haze cones).
// - `disc` 1: radial glow on a flat plane (an impact point), ignores the above.
// Smoke noise rises in world space so neighbouring pieces drift together.
// `reveal` (0..1) condenses it out of nothing.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform float reveal : hint_range(0.0, 1.0) = 0.0;
uniform vec3 aura_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float energy = 1.6;
uniform float opacity = 1.0;
uniform float volume : hint_range(0.0, 1.0) = 0.0;
uniform float disc : hint_range(0.0, 1.0) = 0.0;
/// Smoke cells per metre and how fast they rise.
uniform float noise_scale = 6.0;
uniform float rise_speed = 0.6;
/// 0 = smooth glow, 1 = fully broken into smoke.
uniform float smokiness = 0.6;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME;
	vec2 q = vec2(world_pos.x + world_pos.z * 0.7, world_pos.y) * noise_scale;
	float n = in_fbm(q + vec2(0.0, -t * rise_speed * noise_scale * 0.25));
	float smoke = mix(1.0, smoothstep(0.25, 0.8, n), smokiness);

	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float shape = mix(pow(1.0 - facing, 1.6), pow(facing, 1.8), volume);
	if (disc > 0.5) {
		float r = length(UV - 0.5) * 2.0;
		float rays = 0.75 + 0.25 * sin(atan(UV.y - 0.5, UV.x - 0.5) * 7.0 + n * 4.0);
		shape = pow(clamp(1.0 - r, 0.0, 1.0), 2.2) * rays;
	}
	float breathe = 0.9 + 0.1 * sin(t * 1.9 + world_pos.y * 3.0);
	float shown = in_condense(n, reveal);

	ALBEDO = aura_color * energy;
	ALPHA = clamp(shape * smoke * breathe * shown * opacity, 0.0, 1.0);
}
