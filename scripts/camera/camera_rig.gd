class_name CameraRig
extends Node3D
## Third-person orbit camera. Follows its parent's interpolated position,
## orbits with mouse or right stick, and pulls in when geometry is in the way
## (via the SpringArm3D). Click the game window to capture the mouse; the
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


func _ready() -> void:
	top_level = true
	_shake_noise.frequency = 0.2
	_target = get_parent()
	if _target is CollisionObject3D:
		_arm.add_excluded_object((_target as CollisionObject3D).get_rid())
	_arm_length = distance
	_arm.spring_length = distance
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
	_arm.spring_length = _arm_length
	_update_shake(delta)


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
