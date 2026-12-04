extends NenEffectVisual
## STUNNED: the aura round the head is knocked out of true: a broken ring of
## it reels about the head, flickering, with a few bright motes thrown round
## it. Snaps in wide and tightens.

const DASHES := 7

var _mesh := ImmediateMesh.new()
var _material: ShaderMaterial
var _motes: Array[MeshInstance3D] = []
var _flicker := 1.0
var _flicker_in := 0.0


func _build() -> void:
	fade_in = 0.08
	fade_out = 0.3
	_material = NenFx.material(&"strand", tint, {&"energy": 2.6, &"core_width": 0.32, &"smoke": 0.8})
	NenFx.ribbon_view(self, _mesh)
	for i in 3:
		_motes.append(NenFx.glow(self, tint, 0.11, 3.0))
	pulse = 1.0


func _animate(delta: float) -> void:
	_mesh.clear_surfaces()
	_flicker_in -= delta
	if _flicker_in <= 0.0:
		_flicker_in = randf_range(0.03, 0.09)
		_flicker = randf_range(0.45, 1.0)
	var eye := NenFx.eye(self)
	var head := global_position + Vector3.UP * (height * 0.93 if NenTarget.is_person(target) else height + 0.15)
	var r := maxf(radius, 0.2) * (0.95 + 0.55 * pulse)
	var spin := age * 5.5
	# The whole ring wobbles off level, like a spun plate settling.
	var tilt := Basis(Vector3(cos(age * 3.1), 0.0, sin(age * 3.1)), 0.32 + 0.1 * sin(age * 7.0))
	var a := shown * _flicker
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for d in DASHES:
		var points := PackedVector3Array()
		var a0 := spin + d * TAU / DASHES
		for k in 6:
			var ang := a0 + k / 5.0 * TAU / DASHES * 0.62
			var jitter := 1.0 + 0.07 * sin(age * 31.0 + d * 2.3 + k)
			points.append(head + tilt * Vector3(cos(ang), 0.0, sin(ang)) * r * jitter)
		NenFx.ribbon(_mesh, points, eye, 0.03, a, 0.0, float(d))
	_mesh.surface_end()
	for i in _motes.size():
		var ang := -age * 7.0 + i * TAU / 3.0
		_motes[i].global_position = head + tilt * Vector3(cos(ang), 0.06 * sin(age * 9.0 + i), sin(ang)) * r * 1.12
		_motes[i].material_override.set_shader_parameter(&"strength", a)
