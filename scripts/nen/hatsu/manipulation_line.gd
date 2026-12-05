class_name PuppetLineView
extends Node3D
## Draws the puppet line: a thin ribbon of aura from the guiding hand to the
## controlled object, and the smoky shroud the object is wrapped in.
##
## The line is a cubic curve, not a straight rod: it leaves the hand along the
## pointing fingers, bows behind the object as it moves (the aura lags a
## little) and quivers with a slow wave. It grows from the hand to the object
## as the charge starts, and snaps back to the hand when let go.
##
## Colour (HatsuTint): under a technique (the classic Puppet Line and
## Sentinel, or a form hosted by a carrier) the technique's colour wins and is
## re-read at every new wrap, so a design edit shows on the next use; under a
## carrier (the Puppet carrier's threads) `tint` is what the carrier set,
## AUTO resolving from it.

const LINE_SHADER := preload("res://shaders/hatsu_manipulation_line.gdshader")
const SHROUD_SHADER := preload("res://shaders/hatsu_manipulation_shroud.gdshader")
const SEGMENTS := 24
## Half-width (m) of the ribbon (the core is a fraction of it).
const WIDTH := 0.03
## How far (m) the shroud stands off the object's surface.
const SHROUD_PUSH := 0.035

var tint := HatsuTint.AUTO
## Hand end, object end and the direction the fingers point (world).
var hand := Vector3.ZERO
var target := Vector3.ZERO
var hand_direction := Vector3.FORWARD
## Object velocity (m/s), for the line's lag.
var target_velocity := Vector3.ZERO
## 0..1 share of the line drawn out from the hand.
var reach := 0.0
var strength := 0.0
## How fast aura runs down the line (charging is fast), and the throw flash.
var flow := 0.0
var flash := 0.0

var _mesh := ImmediateMesh.new()
var _line_material: ShaderMaterial
var _shroud_material: ShaderMaterial
var _shrouds: Array[MeshInstance3D] = []
var _shroud_strength := 0.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	if tint.a <= 0.0 or get_parent() is HatsuTechnique:
		tint = _owner_tint()
	tint = Color(tint, 1.0)
	_line_material = ShaderMaterial.new()
	_line_material.shader = LINE_SHADER
	_line_material.set_shader_parameter("tint", tint)
	_shroud_material = ShaderMaterial.new()
	_shroud_material.shader = SHROUD_SHADER
	_shroud_material.set_shader_parameter("tint", tint)
	_shroud_material.set_shader_parameter("push", SHROUD_PUSH)
	var view := MeshInstance3D.new()
	view.name = "Line"
	view.mesh = _mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.top_level = true
	add_child(view)


## The colour of the technique or carrier this hangs under.
func _owner_tint() -> Color:
	var owner_node := get_parent()
	return Color(HatsuTint.of(owner_node), 1.0) if owner_node else NenFx.AURA_WHITE


## Re-colours the line and the shroud.
func set_tint(c: Color) -> void:
	tint = Color(c, 1.0)
	if _line_material:
		_line_material.set_shader_parameter("tint", tint)
		_shroud_material.set_shader_parameter("tint", tint)


## Wraps `body`'s meshes in the shroud (call once per new target).
func wrap(body: Node3D) -> void:
	unwrap()
	if get_parent() is HatsuTechnique:
		var c := _owner_tint()
		if not c.is_equal_approx(tint):
			set_tint(c)
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var source := node as MeshInstance3D
		if source.mesh == null:
			continue
		var shroud := MeshInstance3D.new()
		shroud.name = "PuppetShroud"
		shroud.mesh = source.mesh
		shroud.material_override = _shroud_material
		shroud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		source.add_child(shroud)
		if source.skin and not source.skeleton.is_empty() and source.has_node(source.skeleton):
			# A skinned body (a person): the shroud follows its skeleton.
			shroud.skin = source.skin
			shroud.skeleton = shroud.get_path_to(source.get_node(source.skeleton))
		_shrouds.append(shroud)


func unwrap() -> void:
	for shroud in _shrouds:
		if is_instance_valid(shroud):
			shroud.queue_free()
	_shrouds.clear()


## Shroud density (0..1) and the throw's brightening.
func set_shroud(amount: float, pulse: float) -> void:
	_shroud_strength = amount
	_shroud_material.set_shader_parameter("strength", amount)
	_shroud_material.set_shader_parameter("pulse", pulse)


func clear() -> void:
	unwrap()
	_mesh.clear_surfaces()
	reach = 0.0
	strength = 0.0


func _process(_delta: float) -> void:
	_mesh.clear_surfaces()
	if reach < 0.01 or strength < 0.01:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var span := target - hand
	var length := span.length()
	if length < 0.05:
		return
	var t := Time.get_ticks_msec() * 0.001
	var p0 := hand
	var p3 := target
	var p1 := p0 + hand_direction.normalized() * length * 0.3
	var p2 := p3 - span.normalized() * length * 0.25 - target_velocity * 0.12
	var side := span.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	var up := side.cross(span).normalized()

	var points: Array[Vector3] = []
	var count := maxi(2, int(ceil(SEGMENTS * reach)))
	for k in count + 1:
		var s := float(k) / count * reach
		var wave := sin(s * 9.0 - t * 4.0) * sin(PI * s) * 0.025 * length * 0.15
		points.append(_bezier(p0, p1, p2, p3, s) + side * wave + up * wave * 0.6)

	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _line_material)
	for k in count:
		var a := points[k]
		var b := points[k + 1]
		var tangent := (b - a).normalized()
		var wa := tangent.cross((eye - a).normalized()).normalized() * WIDTH
		var wb := tangent.cross((eye - b).normalized()).normalized() * WIDTH
		var s0 := float(k) / count * reach
		var s1 := float(k + 1) / count * reach
		var quad := [a - wa, a + wa, b + wb, b - wb]
		var uvs := [Vector2(0, s0), Vector2(1, s0), Vector2(1, s1), Vector2(0, s1)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			_mesh.surface_set_color(Color(1, 1, 1, strength))
			_mesh.surface_set_uv(uvs[i])
			_mesh.surface_set_uv2(Vector2(flow, flash))
			_mesh.surface_add_vertex(quad[i])
	_mesh.surface_end()


static func _bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, s: float) -> Vector3:
	var u := 1.0 - s
	return p0 * (u * u * u) + p1 * (3.0 * u * u * s) + p2 * (3.0 * u * s * s) + p3 * (s * s * s)
