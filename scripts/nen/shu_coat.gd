class_name ShuCoat
extends Node3D
## The visible side of Shu: a thin white skin of aura over an object, built as
## a small stack of shells (shaders/shu_coat.gdshader) over every mesh under
## `target`, plus a few wisps lifting off it. A settled coat is even and
## close; `flare()` swells it for a moment (an impact the coat took for the
## object). Driven by `coat` (0..1) and `density` (relative, ~1 at Ten).
## In hides it like the rest of the shroud (`visibility`).

const SHADER := preload("res://shaders/shu_coat.gdshader")
const LAYERS := 4

## 0..1 how much of the object is coated.
var coat := 0.0
## Relative density of the coat.
var density := 1.0
## 0..1 how much of the coat shows (In thins it; Gyo reads it back).
var visibility := 1.0
var _flare := 0.0
var _materials: Array[ShaderMaterial] = []
var _shells: Array[MeshInstance3D] = []
var _wisps: CPUParticles3D
var _sent := Vector4(-1, -1, -1, -1)


## Builds the shells over the meshes under `target` (call once, in the tree).
func build(target: Node3D, noise: Texture3D) -> void:
	for source: MeshInstance3D in target.find_children("*", "MeshInstance3D", true, false):
		if source.mesh == null or source.is_ancestor_of(self) or self.is_ancestor_of(source):
			continue
		for i in LAYERS:
			var material := ShaderMaterial.new()
			material.shader = SHADER
			material.render_priority = i
			material.set_shader_parameter("layer", float(i) / (LAYERS - 1))
			if noise:
				material.set_shader_parameter("noise_tex", noise)
			var shell := MeshInstance3D.new()
			shell.mesh = source.mesh
			shell.material_override = material
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			source.add_child(shell)
			_materials.append(material)
			_shells.append(shell)
	# A few slow wisps off the coat. CPU particles: one small emitter per
	# object, and no process shader to leak.
	_wisps = CPUParticles3D.new()
	_wisps.amount = 14
	_wisps.lifetime = 0.9
	_wisps.local_coords = false
	_wisps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_wisps.emission_box_extents = _extents(target)
	_wisps.direction = Vector3.UP
	_wisps.spread = 30.0
	_wisps.gravity = Vector3(0, 0.5, 0)
	_wisps.initial_velocity_min = 0.03
	_wisps.initial_velocity_max = 0.15
	_wisps.scale_amount_min = 0.5
	_wisps.scale_amount_max = 1.0
	_wisps.scale_amount_curve = _curve()
	_wisps.color_ramp = AuraVisual.fade_ramp().gradient
	_wisps.mesh = AuraVisual.particle_quad(0.07, 1.4)
	_wisps.emitting = false
	add_child(_wisps)
	_apply()


## The coat took an impact for the object: it swells and flashes once.
func flare(amount := 1.0) -> void:
	_flare = maxf(_flare, clampf(amount, 0.0, 1.0))


func _process(delta: float) -> void:
	_flare = maxf(0.0, _flare - delta * 2.5)
	_apply()


func _apply() -> void:
	var shown := coat * lerpf(0.12, 1.0, visibility)
	var now := Vector4(shown, density, _flare, 0.0)
	var visible_now := shown > 0.005
	for shell in _shells:
		shell.visible = visible_now
	if _wisps:
		_wisps.emitting = shown > 0.35 and visibility > 0.3
		_wisps.color = Color(0.92, 0.96, 1.0, 0.35 * shown)
	if now.is_equal_approx(_sent) or not visible_now and _sent.x <= 0.005:
		return
	_sent = now
	for material in _materials:
		material.set_shader_parameter("coat", shown)
		material.set_shader_parameter("density", density)
		material.set_shader_parameter("flare", _flare)


func _extents(target: Node3D) -> Vector3:
	var box := AABB()
	var found := false
	for item: VisualInstance3D in target.find_children("*", "VisualInstance3D", true, false):
		var b := item.transform * item.get_aabb()
		box = b if not found else box.merge(b)
		found = true
	return box.size * 0.5 if found else Vector3.ONE * 0.05


static func _curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.5))
	return curve
