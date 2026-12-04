shader_type sky;
// The HDRI sky, turned so its sun sits where the Sun light shines from: its
// azimuth follows the light, and the sky between the horizon and the sun is
// gently squeezed so the photographed sun's elevation matches the light's.
// Near the horizon it fades into a haze matching the distance fog, and below
// the horizon it is a soft ground bounce. For the ambient and reflection
// maps the sun's own peak is clamped: the Sun light already provides it.
//
// Day and night (WorldTime drives these; with `driven` off the sky is the
// authored late afternoon): the real sun's direction comes from `sun_dir`
// (the one light may be the moon at night), the photographed sky dims
// through twilight into a night gradient with stars and a moon, clouds pick
// up the sunset's colour, and overcast greys the whole dome.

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

// --- Day and night -------------------------------------------------------------
uniform bool driven = false;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
// 0 day .. 1 full night; 0..1 twilight (sun just around the horizon).
uniform float night = 0.0;
uniform float twilight = 0.0;
uniform vec3 night_zenith : source_color = vec3(0.006, 0.01, 0.026);
uniform vec3 night_horizon : source_color = vec3(0.03, 0.045, 0.08);
uniform vec3 twilight_glow : source_color = vec3(1.0, 0.42, 0.16);
uniform vec3 twilight_high : source_color = vec3(0.32, 0.3, 0.52);
uniform float stars = 0.0;
// The sky turns about the celestial pole over the night.
uniform vec3 pole = vec3(0.0, 0.62, -0.79);
uniform float star_turn = 0.0;
uniform float moon_light = 0.0;
// 0 clear .. 1 a closed grey sky (rain).
uniform float overcast = 0.0;
uniform vec3 overcast_color : source_color = vec3(0.58, 0.6, 0.64);

const float HALF_PI = 1.5707963;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 rotate_about(vec3 v, vec3 axis, float a) {
	float c = cos(a);
	float s = sin(a);
	return v * c + cross(axis, v) * s + axis * dot(axis, v) * (1.0 - c);
}

// A field of stars on cells of the unit sphere; a few bright ones.
float star_field(vec3 d) {
	float total = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float scale = layer == 0 ? 90.0 : 210.0;
		vec3 p = d * scale;
		vec3 cell = floor(p);
		float h = hash13(cell + float(layer) * 17.0);
		float threshold = layer == 0 ? 0.985 : 0.965;
		if (h > threshold) {
			vec3 jitter = vec3(hash13(cell + 3.1), hash13(cell + 7.7), hash13(cell + 11.3)) * 0.6 + 0.2;
			float r = length(p - (cell + jitter));
			float size = layer == 0 ? 0.11 : 0.085;
			float bright = (h - threshold) / (1.0 - threshold);
			bright = layer == 0 ? 0.4 + 2.6 * pow(bright, 3.0) : 0.25 + 0.6 * bright;
			total += bright * (1.0 - smoothstep(0.0, size, r));
		}
	}
	return total;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 sun = driven ? normalize(sun_dir) : normalize(LIGHT0_DIRECTION);
	float light_elev = asin(clamp(sun.y, -1.0, 1.0));
	float src_elev = radians(source_sun_elevation);
	float light_az = atan(sun.x, -sun.z);
	float src_az = (source_sun_u - 0.5) * TAU;

	float elev = asin(clamp(d.y, -1.0, 1.0));
	float az = atan(d.x, -d.z) + (src_az - light_az);
	// Squeeze or stretch the sky so the light's elevation maps to the source sun.
	float e_src = elev;
	if (elev > 0.0) {
		float lev = max(light_elev, 0.02);
		float squeezed = elev < lev ? elev * src_elev / lev : src_elev + (elev - lev) * (HALF_PI - src_elev) / (HALF_PI - lev);
		if (driven) {
			// Sun below the horizon: the photographed sun sinks out of the
			// picture (the horizon samples above it).
			float hidden = src_elev + 0.1 + elev * (HALF_PI - src_elev - 0.1) / HALF_PI;
			e_src = mix(squeezed, hidden, smoothstep(0.03, -0.08, light_elev));
		} else if (light_elev > 0.02) {
			e_src = squeezed;
		}
	}
	vec2 uv = vec2(az / TAU + 0.5, 0.5 - e_src / PI);
	float lod = AT_CUBEMAP_PASS ? 2.5 : 0.0;
	vec3 raw = textureLod(panorama, vec2(uv.x, max(uv.y, 0.0)), lod).rgb;
	vec3 col = raw * exposure;

	// Clouds in the photograph: grey-white where the sky is blue.
	float hi = max(raw.r, max(raw.g, raw.b));
	float lo = min(raw.r, min(raw.g, raw.b));
	float cloud = smoothstep(0.55, 0.85, lo / max(hi, 1e-4)) * smoothstep(0.02, 0.12, d.y);

	// Warm grade around the sun and along the horizon.
	float sun_dot = max(dot(d, sun), 0.0);
	float horizon = 1.0 - smoothstep(0.0, 0.45, max(d.y, 0.0));
	float warm = clamp(warm_amount * (pow(sun_dot, 6.0) * 0.8 + horizon * 0.5), 0.0, 1.0);
	col *= mix(vec3(1.0), warm_tint * 1.15, warm);

	if (driven) {
		// Overcast: the photograph greys over into a low, even dome.
		float lum = dot(col, vec3(0.3, 0.55, 0.15));
		vec3 grey = overcast_color * exposure * (0.75 + 0.35 * smoothstep(0.0, 0.6, d.y)) * (0.85 + 0.3 * lum / max(exposure, 1e-3));
		col = mix(col, grey, overcast);
		cloud = mix(cloud, 1.0, overcast);

		// Twilight: a glow low over where the sun went down (or comes up),
		// lilac overhead, the clouds lit from below.
		vec2 flat_d = normalize(d.xz + vec2(1e-5));
		vec2 flat_s = normalize(sun.xz + vec2(1e-5));
		float toward = max(dot(flat_d, flat_s), 0.0);
		float low = 1.0 - smoothstep(-0.02, 0.32, d.y);
		float glow = twilight * (pow(toward, 3.0) * 0.85 + 0.15) * low * (1.0 - 0.7 * overcast);
		col += twilight_glow * glow * 0.55;
		col = mix(col, col * 0.6 + twilight_high * 0.1, twilight * smoothstep(0.2, 0.9, d.y) * 0.6);
		col = mix(col, col * twilight_glow * 2.0 + twilight_glow * 0.04, twilight * cloud * (0.35 + 0.65 * toward) * (1.0 - overcast));

		// Night: a deep blue gradient; moonlit clouds; stars; the moon.
		vec3 night_sky = mix(night_horizon, night_zenith, sqrt(max(d.y, 0.0)));
		vec3 moon = normalize(moon_dir);
		float moon_dot = max(dot(d, moon), 0.0);
		night_sky += vec3(0.05, 0.07, 0.12) * moon_light * pow(moon_dot, 12.0) * 0.6;
		vec3 moonlit = vec3(0.07, 0.085, 0.12) * (0.25 + 0.75 * moon_light) * (0.5 + 0.8 * pow(moon_dot, 3.0));
		night_sky = mix(night_sky, moonlit, cloud * 0.85);
		col = mix(col, night_sky, night);
		if (!AT_CUBEMAP_PASS) {
			vec3 sd = rotate_about(d, normalize(pole), star_turn);
			float s = star_field(sd) * stars * smoothstep(0.0, 0.18, d.y) * (1.0 - cloud);
			col += vec3(0.85, 0.9, 1.0) * s * 0.35;
			// The moon's disc and its halo.
			float disc = smoothstep(0.99955, 0.99968, moon_dot);
			float mottle = 0.82 + 0.18 * hash13(floor(d * 900.0));
			col += vec3(0.95, 0.96, 1.0) * disc * mottle * 2.2 * moon_light * (1.0 - 0.85 * cloud) * smoothstep(-0.02, 0.04, moon.y);
			col += vec3(0.4, 0.45, 0.6) * pow(moon_dot, 400.0) * 0.25 * moon_light * (1.0 - 0.6 * cloud);
		}
	}

	// Haze at the horizon (matches the fog on the far mountains).
	float haze = (1.0 - smoothstep(0.0, haze_height, d.y)) * haze_amount;
	vec3 haze_col = haze_color * (1.0 + pow(sun_dot, 8.0) * 1.2 * (1.0 - night));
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
