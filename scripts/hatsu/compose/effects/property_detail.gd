class_name HatsuPropertyDetail
extends Node3D
## The living detail a property gives an ability's aura (HatsuProperty.make_detail):
##   elastic   taut strands strung across it, twanging and wobbling
##   adhesive  glossy, tacky threads drooping off it, beads sliding down
##   edged     thin bright glints racing round its edge
##   electric  jagged arcs crackling over it, re-struck many times a second
##   heavy     dense smoke sinking off it
##   mist      a faint haze spreading off it, barely there
##   barbed    small hooked thorns of smoke standing out of it, flexing
##             like a burr's (round 3)
## A child of the carrier's aura geometry: it follows it, in its frame
## (edged glints run round its local Y axis). `strength` fades it (0..1).
## Drawn in the ability's colour (`tint`, set by make_detail from HatsuTint;
## the property's own default when left unset): strands and arcs in the
## colour, glints white-hot at their core with the colour round them.

var property: StringName = &"plain"
var radius := 0.3
var tint := HatsuTint.AUTO
var strength := 1.0

var _mesh: ImmediateMesh
var _material: ShaderMaterial
var _particles: GPUParticles3D
var _glints: Array[MeshInstance3D] = []
var _time := randf() * 10.0
var _arcs: Array[PackedVector3Array] = []
var _arc_timer := 0.0
var _ends: Array[Vector3] = []
var _twang: Array[float] = []
var _twang_in := 0.0


## Jagged arcs: `count` bolts between random points on a sphere of `r` about `center`.
static func arcs(center: Vector3, r: float, count: int) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	for i in count:
		var a := _sphere_point() * r
		var b := _sphere_point() * r
		if randf() < 0.3:
			b *= randf_range(1.3, 1.8) # A fork reaching out past the body.
		var points := PackedVector3Array()
		var steps := 6 + randi() % 4
		var span := (b - a).length()
		for k in steps + 1:
			var s := float(k) / steps
			var p := a.lerp(b, s)
			if k > 0 and k < steps:
				p += _sphere_point() * span * 0.16
			points.append(center + p)
		out.append(points)
	return out


static func _sphere_point() -> Vector3:
	var v := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
	return v.normalized() if v.length_squared() > 1e-4 else Vector3.UP


func _ready() -> void:
	if tint.a <= 0.0:
		tint = HatsuProperty.tint(property)
	tint = Color(tint.r, tint.g, tint.b, 1.0)
	match property:
		&"elastic":
			_ribbons(1.7, 0.18)
			for i in 3:
				_ends.append(_sphere_point())
				_ends.append(-_ends[_ends.size() - 1].rotated(Vector3.UP, randf_range(-0.6, 0.6)))
				_twang.append(0.0)
		&"adhesive":
			_mesh = ImmediateMesh.new()
			_material = ShaderMaterial.new()
			_material.shader = preload("res://shaders/hatsu_transmutation_strand.gdshader")
			_material.set_shader_parameter(&"tint", tint)
			_material.set_shader_parameter(&"energy", 1.6)
			NenFx.ribbon_view(self, _mesh)
			for i in 4:
				var v := _sphere_point()
				v.y = -absf(v.y) * 0.6 - 0.4
				_ends.append(v.normalized())
		&"edged":
			for i in 2:
				_glints.append(NenFx.glow(self, HatsuTint.core(tint), radius * 0.5, 3.4))
			_ribbons(3.0, 0.2)
		&"electric":
			_ribbons(3.2, 0.25)
			_glints.append(NenFx.glow(self, HatsuTint.haze(tint), radius * 2.4, 1.2))
		&"heavy":
			var dense := Color(tint.r * 0.82, tint.g * 0.82, tint.b * 0.86)
			_particles = NenFx.wisps(self, dense, {"radius": radius * 0.8, "direction": Vector3.DOWN, "spread": 25.0,
				"velocity": Vector2(0.1, 0.3), "gravity": Vector3(0, -1.2, 0), "amount": 20, "lifetime": 1.1,
				"alpha": 0.45, "size": Vector2(0.9, 1.6), "quad": radius * 0.9, "energy": 1.1, "damping": Vector2(0.2, 0.6)})
			_particles.emitting = true
		&"barbed":
			_ribbons(2.4, 0.22)
			for i in 7:
				var v := _sphere_point()
				_ends.append(v)
				_twang.append(randf() * TAU)
		&"mist":
			_particles = NenFx.wisps(self, tint, {"radius": radius * 1.2, "spread": 180.0, "velocity": Vector2(0.05, 0.25),
				"gravity": Vector3(0, 0.05, 0), "amount": 14, "lifetime": 1.8, "alpha": 0.1, "size": Vector2(1.4, 2.4),
				"quad": radius * 1.6, "energy": 0.9})
			_particles.emitting = true


func _ribbons(energy: float, core: float) -> void:
	_mesh = ImmediateMesh.new()
	_material = NenFx.material(&"strand", tint, {&"energy": energy, &"core_width": core, &"smoke": 0.35})
	NenFx.ribbon_view(self, _mesh)


func _process(delta: float) -> void:
	_time += delta
	if _particles:
		_particles.amount_ratio = clampf(strength, 0.05, 1.0)
		_particles.emitting = strength > 0.02 and is_visible_in_tree()
	if _mesh == null:
		return
	_mesh.clear_surfaces()
	if strength < 0.01 or not is_visible_in_tree():
		for g in _glints:
			g.visible = false
		return
	var eye := NenFx.eye(self)
	var xf := global_transform
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	match property:
		&"elastic": _draw_elastic(delta, xf, eye)
		&"adhesive": _draw_adhesive(xf, eye)
		&"edged": _draw_edged(xf, eye)
		&"electric": _draw_electric(delta, xf, eye)
		&"barbed": _draw_barbed(xf, eye)
	_mesh.surface_end()


func _draw_elastic(delta: float, xf: Transform3D, eye: Vector3) -> void:
	_twang_in -= delta
	if _twang_in <= 0.0:
		_twang_in = randf_range(0.35, 0.9)
		_twang[randi() % _twang.size()] = 1.0
	for i in _twang.size():
		_twang[i] = maxf(0.0, _twang[i] - delta * 1.8)
		var a := xf * (_ends[i * 2] * radius * 1.05)
		var b := xf * (_ends[i * 2 + 1] * radius * 1.05)
		var span := b - a
		var side := span.cross(eye - a).normalized() if span.cross(eye - a).length_squared() > 1e-8 else Vector3.UP
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		# Stretched taut: necks thin in the middle; a twang ripples it.
		var stretch := 0.5 + 0.5 * sin(_time * 2.3 + i * 2.0)
		for k in 13:
			var s := k / 12.0
			var wobble := sin(PI * s) * (sin(_time * 31.0 + i) * 0.06 * _twang[i] + sin(_time * 4.0 + s * 6.0 + i) * 0.012)
			points.append(a.lerp(b, s) + side * wobble * radius * 3.0)
			widths.append(lerpf(0.016, 0.006 + 0.006 * (1.0 - stretch), sin(PI * s)) * maxf(radius / 0.3, 0.5))
		NenFx.ribbon(_mesh, points, eye, 0.01, strength * 0.85, 0.0, float(i), widths)


## Thorns: a short spine out of the surface, then a hook curling back,
## tapering to a point; each flexes slowly on its own beat.
func _draw_barbed(xf: Transform3D, eye: Vector3) -> void:
	var size_k := maxf(radius / 0.3, 0.5)
	for i in _ends.size():
		var out := (xf.basis * _ends[i]).normalized()
		var root := xf.origin + out * radius * 0.92
		var side := out.cross(Vector3.UP)
		if side.length_squared() < 1e-4:
			side = Vector3.RIGHT
		side = side.normalized().rotated(out, _twang[i])
		var flex := 0.5 + 0.5 * sin(_time * 1.7 + _twang[i] * 3.0)
		var length := radius * (0.38 + 0.12 * flex)
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		for k in 9:
			var s := k / 8.0
			# Straight out for the first half, then hooked back toward the surface.
			var hook := maxf(0.0, s - 0.5) * 2.0
			var p := root + out * length * (s - 0.55 * hook * hook) + side * length * (0.75 * hook * hook + 0.05 * flex * s)
			points.append(p)
			widths.append(lerpf(0.016, 0.002, s) * size_k)
		NenFx.ribbon(_mesh, points, eye, 0.01, strength * 0.9, 0.0, float(i), widths)


func _draw_adhesive(xf: Transform3D, eye: Vector3) -> void:
	for i in _ends.size():
		var root := xf * (_ends[i] * radius * 0.9)
		var stretch := 0.5 + 0.5 * sin(_time * (0.9 + 0.2 * i) + i * 1.7)
		var drop := radius * (0.6 + 1.1 * stretch)
		var tip := root + Vector3.DOWN * drop + (root - xf.origin).normalized() * radius * 0.25
		var points := PackedVector3Array()
		for k in 9:
			var s := k / 8.0
			var p := root.lerp(tip, s)
			p += (root - xf.origin) * 0.15 * sin(PI * s) # Bellies out before it hangs.
			points.append(p)
		var width := 0.018 * maxf(radius / 0.3, 0.5)
		NenFx.ribbon(_mesh, points, eye, width, strength * (1.0 - 0.4 * stretch), stretch, float(i))


func _draw_edged(xf: Transform3D, eye: Vector3) -> void:
	var r := radius * 1.02
	for i in _glints.size():
		var ang := _time * (7.5 + i * 2.0) + i * PI
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		for k in 8:
			var a := ang - k * 0.09
			points.append(xf * (Vector3(cos(a), 0.0, sin(a)) * r))
			widths.append(0.012 * (1.0 - k / 8.0) * maxf(radius / 0.3, 0.5))
		NenFx.ribbon(_mesh, points, eye, 0.01, strength, 0.0, float(i), widths)
		var g := _glints[i]
		g.visible = true
		g.global_position = points[0]
		var sparkle := pow(maxf(sin(_time * 3.0 + i * 2.0), 0.0), 8.0)
		g.material_override.set_shader_parameter(&"strength", strength * (0.35 + 0.65 * sparkle))


func _draw_electric(delta: float, xf: Transform3D, eye: Vector3) -> void:
	_arc_timer -= delta
	if _arc_timer <= 0.0:
		_arc_timer = randf_range(0.035, 0.08)
		_arcs = arcs(Vector3.ZERO, radius * 1.05, 2 + randi() % 2)
	var flick := randf_range(0.55, 1.0)
	for arc in _arcs:
		var world := PackedVector3Array()
		for p in arc:
			world.append(xf * p)
		NenFx.ribbon(_mesh, world, eye, 0.008 * maxf(radius / 0.3, 0.5), strength * flick, 0.0, 0.0)
	if not _glints.is_empty():
		_glints[0].visible = true
		_glints[0].global_position = xf.origin
		_glints[0].material_override.set_shader_parameter(&"strength", strength * 0.25 * flick)
