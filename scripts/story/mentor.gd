class_name StoryMentor
extends CharacterBody3D
## The mentor: an original character on the player's X Bot rig. An indigo
## training top, dark pleated trousers, an off-white sash and a topknot
## (StoryMentor._dress). A small NPC controller walks them along waypoints,
## turns them to face things, and layers gestures (StoryPoses) through a
## ProceduralPose overlay over the idle / walk / run clips, with the rig's own
## nod and head-shake clips as one-shots. Their aura is a MentorAura.

signal arrived

const MODEL := preload("res://assets/characters/xbot/xbot.glb")
const GI_SHADER := preload("res://assets/story/shaders/mentor_gi.gdshader")
const NAME := "Oboro"
const KANJI := "朧"
## Gestures a pose overlay knows (see StoryPoses).
const GESTURES := ["behind", "talk", "point", "bow", "palm", "write", "seiza"]

@export var walk_speed := 1.45
@export var run_speed := 3.6
@export var turn_sharpness := 6.0

var visual: Node3D
var model: Node3D
var skeleton: Skeleton3D
var pose: ProceduralPose
var aura: MentorAura
var tree: AnimationTree
var facing := 0.0
## Head follows this (null = straight ahead).
var look_target: Node3D
## World point the pointing gesture aims at.
var point_target := Vector3.ZERO
## 0..1, the palm strike's reach (set while "palm" is up).
var palm_reach := 0.0
## Fingertip position in the writing plane while "write" is up.
var pen := Vector2.ZERO
## 0..1 Ren stance (drives ProceduralPose.ren).
var ren := 0.0

var _gesture := "behind"
var _weights := {}
var _path: Array = []
var _speed := 0.0
var _move_speed := 0.0
var _face_target := NAN
var _time := 0.0
var _stuck := 0.0
const STEP_HEIGHT := 0.3
var _locomotion := 0.0
var _anim_shot: AnimationNodeAnimation
const P_LOCOMOTION := &"parameters/locomotion/blend_position"
const P_SHOT := &"parameters/gesture/request"


func _ready() -> void:
	add_to_group("story_mentor")
	collision_layer = 1
	collision_mask = 1
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 1.8
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3.UP * 0.9
	add_child(collision)

	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	model = MODEL.instantiate()
	model.name = "Model"
	visual.add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_build_animation()
	pose = ProceduralPose.new()
	pose.name = "ProceduralPose"
	skeleton.add_child(pose)
	pose.add_overlay(_overlay)
	dress_body(model, skeleton)
	aura = MentorAura.new()
	aura.name = "Aura"
	add_child(aura)
	aura.setup(model)
	for gesture: String in GESTURES:
		_weights[gesture] = 0.0
	_weights["behind"] = 1.0
	visual.rotation.y = facing


# --- Control --------------------------------------------------------------------

## Brings one gesture up and lets the others go ("" = arms relaxed).
func gesture(name: String) -> void:
	_gesture = name


func current_gesture() -> String:
	return _gesture


## Places the mentor at once.
func place(at: Vector3, yaw: float) -> void:
	_path.clear()
	global_position = at
	facing = yaw
	_face_target = NAN
	visual.rotation.y = yaw
	velocity = Vector3.ZERO
	reset_physics_interpolation()


## Walks through `points` (world positions on the ground). Emits `arrived`.
func walk_to(points: Array, run := false) -> void:
	_path = points.duplicate()
	_move_speed = run_speed if run else walk_speed
	_face_target = NAN


func is_walking() -> bool:
	return not _path.is_empty()


## Turns (in place) to face a world point.
func face_point(point: Vector3) -> void:
	var d := point - global_position
	_face_target = atan2(d.x, d.z)


## Plays the rig's nod ("agree") or head shake ("headShake") over everything.
func nod(clip := "agree") -> void:
	_anim_shot.animation = clip
	tree.set(P_SHOT, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


# --- Frame ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_time += delta
	var wish := Vector3.ZERO
	if not _path.is_empty():
		var target: Vector3 = _path[0]
		var to := target - global_position
		to.y = 0.0
		var last := _path.size() == 1
		if to.length() < (0.15 if last else 0.6):
			_path.pop_front()
			if _path.is_empty():
				arrived.emit()
		else:
			var slow := clampf(to.length() / 0.8, 0.35, 1.0) if last else 1.0
			wish = to.normalized() * _move_speed * slow
	var accel := 6.0 if wish.length() > 0.01 else 9.0
	var planar := Vector3(velocity.x, 0, velocity.z).move_toward(wish, accel * delta)
	velocity = Vector3(planar.x, velocity.y - 20.0 * delta if not is_on_floor() else -0.5, planar.z)
	move_and_slide()
	# Step up kerbs and mat edges (a CharacterBody won't on its own).
	if wish.length() > 0.01 and is_on_wall():
		var step := Vector3.UP * STEP_HEIGHT
		var ahead := wish.normalized() * 0.2
		if not test_move(global_transform, step) and not test_move(global_transform.translated(step), ahead):
			global_position += step + ahead
	# Hopelessly stuck (blocked by something solid): give up on that waypoint.
	if wish.length() > 0.01 and get_real_velocity().length() < 0.1:
		_stuck += delta
		if _stuck > 2.5:
			_stuck = 0.0
			var target: Vector3 = _path.pop_front()
			if _path.is_empty():
				place(Vector3(target.x, global_position.y, target.z), facing)
				arrived.emit()
	else:
		_stuck = 0.0
	_speed = planar.length()
	if _speed > 0.2:
		facing = lerp_angle(facing, atan2(planar.x, planar.z), 1.0 - exp(-turn_sharpness * delta))
	elif not is_nan(_face_target):
		facing = lerp_angle(facing, _face_target, 1.0 - exp(-turn_sharpness * 0.7 * delta))
	visual.rotation.y = facing
	_locomotion = lerpf(_locomotion, minf(_speed, 3.68), 1.0 - exp(-10.0 * delta))
	tree.set(P_LOCOMOTION, _locomotion)
	pose.stationary = clampf(1.0 - _speed / 1.2, 0.0, 1.0)
	pose.ren = ren
	pose.tremble = 0.0


func _process(delta: float) -> void:
	for gesture: String in GESTURES:
		var target := 1.0 if gesture == _gesture else 0.0
		if gesture == "behind" and _speed > 0.3:
			target = 0.0
		var rate := 5.0 if target > _weights[gesture] else 4.0
		if gesture == "seiza":
			rate = 2.2
		_weights[gesture] = lerpf(_weights[gesture], target, 1.0 - exp(-rate * delta))
	# Kneeling lowers the whole body onto the heels.
	var sit: float = _smooth(_weights.seiza)
	model.position.y = -StoryPoses.SEIZA_DROP * sit


func _overlay(p: ProceduralPose, _delta: float) -> void:
	var w := _weights
	StoryPoses.hands_behind(p, _smooth(w.behind))
	StoryPoses.talk(p, _smooth(w.talk), _time)
	StoryPoses.point(p, _smooth(w.point), _bearing(point_target), _elevation(point_target))
	StoryPoses.bow(p, _smooth(w.bow))
	StoryPoses.palm(p, _smooth(w.palm), palm_reach)
	StoryPoses.write(p, _smooth(w.write), pen)
	StoryPoses.seiza(p, _smooth(w.seiza), sin(_time * 1.1))
	if look_target != null and is_instance_valid(look_target) and w.bow < 0.5:
		var head := look_target.global_position + Vector3.UP * 1.55
		StoryPoses.look(p, 0.85, _bearing(head), _elevation(head))


## Bearing of a world point relative to the body's facing (+ = to the left).
func _bearing(point: Vector3) -> float:
	var d := point - global_position
	return wrapf(atan2(d.x, d.z) - facing, -PI, PI)


func _elevation(point: Vector3) -> float:
	var d := point - (global_position + Vector3.UP * 1.5)
	return atan2(d.y, Vector2(d.x, d.z).length())


static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


# --- Construction -----------------------------------------------------------------

func _build_animation() -> void:
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	for clip: String in ["idle", "walk", "run"]:
		if player.has_animation(clip):
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var locomotion := AnimationNodeBlendSpace1D.new()
	locomotion.add_blend_point(_clip("idle"), 0.0, -1, &"idle")
	locomotion.add_blend_point(_clip("walk"), 1.67, -1, &"walk")
	locomotion.add_blend_point(_clip("run"), 3.68, -1, &"run")
	locomotion.min_space = 0.0
	locomotion.max_space = 3.68
	_anim_shot = _clip("agree")
	var shot := AnimationNodeOneShot.new()
	shot.fadein_time = 0.25
	shot.fadeout_time = 0.35
	var root := AnimationNodeBlendTree.new()
	root.add_node(&"locomotion", locomotion, Vector2(0, 0))
	root.add_node(&"shot_clip", _anim_shot, Vector2(0, 200))
	root.add_node(&"gesture", shot, Vector2(250, 100))
	root.connect_node(&"gesture", 0, &"locomotion")
	root.connect_node(&"gesture", 1, &"shot_clip")
	root.connect_node(&"output", 0, &"gesture")
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	tree.tree_root = root
	player.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.active = true


func _clip(clip_name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node


## Clothes and hair: the gi shader on the body (part per skin bind), and a
## sash and topknot on bone attachments. Static: Oboro's fighting body for
## the graduation bout (MentorFighter) wears the same.
static func dress_body(body: Node3D, skel: Skeleton3D) -> void:
	var weave := NoiseTexture2D.new()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.08
	weave.noise = noise
	weave.seamless = true
	weave.width = 256
	weave.height = 256
	weave.generate_mipmaps = true
	for source: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var parts := PackedInt32Array()
		parts.resize(128)
		var joints := source.name.contains("Joints")
		for b in mini(source.skin.get_bind_count(), 128):
			var bone := source.skin.get_bind_bone(b)
			var bone_name := source.skin.get_bind_name(b)
			if bone >= 0:
				bone_name = skel.get_bone_name(bone)
			parts[b] = _part_for(bone_name, joints)
		var material := ShaderMaterial.new()
		material.shader = GI_SHADER
		material.set_shader_parameter("bind_part", parts)
		material.set_shader_parameter("weave", weave)
		source.material_override = material

	# Sash: an off-white band at the waist with two short tails at the front.
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.86, 0.83, 0.76)
	cloth.roughness = 0.95
	var hips := _attachment(skel, "mixamorig_Hips")
	var band := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.135
	torus.outer_radius = 0.175
	torus.rings = 24
	torus.ring_segments = 8
	band.mesh = torus
	band.material_override = cloth
	band.scale = Vector3(1.0, 1.0, 0.78) / 0.01
	band.position = Vector3(0, 8.0, 1.2)
	hips.add_child(band)
	for side in [-1.0, 1.0]:
		var tail := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.045, 0.2, 0.012)
		tail.mesh = box
		tail.material_override = cloth
		tail.scale = Vector3.ONE / 0.01
		tail.position = Vector3(side * 5.5, -1.5, 14.5)
		tail.rotation = Vector3(0.15, 0, side * 0.12)
		hips.add_child(tail)
	var knot := MeshInstance3D.new()
	var knot_mesh := SphereMesh.new()
	knot_mesh.radius = 0.03
	knot_mesh.height = 0.05
	knot.mesh = knot_mesh
	knot.material_override = cloth
	knot.scale = Vector3.ONE / 0.01
	knot.position = Vector3(2.0, 8.0, 14.0)
	hips.add_child(knot)

	# Hair: a close dark cap over the crown and a topknot.
	var hair := StandardMaterial3D.new()
	hair.albedo_color = Color(0.05, 0.05, 0.06)
	hair.roughness = 0.55
	hair.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	var head := _attachment(skel, "mixamorig_Head")
	var cap := MeshInstance3D.new()
	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.108
	cap_mesh.height = 0.2
	cap_mesh.is_hemisphere = true
	cap.mesh = cap_mesh
	cap.material_override = hair
	cap.scale = Vector3(0.98, 1.05, 1.08) / 0.01
	cap.position = Vector3(0, 8.6, -1.6)
	cap.rotation.x = -0.38
	head.add_child(cap)
	var bun := MeshInstance3D.new()
	var bun_mesh := SphereMesh.new()
	bun_mesh.radius = 0.045
	bun_mesh.height = 0.075
	bun.mesh = bun_mesh
	bun.material_override = hair
	bun.scale = Vector3.ONE / 0.01
	bun.position = Vector3(0, 17.5, -6.5)
	head.add_child(bun)
	var tie := MeshInstance3D.new()
	var tie_mesh := TorusMesh.new()
	tie_mesh.inner_radius = 0.022
	tie_mesh.outer_radius = 0.03
	tie.mesh = tie_mesh
	tie.material_override = cloth
	tie.scale = Vector3.ONE / 0.01
	tie.position = Vector3(0, 15.3, -5.4)
	tie.rotation.x = -0.5
	head.add_child(tie)


static func _attachment(skel: Skeleton3D, bone_name: String) -> BoneAttachment3D:
	var attach := BoneAttachment3D.new()
	attach.bone_name = bone_name
	skel.add_child(attach)
	return attach


static func _part_for(bone_name: String, joints: bool) -> int:
	var n := bone_name.trim_prefix("mixamorig_")
	if n.begins_with("Head") or n.ends_with("Eye") or n == "Neck":
		return 2
	if n.contains("Hand"):
		return 2
	if n.contains("Leg") or n.contains("Foot") or n.contains("Toe") or n == "Hips":
		return 1
	return 3 if joints else 0
