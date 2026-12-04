extends NenEffectVisual
## BOUND: strands of aura rise out of the ground around the body and wind up
## it, taut, trembling with the strain; a pool of smoke where they are rooted.
## They grow out of the ground when the bind takes and fray back into it when
## it lets go.

const STRANDS := 5
const SEGMENTS := 22

var _mesh := ImmediateMesh.new()
var _material: ShaderMaterial
var _pool: MeshInstance3D
var _anchors: Array[MeshInstance3D] = []
var _angles: Array[float] = []
var _spin: Array[float] = []
var _rise: Array[Vector2] = []


func _build() -> void:
	fade_in = 0.35
	fade_out = 0.5
	_material = NenFx.material(&"strand", tint, {&"energy": 1.8, &"core_width": 0.24})
	NenFx.ribbon_view(self, _mesh)
	_pool = NenFx.pool(self, tint, (radius + 0.6) * 2.0, {&"alpha": 0.0, &"swirl": 0.25, &"energy": 1.3})
	_pool.position.y = 0.025
	var offset := randf() * TAU
	for i in STRANDS:
		_angles.append(offset + i * TAU / STRANDS + randf_range(-0.25, 0.25))
		_spin.append(1.0 if i % 2 == 0 else -1.0)
		var h0 := at_height(randf_range(0.22, 0.4))
		_rise.append(Vector2(h0, at_height(randf_range(0.95, 1.4))))
		var anchor := NenFx.glow(self, tint, 0.18, 1.6)
		_anchors.append(anchor)


func _animate(_delta: float) -> void:
	_mesh.clear_surfaces()
	var eye := NenFx.eye(self)
	var feet := global_position
	# Grows up out of the ground; on release the strands draw back down.
	var grow := ease(shown, 0.6) if not dying else shown
	var strain := 0.6 + 0.4 * pulse
	_pool.material_override.set_shader_parameter(&"alpha", 0.55 * shown)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for i in STRANDS:
		var a := _angles[i]
		var out := Vector3(cos(a), 0.0, sin(a))
		var ground := feet + out * (radius + 0.42) + Vector3.UP * 0.02
		_anchors[i].position = out * (radius + 0.42) + Vector3.UP * 0.05
		_anchors[i].material_override.set_shader_parameter(&"strength", shown * (0.6 + 0.4 * pulse))
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		var count := maxi(2, int(SEGMENTS * grow))
		for k in count + 1:
			var s := float(k) / SEGMENTS
			var p := _path(i, s, feet, ground, out)
			# Taut tremble: fast and small, strongest mid-span.
			var shake := sin(age * 41.0 + i * 3.1 + s * 17.0) * 0.006 * strain * sin(PI * minf(s * 1.5, 1.0))
			p += Vector3(-out.z, 0.0, out.x) * shake
			points.append(p)
			widths.append(lerpf(0.03, 0.017, s))
		NenFx.ribbon(_mesh, points, eye, 0.02, shown * minf(strength * 1.4, 1.0), 0.5, float(i), widths)
	_mesh.surface_end()


## Point `s` (0 ground .. 1 end) along strand i.
func _path(i: int, s: float, feet: Vector3, ground: Vector3, out: Vector3) -> Vector3:
	var rb := radius * 1.06
	var h := _rise[i]
	var a := _angles[i]
	var start := feet + out * rb + Vector3.UP * h.x
	if s < 0.3:
		var u := s / 0.3
		return NenFx.bezier(ground, ground + Vector3.UP * 0.12, start + out * 0.22 - Vector3.UP * 0.04, start, u)
	var u := (s - 0.3) / 0.7
	var angle := a + _spin[i] * u * PI * 1.25
	return feet + Vector3(cos(angle), 0.0, sin(angle)) * rb + Vector3.UP * lerpf(h.x, h.y, u)
