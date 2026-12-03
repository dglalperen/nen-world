// The Specialist sign: water lifted out of the glass into a hovering sphere
// that will not hold still. The surface trembles with overlapping wobbles;
// like any ball of water it is a lens, showing the scene behind it upside
// down and mirrored, ringed by a bright fresnel edge.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float wobble = 0.0;
uniform float lens = 0.9;
uniform vec3 absorb : source_color = vec3(0.88, 0.96, 1.0);
uniform float glow = 0.0;
uniform vec3 glow_color : source_color = vec3(0.92, 0.96, 1.0);

void vertex() {
	float t = TIME;
	vec3 p = VERTEX;
	float w = sin(p.x * 5.0 + t * 9.0) * sin(p.y * 4.0 - t * 7.0) * 0.6
		+ sin(p.z * 6.0 + t * 13.0) * 0.3 + sin((p.x + p.y) * 9.0 - t * 17.0) * 0.15;
	VERTEX += NORMAL * w * wobble;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
	vec4 centre = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(NODE_POSITION_WORLD, 1.0));
	vec2 c = centre.xy / centre.w * 0.5 + 0.5;
	vec2 ref_uv = c - (SCREEN_UV - c) * lens;
	vec3 bg = textureLod(screen_tex, clamp(ref_uv, vec2(0.001), vec2(0.999)), 0.0).rgb;
	float edge = pow(1.0 - ndv, 2.0);
	vec3 col = bg * absorb * mix(1.0, 0.4, edge);
	col += glow_color * glow * (0.1 + 0.4 * pow(edge, 2.0));
	// Like any water drop, brighter toward the middle where the light gathers.
	col += glow_color * 0.06 * pow(ndv, 4.0);
	// A thin bright skin at the silhouette.
	col += vec3(0.85, 0.92, 1.0) * 0.5 * smoothstep(0.55, 0.95, 1.0 - ndv);
	// Sky and a key light caught in the curved surface: the glints that make
	// a ball of water read as water rather than glass or a hole.
	col = mix(col, vec3(0.75, 0.82, 0.9), 0.18);
	vec3 r = reflect(-VIEW, n);
	float key = pow(max(dot(r, normalize(vec3(-0.45, 0.6, 0.65))), 0.0), 90.0);
	float fill = pow(max(dot(r, normalize(vec3(0.6, -0.2, 0.75))), 0.0), 30.0);
	col += vec3(1.0) * (key * 2.5 + fill * 0.35);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.03;
	SPECULAR = 0.5;
	EMISSION = col * (1.0 - fres);
	ALPHA = 1.0;
}
