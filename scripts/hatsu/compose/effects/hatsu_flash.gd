class_name HatsuFlash
extends RefCounted
## The two crisp beats of a Hatsu in its own colour (HatsuTint):
## - cast(): the tell as a move begins. A hot point that blooms and is gone
##   in about a quarter second, a thin ring breathing out from it, and on
##   High a brief coloured light on the surroundings. Short and readable: an
##   opponent who watches the hands sees the colour before the move lands.
## - impact(): the accent where a move reaches something. A smaller, sharper
##   point and a ring that opens across the struck surface.
##
## Both are a glow quad and a ring (NenFx shaders), tweened and freed: no
## particles, so the smoke around them stays smooth, and nothing lingers.
## Low effects quality draws the point only. A strength below NenFx.SEE_MIN
## (a cast under In, an onlooker without Gyo) draws nothing.

## Seconds the cast tell lasts (bloom + fade), and the impact accent.
const CAST_TIME := 0.26
const IMPACT_TIME := 0.2
## Light on High: energy at the peak, range (m).
const CAST_LIGHT := 1.4
const CAST_LIGHT_RANGE := 3.0


## The cast tell at `at` (world), under `parent` (the carrier, so In fades it
## with the rest; top level so it stays where it was cast). `size` ~ the
## hand-sized point's diameter (m), `strength` 0..1 (visibility included).
static func cast(parent: Node, at: Vector3, color: Color, size := 0.5, strength := 1.0) -> Node3D:
	if parent == null or not parent.is_inside_tree() or strength < NenFx.SEE_MIN:
		return null
	var c := HatsuTint.flash(color)
	var root := Node3D.new()
	root.name = "CastFlash"
	root.top_level = true
	parent.add_child(root)
	root.global_position = at
	var point := NenFx.glow(root, c, size, 3.2)
	var pm := point.material_override as ShaderMaterial
	pm.set_shader_parameter(&"core", 0.22)
	pm.set_shader_parameter(&"halo", 0.55)
	pm.set_shader_parameter(&"strength", strength)
	point.scale = Vector3.ONE * 0.45
	var level := GraphicsQuality.level(&"effects")
	var t := root.create_tween().set_parallel(true)
	t.tween_property(point, "scale", Vector3.ONE * 1.2, CAST_TIME * 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float) -> void: pm.set_shader_parameter(&"strength", v), strength, 0.0, CAST_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if level >= 1:
		var ring := _ring(root, HatsuTint.rim(color), size * 3.2, strength)
		ring.global_basis = facing(_toward_eye(root, at))
		_open_ring(t, ring, strength, CAST_TIME)
	if level >= 2:
		var light := OmniLight3D.new()
		light.light_color = c
		light.omni_range = CAST_LIGHT_RANGE
		light.light_energy = CAST_LIGHT * strength
		light.shadow_enabled = false
		root.add_child(light)
		t.tween_property(light, "light_energy", 0.0, CAST_TIME).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(root.queue_free)
	return root


## The accent where a move reaches something: at `at` (world) across a
## surface facing `normal`, in the scene (a shot that lands is gone at once).
static func impact(anchor: Node, at: Vector3, normal: Vector3, color: Color, strength := 1.0) -> Node3D:
	var scene := NenFx.scene_root(anchor)
	if scene == null or strength < NenFx.SEE_MIN:
		return null
	var root := Node3D.new()
	root.name = "ImpactAccent"
	scene.add_child(root)
	root.global_position = at
	var s := clampf(strength, 0.0, 1.0)
	var point := NenFx.glow(root, HatsuTint.flash(color), 0.32 + 0.22 * s, 3.6)
	var pm := point.material_override as ShaderMaterial
	pm.set_shader_parameter(&"core", 0.16)
	pm.set_shader_parameter(&"halo", 0.35)
	pm.set_shader_parameter(&"strength", s)
	point.scale = Vector3.ONE * 0.6
	var t := root.create_tween().set_parallel(true)
	t.tween_property(point, "scale", Vector3.ONE * 1.1, IMPACT_TIME * 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float) -> void: pm.set_shader_parameter(&"strength", v), s, 0.0, IMPACT_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if GraphicsQuality.level(&"effects") >= 1:
		var ring := _ring(root, HatsuTint.rim(color), 0.9 + 0.6 * s, s)
		ring.global_basis = facing(normal)
		_open_ring(t, ring, s, IMPACT_TIME * 1.3)
	t.chain().tween_callback(root.queue_free)
	return root


## A basis whose +Y (a PlaneMesh's face) points along `n`.
static func facing(n: Vector3) -> Basis:
	var up := n.normalized() if n.length_squared() > 1e-4 else Vector3.UP
	var side := Vector3.FORWARD if absf(up.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var x := side.cross(up).normalized()
	return Basis(x, up, x.cross(up).normalized())


static func _ring(parent: Node3D, c: Color, size: float, strength: float) -> MeshInstance3D:
	return NenFx.pool(parent, c, size, {&"ring": 1.0, &"progress": 0.05, &"width": 0.05, &"alpha": strength, &"energy": 2.2, &"swirl": 1.2})


static func _open_ring(t: Tween, ring: MeshInstance3D, strength: float, time: float) -> void:
	var rm := ring.material_override as ShaderMaterial
	t.tween_method(func(v: float) -> void:
		rm.set_shader_parameter(&"progress", v)
		rm.set_shader_parameter(&"alpha", strength * (1.0 - v * v)), 0.05, 0.95, time) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


static func _toward_eye(node: Node, at: Vector3) -> Vector3:
	var d := NenFx.eye(node) - at
	return d.normalized() if d.length_squared() > 1e-4 else Vector3.BACK
