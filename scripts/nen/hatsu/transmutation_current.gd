class_name CurrentVisual
extends Node3D
## How Current looks: the aura on the fists turned to electricity.
##
## While charged, thin jagged arcs crawl over each fist, re-forming many times
## a second, with a cold flicker of light; the hotter the charge, the more
## arcs and the further they reach off the knuckles. A discharge throws one
## bright, branching bolt from the fist into the target, and on from there to
## any second target the current jumps to. Everything is drawn into one
## ImmediateMesh of camera-facing strips, re-built each frame while visible.
##
## Colour (HatsuTint): the ability's colour, re-read from the technique or
## carrier it hangs under each time it wakes (a design edit shows on the next
## charge). Electricity needs a hue: an ability whose colour is the plain
## white takes the electric property's pale blue instead.

## Transmutation's accent: a cold electric white with a blue cast (the old
## fixed colour; kept for reference by other scripts).
const TINT := Color(0.82, 0.9, 1.0)
const BOLT_TIME := 0.18
## Seconds between re-forming the crawling arcs (they flicker, not slide).
const RESHAPE := 0.045

var player: Player
## The arcs' colour (HatsuTint.AUTO: resolve from the owner at each wake).
var tint := HatsuTint.AUTO
var _auto_tint := true
var _shown_tint := TINT
## 0..1+ how charged the fists are (set by the technique each tick).
var charge := 0.0
var _mesh := ImmediateMesh.new()
var _view: MeshInstance3D
var _material: StandardMaterial3D
var _light: OmniLight3D
var _arcs: Array[PackedVector3Array] = []
var _reshape := 0.0
## Bolts in flight: {"points": PackedVector3Array, "age": float, "width": float}.
var _bolts: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
## This frame's strips, gathered before any surface is opened.
var _verts := PackedVector3Array()
var _colors := PackedColorArray()


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform3D.IDENTITY
	_auto_tint = tint.a <= 0.0
	_shown_tint = _owner_tint() if _auto_tint else Color(tint, 1.0)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.vertex_color_use_as_albedo = true
	_material.no_depth_test = false
	_view = MeshInstance3D.new()
	_view.mesh = _mesh
	_view.material_override = _material
	_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view.extra_cull_margin = 20.0
	add_child(_view)
	_light = OmniLight3D.new()
	_light.light_color = _shown_tint
	_light.omni_range = 2.4
	_light.light_energy = 0.0
	add_child(_light)
	set_process(false)


func wake() -> void:
	if not is_processing():
		if _auto_tint:
			_shown_tint = _owner_tint()
			_light.light_color = _shown_tint
		set_process(true)


## The colour of the technique or carrier this hangs under (see class comment).
func _owner_tint() -> Color:
	var owner_node := get_parent()
	var c := HatsuTint.of(owner_node) if owner_node else HatsuTint.of_user(player)
	if HatsuTint.is_white(c):
		c = HatsuTint.default_for(NenType.Type.TRANSMUTER, &"electric")
	return Color(c, 1.0)


## Sets the arcs' colour (stops following the owner).
func set_tint(c: Color) -> void:
	_auto_tint = false
	tint = Color(c, 1.0)
	_shown_tint = tint
	if _light:
		_light.light_color = tint


## A bolt from `from` to `to` (a discharge, or the current jumping on).
func bolt(from: Vector3, to: Vector3, width := 0.025) -> void:
	_bolts.append({"points": _jagged(from, to, 9, 0.18), "age": 0.0, "width": width})
	# A branch splitting off partway, as real discharges do.
	var mid := from.lerp(to, _rng.randf_range(0.3, 0.6))
	var off := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.6, 0.6), _rng.randf_range(-1, 1)).normalized()
	_bolts.append({"points": _jagged(mid, mid + off * from.distance_to(to) * 0.3, 4, 0.12), "age": 0.0, "width": width * 0.5})
	wake()


func clear() -> void:
	charge = 0.0
	_bolts.clear()
	_arcs.clear()
	_mesh.clear_surfaces()
	_light.light_energy = 0.0


func _process(delta: float) -> void:
	_mesh.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	var c := clampf(charge, 0.0, 1.4)
	for b in _bolts:
		b.age += delta
	_bolts = _bolts.filter(func(b: Dictionary) -> bool: return b.age < BOLT_TIME)
	if (c <= 0.01 and _bolts.is_empty()) or camera == null:
		_light.light_energy = 0.0
		set_process(false)
		return
	_reshape -= delta
	if _reshape <= 0.0:
		_reshape = RESHAPE
		_reshape_arcs(c)
	var eye := camera.global_position
	var flicker := 0.7 + 0.3 * _rng.randf()
	_verts.clear()
	_colors.clear()
	for arc in _arcs:
		# A hot thread with a faint halo, so the arcs read at a distance.
		_strip(arc, eye, 0.01 + 0.008 * c, 0.85 * c * flicker)
		_strip(arc, eye, 0.035 + 0.02 * c, 0.12 * c * flicker)
	for b in _bolts:
		var k: float = 1.0 - b.age / BOLT_TIME
		_strip(b.points, eye, b.width * (0.6 + 0.4 * k), k)
		# A soft glow around the hot core.
		_strip(b.points, eye, b.width * 2.5, 0.14 * k)
	# Only open a surface with something in it: an empty one is an error.
	if not _verts.is_empty():
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
		for i in _verts.size():
			_mesh.surface_set_color(_colors[i])
			_mesh.surface_add_vertex(_verts[i])
		_mesh.surface_end()
	var bolt_light := 0.0
	for b in _bolts:
		bolt_light = maxf(bolt_light, 1.0 - b.age / BOLT_TIME)
	if not _bolts.is_empty():
		_light.global_position = (_bolts[0].points as PackedVector3Array)[0]
	elif player.combat:
		_light.global_position = player.combat.fist_position(1)
	_light.light_energy = (0.5 + 1.2 * c) * flicker + 4.0 * bolt_light


## Fresh arcs crawling over both fists: short hops between points just off
## the knuckles, more and longer as the charge grows.
func _reshape_arcs(c: float) -> void:
	_arcs.clear()
	if c <= 0.01 or player.combat == null:
		return
	for side in 2:
		var fist := player.combat.fist_position(side)
		var count := 2 + int(4.0 * c)
		for i in count:
			var a := fist + _scatter(0.07)
			var b := fist + _scatter(0.08 + 0.1 * c)
			_arcs.append(_jagged(a, b, 4, 0.25))


func _scatter(radius: float) -> Vector3:
	return Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized() * radius


## A zigzag from `a` to `b` in `segments` hops, each kink pushed sideways by
## up to `jag` of a hop's length.
func _jagged(a: Vector3, b: Vector3, segments: int, jag: float) -> PackedVector3Array:
	var points := PackedVector3Array([a])
	var hop := a.distance_to(b) / float(segments)
	for i in range(1, segments):
		var p := a.lerp(b, float(i) / float(segments))
		points.append(p + _scatter(hop * jag * _rng.randf_range(0.4, 1.0) * 2.0))
	points.append(b)
	return points


func _strip(points: PackedVector3Array, eye: Vector3, width: float, alpha: float) -> void:
	if points.size() < 2 or alpha <= 0.001:
		return
	# Additive: a little over 1 so the strips burn hot, the hue kept.
	var c := _shown_tint
	var color := Color(c.r * 1.3, c.g * 1.3, c.b * 1.4, clampf(alpha, 0.0, 1.0))
	for k in points.size() - 1:
		var a := points[k]
		var b := points[k + 1]
		var along := b - a
		if along.length_squared() < 1e-8:
			continue
		var side_a := along.cross(eye - a).normalized() * width
		var side_b := along.cross(eye - b).normalized() * width
		for v: Vector3 in [a - side_a, a + side_a, b + side_b, a - side_a, b + side_b, b - side_b]:
			_verts.append(v)
			_colors.append(color)
