shader_type spatial;
// A woven rattan ball: six cane strips wound around great circles (the
// icosahedron's axes) cross over and under, leaving open pentagons and
// hexagons through which the inside of the far wall shows.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform vec3 cane_color : source_color = vec3(0.72, 0.56, 0.34);
uniform float strip = 0.15;

varying vec3 o_pos;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	o_pos = VERTEX;
}

void fragment() {
	vec3 d = normalize(o_pos);
	const float PHI = 1.618034;
	vec3 axes[6] = vec3[6](
		normalize(vec3(0.0, 1.0, PHI)), normalize(vec3(0.0, 1.0, -PHI)),
		normalize(vec3(1.0, PHI, 0.0)), normalize(vec3(1.0, -PHI, 0.0)),
		normalize(vec3(PHI, 0.0, 1.0)), normalize(vec3(-PHI, 0.0, 1.0)));
	float best = 1.0;
	float second = 1.0;
	int top = 0;
	float along = 0.0;
	for (int k = 0; k < 6; k++) {
		float dist = abs(dot(d, axes[k]));
		if (dist < best) {
			second = best;
			best = dist;
			top = k;
		} else if (dist < second) {
			second = dist;
		}
	}
	if (best > strip) {
		discard;
	}
	// Position along the top strip, for fibres and over/under shading.
	vec3 ax = axes[top];
	vec3 ref = abs(ax.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 u = normalize(cross(ax, ref));
	vec3 v = cross(ax, u);
	along = atan(dot(d, v), dot(d, u));
	float across = best / strip;
	float crown = sqrt(max(0.0, 1.0 - across * across));
	// Where another strip crosses, the lower one dips into shadow.
	float crossing = 1.0 - smoothstep(strip * 0.9, strip * 1.25, second);
	float under = step(0.5, hash11(floor(along * 4.0) + float(top) * 13.0));
	vec3 alb = cane_color * (0.55 + 0.45 * crown);
	alb *= 1.0 - crossing * under * 0.35;
	float fibre = fract(sin(across * 40.0 + float(top)) * 43758.5);
	alb *= 0.92 + 0.12 * fibre;
	alb *= 0.9 + 0.2 * hash11(float(top) * 7.0);
	if (!FRONT_FACING) {
		alb *= 0.45;
	}
	ALBEDO = alb;
	ROUGHNESS = 0.55;
	SPECULAR = 0.4;
}
