extends NenEffectVisual
## COVENANT (round 3): a cord of white smoke wound twice round the body at the
## chest and tied in a knot over the heart, a faint thread running from the
## knot to the one it protects. The cord breathes slowly; it draws tight and
## the knot brightens when the body squares up to its protector (close, and
## facing them: about to break it), and flares when struck.

const LOOP_POINTS := 28
const THREAD_POINTS := 18

var _mesh := ImmediateMesh.new()
var _material: ShaderMaterial
var _thread_material: ShaderMaterial
var _knot: MeshInstance3D
var _wisps: GPUParticles3D
var _spin := randf() * TAU
## 0..1 how near the body is to breaking it (close to and facing its protector).
var _tension := 0.0


func _build() -> void:
	fade_in = 0.45
	fade_out = 0.6
	_material = NenFx.material(&"strand", tint, {&"energy": 1.7, &"core_width": 0.22})
	_thread_material = NenFx.material(&"strand", tint, {&"energy": 1.1, &"core_width": 0.18, &"smoke": 0.5})
	NenFx.ribbon_view(self, _mesh)
	_knot = NenFx.glow(self, tint, 0.2, 2.0)
	_wisps = NenFx.wisps(self, tint, {"radius": 0.06, "amount": 8, "lifetime": 1.2, "velocity": Vector2(0.05, 0.25),
		"spread": 60.0, "gravity": Vector3(0, 0.3, 0), "alpha": 0.22, "size": Vector2(0.4, 0.9)})


func _animate(delta: float) -> void:
	_mesh.clear_surfaces()
	_spin += delta * 0.35
	var frame := facing_basis()
	var chest := global_position + Vector3.UP * at_height(1.22)
	_update_tension(delta, frame)
	var squeeze := 1.0 - 0.12 * _tension - 0.08 * pulse
	var r := radius * 1.18 * squeeze
	var breathe := 0.5 + 0.5 * sin(age * 1.6)
	var knot := chest + frame.z * r
	_knot.global_position = knot
	_knot.material_override.set_shader_parameter(&"strength", shown * (0.55 + 0.35 * breathe + 0.6 * _tension + 0.8 * pulse))
	_wisps.global_position = knot
	_wisps.emitting = shown > 0.2 and not dying
	var eye := NenFx.eye(self)
	var grow := ease(shown, 0.6)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	# Two turns of cord, a little apart, both starting and ending at the knot.
	for turn in 2:
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		var count := maxi(2, int(LOOP_POINTS * grow))
		var lift := at_height(0.05) * (1.0 if turn == 0 else -1.0)
		for k in count + 1:
			var s := float(k) / LOOP_POINTS
			var a := TAU * s * (1.0 if turn == 0 else -1.0)
			var out := frame * Vector3(sin(a), 0.0, cos(a))
			var wobble := sin(age * 2.2 + s * 9.0 + turn * 2.0) * 0.012
			var p := chest + out * (r + wobble) + Vector3.UP * (lift * cos(a * 0.5) + 0.01 * sin(age * 3.0 + s * 12.0))
			points.append(p)
			widths.append(lerpf(0.016, 0.022, 0.5 + 0.5 * cos(a)) * (1.0 + 0.4 * _tension))
		NenFx.ribbon(_mesh, points, eye, 0.018, shown * clampf(0.6 + 0.4 * strength, 0.0, 1.0), 0.3, float(turn), widths)
	_mesh.surface_end()
	# The thread to its protector: slack and faint far off, drawn taut near.
	if NenTarget.alive(source) and not dying:
		var to := NenTarget.center(source)
		var span := to - knot
		var length := span.length()
		if length > 0.2:
			_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _thread_material)
			var sag := Vector3.DOWN * minf(length * 0.12, 0.9) * (1.0 - 0.7 * _tension)
			var points := PackedVector3Array()
			var alphas := PackedFloat32Array()
			for k in THREAD_POINTS + 1:
				var s := float(k) / THREAD_POINTS
				points.append(knot + span * s + sag * 4.0 * s * (1.0 - s))
				# Strongest at the knot, thinning out toward the protected one.
				alphas.append(lerpf(1.0, 0.15, s))
			var a := shown * clampf(0.25 + 0.5 * _tension + 0.3 * pulse, 0.0, 1.0) * clampf(8.0 / maxf(length, 1.0), 0.3, 1.0)
			NenFx.ribbon(_mesh, points, eye, 0.008, a, 0.6, 7.0, PackedFloat32Array(), alphas)
			_mesh.surface_end()


func _update_tension(delta: float, frame: Basis) -> void:
	var want := 0.0
	if NenTarget.alive(source):
		var to := source.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > 0.01:
			var facing := frame.z.dot(to / d)
			want = clampf(1.0 - (d - 1.2) / 2.5, 0.0, 1.0) * clampf(facing * 1.4, 0.0, 1.0)
	_tension = move_toward(_tension, want, delta * 3.0)
