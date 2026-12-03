shader_type sky;
// The HDRI sky, turned so its sun sits where the Sun light shines from: its
// azimuth follows the light, and the sky between the horizon and the sun is
// gently squeezed so the photographed sun's elevation matches the light's.
// Near the horizon it fades into a haze matching the distance fog, and below
// the horizon it is a soft ground bounce. For the ambient and reflection
// maps the sun's own peak is clamped: the Sun light already provides it.

uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
// Where the sun is in the panorama: U (0..1) and elevation in degrees.
uniform float source_sun_u = 0.6;
uniform float source_sun_elevation = 38.0;
uniform float exposure = 1.0;
// Late-afternoon grade: warms the sky near the sun and the horizon.
uniform vec3 warm_tint : source_color = vec3(1.0, 0.86, 0.68);
uniform float warm_amount = 0.35;
uniform vec3 haze_color : source_color = vec3(0.70, 0.74, 0.80);
uniform float haze_height = 0.10;
uniform float haze_amount = 0.6;
uniform vec3 ground_color : source_color = vec3(0.20, 0.21, 0.19);
// Largest value the radiance (ambient/reflection) pass may see.
uniform float radiance_clamp = 6.0;
// Above this the sky's highlights are compressed.
uniform float highlight_knee = 3.0;

const float HALF_PI = 1.5707963;

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 sun = normalize(LIGHT0_DIRECTION);
	float light_elev = asin(clamp(sun.y, -1.0, 1.0));
	float src_elev = radians(source_sun_elevation);
	float light_az = atan(sun.x, -sun.z);
	float src_az = (source_sun_u - 0.5) * TAU;

	float elev = asin(clamp(d.y, -1.0, 1.0));
	float az = atan(d.x, -d.z) + (src_az - light_az);
	// Squeeze or stretch the sky so the light's elevation maps to the source sun.
	float e_src = elev;
	if (elev > 0.0 && light_elev > 0.02) {
		if (elev < light_elev) {
			e_src = elev * src_elev / light_elev;
		} else {
			e_src = src_elev + (elev - light_elev) * (HALF_PI - src_elev) / (HALF_PI - light_elev);
		}
	}
	vec2 uv = vec2(az / TAU + 0.5, 0.5 - e_src / PI);
	float lod = AT_CUBEMAP_PASS ? 2.5 : 0.0;
	vec3 col = textureLod(panorama, vec2(uv.x, max(uv.y, 0.0)), lod).rgb * exposure;

	// Warm grade around the sun and along the horizon.
	float sun_dot = max(dot(d, sun), 0.0);
	float horizon = 1.0 - smoothstep(0.0, 0.45, max(d.y, 0.0));
	float warm = clamp(warm_amount * (pow(sun_dot, 6.0) * 0.8 + horizon * 0.5), 0.0, 1.0);
	col *= mix(vec3(1.0), warm_tint * 1.15, warm);

	// Haze at the horizon (matches the fog on the far mountains).
	float haze = (1.0 - smoothstep(0.0, haze_height, d.y)) * haze_amount;
	vec3 haze_col = haze_color * (1.0 + pow(sun_dot, 8.0) * 1.2);
	col = mix(col, haze_col, haze);

	// Below the horizon: soft ground bounce.
	if (d.y < 0.0) {
		col = mix(haze_col, ground_color, smoothstep(0.0, 0.25, -d.y));
	}

	if (AT_CUBEMAP_PASS) {
		col = min(col, vec3(radiance_clamp));
	} else {
		// Soften the brightest clouds around the sun so it does not blow out.
		float peak = max(col.r, max(col.g, col.b));
		col *= mix(1.0, (highlight_knee + (peak - highlight_knee) * 0.35) / max(peak, 1e-4), step(highlight_knee, peak));
	}
	COLOR = col;
}
