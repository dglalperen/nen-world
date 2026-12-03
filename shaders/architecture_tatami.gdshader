shader_type spatial;
// The dojo floor on the 10 x 10 m sparring mat: a border of light timber
// boards and a field of tatami laid in alternating rows (a row of standing
// mats, then two rows of mats lying across), each with cloth edges along its
// long sides, a tight seam at its short ends and its own shade of rush.
// Mesh UVs are metres across the mat from its north-west corner.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D tatami_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tatami_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tatami_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec2 mat_size = vec2(10.0, 10.0);
uniform float border = 0.4;
uniform vec2 tatami = vec2(0.92, 1.84);
uniform vec3 heri_color : source_color = vec3(0.10, 0.11, 0.13);
uniform vec3 wood_tint : source_color = vec3(0.82, 0.70, 0.56);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 p = UV;
	vec3 alb;
	float rough;
	float ao = 1.0;
	vec2 nxy;
	vec2 inner = p - vec2(border);
	vec2 field = mat_size - 2.0 * vec2(border);
	bool in_field = inner.x > 0.0 && inner.y > 0.0 && inner.x < field.x && inner.y < field.y;
	// Which way the surface runs: 0 = long axis along V, 1 = along U.
	if (in_field) {
		float row = floor(inner.y / tatami.y);
		bool across = mod(row, 2.0) > 0.5;
		vec2 cell;
		vec2 local;
		vec2 size;
		if (!across) {
			size = tatami;
			cell = floor(inner / size);
			local = inner - cell * size;
		} else {
			size = tatami.yx;
			cell = floor(inner / size);
			local = inner - cell * size;
		}
		// Long axis -> texture U (rush stalks), short axis -> V (one mat = 0.5 V).
		float along = across ? local.x : local.y;
		float span = across ? local.y : local.x;
		float rnd = hash12(cell + row * 17.0 + (across ? 5.0 : 0.0));
		vec2 tuv = vec2(along / (tatami.y) + rnd * 3.0, span / tatami.x * 0.5 + (rnd > 0.5 ? 0.5 : 0.0));
		alb = texture(tatami_albedo, tuv).rgb;
		vec3 arm = texture(tatami_arm, tuv).rgb;
		nxy = texture(tatami_normal, tuv).xy * 2.0 - 1.0;
		rough = arm.g;
		ao = arm.r;
		// Each mat a little different: greener when new, straw-gold when old.
		vec3 aged = vec3(dot(alb, vec3(0.35, 0.5, 0.15))) * vec3(1.18, 1.02, 0.72);
		alb = mix(alb, aged, 0.1 + rnd * 0.25);
		// Rush greys toward olive with age; keep it from reading as cream.
		alb = mix(alb, vec3(dot(alb, vec3(0.33))) * vec3(0.95, 1.0, 0.78), 0.35);
		alb *= 0.56 + rnd * 0.1;
		// Our own cloth edges along the long sides (the texture's are hidden).
		float side = min(span, tatami.x - span);
		float heri = 1.0 - smoothstep(0.034, 0.038, side);
		float stripe = step(0.5, fract(along * 18.0)) * 0.15;
		alb = mix(alb, heri_color * (0.9 + stripe), heri);
		rough = mix(rough, 0.75, heri);
		nxy = mix(nxy, vec2(0.0), heri);
		// Seams: hairline at the short ends, a crease at the cloth edge.
		float end = min(along, tatami.y - along);
		float seam = 1.0 - smoothstep(0.0, 0.006, min(end, side));
		alb *= 1.0 - seam * 0.6;
		ao *= 1.0 - seam * 0.5;
		// Polished where feet go, a little.
		float wear = smoothstep(4.5, 0.5, length(p - mat_size * 0.5));
		rough = mix(rough, rough * 0.8, wear);
	} else {
		// Timber border: boards running around the field.
		bool horiz = (p.y < border || p.y > mat_size.y - border) && p.x > p.y * 0.0;
		vec2 wuv = horiz ? vec2(p.x, p.y) : vec2(p.y, p.x);
		wuv /= 1.9;
		alb = texture(wood_albedo, wuv).rgb * wood_tint;
		vec3 arm = texture(wood_arm, wuv).rgb;
		nxy = texture(wood_normal, wuv).xy * 2.0 - 1.0;
		if (!horiz) nxy = nxy.yx;
		rough = arm.g * 0.85;
		ao = arm.r;
		float lum = dot(alb, vec3(0.3, 0.59, 0.11));
		alb = mix(alb, vec3(lum) * vec3(1.0, 0.92, 0.82), 0.6) * 0.8;
		// Seam between border and field.
		vec2 d = abs(p - mat_size * 0.5) - (field * 0.5);
		float seam = 1.0 - smoothstep(0.0, 0.008, max(d.x, d.y));
		alb *= 1.0 - seam * 0.6;
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	AO = ao;
	AO_LIGHT_AFFECT = 0.2;
	SPECULAR = 0.4;
	NORMAL_MAP = vec3(clamp(nxy * 1.6, -1.0, 1.0) * 0.5 + 0.5, 1.0);
}
