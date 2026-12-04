// One layer of the aura's skin-hugging shroud. A few copies of the skinned
// body mesh are stacked outward (`layer` 0 = against the skin, 1 = outermost),
// like fur shells. Smooth, domain-warped noise rising through them modulates
// their density in wide soft bands (never a hard carve, so nothing pops or
// shows as slivers), and each outer layer's own outline fades out, so the
// stack has no contour lines: the outer flame silhouette is drawn by
// aura_flame.gdshader. Surfaces facing the camera stay faint and the
// silhouette glows, which keeps the body readable underneath.
//
// Ryu: every skin bind belongs to a body region (`bind_region`) and sits at a
// depth along its limb (`bind_depth`, 0 = where the limb meets the torso,
// 1 = finger tips / toes). Each region has two smoothed densities, one at the
// root and one at the tip, so aura visibly travels down a limb into the fist.
// Density is relative (1 = the region's share in a steady Ten) and multiplies
// `intensity`. Above ~1.5 the aura concentrates: it stays compact (thickness
// is compressed logarithmically) and the surplus goes into opacity, brightness
// and a fast churning motion instead of a taller flame.
// Lengths are in metres; the vertex code undoes the model's scale.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// 0 = no aura, 1 = steady Ten, `ren_ceiling` = full Ren.
uniform float intensity = 1.0;
uniform float ren_ceiling = 3.5;
uniform float layer = 0.0;

uniform float ten_thickness = 0.025;
uniform float ren_thickness = 0.06;
uniform float ten_lift = 0.03;
uniform float ren_lift = 0.42;

uniform vec3 aura_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float layer_opacity = 0.32;
// How visible the aura is over surfaces facing the camera (silhouette = 1).
uniform float front_opacity = 0.025;
// Values above 1 feed the environment's glow.
uniform float energy = 1.8;
uniform float noise_scale = 3.0;
uniform float rise_speed = 1.0;

// Relative density at which concentration is complete (a full Ko is ~11).
uniform float focus_full = 11.0;
// Extra thickness at full concentration, as a fraction of the normal thickness.
uniform float focus_swell = 0.55;
// How much a concentrated shroud churns (metres of normal displacement).
uniform float focus_roil = 0.022;
// Extra brightness / opacity at full concentration.
uniform float focus_glow = 2.6;
uniform float focus_opacity = 2.4;

// Body region per skin bind and depth along the limb (uploaded once).
uniform int bind_region[128];
uniform float bind_depth[128];
// Relative density per region at the limb root and at the limb tip.
uniform float region_root[8];
uniform float region_tip[8];
uniform sampler3D noise_tex : filter_linear_mipmap, repeat_enable;

varying float v_density;
varying float v_focus;
varying vec3 v_world;

// Density of one bind. A concentrated limb gathers toward its tip: a Ko arm is
// densest at the fist and forearm and almost bare at the shoulder.
float bind_density(uint b) {
	int r = bind_region[b];
	float d = bind_depth[b];
	float v = mix(region_root[r], region_tip[r], d);
	float gather = clamp((v - 1.5) / 6.0, 0.0, 1.0);
	return v * mix(1.0, mix(0.12, 1.3, smoothstep(0.05, 0.7, d)), gather);
}

// 0 at or below a normal share, 1 at `focus_full`. Logarithmic, so moderate
// Ryu already reads while a full Ko doesn't explode.
float focus_of(float density) {
	return clamp(log(max(density, 1.0)) / log(focus_full), 0.0, 1.0);
}

// How much shroud there is at all. A region drained by Ryu / Ko thins faster
// than its share (a Ko body reads as bare as Zetsu even in Ren); intensity
// still scales linearly so Ten, leaking and Zetsu look as before.
float shell_presence(float density) {
	return clamp(intensity * pow(clamp(density, 0.0, 1.0), 1.6) * max(density, 1.0), 0.0, 1.0);
}

void vertex() {
	v_density = bind_density(BONE_INDICES.x) * BONE_WEIGHTS.x
		+ bind_density(BONE_INDICES.y) * BONE_WEIGHTS.y
		+ bind_density(BONE_INDICES.z) * BONE_WEIGHTS.z
		+ bind_density(BONE_INDICES.w) * BONE_WEIGHTS.w;
	v_focus = focus_of(v_density);

	float scale = length(MODEL_MATRIX[0].xyz);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);

	float presence = shell_presence(v_density);
	// Output (Ren) comes from the whole shroud; concentration from the share.
	float ren = clamp((intensity - 1.0) / max(ren_ceiling - 1.0, 0.001), 0.0, 1.0);

	vec3 np = world * noise_scale * vec3(0.35, 0.18, 0.35) - vec3(0.0, TIME * rise_speed * 0.4, 0.0);
	float n = textureLod(noise_tex, np, 0.0).r;
	float sway = textureLod(noise_tex, np + vec3(17.0, 0.0, 5.0), 0.0).r - 0.5;
	// Fast, fine churn for a concentrated shroud: it boils in place.
	vec3 cp = world * noise_scale * 2.2 + vec3(0.0, -TIME * 2.4, TIME * 1.3);
	float churn = textureLod(noise_tex, cp, 0.0).r - 0.5;

	float thickness = mix(ten_thickness, ren_thickness, ren) * layer * presence * (1.0 + focus_swell * v_focus);
	float up_bias = clamp(world_normal.y * 0.5 + 0.55, 0.0, 1.0);
	// Concentrated aura is held tight: less lift, more churn.
	float lift = mix(ten_lift, ren_lift, ren) * 0.16 * layer * layer * presence * up_bias * (0.35 + 0.8 * n) * (1.0 - 0.45 * v_focus);
	vec3 drift = vec3(sway, 0.0, -sway) * lift * 0.35;
	float roil = churn * focus_roil * v_focus * layer * presence;

	vec3 offset = world_normal * (thickness + roil) + vec3(0.0, lift, 0.0) + drift;
	// World offset back into model space (rotation + uniform scale).
	VERTEX += transpose(mat3(MODEL_MATRIX)) * offset / (scale * scale);
	v_world = world + offset;
}

void fragment() {
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 1.4);

	// Smooth, domain-warped flow noise rising through the layer. It only
	// modulates density (wide smoothstep bands), it never carves: no slivers,
	// no popping. A concentrated shroud churns faster and in finer grain.
	float speed = rise_speed * (1.0 + 1.8 * v_focus);
	vec3 p = v_world * noise_scale * mix(vec3(0.8, 0.35, 0.8), vec3(1.1, 0.7, 1.1), v_focus)
		- vec3(0.0, TIME * speed * 0.9, 0.0);
	vec3 warp = vec3(textureLod(noise_tex, p * 0.45 + vec3(0.3, 0.0, 0.7), 0.0).r,
		0.0, textureLod(noise_tex, p * 0.45 + vec3(0.8, 0.2, 0.1), 0.0).r) - vec3(0.5, 0.0, 0.5);
	float n = texture(noise_tex, p * 0.5 + warp * 0.4 + vec3(0.0, 0.0, TIME * 0.05)).r * 0.7
		+ texture(noise_tex, p * 1.1 + vec3(13.1, -TIME * 0.5 * (1.0 + 2.0 * v_focus), 7.7)).r * 0.3;

	float lo = mix(0.15, 0.42, layer) - 0.12 * v_focus;
	float wisps = smoothstep(lo, lo + 0.5, n);

	float presence = shell_presence(v_density);
	float ren = clamp((intensity - 1.0) / max(ren_ceiling - 1.0, 0.001), 0.0, 1.0);
	// Concentrated aura is dense enough to show even where the body faces the camera.
	float view = mix(front_opacity + 0.3 * v_focus * v_focus * (1.0 - layer * 0.5), 1.0, rim);
	// An outer layer's own outline fades out, so the stack has no contour
	// lines: the silhouette sheet (aura_flame) draws the outer edge.
	view *= 1.0 - smoothstep(0.55, 1.0, rim) * layer * 0.85;

	// Ten is a quiet shroud; Ren is dense and bright; a focused region is both, and compact.
	float alpha = wisps * view * layer_opacity * presence * (1.0 - 0.5 * layer) * mix(0.42, 1.25, ren)
		* (1.0 + focus_opacity * v_focus);
	ALBEDO = aura_color * energy * (1.0 + 0.5 * (1.0 - layer) + 0.5 * ren + focus_glow * v_focus * (1.0 - 0.4 * layer));
	ALPHA *= clamp(alpha, 0.0, 1.0);
}
