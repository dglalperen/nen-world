class_name SlipFx
extends RefCounted
## The island's shared look for slips, seals and conjured beasts: a few small
## shaders (kept here as code, built once and cached) and the colours that
## mean rarity. Everything aura is white smoke that drifts and curls (noise
## flowing through soft shapes), never sparks; rarity shows as a soft glow
## behind the paper, not as a colour on the aura itself.
##
## Cost: `detail()` is the effects quality (GraphicsQuality, Low..Ultra).
## Low draws the paper, one smoke wreath and no lights or particles; Medium
## adds the rarity glow; High adds wisps peeling off; Ultra adds the light.

## Glow colour per rarity (0 common .. 3 legendary): white, cool silver,
## warm gold, deep vermilion-gold.
const RARITY_GLOW := [Color(0.88, 0.93, 1.0), Color(0.72, 0.86, 1.0), Color(1.0, 0.84, 0.52), Color(1.0, 0.56, 0.36)]
const RARITY_NAMES := ["common", "uncommon", "rare", "legendary"]
const PAPER := Color(0.94, 0.915, 0.855)
const INK := Color(0.08, 0.07, 0.08)
const SEAL_RED := Color(0.72, 0.13, 0.1)
const AURA := Color(0.92, 0.96, 1.0)

const _NOISE := """
float sf_hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float sf_noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(sf_hash(i), sf_hash(i + vec2(1.0, 0.0)), u.x), mix(sf_hash(i + vec2(0.0, 1.0)), sf_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float sf_fbm(vec2 p) {
	float v = 0.0; float a = 0.5; mat2 r = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	for (int i = 0; i < 4; i++) { v += a * sf_noise(p); p = r * p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v / 0.9375;
}
"""

## Washi paper with a vermilion inner border and a deckled edge. `presence`
## fades the whole slip (In reveal, flying into the hand, dissolving);
## `glow` lights the paper's rim in the rarity colour.
const PAPER_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, specular_disabled;
uniform float presence : hint_range(0.0, 1.0) = 1.0;
uniform vec3 glow_color : source_color = vec3(0.9, 0.95, 1.0);
uniform float glow = 0.2;
uniform float burn = 0.0;
%s
void fragment() {
	vec2 p = UV;
	float fib = sf_noise(vec2(p.x * 60.0, p.y * 7.0)) * 0.5 + sf_noise(vec2(p.x * 9.0, p.y * 90.0)) * 0.5;
	vec3 paper = vec3(0.94, 0.915, 0.855) * (0.93 + 0.09 * fib) - 0.035 * sf_noise(p * 14.0);
	vec2 e = min(p, 1.0 - p);
	float outer = step(0.07, e.x) * step(0.045, e.y);
	float inner = step(0.1, e.x) * step(0.065, e.y);
	paper = mix(paper, vec3(0.62, 0.12, 0.09), (outer - inner) * 0.85);
	float edge = min(e.x, e.y);
	float deckle = smoothstep(0.0, 0.015 + 0.02 * sf_noise(p * 40.0), edge);
	// Dissolving: the paper frays from noisy patches into nothing.
	float n = sf_fbm(p * 6.0);
	float keep = smoothstep(burn - 0.08, burn + 0.08, n * 1.1);
	float rim = (1.0 - smoothstep(0.0, 0.12, edge)) + (1.0 - smoothstep(0.0, 0.1, abs(n * 1.1 - burn))) * step(0.01, burn);
	ALBEDO = paper;
	EMISSION = glow_color * glow * rim + paper * 0.18;
	ROUGHNESS = 0.92;
	ALPHA = presence * deckle * keep;
}
"""

## A camera-facing wreath of aura smoke: soft, curling noise flowing up
## through a teardrop. `strength` fades it; colour from `tint`.
const SMOKE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.92, 0.96, 1.0);
uniform float strength = 1.0;
uniform float speed = 0.35;
uniform float seed = 0.0;
%s
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float t = TIME * speed + seed * 13.0;
	// Narrower toward the top, so it reads as smoke rising off the slip.
	float width = mix(0.75, 0.25, clamp(p.y * 0.5 + 0.5, 0.0, 1.0));
	vec2 q = vec2(p.x / width, p.y);
	vec2 warp = vec2(sf_fbm(q * 1.4 + vec2(0.0, -t)), sf_fbm(q * 1.4 + vec2(5.2, -t * 1.3)));
	float n = sf_fbm(q * 2.2 + warp * 1.6 + vec2(seed, -t * 1.7));
	float shape = 1.0 - smoothstep(0.35, 1.0, length(q * vec2(1.0, 0.8)));
	float a = shape * smoothstep(0.38, 0.8, n);
	ALBEDO = tint * 1.4;
	ALPHA = clamp(a * strength, 0.0, 1.0);
}
"""

## A soft additive halo behind a slip, churning slightly: the rarity glow.
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(0.9, 0.95, 1.0);
uniform float strength = 1.0;
%s
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p) * (0.9 + 0.2 * sf_noise(p * 3.0 + TIME * 0.6));
	float halo = pow(clamp(1.0 - d, 0.0, 1.0), 2.4);
	ALBEDO = color * halo * strength;
}
"""

## A flat ring on the ground: En's pulse over a buried slip, a trial's
## circle filling with progress (`fill` 0..1 of the arc, `pulse` 0..1 an
## expanding wave). Aura white, frayed by noise.
const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.92, 0.96, 1.0);
uniform float strength = 1.0;
uniform float fill = 1.0;
uniform float pulse = -1.0;
uniform float width = 0.06;
%s
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = fract(atan(p.x, -p.y) / 6.28318 + 1.0);
	float n = sf_fbm(vec2(ang * 18.0, r * 4.0 - TIME * 0.4));
	float ring = 1.0 - smoothstep(width * 0.4, width, abs(r - 0.86 + (n - 0.5) * 0.04));
	float base_ring = ring * 0.25;
	float filled = ring * step(ang, fill);
	float wave = 0.0;
	if (pulse >= 0.0) {
		wave = (1.0 - smoothstep(0.0, 0.08, abs(r - pulse * 0.95))) * (1.0 - pulse) * smoothstep(0.3, 0.6, n);
	}
	float a = max(max(base_ring, filled), wave);
	ALBEDO = tint * 1.3;
	ALPHA = clamp(a * strength, 0.0, 1.0);
}
"""

## A conjured beast's body: a shell of aura smoke over a sphere, swelling
## with noise, its silhouette bright and its face to the camera faint.
## `strength` fades it (defeat, daylight), `flash` whitens it on a hit.
const BODY_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.9, 0.94, 1.0);
uniform float strength = 1.0;
uniform float flash = 0.0;
uniform float swell = 0.08;
uniform float seed = 0.0;
varying vec3 v_local;
%s
void vertex() {
	vec3 n = normalize(VERTEX);
	float t = TIME * 0.6 + seed * 7.0;
	float s = sf_fbm(n.xz * 2.0 + vec2(n.y * 1.5 - t, t * 0.5));
	VERTEX += NORMAL * (s - 0.4) * swell;
	v_local = VERTEX;
}
void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float t = TIME * 0.5 + seed * 3.0;
	float streak = sf_fbm(vec2(v_local.x * 5.0 + v_local.z * 3.0, v_local.y * 3.0 - t * 1.6));
	float a = (0.12 + 0.85 * pow(rim, 1.6)) * smoothstep(0.2, 0.75, streak + rim * 0.4);
	ALBEDO = mix(tint, vec3(1.0), flash) * (1.2 + flash);
	ALPHA = clamp(a * strength + flash * 0.3 * strength, 0.0, 1.0);
}
"""

static var _shaders := {}


## The compiled shader for one of the sources above (cached by name).
static func shader(name: StringName) -> Shader:
	if _shaders.has(name):
		return _shaders[name]
	var code := ""
	match name:
		&"paper": code = PAPER_SHADER
		&"smoke": code = SMOKE_SHADER
		&"glow": code = GLOW_SHADER
		&"ring": code = RING_SHADER
		&"body": code = BODY_SHADER
	var s := Shader.new()
	s.code = code % _NOISE
	_shaders[name] = s
	return s


static func material(name: StringName) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(name)
	return m


## Effects detail (GraphicsQuality.LOW .. ULTRA; High with no Settings).
static func detail() -> int:
	return GraphicsQuality.level(&"effects")


static func rarity_color(rarity: int) -> Color:
	return RARITY_GLOW[clampi(rarity, 0, RARITY_GLOW.size() - 1)]


## A camera-facing quad of `size` with `mat`, shadows off.
static func billboard(mat: Material, size: Vector2) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## A flat ground ring of `radius` (lying in XZ) with the ring shader.
static func ground_ring(radius: float) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = material(&"ring")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.03
	return mi


## Plain lit material for props (wood, stone, soil, cloth).
static func prop_material(color: Color, roughness := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


## Soft white aura wisps peeling off and rising (High and up only; the
## caller checks detail()). Uses the In wisp shader with reveal 1, the same
## smoke language as hidden aura. Never named before add_child (engine gotcha).
static func wisps(parent: Node3D, extents: Vector3, amount: int, puff: float) -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = extents
	process.direction = Vector3.UP
	process.spread = 25.0
	process.initial_velocity_min = 0.04
	process.initial_velocity_max = 0.12
	process.gravity = Vector3(0.0, 0.2, 0.0)
	process.damping_min = 0.05
	process.damping_max = 0.15
	process.scale_min = puff * 0.6
	process.scale_max = puff * 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.6))
	var grow_texture := CurveTexture.new()
	grow_texture.curve = grow
	process.scale_curve = grow_texture
	var fade := Gradient.new()
	fade.set_color(0, Color(AURA, 0.0))
	fade.set_color(1, Color(AURA, 0.0))
	fade.add_point(0.2, Color(AURA, 0.4))
	fade.add_point(0.6, Color(AURA, 0.2))
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	process.color_ramp = fade_texture
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = InHiddenPiece.WISP_SHADER
	mat.set_shader_parameter(&"reveal", 1.0)
	quad.material = mat
	var emitter := GPUParticles3D.new()
	emitter.process_material = process
	emitter.draw_pass_1 = quad
	emitter.amount = amount
	emitter.lifetime = 2.0
	emitter.preprocess = 1.5
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 3, 2))
	parent.add_child(emitter)
	return emitter
