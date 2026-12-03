class_name LedgeClimber
extends Node
## Ledge grabbing for the Player.
##
## While airborne and steering into a wall, looks for a ledge within arm's
## reach that has room to stand on. Low ledges are mantled straight away;
## high ones are grabbed into a hang. From a hang: jump, or keep holding
## toward the wall, to climb up; pull away to drop. A wall-crawling technique
## (Cling) hands over with grab_toward when it reaches the top of a wall.

enum State { NONE, HANGING, CLIMBING }

@export_group("Reach (metres above the feet)")
## Lowest ledge that counts; anything lower is a step or a landing.
@export var min_ledge := 0.5
## Highest ledge the hands can catch.
@export var max_ledge := 2.4
## Ledges up to this height are mantled directly instead of hung from.
@export var mantle_height := 1.5
## Feet hang this far below the ledge top.
@export var hang_depth := 1.95

@export_group("Detection")
## How far ahead of the body centre to look for a wall.
@export var wall_probe_distance := 0.6
## Only grab near the jump's apex or while falling.
@export var max_rise_speed := 2.0
@export var regrab_delay := 0.35

@export_group("Climb")
@export var hang_climb_duration := 0.6
@export var mantle_duration := 0.32
## Holding toward the wall this long while hanging climbs up.
@export var hold_to_climb_time := 0.25

const WALL_INSET := 0.12
const STAND_MARGIN := 0.08
const HANG_GAP := 0.02

var state := State.NONE

var _player: Player
var _shape: CylinderShape3D
var _wall_normal := Vector3.ZERO
var _ledge_y := 0.0
var _stand_position := Vector3.ZERO
var _climb_from := Vector3.ZERO
var _climb_time := 0.0
var _climb_duration := 0.0
var _hang_time := 0.0
var _cooldown := 0.0


func _ready() -> void:
	_player = get_parent() as Player
	_shape = (_player.get_node("Collision") as CollisionShape3D).shape as CylinderShape3D


func is_busy() -> bool:
	return state != State.NONE


func cancel() -> void:
	state = State.NONE


## Call every physics frame while not busy. Returns true if a ledge was caught.
func try_grab(delta: float) -> bool:
	_cooldown -= delta
	if _cooldown > 0.0 or _player.is_on_floor() or _player.velocity.y > max_rise_speed:
		return false
	var intent := _player.camera_relative(_player.move_input)
	if intent.length_squared() < 0.04:
		return false
	return _grab(intent.normalized(), false)


## Grabs a ledge straight ahead along `forward` (horizontal), whatever the body
## is doing: used by Cling at the top of a wall. With `climb` the body pulls
## itself up at once instead of hanging. Returns true if a ledge was caught.
func grab_toward(forward: Vector3, climb: bool) -> bool:
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		return false
	return _grab(forward.normalized(), climb)


func _grab(forward: Vector3, climb: bool) -> bool:
	var space := _player.get_world_3d().direct_space_state
	var feet := _player.global_position

	# 1. A roughly vertical static wall ahead, that we are moving into.
	var probe_from := feet + Vector3.UP * (min_ledge + 0.1)
	var wall := _ray(space, probe_from, probe_from + forward * wall_probe_distance)
	if wall.is_empty() or not (wall.collider is StaticBody3D):
		return false
	var normal: Vector3 = wall.normal
	if absf(normal.y) > 0.3:
		return false
	normal = Vector3(normal.x, 0.0, normal.z).normalized()
	if forward.dot(-normal) < 0.5:
		return false

	# 2. The ledge top, probed downward just inside the wall face.
	var face: Vector3 = wall.position
	var inside := face - normal * WALL_INSET
	var top := _ray(space,
		Vector3(inside.x, feet.y + max_ledge + 0.1, inside.z),
		Vector3(inside.x, feet.y + min_ledge, inside.z))
	if top.is_empty() or (top.normal as Vector3).angle_to(Vector3.UP) > _player.floor_max_angle:
		return false
	var ledge_y: float = top.position.y

	# 3. Room to stand on top.
	var stand := Vector3(face.x, ledge_y + 0.02, face.z) - normal * (_shape.radius + STAND_MARGIN)
	if not _fits(space, stand):
		return false

	_wall_normal = normal
	_ledge_y = ledge_y
	_stand_position = stand
	_player.velocity = Vector3.ZERO
	_player.face(atan2(-normal.x, -normal.z))

	var hang := Vector3(face.x, ledge_y - hang_depth, face.z) + normal * (_shape.radius + HANG_GAP)
	if climb:
		_start_climb(lerpf(mantle_duration, hang_climb_duration, clampf((ledge_y - feet.y) / max_ledge, 0.0, 1.0)))
	elif ledge_y - feet.y <= mantle_height or not _fits(space, hang):
		_start_climb(mantle_duration)
	else:
		_player.global_position = hang
		_player.offset_visual(feet.y - hang.y)
		state = State.HANGING
		_hang_time = 0.0
	return true


## Call every physics frame while busy.
func update(delta: float) -> void:
	match state:
		State.HANGING:
			_update_hang(delta)
		State.CLIMBING:
			_update_climb(delta)


func _update_hang(delta: float) -> void:
	_player.velocity = Vector3.ZERO
	_hang_time += delta
	var toward_wall := _player.camera_relative(_player.move_input).dot(-_wall_normal)
	if toward_wall < -0.5:
		state = State.NONE
		_cooldown = regrab_delay
		_player.velocity = _wall_normal * 1.5
		return
	var holding_in := toward_wall > 0.5 and _hang_time >= hold_to_climb_time
	if Input.is_action_just_pressed("jump") or holding_in:
		_start_climb(hang_climb_duration)


func _start_climb(duration: float) -> void:
	state = State.CLIMBING
	_climb_from = _player.global_position
	_climb_time = 0.0
	_climb_duration = duration


## Pull up beside the wall, then step onto the top.
func _update_climb(delta: float) -> void:
	_climb_time += delta
	var t := clampf(_climb_time / _climb_duration, 0.0, 1.0)
	var rise_t := smoothstep(0.0, 0.65, t)
	var over_t := smoothstep(0.45, 1.0, t)
	var flat_from := Vector3(_climb_from.x, 0.0, _climb_from.z)
	var flat_to := Vector3(_stand_position.x, 0.0, _stand_position.z)
	var flat := flat_from.lerp(flat_to, over_t)
	_player.global_position = Vector3(flat.x, lerpf(_climb_from.y, _stand_position.y, rise_t), flat.z)
	if t >= 1.0:
		state = State.NONE
		_cooldown = regrab_delay
		_player.velocity = Vector3.ZERO


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, _player.collision_mask, [_player.get_rid()])
	return space.intersect_ray(query)


## True if the body, standing with its feet at `feet`, overlaps nothing.
func _fits(space: PhysicsDirectSpaceState3D, feet: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape
	query.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (_shape.height * 0.5))
	query.collision_mask = _player.collision_mask
	query.exclude = [_player.get_rid()]
	return space.intersect_shape(query, 1).is_empty()
