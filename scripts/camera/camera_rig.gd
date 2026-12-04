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
## sustained rumble, FOV kicks and a directional punch (the view knocked
## along a blow, springing back). Sensitivity, inversion, FOV and shake
## strength come from the player's Settings.
##
## Lock-on (PlayerCombat.lock_target): the view swings round behind the
## player toward the target, the focus moves toward it and the camera pulls
## back with the distance between them, so both stay framed. The mouse still
## nudges it; the pull is soft.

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
## Metres the camera is knocked by a full-strength punch.
@export var punch_distance := 0.09
@export_group("Lock-on")
## How quickly the view swings toward the target (1/s).
@export var lock_turn := 5.0
## Yaw offset (rad) so the player stands to one side of the target, not on it.
@export var lock_side := 0.16
## Share of the way from the player to the target the focus moves.
@export var lock_focus_share := 0.32
## Extra camera distance per metre between the two, and its cap.
@export var lock_pull_back := 0.35
@export var lock_max_extra := 3.2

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
var _punch := Vector2.ZERO
var _punch_vel := Vector2.ZERO
var _lock_blend := 0.0
var _lock_point := Vector3.ZERO
var _lock_extra := 0.0
## The PlayerCombat whose defence events the camera answers (hooked lazily:
## agent A's signals may not exist on older builds).
var _hooked_combat: Object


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
		# With guard held the wheel shifts Ryu (ryu_bias_up/down) instead.
		var wheel_free := not Input.is_action_pressed(&"guard")
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP when wheel_free:
				distance = maxf(min_distance, distance - zoom_step)
			MOUSE_BUTTON_WHEEL_DOWN when wheel_free:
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
	_hook_combat()
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	var sensitivity := stick_sensitivity * Settings.stick_sensitivity
	yaw -= look.x * sensitivity * delta
	pitch -= look.y * sensitivity * delta * (-1.0 if Settings.invert_y else 1.0)
	pitch = clampf(pitch, deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))

	_update_lock(delta)
	_yaw_node.rotation.y = yaw
	_pitch_node.rotation.x = pitch
	global_position = global_position.lerp(_focus_point(), 1.0 - exp(-follow_sharpness * delta))
	_arm_length = lerpf(_arm_length, distance + _lock_extra * _lock_blend, 1.0 - exp(-10.0 * delta))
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


# --- Lock-on ------------------------------------------------------------------

func _lock_target() -> Node3D:
	var player := _target as Player
	if player == null or player.combat == null:
		return null
	return player.combat.lock_target()


## Swings the view toward the locked target and frames the two together.
func _update_lock(delta: float) -> void:
	var target := _lock_target()
	_lock_blend = move_toward(_lock_blend, 1.0 if target else 0.0, delta * 3.0)
	if target == null:
		return
	var from := _target.get_global_transform_interpolated().origin
	_lock_point = LockOn.point_of(target)
	var offset := _lock_point - from
	var flat := Vector2(offset.x, offset.z).length()
	if flat < 0.4:
		return
	var want_yaw := atan2(-offset.x, -offset.z) + lock_side
	var k := 1.0 - exp(-lock_turn * delta)
	yaw = lerp_angle(yaw, want_yaw, k)
	# Look a little down onto the pair; further apart, a little higher.
	# Chest to chest: a target on higher ground tilts the view up, one below down.
	var rise := offset.y - LockOn.CHEST
	var want_pitch := clampf(-0.2 - flat * 0.012 - atan2(rise, maxf(flat, 1.5)) * 0.5, deg_to_rad(-35.0), deg_to_rad(-6.0))
	pitch = lerpf(pitch, want_pitch, k * 0.5)
	_lock_extra = clampf((flat - 1.5) * lock_pull_back, 0.0, lock_max_extra)


## A lock-on press with nobody to lock onto: re-centre behind the player.
func nudge_no_target() -> void:
	var player := _target as Player
	if player == null:
		return
	var forward := player.forward()
	yaw = atan2(-forward.x, -forward.z)


## Knocks the view along `direction` (world) by `amount` 0..1; it springs back.
func punch(direction: Vector3, amount: float) -> void:
	if camera == null:
		return
	var right := camera.global_basis.x
	var up := camera.global_basis.y
	var push := Vector2(direction.dot(right), direction.dot(up) + 0.25)
	if push.length_squared() < 0.0001:
		push = Vector2(0.0, -1.0)
	_punch_vel += push.normalized() * clampf(amount, 0.0, 1.5) * punch_distance * 30.0


## The camera's answer to the player's defence (PlayerCombat signals, when
## they exist): a parry is a crisp tick (a little push toward the striker, a
## hair of FOV), a counter that lands opens the view, a guard breaking is a
## heavy jolt, a grab a small one. Kept small: the hit-stop carries the beat.
func _hook_combat() -> void:
	var player := _target as Player
	var combat: Object = player.combat if player else null
	if combat == _hooked_combat:
		return
	_hooked_combat = combat
	if combat == null:
		return
	var hooks := {&"parried": _on_parried, &"guard_broken": _on_guard_broken,
		&"counter_landed": _on_counter_landed, &"grabbed": _on_grabbed}
	for sig: StringName in hooks:
		if combat.has_signal(sig) and not combat.is_connected(sig, hooks[sig]):
			combat.connect(sig, hooks[sig])


func _on_parried(attacker: Variant = null) -> void:
	var dir := Vector3.ZERO
	if attacker is Node3D and _target:
		dir = ((attacker as Node3D).global_position - _target.global_position).normalized()
	punch(dir, 0.18)
	kick_fov(1.2)
	add_trauma(0.12)


func _on_guard_broken() -> void:
	punch(Vector3.DOWN, 0.5)
	add_trauma(0.45)
	kick_fov(-1.5)


func _on_counter_landed(_target_node: Variant = null) -> void:
	kick_fov(2.5)
	add_trauma(0.22)


func _on_grabbed(_target_node: Variant = null) -> void:
	add_trauma(0.1)


## Adds an impact shake; trauma 0..1, felt as trauma squared.
func add_trauma(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)


## Briefly widens the field of view by `degrees`.
func kick_fov(degrees: float) -> void:
	# Negative kicks (a guard caving in narrows the view) win only over none.
	_fov_kick = maxf(_fov_kick, degrees) if degrees >= 0.0 else minf(_fov_kick, degrees) if _fov_kick <= 0.0 else _fov_kick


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
	# Punch: a stiff, damped spring back to centre.
	_punch_vel += (-420.0 * _punch - 2.0 * sqrt(420.0) * 0.6 * _punch_vel) * delta
	_punch += _punch_vel * delta
	camera.h_offset = _punch.x * Settings.camera_shake
	camera.v_offset = _punch.y * Settings.camera_shake


## Rotation that maps local movement input onto the ground plane, as seen from the camera.
func get_planar_basis() -> Basis:
	return Basis(Vector3.UP, yaw)


func set_view(new_yaw: float, new_pitch: float) -> void:
	yaw = new_yaw
	pitch = new_pitch


func snap_to_target() -> void:
	global_position = _focus_point()


func _focus_point() -> Vector3:
	var own := _target.get_global_transform_interpolated().origin + Vector3.UP * height_offset
	if _lock_blend <= 0.0:
		return own
	var toward := own.lerp(_lock_point, lock_focus_share)
	toward.y = lerpf(own.y, _lock_point.y + 0.3, lock_focus_share)
	return own.lerp(toward, _lock_blend * _lock_blend * (3.0 - 2.0 * _lock_blend))
