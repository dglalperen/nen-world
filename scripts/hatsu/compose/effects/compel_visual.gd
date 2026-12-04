extends NenEffectVisual
## COMPELLED: fine threads of aura run down from a point above the body to the
## head, shoulders and hips, as if it hung from a hand overhead. The hand
## leans the way the body is being steered, and the threads draw taut and
## bright while the steering is strong, slack and faint while it rests.
## When a puppet carrier steers it (NenEffects.compel_hosted) its own finger
## threads are the strings: then only a faint knot at the head remains.

const POINTS := [Vector3(0, 1.62, 0), Vector3(0.22, 1.42, 0), Vector3(-0.22, 1.42, 0),
	Vector3(0.12, 0.95, 0.02), Vector3(-0.12, 0.95, 0.02)]

var _mesh := ImmediateMesh.new()
var _material: ShaderMaterial
var _hand: MeshInstance3D
var _lean := Vector3.ZERO
var _knot: MeshInstance3D
var _quiet := 0.0


func _build() -> void:
	fade_in = 0.3
	fade_out = 0.4
	_material = NenFx.material(&"strand", tint, {&"energy": 2.0, &"core_width": 0.3, &"smoke": 0.5})
	NenFx.ribbon_view(self, _mesh)
	_hand = NenFx.glow(self, tint, 0.3, 2.0)
	_knot = NenFx.glow(self, tint, 0.16, 1.6)


func _animate(delta: float) -> void:
	_mesh.clear_surfaces()
	var steer := Vector3.ZERO
	var pull := 0.4
	if effects:
		steer = effects.compel_direction() * effects.compel_strength()
		pull = clampf(effects.compel_strength(), 0.0, 1.0)
	_lean = _lean.lerp(steer, 1.0 - exp(-4.0 * delta))
	var feet := global_position
	var top := feet + Vector3.UP * (height + 1.1) + _lean * 0.8 \
		+ Vector3(sin(age * 0.9), 0.0, cos(age * 0.7)) * 0.05
	_hand.global_position = top
	var hosted := effects != null and effects.compel_hosted
	_quiet = move_toward(_quiet, 1.0 if hosted else 0.0, delta * 3.0)
	var a := shown * (0.35 + 0.65 * pull) * (1.0 - _quiet)
	_hand.material_override.set_shader_parameter(&"strength", a)
	_knot.global_position = feet + Vector3.UP * at_height(1.66)
	_knot.material_override.set_shader_parameter(&"strength", shown * _quiet * (0.25 + 0.3 * pull))
	if a < 0.01:
		return
	var eye := NenFx.eye(self)
	var b := facing_basis()
	var person := NenTarget.is_person(target)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for i in POINTS.size():
		var local: Vector3 = POINTS[i]
		var end := feet + (b * Vector3(local.x, at_height(local.y), local.z) if person else Vector3.UP * height * (0.6 + 0.1 * i))
		var points := PackedVector3Array()
		var slack := (1.0 - pull) * 0.12
		for k in 11:
			var u := k / 10.0
			var p := top.lerp(end, u)
			p += Vector3.DOWN * sin(PI * u) * slack + b.x * sin(age * 2.0 + i + u * 3.0) * 0.01
			points.append(p)
		NenFx.ribbon(_mesh, points, eye, 0.011 + 0.005 * pull, a, -0.8 - pull, float(i))
	_mesh.surface_end()
