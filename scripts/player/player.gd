class_name Player
extends CharacterBody3D
## Third-person character controller.
##
## Movement is camera-relative with separate acceleration and deceleration,
## jumps are defined by height and timing (not raw gravity), and the usual
## "game feel" helpers are in: coyote time, jump buffering, variable jump
## height, step climbing, body lean and landing dip. The body is a cylinder:
## a flat bottom stays supported on a step edge, where a capsule would roll off.
## Pushing rigid bodies uses a force limit based on body weight, so light
## crates fly and heavy ones resist. Ledge grabbing lives in LedgeClimber,
## strikes, kicks, grabs, guard and hits in PlayerCombat, the aura step / air dash, landing
## compression, rolls and knockdowns in PlayerMoves (both created here,
## stepped each tick). PlayerFootIK fits the feet to stairs and rocks.
## Standing still, a turn of the body (lock-on, a strike's aim) is stepped
## out by the walk cycle instead of sliding the feet round.
##
## A Hatsu can take over locomotion (take_movement): Cling crawls on walls with
## it. While it is held the technique moves the body itself, and can ask for a
## lean and a model offset (set_body_pose) so the body lies close to the
## surface. Aiming techniques turn the body with `aim_yaw`.
##
## Shared inputs read here (InputSetup's layout): the step key (tap = step,
## hold = sprint) in PlayerMoves.read_step_key, and on a pad the interact
## button, which also carries Zetsu: held ZETSU_HOLD it closes the nodes,
## with guard held it is In at once (guard + Zetsu, read by NenController).

signal jumped
signal landed(impact_speed: float)

const STEP_PROBE_CLEARANCE := 0.05
const STEP_LIFT_MARGIN := 0.01
## CharacterBody3D's default; a technique holding locomotion may lower it.
const DEFAULT_WALL_MIN_SLIDE_ANGLE := 0.2617994 # 15 degrees
## Interact held this long (s) on a pad closes the nodes (Zetsu). Longer than
## the step key's tap: a talk or pick-up press must never also Zetsu.
const ZETSU_HOLD := 0.35

@export_group("Ground")
@export var walk_speed := 1.67
@export var run_speed := 4.5
@export var sprint_speed := 7.5
@export var acceleration := 30.0
@export var deceleration := 40.0
@export var turn_sharpness := 12.0

@export_group("Air")
@export var air_acceleration := 10.0
@export var jump_height := 1.35
@export var time_to_apex := 0.38
@export var time_to_land := 0.30
## Vertical speed is multiplied by this when jump is released early.
@export_range(0.0, 1.0) var jump_cut := 0.45
@export var terminal_velocity := 45.0
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.15

@export_group("Steps")
@export var max_step_height := 0.42
@export var step_smoothing := 18.0

@export_group("Feel")
@export var max_lean_degrees := 14.0
@export var lean_sharpness := 8.0
## Metres of visual whole-model dip per m/s of landing speed. Small: the
## knees take the landing (PlayerMoves.land), the feet stay on the ground.
@export var land_dip_per_speed := 0.002
## Extra forward lean (degrees) at a full sprint.
@export var sprint_lean_degrees := 7.0

@export_group("Physics")
@export var body_mass := 75.0
## Fraction of body weight the character can push with.
@export var push_strength := 0.8

@export_group("Combat")
## How quickly the body turns to face a strike's target.
@export var strike_turn_sharpness := 30.0

@export_group("Hatsu")
## How quickly the body turns toward what a technique aims at (aim_yaw).
@export var aim_turn_sharpness := 10.0
## How quickly the model eases into the lean and offset a technique asks for.
@export var body_pose_sharpness := 10.0

## Multiplies every acceleration and turn rate. A technique that slows the
## world (Foresight) raises it so the body still answers crisply; 1 is normal.
var reflex := 1.0

@onready var camera_rig: CameraRig = $CameraRig
@onready var visual: Node3D = $Visual
@onready var lean_pivot: Node3D = $Visual/LeanPivot
@onready var animator: PlayerAnimator = $Animator
@onready var ledge: LedgeClimber = $LedgeClimber
@onready var nen: NenController = $Nen

var move_input := Vector2.ZERO
var combat: PlayerCombat
var moves: PlayerMoves
var foot_ik: PlayerFootIK

var _coyote_timer := 0.0
var _jump_buffer_timer := 0.0
var _jump_rising := false
var _was_on_floor := true
var _pre_slide_velocity := Vector3.ZERO
var _facing := 0.0
var _yaw_rate := 0.0
var _prev_planar_velocity := Vector3.ZERO
var _visual_offset_y := 0.0
## Locomotion handed to a technique (see take_movement). Invalid = walk normally.
var _movement_override := Callable()
## Forward lean (radians) and model offset a technique asks for, and the eased offset.
var _pose_lean := 0.0
var _pose_shift_target := Vector3.ZERO
var _pose_shift := Vector3.ZERO
## Yaw a technique wants the body to face this frame (NAN = none). Aiming
## techniques set it every tick; it is used once and cleared.
var aim_yaw := NAN
## Multiplayer puppet: another player's avatar (scripts/net/remote_player.gd).
## Set before the node enters the tree. A puppet reads no input and runs no
## locomotion; its RemotePlayer child writes body, pose and aura each tick.
## It joins "remote_player" and "nen_user" instead of "player".
var remote := false
## The pad's interact button as Zetsu (see the class notes).
var _context_key := PlayerMoves.TapHold.new(ZETSU_HOLD)
## Physics frames until the Zetsu press sent for the context key is let go.
var _zetsu_pulse := 0


## Jump height after aura enhancement. Timing stays fixed, so a stronger
## jump launches faster and falls harder rather than floating longer.
var effective_jump_height: float:
	get: return jump_height * nen.jump_multiplier
var jump_velocity: float:
	get: return 2.0 * effective_jump_height / time_to_apex
var rise_gravity: float:
	get: return 2.0 * effective_jump_height / (time_to_apex * time_to_apex)
var fall_gravity: float:
	get: return 2.0 * jump_height / (time_to_land * time_to_land)
var planar_velocity: Vector3:
	get: return Vector3(velocity.x, 0.0, velocity.z)


func _ready() -> void:
	if remote: # Multiplayer puppet (see `remote`).
		add_to_group("remote_player")
		add_to_group("nen_user")
	else:
		add_to_group("player")
	_facing = visual.rotation.y
	combat = PlayerCombat.new()
	combat.name = "Combat"
	add_child(combat)
	moves = PlayerMoves.new()
	moves.name = "Moves"
	add_child(moves)
	_add_foot_ik.call_deferred()


## The foot IK runs after every pose layer: added once the skeleton has its
## ProceduralPose (and the dresser its BodyShape).
func _add_foot_ik() -> void:
	var skeleton := animator.pose.get_skeleton() if animator.pose else null
	if skeleton == null:
		return
	foot_ik = PlayerFootIK.new()
	foot_ik.name = "FootIK"
	foot_ik.exclude = [get_rid()]
	foot_ik.weight_source = foot_ik_weight
	skeleton.add_child(foot_ik)


func _physics_process(delta: float) -> void:
	if remote:
		return # Multiplayer puppet: RemotePlayer drives the body.
	if delta < 1e-5:
		return # Time frozen (hit-stop, screenshots): rates below divide by delta.
	_read_input()
	if ledge.is_busy():
		combat.cancel()
		moves.cancel()
		ledge.update(delta)
		_was_on_floor = true
		_update_visual_feel(delta)
		animator.update_locomotion(0.0, true, delta)
		_update_pose()
		return
	if _movement_override.is_valid():
		combat.cancel()
		moves.cancel()
		_jump_buffer_timer -= delta
		_movement_override.call(delta)
		_was_on_floor = is_on_floor()
		_update_visual_feel(delta)
		# A full-body pose is layered on top: keep the base animation quiet.
		animator.update_locomotion(0.0, true, delta)
		_update_pose()
		return
	combat.physics_update(delta)
	# Nen effects on this body (NenEffects): stunned / fully bound / taken
	# over, it can't strike, guard or jump.
	var can_act := NenEffects.can_act_of(self)
	if not can_act:
		combat.cancel()
		combat.guarding = false
		_jump_buffer_timer = 0.0
	if can_act or moves.is_down:
		moves.update(delta)
	_tick_timers(delta)
	_apply_gravity(delta)
	if not moves.drives():
		_try_jump()
	_apply_planar_movement(delta)
	_update_facing(delta)
	_try_step_up(delta)
	_pre_slide_velocity = velocity
	move_and_slide()
	_push_rigid_bodies(delta)
	_check_landing()
	if not moves.busy():
		ledge.try_grab(delta)
	_update_visual_feel(delta)
	# The step-in of a strike is a push-off, not a walk: keep it out of the
	# gait, and so is a step, a roll or a slide on the back.
	var gait_speed := 0.0 if moves.drives() else maxf(0.0, planar_velocity.length() - combat.lunge_speed())
	# Turning on the spot steps the feet round instead of sliding them.
	if is_on_floor() and not moves.drives() and not combat.striking:
		gait_speed = maxf(gait_speed, minf(absf(_yaw_rate) * 0.32, 1.1))
	animator.update_locomotion(gait_speed, is_on_floor() or moves.busy(), delta)
	_update_pose()


func teleport(position_: Vector3, facing: float = 0.0) -> void:
	ledge.cancel()
	if combat:
		combat.cancel()
	if moves:
		moves.cancel()
	if nen and nen.hatsu:
		nen.hatsu.cancel()
	release_movement(_movement_override)
	_pose_shift = Vector3.ZERO
	_pose_shift_target = Vector3.ZERO
	_pose_lean = 0.0
	global_position = position_
	velocity = Vector3.ZERO
	_facing = facing
	visual.rotation.y = facing
	reset_physics_interpolation()
	camera_rig.snap_to_target()


## An opponent parried this player's blow (receivers call it on the strike's
## attacker, which is the Player): PlayerCombat staggers.
func on_parried(by: Node3D) -> void:
	if combat:
		combat.on_parried(by)


## Another fighter's Ren flare reached this player (PlayerCombat shoves and
## breaks the windup).
func on_ren_flare(from: Node3D, strength: float) -> void:
	if combat:
		combat.on_ren_flare(from, strength)


## Converts stick/WASD input into a world-space direction on the ground plane.
func camera_relative(input: Vector2) -> Vector3:
	return camera_rig.get_planar_basis() * Vector3(input.x, 0.0, input.y)


## Turns the body to `angle` (yaw, model faces +Z) instantly.
func face(angle: float) -> void:
	_facing = angle
	visual.rotation.y = angle


## The way the body faces, on the ground plane.
func forward() -> Vector3:
	return Vector3(sin(_facing), 0.0, cos(_facing))


## How fast the body is turning (rad/s, + = to its left).
var yaw_rate: float:
	get: return _yaw_rate


## Foot IK weight: feet on the ground and the body upright (not in the air,
## on a ledge, held by a technique, rolling or knocked down).
func foot_ik_weight() -> float:
	if not is_on_floor() or ledge.state != LedgeClimber.State.NONE:
		return 0.0
	if not remote and _movement_override.is_valid():
		return 0.0
	var pose := animator.pose
	if pose == null:
		return 0.0
	# A kicking leg is posed in the air: the ground fit lets go while it kicks.
	return (1.0 - maxf(ReactionPoses.takeover(pose.roll, pose.fall, pose.rise), pose.air_dash)) * (1.0 - (pose.ground_release() if pose.has_method(&"ground_release") else pose.kick_weight))


## Shifts the model vertically by `dy`; it eases back to the body. Hides snaps.
func offset_visual(dy: float) -> void:
	_visual_offset_y += dy


## Hands locomotion to `mover`, a `func(delta: float)` called every physics
## frame instead of walking, jumping and ledge grabbing. It moves the body itself.
func take_movement(mover: Callable) -> void:
	_movement_override = mover
	_jump_rising = false


## Takes locomotion back (only from the technique that holds it). Restores the
## grounded motion mode, the lean and the model offset.
func release_movement(mover: Callable) -> void:
	if not _movement_override.is_valid() or _movement_override != mover:
		return
	_movement_override = Callable()
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	up_direction = Vector3.UP
	wall_min_slide_angle = DEFAULT_WALL_MIN_SLIDE_ANGLE
	_pose_lean = 0.0
	_pose_shift_target = Vector3.ZERO
	_coyote_timer = 0.0


func has_movement_override() -> bool:
	return _movement_override.is_valid()


## Asks for a forward lean (radians, about the feet) and a model offset (world
## metres); both are eased in. Only used while a technique holds locomotion.
func set_body_pose(lean: float, shift: Vector3) -> void:
	_pose_lean = lean
	_pose_shift_target = shift


## True (once) if jump was pressed within the buffer window.
func consume_jump() -> bool:
	if _jump_buffer_timer <= 0.0:
		return false
	_jump_buffer_timer = 0.0
	return true


## Throws the body into the air with `launch_velocity`, as a jump: holding the
## button keeps the rise, releasing it early cuts it.
func launch(launch_velocity: Vector3) -> void:
	velocity = launch_velocity
	_jump_rising = launch_velocity.y > 0.0
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_was_on_floor = false
	jumped.emit()


## Feeds the procedural pose layer from aura and movement state.
func _update_pose() -> void:
	var aura := nen.aura
	var pose := animator.pose
	var in_ren := aura.mode == AuraState.Mode.REN
	pose.ren = clampf(aura.ren_power * 1.5, 0.0, 1.0) if in_ren else 0.0
	pose.tremble = clampf((aura.intensity - 1.6) / 1.6, 0.0, 1.0) if in_ren else 0.0
	pose.zetsu = 1.0 if aura.mode == AuraState.Mode.ZETSU and not aura.is_exhausted else 0.0
	pose.exhausted = 1.0 if aura.is_exhausted else 0.0
	pose.hang = 1.0 if ledge.state == LedgeClimber.State.HANGING else 0.0
	var grounded := is_on_floor() and not ledge.is_busy()
	var gait_speed := maxf(0.0, planar_velocity.length() - combat.lunge_speed())
	pose.stationary = clampf(1.0 - gait_speed / 1.5, 0.0, 1.0) if grounded else 0.0
	moves.apply_pose(pose, get_physics_process_delta_time())
	# Locked on while moving past: head and chest stay on the target.
	var lock_yaw := _lock_yaw()
	var look := 0.0
	if not is_nan(lock_yaw):
		look = rad_to_deg(wrapf(lock_yaw - _facing, -PI, PI))
		if absf(look) > 110.0:
			look = 0.0 # Behind: let it go rather than wring the neck.
	pose.look_yaw = lerpf(pose.look_yaw, look, 1.0 - exp(-8.0 * get_physics_process_delta_time()))
	combat.apply_pose(pose)


func _read_input() -> void:
	moves.read_step_key()
	_read_context_key()
	move_input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if Input.is_action_just_pressed("jump"):
		_jump_buffer_timer = jump_buffer_time
	if Input.is_action_just_released("jump") and _jump_rising and velocity.y > 0.0:
		velocity.y *= jump_cut
		_jump_rising = false


## On a pad with no Zetsu button of its own, interact doubles as Zetsu: a
## press still talks or picks up (every prompt reads interact on the press),
## a hold of ZETSU_HOLD closes the nodes, and with guard held the press is
## Zetsu at once so guard + it gives In.
func _read_context_key() -> void:
	if _zetsu_pulse > 0:
		_zetsu_pulse -= 1
		if _zetsu_pulse == 0:
			_send_action(&"zetsu", false)
	var pad := Settings.active_device == Settings.Device.CONTROLLER \
		and Settings.events_for(&"zetsu", Settings.Device.CONTROLLER).is_empty()
	var down := pad and Input.is_action_pressed(&"interact")
	match _context_key.update(down, Time.get_ticks_usec() / 1e6):
		PlayerMoves.TapHold.PRESS:
			if Input.is_action_pressed(&"guard") and _zetsu_free():
				_context_key.consume()
				_pulse_zetsu()
		PlayerMoves.TapHold.HOLD:
			if not _context_key.used and _zetsu_free():
				_pulse_zetsu()


## Not while the story holds the body (dialogue) or a training spot does
## (their own holds use interact). Lessons that read Zetsu themselves (the
## controller's input off) still get it: they poll the same action.
func _zetsu_free() -> bool:
	return not _movement_override.is_valid() and not ledge.is_busy()


## One Zetsu press, sent as an input event so it reads exactly like a real
## button (just-pressed for one physics frame), let go two frames later.
func _pulse_zetsu() -> void:
	if _zetsu_pulse > 0:
		return
	_send_action(&"zetsu", true)
	_zetsu_pulse = 2


func _send_action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)


func _tick_timers(delta: float) -> void:
	_coyote_timer = coyote_time if is_on_floor() else _coyote_timer - delta
	_jump_buffer_timer -= delta


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		return
	var gravity := rise_gravity if (_jump_rising and velocity.y > 0.0) else fall_gravity
	velocity.y = maxf(velocity.y - gravity * moves.gravity_scale() * delta, -terminal_velocity)
	velocity.y = moves.vertical_velocity(velocity.y)
	velocity.y = combat.vertical_velocity(velocity.y)
	if velocity.y <= 0.0:
		_jump_rising = false


func _try_jump() -> void:
	if _jump_buffer_timer <= 0.0 or _coyote_timer <= 0.0:
		return
	velocity.y = jump_velocity
	_jump_rising = true
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	jumped.emit()


func _apply_planar_movement(delta: float) -> void:
	var wish := camera_relative(move_input)
	var has_input := wish.length_squared() > 0.0001
	var top_speed := run_speed
	if Input.is_action_pressed("sprint"):
		top_speed = sprint_speed
	elif Input.is_action_pressed("walk"):
		top_speed = walk_speed
	top_speed *= nen.speed_multiplier * combat.move_speed_factor()
	# Nen effects (NenEffects): slowed or bound legs, and a puppet's steering.
	var effects := NenEffects.find(self)
	var steer := Vector3.ZERO
	if effects:
		top_speed *= effects.speed_scale()
		steer = effects.compel_velocity()

	var rate: float
	if is_on_floor():
		rate = acceleration if has_input else deceleration
	else:
		# Keep momentum in the air unless the player steers.
		rate = air_acceleration if has_input else 0.0
	rate *= reflex

	if steer != Vector3.ZERO:
		rate = maxf(rate, acceleration) # Driven even when the stick is let go.
	if moves.drives():
		var driven := moves.planar_velocity(planar_velocity, delta)
		velocity.x = driven.x
		velocity.z = driven.z
		return
	# Starting off is a push (quick), coming round past 90 degrees a plant and
	# turn (slower, so the body reads the change), stopping a few short steps.
	if is_on_floor() and has_input:
		var current := planar_velocity
		if current.length_squared() > 1.0 and current.normalized().dot(wish.normalized()) < -0.2:
			rate *= 0.55
	var planar := planar_velocity.move_toward(wish * top_speed + steer, rate * delta)
	var lunge := combat.lunge_speed()
	if lunge > 0.0:
		# Step into the strike along the facing, on top of what the stick asks.
		planar = Vector3(sin(_facing), 0.0, cos(_facing)) * lunge + wish * top_speed
	velocity.x = planar.x
	velocity.z = planar.z


## Yaw toward the locked-on target (NAN = none).
func _lock_yaw() -> float:
	var target := combat.lock_target()
	if target == null:
		return NAN
	var offset := target.global_position - global_position
	if Vector2(offset.x, offset.z).length_squared() < 0.04:
		return NAN
	return atan2(offset.x, offset.z)


func _update_facing(delta: float) -> void:
	var previous := _facing
	var turn_delta := delta * reflex
	var aim := combat.facing_override
	var hatsu_aim := aim_yaw
	aim_yaw = NAN
	var lock_yaw := _lock_yaw()
	if moves.drives():
		pass # A step, roll or fall keeps the way it was set.
	elif not is_nan(aim):
		_facing = lerp_angle(_facing, aim, 1.0 - exp(-strike_turn_sharpness * turn_delta))
	elif not is_nan(hatsu_aim):
		_facing = lerp_angle(_facing, hatsu_aim, 1.0 - exp(-aim_turn_sharpness * turn_delta))
	elif not is_nan(lock_yaw) and (move_input.length_squared() <= 0.01 or planar_velocity.length() < 0.6):
		# Locked on and standing: square up to the target (the feet step it round).
		_facing = lerp_angle(_facing, lock_yaw, 1.0 - exp(-8.0 * turn_delta))
	elif move_input.length_squared() > 0.01:
		var wish := camera_relative(move_input)
		# The model faces +Z, so its yaw is atan2(x, z).
		var target := atan2(wish.x, wish.z)
		var sharpness := turn_sharpness if is_on_floor() else turn_sharpness * 0.4
		_facing = lerp_angle(_facing, target, 1.0 - exp(-sharpness * turn_delta))
	visual.rotation.y = _facing
	_yaw_rate = wrapf(_facing - previous, -PI, PI) / delta


## Lifts the body onto a step when a short vertical wall blocks the way.
## Only the height changes here; move_and_slide carries us over the edge.
func _try_step_up(delta: float) -> void:
	var grounded := is_on_floor() or (_coyote_timer > 0.0 and not _jump_rising)
	if not grounded or max_step_height <= 0.0:
		return
	var planar := planar_velocity
	if planar.length_squared() < 0.04:
		return
	var direction := planar.normalized()
	var probe := direction * maxf(planar.length() * delta, 0.06)
	var from := global_transform

	# Probe from slightly above the feet so the floor we stand on isn't reported as the blocker.
	var blocker := KinematicCollision3D.new()
	if not test_move(from.translated(Vector3.UP * STEP_PROBE_CLEARANCE), probe, blocker):
		return
	if blocker.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
		return # A walkable slope, move_and_slide handles it.

	# Read the step's top with a ray just past its edge. (A capsule sweep would
	# catch the edge itself with its rounded bottom and report a steep normal.)
	var ahead := blocker.get_position() + direction * 0.04
	ahead.y = global_position.y
	var query := PhysicsRayQueryParameters3D.create(
		ahead + Vector3.UP * (max_step_height + 0.05), ahead + Vector3.UP * 0.01,
		collision_mask, [get_rid()])
	var top := get_world_3d().direct_space_state.intersect_ray(query)
	if top.is_empty():
		return # Nothing below step height: a wall, or it starts above us.
	if (top.normal as Vector3).angle_to(Vector3.UP) > floor_max_angle:
		return
	var rise: float = top.position.y - global_position.y
	if rise <= 0.01 or rise > max_step_height:
		return

	var lift := Vector3.UP * (rise + STEP_LIFT_MARGIN)
	if test_move(from, lift):
		return # No headroom.
	if test_move(from.translated(lift), probe):
		return # Still blocked once raised.
	global_position.y += rise + STEP_LIFT_MARGIN
	_visual_offset_y -= rise


## Pushes rigid bodies we walk into. The push is a force capped at a fraction
## of body weight, and only until the body moves as fast as we are trying to go.
func _push_rigid_bodies(delta: float) -> void:
	var max_force := push_strength * body_mass * 9.81 * nen.strength_multiplier
	var intended := camera_relative(move_input) * run_speed
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var body := hit.get_collider() as RigidBody3D
		if body == null:
			continue
		var direction := -hit.get_normal()
		direction.y = 0.0
		if direction.length_squared() < 0.0001:
			continue
		direction = direction.normalized()
		var wanted_speed := maxf(intended.dot(direction), _pre_slide_velocity.dot(direction))
		var closing_speed := wanted_speed - body.linear_velocity.dot(direction)
		if closing_speed <= 0.0:
			continue
		var impulse := minf(body.mass * closing_speed, max_force * delta)
		body.apply_impulse(direction * impulse, hit.get_position() - body.global_position)


func _check_landing() -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		var impact := maxf(-_pre_slide_velocity.y, 0.0)
		_visual_offset_y -= clampf(impact * land_dip_per_speed, 0.0, 0.18)
		# An air attack takes the landing itself (stomp shock, landing recovery).
		if combat.on_landed(impact):
			impact = minf(impact, PlayerMoves.HARD_LANDING - 0.01)
		moves.on_landed(impact)
		landed.emit(impact)
	_was_on_floor = on_floor


func _update_visual_feel(delta: float) -> void:
	_visual_offset_y = lerpf(_visual_offset_y, 0.0, 1.0 - exp(-step_smoothing * delta))
	var pose_blend := 1.0 - exp(-body_pose_sharpness * delta)
	_pose_shift = _pose_shift.lerp(_pose_shift_target, pose_blend)
	visual.position = _pose_shift + Vector3.UP * _visual_offset_y

	var planar := planar_velocity
	var accel := (planar - _prev_planar_velocity) / delta
	_prev_planar_velocity = planar
	var forward := Vector3(sin(_facing), 0.0, cos(_facing))
	var max_lean := deg_to_rad(max_lean_degrees)
	var lean_forward := 0.0
	var lean_side := 0.0
	var blend_override_lean := false
	if is_on_floor() and not moves.busy():
		lean_forward = clampf(accel.dot(forward) * 0.015, -1.0, 1.0) * max_lean
		# Lean into turns, proportional to centripetal acceleration.
		lean_side = clampf(-_yaw_rate * planar.length() * 0.02, -1.0, 1.0) * max_lean
		# Sprinting: the body stays pitched into the run, not only while speeding up.
		var sprinting := clampf((planar.length() - run_speed) / maxf(sprint_speed - run_speed, 0.1), 0.0, 1.0)
		lean_forward += deg_to_rad(sprint_lean_degrees) * sprinting
		if moves.state == PlayerMoves.State.STEP:
			lean_forward *= 0.35 # The step's own lean is in the pose.
	if _movement_override.is_valid():
		lean_forward = _pose_lean
		lean_side = 0.0
		blend_override_lean = true
	var blend := 1.0 - exp(-(body_pose_sharpness if blend_override_lean else lean_sharpness) * delta)
	lean_pivot.rotation.x = lerpf(lean_pivot.rotation.x, lean_forward, blend)
	lean_pivot.rotation.z = lerpf(lean_pivot.rotation.z, lean_side, blend)
