// Water that has spilled over the rim, on a thin shell just outside the glass.
// A sheet glazes the lip all around; rivulets run down the wall at their own
// speeds, each led by a bead, narrowing as they go. Drying shrinks them away.
// Drawn after the glass as a faint film: a slight darkening inside a rivulet
// and bright edges where its curved surface catches the light.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, specular_schlick_ggx;

uniform float rim = 0.115;
// 0..1: how far the spill has run (1 = every rivulet at the foot).
uniform float spill = 0.0;
// 0..1: wet .. dried away.
uniform float dry = 0.0;
uniform int rivulets = 9;
uniform vec3 shine : source_color = vec3(0.92, 0.96, 1.0);

varying vec3 v_obj;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	v_obj = VERTEX;
}

void fragment() {
	float ang = atan(v_obj.z, v_obj.x);
	float y = v_obj.y;
	float wet = 0.0;
	// The bright streak a curved run of water shows down its middle.
	float core = 0.0;
	// Glaze over the lip.
	float lip = smoothstep(rim - 0.007, rim - 0.0015, y) * smoothstep(0.0, 0.12, spill);
	wet = lip * 0.75;
	for (int i = 0; i < rivulets; i++) {
		float fi = float(i);
		// Spread evenly round the glass with some jitter, so every side runs.
		float a0 = (fi + 0.5 + (hash(fi + 1.0) - 0.5) * 0.7) / float(rivulets) * 6.2832 - 3.1416;
		float half_width = 0.13 + hash(fi + 7.3) * 0.12;
		float speed = 0.75 + hash(fi + 3.1) * 0.5;
		float start = hash(fi + 11.7) * 0.3;
		float prog = clamp((spill - start) / (1.0 - start) * speed, 0.0, 1.0);
		if (prog <= 0.0) {
			continue;
		}
		float front = rim - prog * (rim + 0.002);
		float wobble = sin(y * 140.0 + fi * 2.0) * 0.035 + sin(y * 57.0 + fi) * 0.04;
		float da = abs(mod(ang - a0 + wobble + 3.1416, 6.2832) - 3.1416);
		float run = clamp((y - front) / max(rim - front, 0.001), 0.0, 1.0);
		float w = half_width * mix(0.45, 1.0, run) * (1.0 - dry * 0.8);
		float lane = (1.0 - smoothstep(w * 0.55, w, da)) * step(front, y) * step(y, rim);
		float bead_r = w * 1.5;
		float bead = 1.0 - smoothstep(0.75, 1.0, length(vec2(da / bead_r, (y - front - 0.002) / 0.005)));
		wet = max(wet, max(lane, bead * (1.0 - step(0.999, prog))));
		float streak = (1.0 - smoothstep(0.0, w * 0.22, abs(da - w * 0.18))) * step(front, y) * step(y, rim);
		core = max(core, max(streak, bead * 0.8 * (1.0 - step(0.999, prog))));
	}
	float fade = 1.0 - smoothstep(0.55, 1.0, dry);
	wet *= fade;
	core *= fade;
	if (wet < 0.01) {
		discard;
	}
	float ndv = clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
	// Water on glass reads by its outline: the edges of a run bend light away
	// (a thin dark border), its rounded middle throws back a bright streak.
	float border = wet * (1.0 - wet) * 4.0;
	ALBEDO = vec3(0.01, 0.012, 0.015);
	ROUGHNESS = 0.02;
	SPECULAR = 0.8;
	EMISSION = shine * (core * 1.7 + pow(1.0 - ndv, 3.0) * 0.6 * wet + wet * 0.06 + lip * 0.5);
	ALPHA = clamp(wet * 0.22 + border * 0.65 + core * 0.7, 0.0, 1.0);
}
