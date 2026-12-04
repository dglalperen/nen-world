extends NenEffectVisual
## BARBED (round 3): small hooks of aura lodged in the body where a Barbed
## move caught it, each a short curved thorn of white smoke standing out of
## the skin with a thread of smoke bleeding off it. Each sting (NenEffects
## BARB_TICK) makes them flare and twitch; as the effect runs out they
## loosen and drift off as smoke.

const HOOKS := 5
const POINTS := 8

var _mesh := ImmediateMesh.new()
var _material: ShaderMaterial
var _bleed: GPUParticles3D
## Per hook: around the body (angle), height share, tilt, beat.
var _hooks: Array[Vector4] = []


func _build() -> void:
	fade_in = 0.12
	fade_out = 0.7
	_material = NenFx.material(&"strand", tint, {&"energy": 2.4, &"core_width": 0.26})
	NenFx.ribbon_view(self, _mesh)
	for i in HOOKS:
		_hooks.append(Vector4(randf() * TAU, randf_range(0.38, 0.86), randf_range(-0.6, 0.6), randf() * TAU))
	_bleed = NenFx.wisps(self, tint, {"radius": radius * 0.9, "amount": 10, "lifetime": 0.9, "velocity": Vector2(0.1, 0.4),
		"spread": 70.0, "gravity": Vector3(0, 0.5, 0), "alpha": 0.18, "size": Vector2(0.35, 0.7)})
	_bleed.position.y = height * 0.6


func _animate(_delta: float) -> void:
	_mesh.clear_surfaces()
	_bleed.emitting = shown > 0.2 and not dying
	var frame := facing_basis()
	var eye := NenFx.eye(self)
	# Dying, the hooks back out of the skin and come loose.
	var loose := 1.0 - shown if dying else 0.0
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for i in _hooks.size():
		var h := _hooks[i]
		var out := frame * Vector3(sin(h.x), 0.0, cos(h.x))
		var root := global_position + Vector3.UP * at_height(1.75 * h.y) + out * radius * (0.92 + 0.6 * loose)
		var side := out.cross(Vector3.UP).normalized().rotated(out, h.z)
		var twitch := pulse * sin(age * 38.0 + h.w) * 0.25
		var length := (0.11 + 0.03 * sin(age * 2.0 + h.w)) * (1.0 + 0.3 * pulse) * maxf(radius / 0.27, 0.6)
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		for k in POINTS + 1:
			var s := float(k) / POINTS
			var hook := maxf(0.0, s - 0.45) / 0.55
			var bend := hook * hook
			var p := root + out * length * (s - 0.5 * bend) + side * length * (0.8 * bend + twitch * s) + Vector3.UP * loose * 0.3 * s
			points.append(p)
			widths.append(lerpf(0.014, 0.002, s))
		NenFx.ribbon(_mesh, points, eye, 0.01, shown * clampf(0.55 + 0.35 * strength + 0.4 * pulse, 0.0, 1.0), 0.0, float(i), widths)
	_mesh.surface_end()
