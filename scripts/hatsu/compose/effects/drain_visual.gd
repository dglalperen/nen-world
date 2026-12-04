extends NenEffectVisual
## DRAINED: the body's aura is pulled out of it in a twisting stream that runs
## to whoever is taking it, beads of it travelling along, smoke peeling off the
## body toward them and gathering into a bright knot at their end.

const SEGMENTS := 24

var _mesh := ImmediateMesh.new()
var _material: ShaderMaterial
var _peel: GPUParticles3D
var _peel_process: ParticleProcessMaterial
var _gather: MeshInstance3D


func _build() -> void:
	fade_in = 0.3
	fade_out = 0.5
	_material = NenFx.material(&"strand", tint, {&"energy": 1.9, &"core_width": 0.26})
	NenFx.ribbon_view(self, _mesh)
	_peel = NenFx.wisps(self, tint, {"radius": radius * 0.9, "amount": 14, "lifetime": 0.8,
		"velocity": Vector2(0.6, 1.3), "spread": 25.0, "gravity": Vector3.ZERO, "alpha": 0.3, "size": Vector2(0.5, 1.0)})
	_peel.position.y = height * 0.62
	_peel_process = _peel.process_material as ParticleProcessMaterial
	_gather = NenFx.glow(self, tint, 0.4, 2.2)
	_gather.top_level = true


func _animate(_delta: float) -> void:
	_mesh.clear_surfaces()
	var has_source := NenTarget.alive(source)
	_peel.emitting = shown > 0.1 and not dying
	_gather.visible = has_source
	if not has_source or shown < 0.01:
		if not has_source:
			_peel_process.direction = Vector3.UP
		return
	var from := global_position + Vector3.UP * height * 0.62
	var to := NenTarget.center(source)
	var span := to - from
	var length := span.length()
	if length < 0.1:
		return
	var dir := span / length
	_peel_process.direction = dir
	_peel_process.initial_velocity_max = clampf(length * 0.9, 0.8, 3.0)
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var up := side.cross(dir).normalized()
	# A slight sag, as if the stream had weight; three strands twist round it.
	var sag := Vector3.DOWN * minf(length * 0.08, 0.6)
	var p1 := from + span * 0.33 + sag
	var p2 := from + span * 0.66 + sag
	var eye := NenFx.eye(self)
	var a := shown * clampf(0.5 + 0.5 * strength, 0.0, 1.0)
	var twist_r := clampf(length * 0.025, 0.04, 0.12)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for strand in 3:
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		for k in SEGMENTS + 1:
			var s := float(k) / SEGMENTS
			var c := NenFx.bezier(from, p1, p2, to, s)
			var ang := s * length * 2.2 - age * 5.0 + strand * TAU / 3.0
			var r := twist_r * sin(PI * s) * (1.0 if strand > 0 else 0.15)
			points.append(c + (side * cos(ang) + up * sin(ang)) * r)
			widths.append(lerpf(0.035, 0.016, s) * (1.0 if strand == 0 else 0.6))
		NenFx.ribbon(_mesh, points, eye, 0.03, a * (1.0 if strand == 0 else 0.7), 1.4, float(strand), widths)
	_mesh.surface_end()
	_gather.global_position = to
	_gather.material_override.set_shader_parameter(&"strength", a * (0.6 + 0.4 * sin(age * 8.0)))
