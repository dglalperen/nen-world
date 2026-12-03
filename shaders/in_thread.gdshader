// A single thread of aura rising from a concealed object, like smoke from an
// incense stick: tight and bright at the source, wandering, splitting into a
// fainter twin and thinning as it climbs, then dissolving into haze. Drawn on
// a tall quad (bottom at the node's origin) that turns about Y to face the
// camera. `reveal` (0..1) grows the thread upward from its source.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://shaders/in_noise.gdshaderinc"

uniform float reveal : hint_range(0.0, 1.0) = 0.0;
uniform vec3 aura_color : source_color = vec3(0.92, 0.96, 1.0);
/// Kept low so only the source end feeds the glow pass.
uniform float energy = 1.25;
/// Quad size in metres (x = width, y = height); set from script.
uniform vec2 quad_size = vec2(1.2, 5.0);
/// How far (m) the thread wanders sideways at the top.
uniform float wander = 0.38;
uniform float rise_speed = 0.32;
uniform float seed = 0.0;

void vertex() {
	// Cylindrical billboard: keep Y, turn the quad's X toward the camera.
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec2 to_cam = normalize(cam.xz + vec2(1e-4, 0.0));
	vec3 right = vec3(to_cam.y, 0.0, -to_cam.x);
	VERTEX = right * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
}

float strand(float x, float y, float h, float phase, float width) {
	float spread = h * h * (3.0 - 2.0 * h);
	float centre = sin(y * 1.4 - TIME * 0.9 + phase) * 0.06 * spread
		+ (in_fbm(vec2(y * 0.55 - TIME * rise_speed, phase)) - 0.5) * wander * 2.0 * spread;
	float dist = abs(x - centre);
	return exp(-pow(dist / width, 2.0));
}

void fragment() {
	float t = TIME;
	float h = 1.0 - UV.y;           // 0 at the source, 1 at the top
	float y = h * quad_size.y;      // metres above the source
	float x = (UV.x - 0.5) * quad_size.x;
	float spread = smoothstep(0.0, 1.0, h);

	float width = mix(0.005, 0.03, spread);
	float main = strand(x, y, h, seed, width);
	float twin = strand(x, y, h, seed + 1.7, width * 1.6) * smoothstep(0.08, 0.4, h) * 0.45;
	float glow = strand(x, y, h, seed, mix(0.012, 0.2, spread)) * mix(0.16, 0.1, spread);

	// Brighter beads travel up; higher up the thread breaks into haze.
	float beads = 0.5 + 0.5 * smoothstep(0.25, 0.75, in_fbm(vec2(y * 1.6 - t * 1.1, seed + 3.0)));
	float breakup = in_fbm(vec2(x * 7.0, y * 1.8 - t * 0.55) + seed);
	float haze = mix(1.0, smoothstep(0.35, 0.8, breakup), spread);
	float fade = (1.0 - smoothstep(0.35, 1.0, h)) * smoothstep(0.0, 0.02, h);

	// Grows up from the source as Gyo reveals it.
	float grow = 1.0 - smoothstep(reveal * 1.15 - 0.15, reveal * 1.15, h);
	float shown = grow * in_condense(breakup, reveal);

	float line = max(main * beads * mix(0.95, 0.4, spread), twin);
	float a = (line * haze + glow) * fade * shown;
	ALBEDO = aura_color * energy * mix(1.1, 0.9, spread);
	ALPHA = clamp(a, 0.0, 1.0);
}
