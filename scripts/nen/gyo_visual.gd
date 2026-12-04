class_name GyoVisual
extends Node3D
## Gyo, as seen on the user: aura gathered in the eyes.
## - Two small, very bright points just in front of the eyes.
## - A streak behind each eye that trails when the head moves or turns (a
##   ribbon through the eye's recent positions), gone when the head is still.
## - A thin flicker of aura licking up off the eyes (soft streaks, the same
##   as the shroud's licks), and the points themselves burn a little upward.
## The faint denser shroud on the head comes from AuraVisual (gyo_head_boost).
## A novice's Gyo (stats.gyo_clarity below 1) burns dimmer and gutters like a
## candle; a master's is steady and bright.

const GLOW_SHADER := preload("res://shaders/glow_point.gdshader")
const TRAIL_SHADER := preload("res://shaders/aura_trail.gdshader")
## Fallback if a model has no eye bones: offset from the head bone (m, head space).
const EYE_FALLBACK := [Vector3(0.031, 0.064, 0.093), Vector3(-0.031, 0.064, 0.093)]

## Set by AuraVisual before add_child.
var visual: AuraVisual

## Extra push forward from the eye bone so the glow sits on the face (m).
@export var eye_forward := 0.035
@export var eye_up := 0.0
@export var glow_size := 0.07
## Seconds of history in each trail, and its width at the eye (m).
@export var trail_time := 0.22
@export var trail_width := 0.022

var _head := -1
var _eye_bones := PackedInt32Array()
var _glows: Array[MeshInstance3D] = []
var _glow_material: ShaderMaterial
var _trail_mesh: ImmediateMesh
var _trail: MeshInstance3D
var _trail_material: ShaderMaterial
## Per eye: recent positions and their ages (s).
var _history: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
var _ages: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _wisps: GPUParticles3D
var _flicker := 0.0


func _ready() -> void:
	_head = visual.skeleton.find_bone("mixamorig_Head")
	_eye_bones = PackedInt32Array([
		visual.skeleton.find_bone("mixamorig_LeftEye"),
		visual.skeleton.find_bone("mixamorig_RightEye"),
	])
	_build()


func _process(delta: float) -> void:
	var g := visual.nen.flow.gyo_strength * clampf(visual.shown_intensity, 0.0, 1.3)
	var visible_now := g > 0.01
	_flicker += delta
	for glow in _glows:
		glow.visible = visible_now
	_trail.visible = visible_now
	_wisps.emitting = g > 0.3
	if not visible_now:
		for i in 2:
			_history[i].clear()
			_ages[i].clear()
		return

	var eyes := eye_positions()
	var shimmer := 0.9 + 0.1 * sin(_flicker * 23.0) * sin(_flicker * 7.3)
	var clarity := visual.nen.aura.stats.gyo_clarity
	if clarity < 1.0:
		var unsure := 1.0 - clarity
		var gutter := 0.5 + 0.5 * sin(_flicker * 13.0 + sin(_flicker * 3.1) * 2.0)
		shimmer *= lerpf(1.0, 0.45, unsure) * (1.0 - unsure * 0.45 * gutter)
	_glow_material.set_shader_parameter("strength", g * shimmer)
	for i in 2:
		_glows[i].global_position = eyes[i]
		_glows[i].scale = Vector3.ONE * glow_size * (0.6 + 0.4 * g)
	_wisps.global_position = (eyes[0] + eyes[1]) * 0.5
	_wisps.amount_ratio = g

	_trail_material.set_shader_parameter("energy", 3.2 * g)
	_trail_mesh.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	for i in 2:
		_push_history(i, eyes[i], delta)
		if camera:
			_draw_trail(i, camera.global_position)


## World positions of the two glowing points.
func eye_positions() -> Array[Vector3]:
	var head := visual.skeleton.global_transform * visual.skeleton.get_bone_global_pose(_head)
	var basis := head.basis.orthonormalized()
	var result: Array[Vector3] = []
	for i in 2:
		var base: Vector3
		if _eye_bones[i] >= 0:
			base = visual.bone_position(_eye_bones[i])
		else:
			base = head.origin + basis * EYE_FALLBACK[i]
		result.append(base + basis.z * eye_forward + basis.y * eye_up)
	return result


func _push_history(eye: int, point: Vector3, delta: float) -> void:
	var points := _history[eye]
	var ages := _ages[eye]
	for j in ages.size():
		ages[j] += delta
	# Keep points at least a few mm apart; drop the ones too old to show.
	if points.is_empty() or points[0].distance_to(point) > 0.004:
		points.insert(0, point)
		ages.insert(0, 0.0)
	else:
		points[0] = point
		ages[0] = 0.0
	while ages.size() > 2 and ages[ages.size() - 1] > trail_time:
		points.remove_at(points.size() - 1)
		ages.remove_at(ages.size() - 1)
	_history[eye] = points
	_ages[eye] = ages


## A camera-facing strip through the eye's history, thinning and fading.
func _draw_trail(eye: int, camera_position: Vector3) -> void:
	var points := _history[eye]
	var ages := _ages[eye]
	if points.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _trail_material)
	for j in points.size():
		var tangent := (points[maxi(j - 1, 0)] - points[mini(j + 1, points.size() - 1)])
		if tangent.length_squared() < 0.0000001:
			tangent = Vector3.UP
		var to_camera := (camera_position - points[j]).normalized()
		var side := tangent.cross(to_camera).normalized()
		var life := clampf(1.0 - ages[j] / trail_time, 0.0, 1.0)
		var width := trail_width * (0.25 + 0.75 * life)
		var alpha := pow(life, 1.4)
		_trail_mesh.surface_set_color(Color(1, 1, 1, alpha))
		_trail_mesh.surface_set_uv(Vector2(0.0, float(j)))
		_trail_mesh.surface_add_vertex(points[j] + side * width)
		_trail_mesh.surface_set_color(Color(1, 1, 1, alpha))
		_trail_mesh.surface_set_uv(Vector2(1.0, float(j)))
		_trail_mesh.surface_add_vertex(points[j] - side * width)
	_trail_mesh.surface_end()


# --- Construction -----------------------------------------------------------

func _build() -> void:
	var color := visual.aura_color
	_glow_material = ShaderMaterial.new()
	_glow_material.shader = GLOW_SHADER
	_glow_material.set_shader_parameter("color", color)
	_glow_material.set_shader_parameter("energy", 7.0)
	_glow_material.set_shader_parameter("core", 0.2)
	_glow_material.set_shader_parameter("halo", 0.5)
	_glow_material.set_shader_parameter("roil", 0.25)
	_glow_material.set_shader_parameter("roil_speed", 4.0)
	_glow_material.set_shader_parameter("pull", 0.02)
	_glow_material.set_shader_parameter("lift", 0.3)
	_glow_material.set_shader_parameter("noise_tex", visual.noise)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	for i in 2:
		var glow := MeshInstance3D.new()
		glow.name = "GyoEye%d" % i
		glow.mesh = quad
		glow.material_override = _glow_material
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glow.top_level = true
		glow.visible = false
		add_child(glow)
		_glows.append(glow)

	_trail_material = ShaderMaterial.new()
	_trail_material.shader = TRAIL_SHADER
	_trail_material.set_shader_parameter("color", color)
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.name = "GyoTrails"
	_trail.mesh = _trail_mesh
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.top_level = true
	_trail.visible = false
	# The strips are built in world space; keep them from being culled.
	_trail.custom_aabb = AABB(Vector3(-1000, -1000, -1000), Vector3(2000, 2000, 2000))
	add_child(_trail)

	# Fine wisps lifting off the eyes.
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(0.04, 0.008, 0.01)
	process.direction = Vector3.UP
	process.spread = 25.0
	process.initial_velocity_min = 0.08
	process.initial_velocity_max = 0.25
	process.gravity = Vector3(0, 0.35, 0)
	process.damping_min = 0.5
	process.damping_max = 1.0
	process.particle_flag_align_y = true
	process.scale_min = 0.6
	process.scale_max = 1.0
	process.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.7), Vector2(0.3, 1.0), Vector2(1, 0.5)])
	process.color = Color(color, 0.6)
	process.color_ramp = AuraVisual.lick_ramp()
	_wisps = GPUParticles3D.new()
	_wisps.amount = 14
	_wisps.lifetime = 0.45
	_wisps.randomness = 0.4
	_wisps.emitting = false
	_wisps.local_coords = false
	_wisps.process_material = process
	_wisps.draw_pass_1 = AuraVisual.lick_quad(Vector2(0.018, 0.09), 2.4)
	_wisps.visibility_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	_wisps.top_level = true
	add_child(_wisps)
