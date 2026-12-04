class_name NenFx
extends RefCounted
## Shared look of composed-Hatsu effects: the shaders (aura strands, smoky
## shells, ground pools, sigils, glow points), camera-facing ribbon drawing
## and soft particle wisps, all in the white-smoke aura style. Property tints
## come from HatsuProperty.tint().
##
## Shaders are built once from code (they are part of this module) and shared.

## Camera-facing ribbon of aura. UV.x across, UV.y along (0 start .. 1 end).
## COLOR.a = strength. UV2.x = flow speed along the ribbon (+ toward the end,
## beads travel with it), UV2.y = seed.
const STRAND_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.92, 0.96, 1.0);
uniform float energy = 1.6;
uniform float core_width = 0.22;
uniform float smoke = 1.0;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n21(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) { return 0.5 * n21(p) + 0.3 * n21(p * 2.1 + 3.7) + 0.2 * n21(p * 4.3 + 9.1); }
void fragment() {
	float along = UV.y;
	float across = abs(UV.x - 0.5) * 2.0;
	float flow = UV2.x;
	float seed = UV2.y;
	float t = TIME;
	float n = fbm(vec2(along * 7.0 - t * (0.6 + abs(flow)) * sign(flow + 0.0001) + seed * 13.0, across * 1.7 + t * 0.35));
	float core = exp(-pow(across / core_width, 2.0));
	float halo = exp(-pow(across / 0.85, 2.0)) * (0.08 + 0.4 * n) * smoke;
	float beads = pow(0.5 + 0.5 * sin(along * 34.0 - t * flow * 9.0 + seed * 6.0), 6.0) * step(0.05, abs(flow));
	float ends = smoothstep(0.0, 0.05, along) * smoothstep(0.0, 0.06, 1.0 - along);
	float a = (core * (0.55 + 0.35 * n + 0.6 * beads) + halo) * ends;
	ALBEDO = tint * energy * (0.9 + 0.5 * beads);
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0);
}
"""

## A smoky shell around a body (shield, seal collapse, reveal pulse). Rim-lit,
## faint face-on; `cells` draws the crazed seams of a hardened layer, `flash`
## brightens it all (a blow landing on the shield).
const SHELL_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.92, 0.96, 1.0);
uniform float alpha = 1.0;
uniform float energy = 1.6;
uniform float rim_power = 2.2;
uniform float face = 0.06;
uniform float cells = 0.0;
uniform float flash = 0.0;
uniform float scroll = 0.5;
uniform float noise_scale = 4.0;
uniform float sink = 0.0;
varying vec3 wpos;
varying vec3 lpos;
float h31(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float n31(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float fbm(vec3 p) { return 0.55 * n31(p) + 0.3 * n31(p * 2.03) + 0.15 * n31(p * 4.1); }
vec3 h33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}
float seams(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p);
	float d1 = 8.0; float d2 = 8.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 o = h33(i + g);
				float d = length(g + o - f);
				if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
			}
		}
	}
	return 1.0 - smoothstep(0.0, 0.035, d2 - d1);
}
void vertex() {
	lpos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float n = fbm(wpos * noise_scale + vec3(0.0, -TIME * scroll + sink * TIME, 0.0));
	float c = 0.0;
	if (cells > 0.0) { c = seams(lpos * 5.5 + vec3(0.0, TIME * 0.05, 0.0)) * cells; }
	float body = fres * (0.45 + 0.8 * n) + face * (0.4 + n) + c * (0.25 + 0.5 * fres);
	float a = (body + flash * (0.25 + 0.75 * fres)) * alpha;
	ALBEDO = tint * energy * (1.0 + 0.8 * flash + 0.6 * c);
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

## A flat pool of aura smoke on the ground (PlaneMesh, UV 0..1). `ring` turns
## it into an expanding ring (0 = off): `progress` 0..1 grows it.
const POOL_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.92, 0.96, 1.0);
uniform float alpha = 1.0;
uniform float energy = 1.4;
uniform float swirl = 0.4;
uniform float ring = 0.0;
uniform float progress = 0.0;
uniform float width = 0.08;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n21(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) { return 0.5 * n21(p) + 0.3 * n21(p * 2.1 + 3.7) + 0.2 * n21(p * 4.3 + 9.1); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float tw = ang + swirl * TIME + r * 2.5;
	float n = fbm(vec2(cos(tw), sin(tw)) * 2.5 * r + vec2(TIME * 0.2, 0.0));
	float a;
	if (ring > 0.0) {
		float d = abs(r - progress);
		a = exp(-pow(d / width, 2.0)) * (0.5 + 0.7 * n) * (1.0 - progress * 0.7);
	} else {
		a = pow(clamp(1.0 - r, 0.0, 1.0), 1.6) * (0.25 + 0.9 * n);
	}
	ALBEDO = tint * energy;
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
"""

## Camera-facing glow point (QuadMesh): hot core, soft halo, a little roil.
const GLOW_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(0.92, 0.96, 1.0);
uniform float energy = 2.5;
uniform float strength = 1.0;
uniform float core = 0.18;
uniform float halo = 0.4;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) * (1.0 + 0.08 * sin(atan(p.y, p.x) * 5.0 + TIME * 6.0));
	float hot = exp(-(r * r) / (core * core));
	float soft = pow(clamp(1.0 - r, 0.0, 1.0), 2.2) * halo;
	ALBEDO = color * energy * (hot + soft) * strength;
}
"""

## The mark: a small original sigil (a ring, three hooked strokes turning
## around a point) drawn on a camera-facing quad. Seen only with Gyo:
## `reveal` 0..1 condenses it.
const SIGIL_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.92, 0.96, 1.0);
uniform float reveal = 0.0;
uniform float energy = 2.2;
uniform float spin = 0.4;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n21(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
float stroke(vec2 p, float ang) {
	// A hooked stroke: from r 0.2 out to 0.6, bending around as it goes.
	float r = length(p);
	float a = atan(p.y, p.x) - ang - (r - 0.2) * 2.2;
	a = mod(a + 3.14159, 6.28318) - 3.14159;
	float d = r * abs(a);
	float w = mix(0.05, 0.018, smoothstep(0.2, 0.6, r));
	return exp(-pow(d / w, 2.0)) * smoothstep(0.16, 0.22, r) * (1.0 - smoothstep(0.55, 0.62, r));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = TIME * spin;
	float ring = exp(-pow((r - 0.78) / 0.035, 2.0));
	float ring2 = exp(-pow((r - 0.68) / 0.018, 2.0)) * (0.5 + 0.5 * sin(atan(p.y, p.x) * 9.0 - TIME * 1.5));
	float marks = 0.0;
	for (int i = 0; i < 3; i++) { marks += stroke(p, t + float(i) * 2.0944); }
	float centre = exp(-pow(r / 0.08, 2.0));
	float n = n21(p * 5.0 + vec2(0.0, -TIME * 0.8));
	float shape = clamp(ring + ring2 * 0.6 + marks * 1.2 + centre, 0.0, 1.5);
	float haze = exp(-pow(r / 0.85, 2.0)) * 0.12 * n;
	float grow = smoothstep(0.0, 1.0, reveal);
	ALBEDO = tint * energy;
	ALPHA = clamp((shape * (0.65 + 0.35 * n) + haze) * grow * (1.0 - smoothstep(0.9, 1.0, r)), 0.0, 1.0);
}
"""

const WISP_SHADER := preload("res://shaders/aura_wisp.gdshader")

const AURA_WHITE := Color(0.92, 0.96, 1.0)

static var _shaders := {}

## In: while one contact is being applied (HatsuEffects.apply,
## HatsuProperty.apply_contact), how hidden the ability is (0..1, its
## technique's `concealment`) and how much of it an onlooker sees right now
## (its `visibility()`, Gyo included). Captions, bursts and hit flashes skip
## themselves when `see` is low; lasting visuals take `hidden` and join
## "in_hidden" so Gyo brings them back. Outside a contact: 0 and 1.
static var hidden := 0.0
static var see := 1.0
## Below this much `see`, one-off flashes and captions are not drawn.
const SEE_MIN := 0.3


## Enters the In context of `contact` (pair with end_contact()).
static func begin_contact(contact: HatsuContact) -> void:
	var v := concealment_of(contact.caster if contact else null)
	hidden = v.x
	see = v.y


static func end_contact() -> void:
	hidden = 0.0
	see = 1.0


## (concealment, visibility) of the Hatsu `caster` is using: its NenController's
## technique (duck typed: caster.nen.hatsu.concealment / visibility()).
static func concealment_of(caster: Node) -> Vector2:
	if caster == null or not is_instance_valid(caster):
		return Vector2(0.0, 1.0)
	var nen: Variant = caster.get(&"nen")
	if not (nen is Object) or not is_instance_valid(nen):
		return Vector2(0.0, 1.0)
	var technique: Variant = (nen as Object).get(&"hatsu")
	if not (technique is Object) or not is_instance_valid(technique):
		return Vector2(0.0, 1.0)
	var c: Variant = (technique as Object).get(&"concealment")
	if c == null or float(c) <= 0.001:
		return Vector2(0.0, 1.0)
	var v := 1.0 - float(c)
	if (technique as Object).has_method(&"visibility"):
		v = float((technique as Object).call(&"visibility"))
	return Vector2(clampf(float(c), 0.0, 1.0), clampf(v, 0.0, 1.0))


static func shader(code_name: StringName) -> Shader:
	if _shaders.has(code_name):
		return _shaders[code_name]
	var s := Shader.new()
	match code_name:
		&"strand": s.code = STRAND_CODE
		&"shell": s.code = SHELL_CODE
		&"pool": s.code = POOL_CODE
		&"glow": s.code = GLOW_CODE
		&"sigil": s.code = SIGIL_CODE
	_shaders[code_name] = s
	return s


static func material(code_name: StringName, tint: Color, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(code_name)
	m.set_shader_parameter(&"color" if code_name == &"glow" else &"tint", Color(tint.r, tint.g, tint.b))
	for key: StringName in params:
		m.set_shader_parameter(key, params[key])
	return m


## A MeshInstance3D drawing an ImmediateMesh in world space (top level,
## never culled): ribbons are rebuilt into it every frame.
static func ribbon_view(parent: Node, mesh: ImmediateMesh) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.top_level = true
	view.custom_aabb = AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))
	parent.add_child(view)
	view.global_transform = Transform3D.IDENTITY
	return view


## Appends a camera-facing ribbon through `points` (world space) to an open
## TRIANGLES surface. `widths` per point (or one value), alpha per point via
## `alphas` (or 1), `flow` and `seed` go to UV2.
static func ribbon(mesh: ImmediateMesh, points: PackedVector3Array, eye: Vector3, width: float,
		alpha: float, flow := 0.0, seed := 0.0, widths := PackedFloat32Array(), alphas := PackedFloat32Array()) -> void:
	var count := points.size()
	if count < 2:
		return
	var sides := PackedVector3Array()
	sides.resize(count)
	for k in count:
		var a := points[maxi(k - 1, 0)]
		var b := points[mini(k + 1, count - 1)]
		var tangent := b - a
		if tangent.length_squared() < 1e-10:
			tangent = Vector3.UP
		var side := tangent.cross(eye - points[k])
		if side.length_squared() < 1e-10:
			side = tangent.cross(Vector3.RIGHT)
		var w := widths[k] if k < widths.size() else width
		sides[k] = side.normalized() * w
	# Two triangles per segment (corners 0 1 2, 0 2 3), written out flat: no
	# arrays built per segment (this runs for every strand of every visual).
	var uv2 := Vector2(flow, seed)
	for k in count - 1:
		var s0 := float(k) / (count - 1)
		var s1 := float(k + 1) / (count - 1)
		var c0 := Color(1, 1, 1, alpha * (alphas[k] if k < alphas.size() else 1.0))
		var c1 := Color(1, 1, 1, alpha * (alphas[k + 1] if k + 1 < alphas.size() else 1.0))
		var q0 := points[k] - sides[k]
		var q1 := points[k] + sides[k]
		var q2 := points[k + 1] + sides[k + 1]
		var q3 := points[k + 1] - sides[k + 1]
		var u0 := Vector2(0, s0)
		var u2 := Vector2(1, s1)
		mesh.surface_set_color(c0)
		mesh.surface_set_uv(u0)
		mesh.surface_set_uv2(uv2)
		mesh.surface_add_vertex(q0)
		mesh.surface_set_color(c0)
		mesh.surface_set_uv(Vector2(1, s0))
		mesh.surface_set_uv2(uv2)
		mesh.surface_add_vertex(q1)
		mesh.surface_set_color(c1)
		mesh.surface_set_uv(u2)
		mesh.surface_set_uv2(uv2)
		mesh.surface_add_vertex(q2)
		mesh.surface_set_color(c0)
		mesh.surface_set_uv(u0)
		mesh.surface_set_uv2(uv2)
		mesh.surface_add_vertex(q0)
		mesh.surface_set_color(c1)
		mesh.surface_set_uv(u2)
		mesh.surface_set_uv2(uv2)
		mesh.surface_add_vertex(q2)
		mesh.surface_set_color(c1)
		mesh.surface_set_uv(Vector2(0, s1))
		mesh.surface_set_uv2(uv2)
		mesh.surface_add_vertex(q3)


## Position of the active camera (or a point far above if there is none).
static func eye(node: Node) -> Vector3:
	var viewport := node.get_viewport() if node and node.is_inside_tree() else null
	var camera := viewport.get_camera_3d() if viewport else null
	return camera.global_position if camera else Vector3(0, 50, 0)


## Share of particles Hatsu effects spawn at the effects quality (Settings).
static func effects_share() -> float:
	return [0.4, 0.7, 1.0, 1.0][GraphicsQuality.level(&"effects")]


## Soft particle wisps (the aura's smoke). Not named before it is added
## (that leaks the shader). `options`: amount, lifetime, radius, ring (bool),
## velocity (Vector2 min/max), direction, spread, gravity, size (Vector2 m),
## alpha, damping, energy, local (bool).
static func wisps(parent: Node, tint: Color, options := {}) -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	var radius: float = options.get("radius", 0.2)
	if options.get("ring", false):
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		process.emission_ring_axis = Vector3.UP
		process.emission_ring_radius = radius
		process.emission_ring_inner_radius = radius * 0.6
		process.emission_ring_height = options.get("height", 0.1)
	elif options.has("box"):
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		process.emission_box_extents = options.box
	else:
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		process.emission_sphere_radius = radius
	process.direction = options.get("direction", Vector3.UP)
	process.spread = options.get("spread", 30.0)
	var v: Vector2 = options.get("velocity", Vector2(0.1, 0.3))
	process.initial_velocity_min = v.x
	process.initial_velocity_max = v.y
	process.gravity = options.get("gravity", Vector3(0, 0.4, 0))
	var damp: Vector2 = options.get("damping", Vector2(0.4, 1.0))
	process.damping_min = damp.x
	process.damping_max = damp.y
	var size: Vector2 = options.get("size", Vector2(0.6, 1.3))
	process.scale_min = size.x
	process.scale_max = size.y
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(0.5, 1.0))
	curve.add_point(Vector2(1, 1.3))
	var curve_tex := CurveTexture.new()
	curve_tex.curve = curve
	process.scale_curve = curve_tex
	var alpha: float = options.get("alpha", 0.35)
	var fade := Gradient.new()
	fade.set_color(0, Color(tint, 0.0))
	fade.add_point(0.25, Color(tint, alpha))
	fade.set_color(fade.get_point_count() - 1, Color(tint, 0.0))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	process.color_ramp = fade_tex
	var mat := ShaderMaterial.new()
	mat.shader = WISP_SHADER
	mat.set_shader_parameter(&"energy", options.get("energy", 1.4))
	var quad := QuadMesh.new()
	var quad_size: float = options.get("quad", 0.16)
	quad.size = Vector2.ONE * quad_size
	quad.material = mat
	var particles := GPUParticles3D.new()
	# Effects quality (Settings): Low and Medium draw fewer of them.
	particles.amount = maxi(2, roundi(int(options.get("amount", 16)) * effects_share()))
	particles.lifetime = options.get("lifetime", 1.0)
	particles.local_coords = options.get("local", false)
	particles.process_material = process
	particles.draw_pass_1 = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	parent.add_child(particles)
	return particles


static func glow(parent: Node, tint: Color, size: float, energy := 2.5) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var view := MeshInstance3D.new()
	view.mesh = quad
	view.material_override = material(&"glow", tint, {&"energy": energy})
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return view


static func pool(parent: Node, tint: Color, size: float, params := {}) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * size
	var view := MeshInstance3D.new()
	view.mesh = plane
	view.material_override = material(&"pool", tint, params)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return view


static func shell(parent: Node, tint: Color, mesh: Mesh, params := {}) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material(&"shell", tint, params)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return view


## Cubic Bezier.
static func bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, s: float) -> Vector3:
	var u := 1.0 - s
	return p0 * (u * u * u) + p1 * (3.0 * u * u * s) + p2 * (3.0 * u * s * s) + p3 * (s * s * s)


## Scene root for one-off effects.
static func scene_root(node: Node) -> Node:
	if node == null or not node.is_inside_tree():
		return null
	var tree := node.get_tree()
	return tree.current_scene if tree.current_scene else tree.root


## Sounds go through NenSfx, looked up when first needed: the effects stay
## free of the audio (and through it the whole game's) script dependencies,
## so pure-logic tests can load them.
static var _nen_sfx: Script


static func _sfx_script() -> Script:
	if _nen_sfx == null:
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null or tree.root.get_node_or_null(^"Sfx") == null:
			return null
		_nen_sfx = load("res://scripts/audio/nen/nen_sfx.gd")
	return _nen_sfx


## NenSfx.play (a Node3D or Vector3 `where`).
static func sound(id: StringName, where: Variant = null, volume_offset := 0.0, pitch := 1.0) -> void:
	if where is Node and not (is_instance_valid(where) and (where as Node).is_inside_tree()):
		return # Nowhere to play it (a body out of the world).
	var sfx := _sfx_script()
	if sfx:
		sfx.call(&"play", id, where, volume_offset, pitch)


static var _hatsu_sfx: Script


## HatsuSfx.<method>(args...) (effects, their loops), loaded like NenSfx.
## Skipped for a Node3D `where` that is out of the world.
static func hatsu(method: StringName, args: Array) -> void:
	if _sfx_script() == null:
		return
	if _hatsu_sfx == null:
		_hatsu_sfx = load("res://scripts/audio/hatsu/hatsu_sfx.gd")
	_hatsu_sfx.callv(method, args)


## Gives a Nen user who isn't a Player its aura's voice on the body
## (AuraVoice.attach), when the game's audio is there.
static func aura_voice(body: Node3D) -> void:
	if body != null and _sfx_script() != null:
		load("res://scripts/audio/nen/aura_voice.gd").call(&"attach", body)


## NenSfx.strike_landed.
static func strike_sound(strike: Strike, result: DamageModel.Result, power: float) -> void:
	var sfx := _sfx_script()
	if sfx:
		sfx.call(&"strike_landed", strike, result, power)


## dB for a 0..1 strength over a range (as NenSfx.strength_db).
static func strength_db(strength: float, range_db := 10.0) -> float:
	return -range_db * (1.0 - clampf(strength, 0.0, 1.0))
