// Shared by every vegetation shader: hashing, noise, wind gusts and the
// player / Ren interaction. The global uniforms are added from code by
// scripts/world/vegetation/vegetation.gd before any of these shaders load.

// xy: wind direction (unit, on XZ), z: strength (radians of lean), w: gust speed (m/s).
global uniform vec4 veg_wind;
// xyz: player feet, w: 1 when there is a player.
global uniform vec4 veg_player;
// xy: Ren burst origin (XZ), z: seconds since the burst (<0: none), w: strength 0..1.
global uniform vec4 veg_burst;
// x: steady Ren sway 0..1, y: ground height under the burst origin.
global uniform vec4 veg_ren;

float veg_hash12(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p * 64.0)) + ivec2(65536));
	q = q * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 15u;
	n *= 2246822519u;
	n ^= n >> 13u;
	return float(n) * (1.0 / 4294967295.0);
}

float veg_hash_f(vec2 p, float salt) {
	return veg_hash12(p + vec2(salt * 17.13, salt * 31.71));
}

float veg_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 0..1 gust strength at p: broad patches that travel downwind.
float veg_gust(vec2 p, float time) {
	vec2 dir = veg_wind.xy;
	vec2 q = p - dir * time * veg_wind.w;
	float n = veg_vnoise(q * 0.035) * 0.65 + veg_vnoise(q * 0.09 + vec2(7.1, 3.3)) * 0.35;
	return smoothstep(0.3, 0.8, n);
}

// Lean (radians, as a vector on XZ) of a grass blade or small plant at p.
vec2 veg_wind_lean(vec2 p, float time, float phase) {
	vec2 dir = veg_wind.xy;
	vec2 side = vec2(-dir.y, dir.x);
	float g = veg_gust(p, time);
	float s = veg_wind.z;
	float push = s * (0.25 + 1.1 * g);
	float flutter = sin(time * (2.3 + 0.9 * phase) + phase * 6.2831 + dot(p, dir) * 0.6) * s * (0.25 + 0.45 * g);
	float shimmer = sin(time * 5.1 + phase * 12.0) * s * 0.12;
	return dir * (push + flutter) + side * shimmer;
}

// Arrival time of the Ren pressure wave at distance d: follows the aura's
// shockwave sphere (0.6 -> 6 m in 0.42 s, ease-out cubic) and then the ground
// ring (to 7.2 m over 0.672 s, ease-out 2.5), then carries on, fading.
float veg_burst_arrival(float d) {
	if (d <= 0.6) {
		return 0.0;
	}
	if (d <= 6.0) {
		float u = 1.0 - pow(max(1.0 - (d - 0.6) / 5.4, 0.0), 1.0 / 3.0);
		return 0.42 * u;
	}
	if (d <= 7.15) {
		float u = 1.0 - pow(max(1.0 - d / 7.2, 0.0), 0.4);
		return 0.672 * u;
	}
	return 0.55 + (d - 7.15) / 9.0;
}

// Lean from the player's body and feet, from a Ren burst and from a steady
// strong Ren, at ground point p (ground height gy).
vec2 veg_interaction_lean(vec2 p, float gy, float time, float phase) {
	vec2 lean = vec2(0.0);
	if (veg_player.w > 0.5) {
		vec2 v = p - veg_player.xz;
		float d = length(v);
		float above = veg_player.y - gy;
		float near = (1.0 - smoothstep(0.15, 0.62, d)) * (1.0 - smoothstep(0.4, 1.3, above));
		if (near > 0.0) {
			lean += (d > 0.001 ? v / d : vec2(1.0, 0.0)) * near * 1.35;
		}
		// Steady strong Ren: the aura presses the grass out in pulses.
		float ren = veg_ren.x;
		if (ren > 0.0) {
			float falloff = 1.0 - smoothstep(1.0, 4.5, d);
			float pulse = 0.55 + 0.45 * sin(time * 7.0 - d * 2.6 + phase * 1.5);
			lean += (d > 0.001 ? v / d : vec2(1.0, 0.0)) * ren * falloff * pulse * 0.55 * (1.0 - smoothstep(0.6, 2.0, above));
		}
	}
	float age = veg_burst.z;
	if (age >= 0.0) {
		vec2 v = p - veg_burst.xy;
		float d = length(v);
		float local_t = age - veg_burst_arrival(d);
		if (local_t > 0.0) {
			float reach = 1.0 - smoothstep(5.0, 11.0, d);
			float amp = veg_burst.w * reach * 1.45;
			// Slam down fast, then spring back with a damped wobble.
			float hit = 1.0 - exp(-local_t * 28.0);
			float spring = exp(-local_t * 2.6) * (0.8 + 0.2 * cos(local_t * 9.0));
			float back = -0.18 * exp(-local_t * 2.2) * sin(local_t * 9.0) * step(0.35, local_t);
			lean += (d > 0.001 ? v / d : vec2(1.0, 0.0)) * amp * (hit * spring + back);
		}
	}
	return lean;
}

// Bends a blade of height h along a circular arc: returns the offset of a
// point at normalised height ly (0 root .. 1 tip) for lean vector `lean`.
vec3 veg_arc(vec2 lean, float ly, float h) {
	float phi = min(length(lean), 1.45);
	vec2 dir = phi > 0.0001 ? lean / length(lean) : vec2(1.0, 0.0);
	if (phi < 0.001) {
		return vec3(0.0, ly * h, 0.0);
	}
	float a = phi * ly;
	float horizontal = h * (1.0 - cos(a)) / phi;
	float vertical = h * sin(a) / phi;
	return vec3(dir.x * horizontal, vertical, dir.y * horizontal);
}

// World-space sway of a tree or plant vertex. `root` is the instance origin,
// `h` the vertex height over the root (m), `height` the plant's height (m),
// `flex` 0..1 how loose the vertex is (branch tips), `phase` a random 0..1.
vec3 veg_tree_sway(vec3 root, float h, float height, float flex, float phase, float time) {
	vec2 dir = veg_wind.xy;
	float s = veg_wind.z;
	float g = veg_gust(root.xz, time);
	float k = clamp(h / max(height, 0.1), 0.0, 1.3);
	float rock = 0.55 + 0.45 * sin(time * (0.7 + 0.25 * phase) + phase * 6.2831);
	float lean = s * (0.25 + 1.2 * g) * rock * k * k * height * 0.05;
	vec3 offset = vec3(dir.x, 0.0, dir.y) * lean;
	float f = flex * s * (0.35 + 1.1 * g);
	float a = time * (2.1 + phase) + phase * 40.0 + h * 0.9;
	offset += vec3(sin(a), 0.6 * sin(a * 1.31 + 1.7), cos(a * 0.87 + 0.4)) * f * 0.16;
	return offset;
}

// Turns a world-space offset into the object space of MODEL_MATRIX
// (rotation and uniform scale).
vec3 veg_to_object(mat4 model, vec3 offset) {
	mat3 m = mat3(model);
	return (transpose(m) * offset) / dot(m[0], m[0]);
}
