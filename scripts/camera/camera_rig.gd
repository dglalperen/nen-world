class_name CameraRig
extends Node3D
## Third-person orbit camera. Follows its parent's interpolated position,
## orbits with mouse or right stick, and handles what gets in the way itself
## (the SpringArm3D only places the camera):
## - Thin things between the camera and the character (posts, trunks, people,
##   dummies, props) fade out instead of yanking the camera in to the head.
## - Walls and big shapes still pull it in: quickly, and it eases back out
##   slowly so it doesn't pump in and out past corners.
## - Pulled in close, the character itself fades so it never fills the view.
## Click the game window to capture the mouse; the
## pause menu (Esc) releases it. Supports trauma-based shake (impacts), a
## sustained rumble and FOV kicks. Sensitivity, inversion, FOV and shake
## strength come from the player's Settings.

@export var height_offset := 1.5
@export var mouse_sensitivity := 0.0025
@export var stick_sensitivity := 3.0
@export_range(-89.0, 0.0) var min_pitch_degrees := -70.0
@export_range(0.0, 89.0) var max_pitch_degrees := 40.0
@export var follow_sharpness := 16.0
@export var distance := 4.2
@export var min_distance := 1.6
@export var max_distance := 9.0
@export var zoom_step := 0.5
@export_group("Occlusion")
## Radius of the probe swept from the character to the camera.
@export var probe_radius := 0.2
## Obstacles narrower than this (m, across) fade instead of pulling the camera in.
@export var thin_obstacle := 0.9
## How see-through a faded obstacle gets (GeometryInstance3D.transparency).
@export var obstacle_fade := 0.78
## Below this camera distance the character fades, fully by `self_fade_full`.
@export var self_fade_start := 1.25
@export var self_fade_full := 0.55
## The closest the camera is pulled in.
@export var min_pull := 0.45
@export_group("Shake")
## Max shake rotation (radians) at full trauma.
@export var shake_angle := 0.035
## Trauma lost per second.
@export var trauma_decay := 1.6

@onready var _yaw_node: Node3D = $Yaw
@onready var _pitch_node: Node3D = $Yaw/Pitch
@onready var _arm: SpringArm3D = $Yaw/Pitch/SpringArm3D
@onready var camera: Camera3D = $Yaw/Pitch/SpringArm3D/Camera3D

var yaw := 0.0
var pitch := deg_to_rad(-15.0)
var _target: Node3D
var _arm_length := distance
## Continuous shake level 0..1, set by whoever is rumbling (e.g. held Ren).
var sustained_shake := 0.0
var _trauma := 0.0
var _fov_kick := 0.0
var _shake_noise := FastNoiseLite.new()
## Arm length after occlusion, eased (in fast, out slow).
var _shown_length := distance
var _probe := SphereShape3D.new()
## Collider instance id -> true if it is thin (fades) rather than solid.
var _thin_cache := {}
## Faded meshes: GeometryInstance3D -> [fade now, original transparency].
var _faded := {}
## Meshes occluding this frame.
var _occluding := {}
var _self_meshes: Array[GeometryInstance3D] = []
var _self_fade := 0.0


func _ready() -> void:
	top_level = true
	_shake_noise.frequency = 0.2
	_target = get_parent()
	if _target is CollisionObject3D:
		_arm.add_excluded_object((_target as CollisionObject3D).get_rid())
	_arm_length = distance
	_arm.spring_length = distance
	_shown_length = distance
	# The rig resolves collisions itself (see _resolve_length).
	_arm.collision_mask = 0
	_probe.radius = probe_radius
	snap_to_target()


func _unhandled_input(event: InputEvent) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
		var motion := event as InputEventMouseMotion
		var sensitivity := mouse_sensitivity * Settings.mouse_sensitivity
		yaw -= motion.screen_relative.x * sensitivity
		pitch -= motion.screen_relative.y * sensitivity * (-1.0 if Settings.invert_y else 1.0)
	elif event is InputEventMouseButton and event.is_pressed():
		var button := event as InputEventMouseButton
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				distance = maxf(min_distance, distance - zoom_step)
			MOUSE_BUTTON_WHEEL_DOWN:
				distance = minf(max_distance, distance + zoom_step)
			MOUSE_BUTTON_LEFT:
				if not captured:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
					get_viewport().set_input_as_handled()


func _process(scaled_delta: float) -> void:
	# The camera answers the player's hands in real time, even while the world
	# is slowed (hit-stop, Foresight).
	var delta := scaled_delta / maxf(Engine.time_scale, 0.0001) if Engine.time_scale < 0.999 else scaled_delta
	delta = minf(delta, 0.1)
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	var sensitivity := stick_sensitivity * Settings.stick_sensitivity
	yaw -= look.x * sensitivity * delta
	pitch -= look.y * sensitivity * delta * (-1.0 if Settings.invert_y else 1.0)
	pitch = clampf(pitch, deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))

	_yaw_node.rotation.y = yaw
	_pitch_node.rotation.x = pitch
	global_position = global_position.lerp(_focus_point(), 1.0 - exp(-follow_sharpness * delta))
	_arm_length = lerpf(_arm_length, distance, 1.0 - exp(-10.0 * delta))
	var length := _arm_length
	_occluding.clear()
	if camera.current and is_inside_tree():
		length = _resolve_length(_arm_length)
	# In fast (never through a wall), out slowly.
	if length < _shown_length:
		_shown_length = lerpf(_shown_length, length, 1.0 - exp(-30.0 * delta))
	else:
		_shown_length = lerpf(_shown_length, length, 1.0 - exp(-3.5 * delta))
	_arm.spring_length = _shown_length
	_update_fades(delta)
	_update_shake(delta)


# --- Occlusion ----------------------------------------------------------------

## How far back the camera can sit: sweeps a small sphere from the focus
## toward the camera, fading thin obstacles on the way and stopping at the
## first solid one.
func _resolve_length(wanted: float) -> float:
	var space := get_world_3d().direct_space_state
	var origin := _arm.global_position
	var direction := _arm.global_basis.z.normalized()
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _probe
	params.collision_mask = 1
	var exclude: Array[RID] = []
	if _target is CollisionObject3D:
		exclude.append((_target as CollisionObject3D).get_rid())
	for i in 5:
		params.exclude = exclude
		params.transform = Transform3D(Basis.IDENTITY, origin)
		params.motion = direction * wanted
		var hit := space.cast_motion(params)
		if hit.is_empty() or hit[1] >= 1.0:
			return wanted
		# What is there: rest info at the first touching point.
		params.transform = Transform3D(Basis.IDENTITY, origin + direction * wanted * hit[1])
		params.motion = Vector3.ZERO
		var info := space.get_rest_info(params)
		if info.is_empty():
			return maxf(min_pull, wanted * hit[0])
		var collider := instance_from_id(info.collider_id) as Node
		if collider and _is_thin(collider):
			_mark_occluding(collider)
			exclude.append(info.rid)
			continue
		return maxf(min_pull, wanted * hit[0])
	return wanted


## True for obstacles that fade rather than push the camera: bodies that
## move (people, dummies, props) and narrow static shapes (posts, trunks).
func _is_thin(collider: Node) -> bool:
	var id := collider.get_instance_id()
	if _thin_cache.has(id):
		return _thin_cache[id]
	var thin := false
	if collider is CharacterBody3D or collider is RigidBody3D or collider is AnimatableBody3D:
		thin = true
	elif collider is CollisionObject3D:
		var widest := 0.0
		var any := false
		for child in collider.get_children():
			var shape_node := child as CollisionShape3D
			if shape_node == null or shape_node.shape == null:
				continue
			any = true
			var size := _shape_size(shape_node.shape) * shape_node.global_basis.get_scale().abs()
			widest = maxf(widest, maxf(size.x, size.z))
		thin = any and widest < thin_obstacle
	_thin_cache[id] = thin
	return thin


static func _shape_size(shape: Shape3D) -> Vector3:
	if shape is BoxShape3D:
		return (shape as BoxShape3D).size
	if shape is CylinderShape3D:
		var cylinder := shape as CylinderShape3D
		return Vector3(cylinder.radius * 2.0, cylinder.height, cylinder.radius * 2.0)
	if shape is CapsuleShape3D:
		var capsule := shape as CapsuleShape3D
		return Vector3(capsule.radius * 2.0, capsule.height, capsule.radius * 2.0)
	if shape is SphereShape3D:
		var r := (shape as SphereShape3D).radius * 2.0
		return Vector3(r, r, r)
	# Terrain, concave and convex meshes: treat as big.
	return Vector3(1000, 1000, 1000)


func _mark_occluding(collider: Node) -> void:
	for node in collider.find_children("*", "GeometryInstance3D", true, false):
		_occluding[node] = true


## Eases occluding meshes out and the rest back in; fades the character when
## the camera is pulled in close.
func _update_fades(delta: float) -> void:
	for node in _occluding:
		if not _faded.has(node) and is_instance_valid(node):
			# Something else owns its transparency (a Hatsu fading in): leave it.
			if (node as GeometryInstance3D).transparency > 0.01:
				continue
			_faded[node] = [0.0, (node as GeometryInstance3D).transparency]
	for node in _faded.keys():
		var entry: Array = _faded[node]
		if not is_instance_valid(node):
			_faded.erase(node)
			continue
		var target := obstacle_fade if _occluding.has(node) else 0.0
		entry[0] = move_toward(entry[0], target, delta * (6.0 if target > 0.0 else 3.0))
		(node as GeometryInstance3D).transparency = maxf(entry[1], entry[0])
		if entry[0] <= 0.0 and target <= 0.0:
			(node as GeometryInstance3D).transparency = entry[1]
			_faded.erase(node)
	# The character itself, when the camera is right behind its head.
	var want := 0.0
	if camera.current:
		want = clampf(inverse_lerp(self_fade_start, self_fade_full, _arm.spring_length), 0.0, 1.0) * 0.85
	if absf(want - _self_fade) < 0.001 and want <= 0.0:
		return
	_self_fade = move_toward(_self_fade, want, delta * 5.0)
	if _self_meshes.is_empty():
		var visual := _target.get_node_or_null(^"Visual")
		if visual:
			for node in visual.find_children("*", "GeometryInstance3D", true, false):
				_self_meshes.append(node)
	for node in _self_meshes:
		if is_instance_valid(node):
			node.transparency = _self_fade


## Adds an impact shake; trauma 0..1, felt as trauma squared.
func add_trauma(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)


## Briefly widens the field of view by `degrees`.
func kick_fov(degrees: float) -> void:
	_fov_kick = maxf(_fov_kick, degrees)


func _update_shake(delta: float) -> void:
	_trauma = maxf(0.0, _trauma - trauma_decay * delta)
	var shake := maxf(_trauma * _trauma, sustained_shake) * Settings.camera_shake
	var t := Time.get_ticks_msec() * 0.001 * 60.0
	camera.rotation = Vector3(
		_shake_noise.get_noise_2d(t, 0.0),
		_shake_noise.get_noise_2d(t, 100.0),
		_shake_noise.get_noise_2d(t, 200.0) * 0.6) * shake_angle * shake
	_fov_kick = lerpf(_fov_kick, 0.0, 1.0 - exp(-4.0 * delta))
	camera.fov = Settings.fov + _fov_kick * Settings.camera_shake


## Rotation that maps local movement input onto the ground plane, as seen from the camera.
func get_planar_basis() -> Basis:
	return Basis(Vector3.UP, yaw)


func set_view(new_yaw: float, new_pitch: float) -> void:
	yaw = new_yaw
	pitch = new_pitch


func snap_to_target() -> void:
	global_position = _focus_point()


func _focus_point() -> Vector3:
	return _target.get_global_transform_interpolated().origin + Vector3.UP * height_offset
