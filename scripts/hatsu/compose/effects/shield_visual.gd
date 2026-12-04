extends NenEffectVisual
## SHIELDED: the aura hardened into a layer a hand's width off the body: a
## smooth, rim-lit shell with faint seams across it like glaze, settling in
## from a little wider. A blow on it lights it up.

var _shell: MeshInstance3D
var _wisps: GPUParticles3D


func _build() -> void:
	fade_in = 0.35
	fade_out = 0.5
	var mesh: Mesh
	if NenTarget.is_person(target):
		var capsule := CapsuleMesh.new()
		capsule.radius = radius + 0.17
		capsule.height = height + 0.25
		capsule.radial_segments = 28
		capsule.rings = 10
		mesh = capsule
	else:
		var sphere := SphereMesh.new()
		var r := maxf(radius, height * 0.5) + 0.15
		sphere.radius = r
		sphere.height = r * 2.0
		mesh = sphere
	_shell = NenFx.shell(self, tint, mesh, {&"alpha": 0.0, &"energy": 1.5, &"rim_power": 2.2, &"face": 0.03,
		&"cells": 0.3, &"scroll": 0.35, &"noise_scale": 3.5})
	_shell.position.y = height * 0.5 + (0.0 if NenTarget.is_person(target) else 0.0)
	_wisps = NenFx.wisps(self, tint, {"box": Vector3(radius + 0.15, height * 0.45, radius + 0.15), "amount": 10,
		"lifetime": 1.3, "velocity": Vector2(0.05, 0.15), "gravity": Vector3(0, 0.25, 0), "alpha": 0.22})
	_wisps.position.y = height * 0.5


func _animate(_delta: float) -> void:
	var settle := ease(minf(age / 0.35, 1.0), 0.35)
	_shell.scale = Vector3.ONE * lerpf(1.14, 1.0, settle) * (1.0 + 0.03 * pulse)
	var s := clampf(0.55 + 0.45 * strength, 0.0, 1.0)
	_shell.material_override.set_shader_parameter(&"alpha", shown * s)
	_shell.material_override.set_shader_parameter(&"flash", pulse)
	_wisps.emitting = shown > 0.2 and not dying
