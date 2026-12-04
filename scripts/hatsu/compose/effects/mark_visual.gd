extends NenEffectVisual
## MARKED: a small sigil of aura set on the body, over the heart (on a prop,
## above it). Hidden like In: nothing shows to the naked eye; Gyo condenses it
## out of the air, turning slowly. The mark itself is felt, not seen.

var _sigil: MeshInstance3D
var _material: ShaderMaterial
var _reveal := 0.0
var _reveal_target := 0.0


func _build() -> void:
	fade_in = 0.4
	fade_out = 1.0
	add_to_group(&"in_hidden")
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (0.24 if NenTarget.is_person(target) else clampf(radius, 0.18, 0.4))
	_material = NenFx.material(&"sigil", tint, {&"reveal": 0.0})
	_sigil = MeshInstance3D.new()
	_sigil.mesh = quad
	_sigil.material_override = _material
	_sigil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sigil.visible = false
	add_child(_sigil)


## Always hidden like In, whatever laid it: its own reveal does the fading.
func set_concealment(_c: float) -> void:
	concealment = 0.0
	add_to_group(&"in_hidden")


## GyoVision (and Reveal) call this every frame while someone looks.
func set_gyo_reveal(t: float) -> void:
	super.set_gyo_reveal(t)
	_reveal_target = clampf(t, 0.0, 1.0)


func _animate(delta: float) -> void:
	_reveal = lerpf(_reveal, _reveal_target, 1.0 - exp(-8.0 * delta))
	var t := _reveal * shown
	_sigil.visible = t > 0.003
	if not _sigil.visible:
		return
	_material.set_shader_parameter(&"reveal", t)
	if NenTarget.is_person(target):
		var b := facing_basis()
		_sigil.global_position = global_position + b * Vector3(0.06, at_height(1.3), radius + 0.12)
	else:
		_sigil.global_position = global_position + Vector3.UP * (height + 0.18)
	_sigil.scale = Vector3.ONE * (1.0 + 0.04 * sin(age * 2.0))
