// En: the shroud stretched into a sphere around the user. Drawn on a unit
// sphere scaled to the radius, additively, so it can only ever brighten the
// world a little and never hides anything:
// - faint, smooth streams of aura flowing up over the whole surface (noise
//   stretched along the rise and domain-warped, so they bend and braid like
//   the shroud's flame rather than sitting as blotches),
// - bands of ripple drifting up and outward from the ground,
// - a soft fresnel edge where the sphere is seen side-on (from outside),
//   frayed and moving with the streams,
// - a bright wavefront while the sphere is growing (`growth`),
// - a soft glow where the sphere passes through geometry (ground, walls,
//   crates), from the depth buffer.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.92, 0.96, 1.0);
// Overall fade 0..1 (grows in at small radii, out when released).
uniform float strength = 1.0;
// 0..1: how fast the sphere is growing right now; lights the wavefront.
uniform float growth = 0.0;
uniform float radius = 1.0;
uniform float base_glow = 0.007;
uniform float smoke_glow = 0.022;
uniform float ripple_glow = 0.035;
uniform float edge_glow = 0.24;
uniform float wave_glow = 0.9;
uniform float contact_glow = 0.75;
// Metres over which the contact glow fades out from an intersection.
uniform float contact_width = 0.28;
uniform sampler3D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying vec3 v_local;
varying vec3 v_world;

void vertex() {
	v_local = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Seen from outside, the sphere has a silhouette and a fresnel edge. From
	// inside (or right at the surface) every wall is seen at a grazing angle,
	// so the edge terms are faded out there and only the texture remains.
	vec3 center = MODEL_MATRIX[3].xyz;
	float camera_out = smoothstep(1.02, 1.25, length(CAMERA_POSITION_WORLD - center) / max(radius, 0.001));
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 2.2) * camera_out;

	// Streams in world units so they don't stretch as the sphere grows:
	// drawn out along the rise, warped so they bend, flowing slowly up.
	vec3 wp = v_world - MODEL_MATRIX[3].xyz;
	vec3 sp = vec3(wp.x * 0.26, wp.y * 0.09 - TIME * 0.07, wp.z * 0.26);
	vec3 warp = vec3(texture(noise_tex, sp * 0.7 + vec3(0.31, 0.0, 0.53)).r, 0.0,
		texture(noise_tex, sp * 0.7 + vec3(0.77, 0.19, 0.11)).r) - vec3(0.5, 0.0, 0.5);
	float smoke = texture(noise_tex, sp + warp * 0.55).r * 0.7
		+ texture(noise_tex, sp * vec3(2.2, 1.4, 2.2) + vec3(5.3, -TIME * 0.09, 1.9)).r * 0.3;
	smoke = smoothstep(0.3, 0.88, smoke);

	// Ripple bands climbing from the equator (ground level) to the crown.
	float lat = asin(clamp(v_local.y, -1.0, 1.0)) / 1.5708;
	float phase = fract(lat * 3.0 - TIME * 0.18);
	float ripple = pow(1.0 - abs(phase * 2.0 - 1.0), 10.0) * (0.4 + 0.6 * smoke);
	ripple *= smoothstep(1.0, 0.6, lat);

	// Intersection with the scene: distance between the sphere fragment and
	// whatever opaque surface is behind it.
	float scene_depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
	view_pos.xyz /= view_pos.w;
	float gap = VERTEX.z - view_pos.z;
	float contact = 1.0 - smoothstep(0.0, contact_width * (1.0 + radius * 0.03), gap);
	// The intersection is the wavefront as it sweeps the ground: brighter while growing.
	contact *= (0.6 + 0.4 * smoke) * (1.0 + 0.8 * growth);

	// The edge frays with the streams so it reads as aura, not glass.
	float torn = 0.15 + 0.85 * smoothstep(0.05, 0.85, smoke + 0.15);
	float wave = growth * (0.015 + fresnel * torn * 1.1);
	float glow = base_glow * (0.5 + smoke) + smoke * smoke_glow + ripple * ripple_glow
		+ fresnel * edge_glow * torn + wave * wave_glow + contact * contact_glow;
	ALBEDO = color * glow * strength;
}
