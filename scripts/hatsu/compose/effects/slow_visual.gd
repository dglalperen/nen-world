extends NenEffectVisual
## SLOWED: heavy aura smoke clings round the shins and sinks, a dull pool of
## it under the feet, and slack, sagging strands drag from the ankles down
## into it. Denser the stronger the slow.

var _pool: MeshInstance3D
var _sink: GPUParticles3D
var _mesh := ImmediateMesh.new()
var _material: ShaderMaterial
var _seed := randf() * 10.0


func _build() -> void:
	fade_in = 0.3
	fade_out = 0.6
	var dull := Color(tint.r * 0.86, tint.g * 0.87, tint.b * 0.9)
	_pool = NenFx.pool(self, dull, (radius + 0.45) * 2.0, {&"alpha": 0.0, &"swirl": 0.12, &"energy": 1.1})
	_pool.position.y = 0.02
	_sink = NenFx.wisps(self, dull, {"ring": true, "radius": radius * 1.05, "height": at_height(0.35),
		"direction": Vector3.DOWN, "spread": 20.0, "velocity": Vector2(0.05, 0.18), "gravity": Vector3(0, -0.55, 0),
		"amount": 18, "lifetime": 1.5, "size": Vector2(0.9, 1.6), "quad": 0.22, "alpha": 0.32, "energy": 1.15})
	_sink.position.y = at_height(0.42)
	_material = NenFx.material(&"strand", dull, {&"energy": 1.3, &"core_width": 0.32, &"smoke": 1.4})
	NenFx.ribbon_view(self, _mesh)


func _animate(_delta: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	_pool.material_override.set_shader_parameter(&"alpha", (0.35 + 0.35 * s) * shown)
	_sink.emitting = shown > 0.05 and not dying
	_sink.amount_ratio = clampf(0.4 + 0.6 * s, 0.0, 1.0)
	_mesh.clear_surfaces()
	if shown < 0.01:
		return
	var eye := NenFx.eye(self)
	var feet := global_position
	var b := facing_basis()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var front := 0.06 if i < 2 else -0.06
		var ankle := feet + b.x * side * 0.11 + b.z * front + Vector3.UP * at_height(0.16)
		var spread := b.x * side * (0.22 + 0.06 * sin(age * 0.9 + i)) + b.z * (front * 3.0)
		var ground := feet + spread * (1.0 + radius) + Vector3.UP * 0.02
		var points := PackedVector3Array()
		for k in 9:
			var u := k / 8.0
			var p := ankle.lerp(ground, u)
			# Sags like something heavy hangs off it, writhing slowly.
			p.y -= sin(PI * u) * 0.06
			p += b.z * sin(age * 1.7 + u * 4.0 + i + _seed) * 0.02 * sin(PI * u)
			points.append(p)
		NenFx.ribbon(_mesh, points, eye, 0.022, shown * (0.4 + 0.4 * s), -0.3, float(i) + _seed)
	_mesh.surface_end()
