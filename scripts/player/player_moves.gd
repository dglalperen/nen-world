class_name PlayerMoves
extends Node
## The player's movement on top of the walk: the aura step (dodge) and the air
## dash, landing compression and the roll off a hard landing, being knocked
## down and getting up, sprint form and the lead into a turn. Created and
## stepped by Player; the pose comes out through ProceduralPose's fields
## (ReactionPoses draws them), which multiplayer snapshots carry.
##
## The step is Nen-plausible: a short burst of aura pushed into the legs. It
## costs AP, asks Ryu into both legs for its length (through PlayerCombat),
## and goes as far as the legs' aura density lets it: Ten gives a clean step,
## Ren or Ryu already in the legs a long one, Zetsu (or an empty reserve) only
## a plain physical hop with a shorter window of evasion. During the first
## part of a step the body can't be hit (i-frames). In the air it is an air
## dash, once per jump, and needs aura.
##
## A strike during a step, or just after it (DASH_STRIKE_AFTER), turns into the
## dash-in strike (PlayerCombat): the step ends there and its speed carries
## into the strike. Air attacks end on a landing recovery (land_recovery): the
## crouched three-point landing, a short window with no guard, step or strike.
##
## One key, two moves (Shift / B): a tap shorter than TAP_TIME steps (on the
## release; with no direction held it is a backstep), holding it sprints.
## A hold never steps. The `sprint` action is pressed for the player while
## the key is held, so everything that reads sprint keeps working. In the air
## there is nothing to sprint, so the press air-dashes at once. TapHold tells
## the two apart on real time, so slow motion and hit-stop don't stretch it.

signal stepped(direction: Vector3, power: float, aura: bool)
signal rolled
signal knocked_down
signal got_up

enum State { NONE, STEP, AIR_DASH, ROLL, DOWN, HARD_LAND }


## Tap versus hold on one input. Fed the input's state and the time (s) each
## frame; reports PRESS on the edge, then TAP on a release before
## `threshold`, or HOLD once it has been down that long and HOLD_END on its
## release. A press marked used (consume) reports no TAP.
class TapHold:
	enum { NONE, PRESS, TAP, HOLD, HOLD_END }
	var threshold := 0.2
	var down := false
	var holding := false
	var used := false
	var _since := 0.0

	func _init(seconds := 0.2) -> void:
		threshold = seconds

	func update(pressed: bool, now: float) -> int:
		if pressed and not down:
			down = true
			holding = false
			used = false
			_since = now
			return PRESS
		if pressed:
			if not holding and now - _since >= threshold:
				holding = true
				return HOLD
			return NONE
		if not down:
			return NONE
		down = false
		if holding:
			holding = false
			return HOLD_END
		# Released late without a HOLD seen (the game was paused meanwhile):
		# a long press is never a tap.
		if used or now - _since >= threshold:
			return NONE
		return TAP

	## The current press did its job on PRESS: no TAP on its release.
	func consume() -> void:
		used = true

	## Forget the press (the key is treated as up from now on).
	func reset() -> void:
		down = false
		holding = false
		used = false


## Aura step: duration (s), distance (m) at power 1, AP cost, cooldown.
const STEP_TIME := 0.3
const STEP_DISTANCE := 2.0
const STEP_COST := 4.0
const STEP_COOLDOWN := 0.2
## Evasion window (s from the start) with and without aura in the legs.
const IFRAMES_AURA := Vector2(0.02, 0.22)
const IFRAMES_PLAIN := Vector2(0.04, 0.13)
## Air dash: duration, distance at power 1, cost.
const AIR_DASH_TIME := 0.24
const AIR_DASH_DISTANCE := 3.2
const AIR_DASH_COST := 6.0
## Landing speed (m/s) from which a landing is hard: a roll when moving, a
## crouched three-point landing when not.
const HARD_LANDING := 12.5
const ROLL_TIME := 0.62
const HARD_LAND_TIME := 0.42
## Knockdown: falling, lying, getting up (s).
const FALL_TIME := 0.55
const DOWN_TIME := 0.85
const RISE_TIME := 0.8
## Lying this long, a jump or step press gets up at once.
const TECH_AFTER := 0.3
## Ground friction on a knockback slide (m/s per s).
const SLIDE_FRICTION := 9.0
## Fastest a knockdown slide starts (m/s), however hard the blow.
const MAX_SLIDE := 5.0
## A press is remembered this long (s) while the step can't start yet.
const BUFFER_TIME := 0.16
## A strike this soon (s) after a step ends is still a dash-in strike.
const DASH_STRIKE_AFTER := 0.18
## The step key released sooner than this (s) is a tap (a step); held longer
## it sprints.
const TAP_TIME := 0.2

var state := State.NONE
## Seconds into the current state.
var time := 0.0
## Landing compression 0..1 (a spring).
var land := 0.0
## Knockdown progress (ProceduralPose.fall / rise).
var fall := 0.0
var rise := 0.0
## Last step's power (distance multiplier) and whether aura drove it.
var step_power := 1.0
var step_aura := true
## Seconds since the last ground step ended (INF before the first).
var since_step := INF
## Length (s) of the current hard landing (HARD_LAND_TIME, or an air attack's
## landing recovery).
var _hard_land_time := HARD_LAND_TIME

var _player: Player
var _dir := Vector3.FORWARD
## Step direction relative to facing (rad; 0 forward, PI/2 left).
var _rel_angle := PI
var _peak := 0.0
var _iframes := Vector2.ZERO
var _cooldown := 0.0
var _buffer := 0.0
var _air_dash_used := false
var _land_kick := 0.0
var _dodge_w := 0.0
## How the next get-up goes: 0 plain, 1 kip-up (jump), 2 roll away (step key).
var _rise_style := 0
var _air_w := 0.0
var _sprint_w := 0.0
var _turn_w := 0.0
var _down_for := 0.0
var _dust_left := 0.0
var _slide := Vector3.ZERO
var _thudded := false
## Invulnerable until this game time (s) besides the step (getting up).
var _guarded_until := 0.0
var _clock := 0.0
## The step / sprint key (`dodge`): tap steps, hold sprints.
var step_key := TapHold.new(TAP_TIME)
## True while this node holds the `sprint` action down for the step key.
var sprint_held := false
## This frame's step request from the key (a tap, or a press in the air),
## set by read_step_key before update reads it.
var _key_step := false
## This frame's step-key press (getting up off the ground).
var _key_press := false


func _ready() -> void:
	_player = get_parent() as Player


## True while locomotion belongs to a move (no walking, jumping, turning).
func drives() -> bool:
	return state != State.NONE


## True while the body can't be hit (the step's evasion window, lying down,
## getting up).
func invulnerable() -> bool:
	match state:
		State.STEP, State.AIR_DASH:
			return time >= _iframes.x and time <= _iframes.y
		State.DOWN:
			return fall >= 0.6
	return _clock < _guarded_until


## True while the hands can't fight (rolling, down, a hard landing).
func busy() -> bool:
	return state == State.ROLL or state == State.DOWN or state == State.HARD_LAND


var is_down: bool:
	get: return state == State.DOWN


## Gravity multiplier this frame (an air dash floats).
func gravity_scale() -> float:
	return 0.12 if state == State.AIR_DASH else 1.0


## Called by Player each physics frame, before gravity and walking.
func update(delta: float) -> void:
	_clock += delta
	time += delta
	if state != State.STEP:
		since_step += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	_buffer = maxf(0.0, _buffer - delta)
	if _player.is_on_floor():
		_air_dash_used = false
	_read_input()
	match state:
		State.STEP:
			if time >= STEP_TIME:
				_end()
		State.AIR_DASH:
			if time >= AIR_DASH_TIME:
				_end()
		State.ROLL:
			if time >= ROLL_TIME:
				_end()
		State.HARD_LAND:
			if time >= _hard_land_time:
				_end()
		State.DOWN:
			_step_down(delta)
	if _buffer > 0.0 and state == State.NONE and _cooldown <= 0.0 and _player.combat.can_dodge():
		_buffer = 0.0
		_start_step()
	_update_land(delta)


## Planar velocity while a move drives the body.
func planar_velocity(current: Vector3, delta: float) -> Vector3:
	match state:
		State.STEP:
			var u := clampf(time / STEP_TIME, 0.0, 1.0)
			return _dir * _peak * pow(1.0 - u, 1.6)
		State.AIR_DASH:
			var u := clampf(time / AIR_DASH_TIME, 0.0, 1.0)
			return _dir * lerpf(_peak, _peak * 0.45, u * u)
		State.ROLL:
			var forward := _player.forward()
			var speed := maxf(current.dot(forward), 3.0)
			return forward * move_toward(speed, 3.2, delta * 6.0)
		State.HARD_LAND:
			return current.move_toward(Vector3.ZERO, delta * 30.0)
		State.DOWN:
			_slide = _slide.move_toward(Vector3.ZERO, delta * SLIDE_FRICTION * (2.0 if fall >= 1.0 else 1.0))
			return _slide
	return current


## Vertical velocity override (an air dash holds its height).
func vertical_velocity(current: float) -> float:
	if state == State.AIR_DASH:
		return maxf(current, -0.5) if time < AIR_DASH_TIME * 0.7 else current
	return current


## The player landed at `impact` m/s.
func on_landed(impact: float) -> void:
	var amount := clampf((impact - 1.5) / 11.0, 0.0, 1.0)
	_land_kick = maxf(_land_kick, amount)
	if state == State.AIR_DASH:
		_end()
	if state != State.NONE or impact < HARD_LANDING:
		return
	var planar := _player.planar_velocity
	var forward := _player.forward()
	FeelFx.dust(_player.get_tree().current_scene, _player.global_position, planar, clampf(impact / 18.0, 0.4, 1.0))
	_player.camera_rig.add_trauma(clampf((impact - 10.0) / 20.0, 0.1, 0.35))
	if planar.length() > 2.5 and planar.normalized().dot(forward) > 0.2:
		_enter(State.ROLL)
		_player.combat.cancel()
		rolled.emit()
	else:
		_enter(State.HARD_LAND)
		_hard_land_time = HARD_LAND_TIME
		_land_kick = 1.0


## True while a strike now would be the dash-in strike: mid-step (ground) or
## just out of one.
func dash_ready() -> bool:
	return state == State.STEP or since_step <= DASH_STRIKE_AFTER


## Ends a ground step now (a dash-in strike takes the body over); returns the
## step's speed at that moment (m/s) for the strike to carry.
func end_step() -> float:
	var speed := 0.0
	if state == State.STEP:
		var u := clampf(time / STEP_TIME, 0.0, 1.0)
		speed = _peak * pow(1.0 - u, 1.6)
		_end()
	since_step = INF
	return speed


## The crouched landing after an air attack: `seconds` with no guard, step or
## strike (busy), the knees taking it. Punishable on purpose.
func land_recovery(seconds: float) -> void:
	if state == State.DOWN:
		return
	_enter(State.HARD_LAND)
	_hard_land_time = seconds
	_land_kick = 1.0


## Floors the body: it falls away from the blow along `push` (m/s) and slides.
func knock_down(push: Vector3) -> void:
	if state == State.DOWN:
		_slide += Vector3(push.x, 0.0, push.z) * 0.5
		return
	var flat := Vector3(push.x, 0.0, push.z).limit_length(MAX_SLIDE)
	if flat.length_squared() > 0.01:
		# Fall away from the blow: face where it came from.
		_player.face(atan2(-flat.x, -flat.z))
	_slide = flat
	_enter(State.DOWN)
	fall = 0.0
	rise = 0.0
	_rise_style = 0
	_down_for = 0.0
	_thudded = false
	_dust_left = 0.0
	_player.combat.cancel()
	knocked_down.emit()


## Feeds the pose layers. Called from Player._update_pose (local player only).
func apply_pose(pose: ProceduralPose, delta: float) -> void:
	var stepping := state == State.STEP
	_dodge_w = lerpf(_dodge_w, 1.0 if stepping else 0.0, 1.0 - exp(-(28.0 if stepping else 10.0) * delta))
	_air_w = lerpf(_air_w, 1.0 if state == State.AIR_DASH else 0.0, 1.0 - exp(-18.0 * delta))
	var sprinting := Input.is_action_pressed("sprint") and _player.is_on_floor() \
		and _player.planar_velocity.length() > _player.run_speed * 1.1 and state == State.NONE
	_sprint_w = lerpf(_sprint_w, 1.0 if sprinting else 0.0, 1.0 - exp(-5.0 * delta))
	var turning := clampf(_player.yaw_rate / 7.0, -1.0, 1.0) if state == State.NONE else 0.0
	_turn_w = lerpf(_turn_w, turning, 1.0 - exp(-8.0 * delta))
	pose.land = land
	pose.dodge = _dodge_w
	pose.dodge_dir = fposmod(_rel_angle / TAU, 1.0)
	pose.air_dash = _air_w
	pose.roll = clampf(time / ROLL_TIME, 0.0, 1.0) if state == State.ROLL else 0.0
	pose.fall = fall
	pose.rise = rise
	if "rise_style" in pose:
		pose.rise_style = _rise_style
	pose.sprint = _sprint_w
	pose.turn = _turn_w


## Reads the step / sprint key; Player calls it first every physics frame
## (whatever drives the body), so a held sprint is always let go.
## `now` is real time in seconds (tests pass their own clock).
func read_step_key(now := -1.0) -> void:
	if now < 0.0:
		now = Time.get_ticks_usec() / 1e6
	_key_step = false
	_key_press = false
	var down := Input.is_action_pressed("dodge") or Input.is_action_just_pressed("dodge")
	match step_key.update(down, now):
		TapHold.PRESS:
			_key_press = true
			if state == State.DOWN:
				step_key.consume() # Getting up; the release is no step.
			elif not _player.is_on_floor() and not _player.ledge.is_busy():
				_key_step = true # The air dash, at once.
				step_key.consume()
		TapHold.TAP:
			_key_step = true
		TapHold.HOLD:
			_set_sprint(true)
		TapHold.HOLD_END:
			_set_sprint(false)


## Presses or lets go of `sprint` for the held step key.
func _set_sprint(on: bool) -> void:
	if on == sprint_held:
		return
	sprint_held = on
	if on:
		Input.action_press(&"sprint")
	else:
		Input.action_release(&"sprint")


func _exit_tree() -> void:
	_set_sprint(false)


func _read_input() -> void:
	var guard_jump := Input.is_action_pressed("guard") and Input.is_action_just_pressed("jump")
	var pressed := _key_step or guard_jump
	if guard_jump:
		_player.consume_jump()
	if state == State.DOWN:
		# Getting up early: a press once lying.
		if (_key_press or guard_jump or Input.is_action_just_pressed("jump")) and fall >= 1.0 and _down_for >= TECH_AFTER and rise <= 0.0:
			_down_for = DOWN_TIME
			# Jump kips up, the step key rolls away (ProceduralPose.rise_style).
			_rise_style = 2 if _key_press or guard_jump else 1
		return
	if pressed:
		_buffer = BUFFER_TIME


func _start_step() -> void:
	var nen := _player.nen
	var wish := _player.camera_relative(_player.move_input)
	var locked := _player.combat.lock_target() != null
	var in_air := not _player.is_on_floor()
	var forward := _player.forward()
	if wish.length_squared() < 0.01:
		wish = -forward # No direction: a backstep.
	wish = wish.normalized()
	if not locked and not in_air and wish.dot(forward) > -0.2:
		# Free (not locked on): dash where the stick points, turning to it.
		_player.face(atan2(wish.x, wish.z))
		forward = wish
	_dir = wish
	_rel_angle = wrapf(atan2(wish.x, wish.z) - atan2(forward.x, forward.z), -PI, PI)
	var aura := nen.aura
	var can_aura := not aura.is_exhausted and nen.techniques_available \
		and aura.mode != AuraState.Mode.ZETSU and aura.reserve >= (AIR_DASH_COST if in_air else STEP_COST)
	if in_air and (_air_dash_used or not can_aura):
		return
	# Power from the aura already in the legs (Ten = 1, Ren or Ryu more).
	var legs := (nen.density(AuraFlow.Region.LEFT_LEG) + nen.density(AuraFlow.Region.RIGHT_LEG)) * 0.5
	step_aura = can_aura
	step_power = clampf(0.6 + 0.4 * legs, 0.85, 1.55) if can_aura else 0.6
	if can_aura:
		aura.spend(AIR_DASH_COST if in_air else STEP_COST)
	_player.combat.cancel()
	if in_air:
		_air_dash_used = true
		_enter(State.AIR_DASH)
		_peak = AIR_DASH_DISTANCE * step_power / (AIR_DASH_TIME * 0.82)
		_iframes = IFRAMES_AURA * 0.6
		_player.velocity.y = maxf(_player.velocity.y, 0.8)
	else:
		_enter(State.STEP)
		# Distance = peak * T / 2.6 for the (1 - u)^1.6 profile.
		_peak = STEP_DISTANCE * step_power * 2.6 / STEP_TIME
		_iframes = IFRAMES_AURA if can_aura else IFRAMES_PLAIN
	_cooldown = STEP_COOLDOWN + (STEP_TIME if not in_air else AIR_DASH_TIME)
	if can_aura:
		FeelFx.step_burst(_player.get_tree().current_scene, _player.global_position + Vector3.UP * 0.3, _dir, step_power)
	stepped.emit(_dir, step_power, can_aura)


func _step_down(delta: float) -> void:
	if fall < 1.0:
		fall = minf(1.0, time / FALL_TIME)
		if fall >= 0.72 and not _thudded:
			_thudded = true
			FeelFx.dust(_player.get_tree().current_scene, _player.global_position - _player.forward() * 0.6, _slide, 1.0)
			_player.camera_rig.add_trauma(0.25)
	elif rise <= 0.0:
		_down_for += delta
		if _down_for >= DOWN_TIME:
			rise = 0.001
			_guarded_until = _clock + RISE_TIME + 0.25
	else:
		rise = minf(1.0, rise + delta / RISE_TIME)
		if rise >= 1.0:
			fall = 0.0
			rise = 0.0
			_end()
			got_up.emit()
			return
	# Dust trailing a fast slide.
	_dust_left -= delta
	if _slide.length() > 2.0 and _dust_left <= 0.0 and fall > 0.4:
		_dust_left = 0.08
		FeelFx.dust(_player.get_tree().current_scene, _player.global_position, _slide, clampf(_slide.length() / 8.0, 0.2, 0.6))


func _update_land(delta: float) -> void:
	var hold := state == State.HARD_LAND and time < _hard_land_time * 0.55
	land = lerpf(land, _land_kick, 1.0 - exp(-38.0 * delta))
	if not hold:
		_land_kick = move_toward(_land_kick, 0.0, delta / 0.3)


func _enter(next: State) -> void:
	state = next
	time = 0.0


func _end() -> void:
	if state == State.STEP:
		since_step = 0.0
	state = State.NONE
	time = 0.0


## Drops whatever move is running (teleport, ledge grab).
func cancel() -> void:
	_end()
	# The rise's grace window runs on _clock, which only advances in update():
	# a cancelled move (story lock, ledge, override) must not leave it open, or
	# a held player stays untouchable for as long as the hold lasts.
	_guarded_until = 0.0
	fall = 0.0
	rise = 0.0
	_slide = Vector3.ZERO
	_buffer = 0.0
	_key_step = false
	land = 0.0
	_land_kick = 0.0
