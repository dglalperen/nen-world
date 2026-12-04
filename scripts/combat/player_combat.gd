class_name PlayerCombat
extends Node
## The player's fighting: strikes on `attack` (jab/cross string, Ko when the
## fist is charged), a held guard, hit detection at the fist, hit feel
## (hit-stop, camera trauma, impact effect) and the player's own health, so
## incoming strikes are ready to resolve against the player's aura.
##
## Created and stepped by Player (physics_update), which also reads the
## movement modifiers and feeds the pose from here.
##
## Ryu follows the fists: a strike pulls aura into the striking arm during its
## windup and extension, so a patient, well-timed punch lands reinforced and a
## spammed one lands thinner. The guard pulls it into the lead forearm.
##
## Lights and heavies: `attack` strings jab, cross and lead hook; `heavy_attack`
## (or guard + strike with empty hands) throws a planted power straight, or an
## uppercut to finish a string. Heavies wind up longer and floor a body they
## land on cleanly. A strike can be cancelled into a step (PlayerMoves) in its
## windup or its recovery, and into the guard once it has landed; presses made
## mid-strike are buffered.
##
## Lock-on (`lock_on`, LockOn): strikes turn to and aim at the locked target,
## the step goes around it, the camera frames both. Without one, a target in
## front still pulls the strike. Either way the fist aims at the target's head
## or body (camera pitch picks which) from the striker's own shoulder height,
## so short and tall builds both connect.
##
## Taking blows: a flinch by region (head snaps, body folds, legs buckle), a
## stagger on a hard clean hit, a knockdown on a heavy one (PlayerMoves), a
## shove, and a guard that visibly absorbs: white aura splashing off the
## forearms, denser the more Ryu they hold. A step's evasion window lets
## blows pass through.
##
## Held objects (HeldObjectHands): with a stave in hand the strikes are
## swings, swept along the stave (its reach) instead of at the fist, at the
## object's density (DamageModel.object_density: hardness, plus Shu's coat
## carrying the arm's aura). A bare stave snaps on a real blow; a coated one
## holds. Guard + strike (or throw) throws what is in hand.
##
## Kicks (`kick`; guard + kick for the axe kick) sweep the kicking leg's
## shin and foot instead of the fist, and pull Ryu into that leg, so leg
## density decides kick damage exactly as arm density decides a punch.
## Strike + kick together grabs (StrikeSequencer): unblockable, slow to start,
## and a hold that connects turns into a lift and throw (`throw` move) that
## launches the target with the move's knockback. In the air a strike is the
## air strike, a kick or heavy the stomp, which drives the body down and ends
## on a punishable landing (PlayerMoves.land_recovery). Out of an aura step
## any strike is the dash-in strike, carrying the step's speed.
##
## Defence is a skill (GuardState): a guard raised just before a blow parries
## it (white flash, a short hit-stop, the attacker's on_parried) and opens a
## COUNTER_WINDOW in which the next blow lands as a counter (more damage, a
## sure stagger, "COUNTER"). Blocked blows wear the guard by the move's
## guard_wear, less with Ryu in the forearms; a guard worn through breaks and
## leaves the player reeling. A heavy or kick that misses earns extra
## recovery (StrikeMove.whiff_recover) that can't be cancelled, so it can be
## punished. Being grabbed: pressing guard or strike as the hands land, or
## within Grapple.BREAK_WINDOW, breaks free.

signal struck(target: Object, result: DamageModel.Result)
signal hurt(result: DamageModel.Result)
signal strike_started(move: StrikeMove)
## The player parried `attacker`'s blow (sounds, camera, tips).
signal parried(attacker: Node3D)
## The player's guard was worn through.
signal guard_broken()
## A blow inside the counter window landed on `target`.
signal counter_landed(target: Object)
## A grab held `target`; the throw follows.
signal grabbed(target: Object)

const R := AuraFlow.Region
## Ryu share pulled into the lead forearm while guarding.
const GUARD_RYU := 0.5
const GUARD_REGION := AuraFlow.Region.LEFT_ARM
const GUARD_REAR_REGION := AuraFlow.Region.RIGHT_ARM
## Engine time scale during hit-stop.
const HIT_STOP_SCALE := 0.04
## Key of the hit-stop request in TimeScaleCoordinator.
const HIT_STOP_KEY := &"hit_stop"
## After a parry, a blow within this many seconds is a counter.
const COUNTER_WINDOW := 0.6
## A counter's damage multiplier, and the stagger it always causes (s).
const COUNTER_DAMAGE := 1.5
const COUNTER_STAGGER := 0.45
## Freeze (real s) on a parry: short, sharp.
const PARRY_HIT_STOP := 0.1
## Stagger (s) when an opponent parries the player, and when the guard breaks.
const PARRIED_STAGGER := 0.55
const BREAK_STAGGER := 0.8
## Stomp: the plunge (m/s), the landing's reach (m) and share of the damage,
## and the crouched recovery after it (s); an air strike's landing recovery.
const STOMP_SPEED := 15.0
const STOMP_SHOCK_RADIUS := 1.4
const STOMP_SHOCK_SHARE := 0.7
const STOMP_RECOVERY := 0.5
const AIR_LAND_RECOVERY := 0.2
## Kick contact sphere (m) at the shin and foot; the grabbing hands.
const FOOT_RADIUS := 0.13
const HANDS_RADIUS := 0.22
## A throw only lands on a held target still this close (m).
const THROW_RANGE := 2.4
## A dash-in strike carries at least this speed (m/s), even from the tail
## of a step, so it always closes in.
const DASH_MIN_CARRY := 7.0

## Multiplayer hooks (set by scripts/net/, unset offline).
## A strike on a remote player's puppet (Player.remote) goes to its owner's
## machine instead: `func(puppet: Player, strike: Strike) -> DamageModel.Result`
## returns the expected result for the attacker's feedback (no side effects).
static var remote_strike_hook: Callable
## A blow on a loose prop that another machine simulates:
## `func(rigid: RigidBody3D, impulse: Vector3, point: Vector3) -> bool`
## returns true if it took the push over.
static var prop_push_hook: Callable
## The player parried a blow from `attacker` (a remote player's puppet):
## `func(attacker: Node3D)` tells that player's machine (NetPvp).
static var remote_parry_hook: Callable
## The player broke out of a grab by `grabber`: `func(grabber: Object)`.
static var remote_grab_break_hook: Callable

@export_group("Hits")
## Radius (m) of the fist's hit sphere.
@export var fist_radius := 0.15
## Max spacing (m) between sweep samples, so a fast fist can't tunnel.
@export var sweep_step := 0.08
@export_group("Aim")
## Targets within this range and cone pull the strike toward them.
@export var assist_range := 2.4
@export var assist_angle_degrees := 70.0
## Fist height (cm from the shoulder) at camera pitch -10° and -40°.
@export var aim_high := 6.0
@export var aim_low := -24.0
@export_group("Movement")
@export var strike_speed_factor := 0.3
@export var recover_speed_factor := 0.6
@export var guard_speed_factor := 0.5
@export var ko_speed_factor := 0.4
@export var en_speed_factor := 0.7
## Seconds the hands stay up after a strike before relaxing (cut short by
## running, sprinting, jumping, a roll or a fall).
@export var ready_hold := 0.85
@export_group("Reactions")
## A clean hit at least this hard staggers (no strikes, slow feet) for a moment.
@export var stagger_damage := 8.0
## A clean hit this hard floors the body whatever threw it.
@export var knockdown_damage := 22.0
@export_group("Health")
@export var max_health := 100.0
@export var health_regen := 4.0
@export var regen_delay := 3.0

var seq := StrikeSequencer.new()
var guarding := false
## Parry window, wear and break of the player's guard.
var guard := GuardState.new()
## Being grabbed (break-out window).
var grapple := Grapple.new()
## Loose props in hand (pick up, swing, throw) and Shu over them.
var hands: HeldObjectHands
var health := 100.0
## Charge spent by the current Ko strike (0 when none).
var ko_spent := 0.0
## The last blow this player landed on something (tests, logs).
var last_strike: Strike

var _player: Player
var _nen: NenController
var _skeleton: Skeleton3D
var _pose: ProceduralPose
var _fist_valid := false
## Previous sweep samples along a held object.
var _prev_points := PackedVector3Array()
var _hit_ids := {}
var _aim_yaw := NAN
var _aim_height := 4.0
var _ko_charge_at_start := 0.0
var _ko_resolved := true
var _ryu_owned := false
## The Ryu split last sent to AuraFlow, so it is only re-sent when it changes.
var _ryu_request := {}
var _ready_timer := 0.0
var _regen_wait := 0.0
var _suppress_until_msec := 0
var _hit_stop_until_msec := 0
var lock := LockOn.new()
## Set on the strike that started this frame when a target was assisted:
## distance (m) to it, for the step-in.
var _target_distance := -1.0
var _stagger_left := 0.0
## Flinch springs (deg): pitch (+ back), roll (+ to the right), yaw; head snap.
var _flinch := Vector3.ZERO
var _flinch_vel := Vector3.ZERO
var _head_snap := 0.0
var _head_snap_vel := 0.0
## Game-time clock (s) for the guard and counter windows: slow motion slows them.
var _clock := 0.0
var _counter_until := -INF
## The current move touched something (no whiff recovery then).
var _landed := false
var _whiff_checked := false
## Speed (m/s) carried from the aura step into a dash-in strike.
var _carry_speed := 0.0
## What a connected grab holds, for its throw.
var _grab_target: Node = null
var _throw_done := false
## Seconds left of reeling (broken guard, parried): the open-arms pose.
var _reel_left := 0.0
## Clock of the last strike / kick press, for the grab chord.
var _attack_at := -INF
var _kick_at := -INF
## Has the FeelFx parry/shatter API (agent B), checked once.
static var _fx_checked := false
static var _fx_parry := false
static var _fx_shatter := false


func _ready() -> void:
	_player = get_parent() as Player
	_nen = _player.nen
	health = max_health
	process_mode = Node.PROCESS_MODE_ALWAYS
	hands = HeldObjectHands.new()
	hands.name = "Hands"
	add_child(hands)
	if not _player.remote:
		CombatTips.create.call_deferred(_player)
		GuardMeter.create.call_deferred(_player, self)


## Clicks that only capture the mouse must not throw a punch. Joypad and
## programmatic presses (autotests) have no mouse event, so they always count.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed() and event.is_action("attack"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_suppress_until_msec = Time.get_ticks_msec() + 150


func _process(_delta: float) -> void:
	if _hit_stop_until_msec > 0 and Time.get_ticks_msec() >= _hit_stop_until_msec:
		_hit_stop_until_msec = 0
		TimeScaleCoordinator.release(HIT_STOP_KEY)


func _exit_tree() -> void:
	if _hit_stop_until_msec > 0:
		_hit_stop_until_msec = 0
		TimeScaleCoordinator.release(HIT_STOP_KEY)


func physics_update(delta: float) -> void:
	if _skeleton == null:
		_cache_skeleton()
	_clock += delta
	hands.physics_update(delta)
	_step_flinch(delta)
	_stagger_left = maxf(0.0, _stagger_left - delta)
	_reel_left = maxf(0.0, _reel_left - delta)
	if Input.is_action_just_pressed("lock_on"):
		var was := lock.target
		lock.toggle(_player)
		if lock.target == null and was == null:
			_player.camera_rig.nudge_no_target()
	lock.update(_player)
	var moves := _player.moves
	var down := moves != null and moves.busy()
	_read_presses(down)
	# Held by a grab: a press inside the window gets free.
	var holder := grapple.held_by
	if grapple.try_break(_clock, Input.is_action_just_pressed("guard") or Input.is_action_just_pressed("attack")):
		_on_broke_free(holder)
	var want_guard := Input.is_action_pressed("guard") and not hands.throwing and not down
	guarding = want_guard and not guard.is_broken(_clock) and _stagger_left <= 0.0
	# Raising the guard cuts a strike's recovery short once it has landed; a
	# missed heavy or kick has to recover in full.
	if guarding and striking and seq.time > seq.current.active_end and not seq.has_buffered() and not seq.in_whiff_recovery():
		seq.cancel()
	guard.set_guarding(guarding and not striking, _clock)
	guard.step(delta, _clock)
	# Staggered or on the floor: a press waits (buffered), nothing starts.
	var started: StrikeMove = null
	if not ((_stagger_left > 0.0 or down) and seq.current == null):
		var air := not _player.is_on_floor() and _player.ledge.state == LedgeClimber.State.NONE
		var dash := moves != null and moves.dash_ready() and _player.is_on_floor()
		started = seq.step(delta, _nen.flow.ko_charge, air, dash, _pushing_forward())
	if started:
		_begin(started)
		strike_started.emit(started)
	if seq.current:
		_update_strike(delta)
		_ready_timer = ready_hold
	else:
		# Hands come down sooner once the body is on the move.
		var speed := _player.planar_velocity.length()
		var relax := 1.0 + 2.5 * clampf((speed - 1.0) / 2.5, 0.0, 1.0)
		if Input.is_action_pressed("sprint") or not _player.is_on_floor():
			relax = 8.0
		_ready_timer = maxf(0.0, _ready_timer - delta * relax)
		_fist_valid = false
	_update_ryu()

	_regen_wait = maxf(0.0, _regen_wait - delta)
	if _regen_wait <= 0.0:
		health = minf(max_health, health + health_regen * delta)


## Strike, heavy, kick and the strike + kick grab chord (either order, within
## StrikeSequencer.GRAB_CHORD) go to the sequencer.
func _read_presses(down: bool) -> void:
	var attack := Input.is_action_just_pressed("attack") and Time.get_ticks_msec() > _suppress_until_msec and not hands.takes_attack()
	var heavy := Input.is_action_just_pressed("heavy_attack") or (attack and Input.is_action_pressed("guard") and not hands.holding)
	var kick := Input.is_action_just_pressed("kick")
	var grab := Input.is_action_just_pressed("grab") and not hands.holding
	if down:
		return
	if attack:
		_attack_at = _clock
	if kick:
		_kick_at = _clock
	var chord := not hands.holding and absf(_attack_at - _kick_at) <= StrikeSequencer.GRAB_CHORD and (attack or kick)
	if grab or chord:
		_attack_at = -INF
		_kick_at = -INF
		seq.press_grab()
	elif kick:
		seq.press_kick(Input.is_action_pressed("guard"))
	elif attack or heavy:
		seq.press(heavy)


## The stick pushes toward the target (or straight ahead): a kick from
## neutral steps in as a roundhouse.
func _pushing_forward() -> bool:
	if _player.move_input.length() < 0.5:
		return false
	var wish := _player.camera_relative(_player.move_input).normalized()
	var ahead := _player.forward()
	if lock.target:
		var to := lock.target.global_position - _player.global_position
		to.y = 0.0
		if to.length_squared() > 0.01:
			ahead = to.normalized()
	return wish.dot(ahead) > 0.6


## The locked-on target (null = none).
func lock_target() -> Node3D:
	return lock.target


## Locked onto someone close, standing or walking: the hands stay up.
func _squared_up() -> bool:
	if lock.target == null or not _player.is_on_floor():
		return false
	if _player.planar_velocity.length() > 3.0 or Input.is_action_pressed("sprint"):
		return false
	return _player.global_position.distance_to(lock.target.global_position) < 6.0


## True when a step may start now: not mid-blow (the windup and the recovery
## can be cancelled; the extension can't), not staggered.
func can_dodge() -> bool:
	if _stagger_left > 0.0:
		return false
	if not striking:
		return true
	if seq.in_whiff_recovery():
		return false # A missed heavy or kick is punishable: no stepping out.
	if seq.current.kind == StrikeMove.Kind.THROW or seq.current.kind == StrikeMove.Kind.STOMP:
		return false
	return seq.time < seq.current.active_start * 0.8 or seq.time > seq.current.active_end


## Drops any strike in progress (ledge grab, teleport).
func cancel() -> void:
	if seq.current and seq.current.kind == StrikeMove.Kind.KO and not _ko_resolved:
		_resolve_ko_miss()
	seq.cancel()
	_fist_valid = false
	_grab_target = null
	_carry_speed = 0.0
	_release_ryu()


var striking: bool:
	get: return seq.current != null


## Yaw the body should turn to (NAN = free).
var facing_override: float:
	get: return _aim_yaw if striking and seq.time < seq.current.recover_start else NAN


## Multiplier on top speed from what the fighter is doing.
func move_speed_factor() -> float:
	var f := 1.0
	if striking:
		f = strike_speed_factor if seq.time < seq.current.recover_start else recover_speed_factor
	elif guarding:
		f = guard_speed_factor
	if _stagger_left > 0.0:
		f *= 0.3
	if striking and seq.current.kind == StrikeMove.Kind.THROW:
		f = 0.0 # Planted under the lift.
	var ko := clampf(_nen.flow.ko_charge * 3.0, 0.0, 1.0)
	f *= lerpf(1.0, ko_speed_factor, ko)
	if _nen.flow.en_held:
		f *= en_speed_factor
	return f


## Forward step-in speed (m/s) right now: a bell over the late windup and the extension.
func lunge_speed() -> float:
	if not striking or not _player.is_on_floor():
		return 0.0
	var m := seq.current
	var carry := 0.0
	if m.kind == StrikeMove.Kind.DASH and _carry_speed > 0.0:
		# The step's speed runs on into the strike and dies off through it,
		# short of the target rather than through it.
		var v := clampf(seq.time / (m.windup + m.extend + m.hold + 0.08), 0.0, 1.0)
		var room := 1.0 if _target_distance < 0.0 else clampf((_target_distance - 0.6) / 1.2, 0.2, 1.0)
		carry = maxf(_carry_speed, DASH_MIN_CARRY) * room * pow(1.0 - v, 1.2)
	var u := (seq.time - m.windup * 0.6) / (m.windup * 0.4 + m.extend)
	if u <= 0.0 or u >= 1.0:
		return carry
	# With a target, step in as far as it takes: closer in, further out.
	var reach := 1.0
	if _target_distance > 0.0:
		reach = clampf((_target_distance - 0.6 - m.reach) / 0.45, 0.35, 1.7)
	return maxf(carry, m.lunge_speed * reach * sin(u * PI))


## Pushes the fighting and technique state into the procedural pose.
func apply_pose(pose: ProceduralPose) -> void:
	var flow := _nen.flow
	var moves := _player.moves
	pose.guard = 1.0 if guarding and not striking else 0.0
	pose.fight = 1.0 if striking or _ready_timer > 0.0 or _stagger_left > 0.0 or _squared_up() else 0.0
	pose.reel = 1.0 if _reel_left > 0.0 else 0.0
	if moves and moves.state == PlayerMoves.State.STEP:
		pose.fight = 1.0 # Hands up through a step.
	pose.flinch = _flinch
	pose.head_snap = _head_snap
	var ko_live := flow.ko_charge > 0.02 and not (striking and seq.current.kind == StrikeMove.Kind.KO)
	pose.ko = 1.0 if ko_live else 0.0
	pose.ko_charge = flow.ko_charge if ko_live else _ko_charge_at_start
	pose.en = 1.0 if (flow.en_held or flow.en_radius > 0.3) and not striking and not guarding else 0.0
	pose.en_open = clampf(flow.en_radius / flow.stats.en_max_radius, 0.0, 1.0)
	pose.gyo = flow.gyo_strength
	pose.strike_move = seq.current
	pose.strike_time = seq.pose_time()
	pose.strike_aim = _aim_height
	# Ken: a steady, grounded version of the Ren stance (fists at the hips),
	# without Ren's strain tremble until the endurance starts to give.
	if hands.throwing:
		pose.guard = 0.0
		pose.fight = 0.0
	if _nen.ken_active:
		pose.ren = 0.72
		pose.tremble = 0.85 * smoothstep(0.6, 1.0, _nen.aura.ken_fatigue)
	if moves and (moves.busy() or moves.state == PlayerMoves.State.AIR_DASH):
		pose.guard = 0.0
		pose.fight = 0.0


## Resolves a strike landing on the player. The region comes from where it
## hit; a guard facing the blow catches head and body shots on the lead
## forearm (and checks kicks to the legs). The guard decides first
## (GuardState): parried, blocked (worn), broken or not met at all. While Ko
## is charging the rest of the body is nearly bare, so this hurts far more
## then (DamageModel on the live AuraFlow densities). Every result carries its
## GuardState.Outcome.
func receive_strike(strike: Strike) -> DamageModel.Result:
	if _player.remote and remote_strike_hook.is_valid(): # Multiplayer (see remote_strike_hook).
		var expected: DamageModel.Result = remote_strike_hook.call(_player, strike)
		if expected:
			_react(strike, expected) # The puppet flinches on the attacker's screen.
		return expected
	var moves := _player.moves
	if moves and moves.invulnerable():
		# Stepped through it: nothing lands. A zero result, marked as evaded.
		var evaded := _nothing(strike)
		evaded.set_meta(&"evaded", true)
		hurt.emit(evaded)
		return evaded
	var is_grab := strike.kind == &"grab"
	var is_throw := is_grab and strike.move != null and strike.move.kind == StrikeMove.Kind.THROW
	if is_throw and grapple.refuses_throw(strike.attacker, _clock):
		var refused := _nothing(strike)
		refused.set_meta(&"grab_break", true)
		return refused
	if is_grab and not is_throw:
		# The hands land: already acting (guard or strike held) gets free.
		var pressing := Input.is_action_pressed("guard") or Input.is_action_pressed("attack") or striking
		if grapple.on_grabbed(strike.attacker, _clock, pressing):
			var broke := _nothing(strike)
			broke.set_meta(&"grab_break", true)
			_on_broke_free(strike.attacker)
			hurt.emit(broke)
			return broke
		cancel()
		_stagger_left = maxf(_stagger_left, Grapple.BREAK_WINDOW + 0.35)
	if is_throw:
		grapple.release()
	var region := region_at(strike.point)
	var forward := _player.visual.global_basis.z
	var leg_shot := region == R.LEFT_LEG or region == R.RIGHT_LEG
	var covers := forward.dot(-strike.direction) > 0.3 and (not leg_shot or strike.kind == &"kick")
	var outcome := GuardState.Outcome.HIT
	if covers and guarding and not striking:
		outcome = guard.resolve(strike.guard_wear, _clock, _nen.density(GUARD_REGION), strike.unblockable)
	if outcome == GuardState.Outcome.PARRY:
		var turned := _nothing(strike)
		turned.blocked = true
		turned.region = GUARD_REGION
		turned.outcome = outcome
		_on_parry(strike)
		hurt.emit(turned)
		return turned
	var blocked := outcome == GuardState.Outcome.BLOCK
	if blocked:
		region = GUARD_REGION
	# A Nen shield (HatsuEffects) hardens the whole body on top of the aura.
	var effects := NenEffects.find(_player)
	var defence := effects.defence_scale() if effects else 1.0
	if effects:
		effects.notify_struck(strike)
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density, _nen.density(region) * defence,
		strike.strength, blocked)
	result.region = region
	result.outcome = outcome
	health = maxf(0.0, health - result.damage)
	_regen_wait = regen_delay
	var push := strike.direction * strike.impulse / _player.body_mass
	_player.velocity += Vector3(push.x, 0.0, push.z)
	if not blocked and result.damage > 0.0 and strike.knockback != Vector3.ZERO:
		_player.velocity += strike.knockback # Lifted, thrown, launched.
	_player.camera_rig.add_trauma(clampf(result.damage / 40.0, 0.1, 0.7))
	_player.camera_rig.punch(strike.direction, clampf(result.damage / 25.0, 0.15, 0.8))
	_react(strike, result)
	# A clean blow stops a grab or throw that hasn't reached its hands yet.
	if not blocked and result.damage > 0.0 and striking and seq.current.limb == StrikeMove.Limb.HANDS \
			and seq.time < seq.current.active_end:
		cancel()
	if outcome == GuardState.Outcome.BREAK:
		_guard_break(strike)
	if blocked:
		FeelFx.guard_sparks(get_tree().current_scene, strike.point, -strike.direction, _nen.density(GUARD_REGION))
	elif Strike.floors(strike, result, knockdown_damage) and moves:
		moves.knock_down(strike.direction * maxf(strike.impulse / _player.body_mass, 3.5) + Vector3(strike.knockback.x, 0.0, strike.knockback.z))
	elif result.damage >= stagger_damage or (strike.counter and result.damage > 0.0):
		_stagger_left = maxf(_stagger_left, clampf(0.2 + result.damage / 50.0, 0.25, 0.6))
		if strike.counter:
			_stagger_left = maxf(_stagger_left, COUNTER_STAGGER)
		cancel()
	hurt.emit(result)
	return result


## A zero result for a blow that did nothing (stepped through, parried, a
## grab broken), outcome HIT unless set after.
func _nothing(strike: Strike) -> DamageModel.Result:
	var r := DamageModel.Result.new()
	r.damage = 0.0
	r.ratio = 0.0
	r.region = -1
	r.attacker_density = strike.attacker_density
	r.defender_density = _nen.density(GUARD_REGION)
	r.verdict = DamageModel.Verdict.NORMAL
	r.outcome = GuardState.Outcome.HIT
	return r


## The player's guard turned a blow aside: a hard white flash and sparks, a
## short freeze, the attacker staggered (its on_parried), and a counter window.
func _on_parry(strike: Strike) -> void:
	var root := get_tree().current_scene
	var point := strike.point
	FeelFx.guard_sparks(root, point, -strike.direction, _nen.density(GUARD_REGION) * 1.5)
	if _has_fx(&"parry"):
		(FeelFx as Script).call(&"parry_flash", root, point, -strike.direction)
	else:
		HitEffect.spawn(root, point, -strike.direction, 0.7, false)
	hit_stop(PARRY_HIT_STOP)
	_counter_until = _clock + COUNTER_WINDOW
	_player.camera_rig.add_trauma(0.18)
	_flinch_vel += Vector3(40.0, 0.0, 0.0)
	var attacker := strike.attacker
	if attacker and is_instance_valid(attacker) and attacker.has_method(&"on_parried"):
		attacker.call(&"on_parried", _player)
	if remote_parry_hook.is_valid():
		remote_parry_hook.call(attacker)
	parried.emit(attacker)


## The guard was worn through: it bursts (white shroud flung off the
## forearms), the arms are knocked open and the player reels, unable to guard
## for GuardState.BROKEN_TIME.
func _guard_break(strike: Strike) -> void:
	var root := get_tree().current_scene
	var at := (fist_position(0) + fist_position(1)) * 0.5 if _pose and _pose.fists_ready else strike.point
	if _has_fx(&"shatter"):
		(FeelFx as Script).call(&"guard_shatter", root, at)
	else:
		FeelFx.guard_sparks(root, at, -strike.direction, 2.0)
	_stagger_left = maxf(_stagger_left, BREAK_STAGGER)
	_reel_left = BREAK_STAGGER
	cancel()
	_player.camera_rig.add_trauma(0.35)
	guard_broken.emit()


## An opponent parried the player's blow: the strike is knocked aside and
## the player is open (staggered, reeling) for a moment. Player.on_parried
## forwards here, since receivers call it on the strike's attacker.
func on_parried(by: Node3D) -> void:
	if _player.remote:
		return
	cancel()
	_stagger_left = maxf(_stagger_left, PARRIED_STAGGER)
	_reel_left = maxf(_reel_left, PARRIED_STAGGER)
	var away := _player.forward()
	if by and is_instance_valid(by):
		away = (_player.global_position - by.global_position)
		away.y = 0.0
		away = away.normalized() if away.length_squared() > 1e-4 else -_player.forward()
	_player.velocity += away * 2.5
	_flinch_vel += Vector3(160.0, 0.0, 0.0)
	_player.camera_rig.add_trauma(0.22)


## The player got out of a grab: both bodies come apart.
func _on_broke_free(by: Object) -> void:
	var from := by as Node3D
	if from and is_instance_valid(from):
		var away := _player.global_position - from.global_position
		away.y = 0.0
		if away.length_squared() > 1e-4:
			_player.velocity += away.normalized() * 3.0
	_stagger_left = 0.0
	if remote_grab_break_hook.is_valid():
		remote_grab_break_hook.call(by)


## A grab the player threw was broken out of: the hold is lost, both apart.
func on_grab_broken(by: Node3D = null) -> void:
	if striking and (seq.current.kind == StrikeMove.Kind.GRAB or seq.current.kind == StrikeMove.Kind.THROW):
		cancel()
	if by and is_instance_valid(by):
		var away := _player.global_position - by.global_position
		away.y = 0.0
		if away.length_squared() > 1e-4:
			_player.velocity += away.normalized() * 3.0


## True while the guard can't be raised.
func guard_is_broken() -> bool:
	return guard.is_broken(_clock)


## True while a blow landing now would be a counter.
func in_counter_window() -> bool:
	return _clock < _counter_until


## FeelFx's parry flash and guard shatter (agent B's) when present.
static func _has_fx(which: StringName) -> bool:
	if not _fx_checked:
		_fx_checked = true
		for method: Dictionary in (FeelFx as Script).get_script_method_list():
			if method.name == "parry_flash":
				_fx_parry = true
			elif method.name == "guard_shatter":
				_fx_shatter = true
	return _fx_parry if which == &"parry" else _fx_shatter


## The body's answer to a blow: a flinch by region and direction (springs,
## so it rings out), a softer one through a raised guard.
func _react(strike: Strike, result: DamageModel.Result) -> void:
	var local := _player.visual.global_basis.inverse() * strike.direction
	var force := clampf(result.damage / 18.0, 0.15, 1.5)
	if result.blocked:
		force *= 0.4
	# Pushed from the front: bend back; from a side: bend away from it.
	_flinch_vel += Vector3(-local.z * 150.0, local.x * 110.0, -local.x * 80.0) * force
	match result.region:
		R.HEAD:
			_head_snap_vel += 240.0 * force
		R.TORSO:
			if not result.blocked:
				_flinch_vel.x -= 220.0 * force # A body shot folds it forward.
		R.LEFT_LEG, R.RIGHT_LEG:
			_flinch_vel.x -= 90.0 * force
			_flinch_vel.y += (90.0 if result.region == R.LEFT_LEG else -90.0) * force


func _step_flinch(delta: float) -> void:
	var k := 260.0
	var c := 2.0 * sqrt(k) * 0.55
	_flinch_vel += (-k * _flinch - c * _flinch_vel) * delta
	_flinch += _flinch_vel * delta
	_head_snap_vel += (-320.0 * _head_snap - 2.0 * sqrt(320.0) * 0.5 * _head_snap_vel) * delta
	_head_snap += _head_snap_vel * delta


## Body region of the player at a world point (height and side of the body).
func region_at(point: Vector3) -> int:
	var local := _player.visual.global_transform.affine_inverse() * point
	if local.y > 1.5:
		return R.HEAD
	if local.y > 0.95:
		if absf(local.x) > 0.24:
			return R.LEFT_ARM if local.x > 0.0 else R.RIGHT_ARM
		return R.TORSO
	return R.LEFT_LEG if local.x > 0.0 else R.RIGHT_LEG


func _begin(move: StrikeMove) -> void:
	_hit_ids.clear()
	_fist_valid = false
	_target_distance = -1.0
	_landed = false
	_whiff_checked = false
	_throw_done = false
	if move.kind != StrikeMove.Kind.THROW:
		_grab_target = null
	_carry_speed = 0.0
	if move.kind == StrikeMove.Kind.DASH and _player.moves:
		# The step ends here; its speed carries the strike in.
		_carry_speed = maxf(_player.moves.end_step(), _player.planar_velocity.length())
	var target := _pick_target(move)
	var pitch := rad_to_deg(_player.camera_rig.pitch)
	var low := clampf(inverse_lerp(-10.0, -40.0, pitch), 0.0, 1.0)
	_aim_height = lerpf(aim_high, aim_low, low)
	if target:
		var offset := target.global_position - _player.global_position
		offset.y = 0.0
		_aim_yaw = atan2(offset.x, offset.z)
		_target_distance = offset.length()
		_aim_height = _aim_at_target(target, low)
	else:
		_aim_yaw = _pick_aim_yaw()
	if move.kind == StrikeMove.Kind.KO:
		_ko_charge_at_start = _nen.flow.ko_charge
		_ko_resolved = false
	else:
		_ko_charge_at_start = 0.0
		_ko_resolved = true


## What a strike goes at: the locked target when it is within a lunge,
## otherwise a strike target in range and in front (see _pick_aim_yaw).
func _pick_target(move: StrikeMove = null) -> Node3D:
	var reach := assist_range + (hands.held.reach * 0.8 if hands.holding else 0.0)
	if move:
		reach += move.reach
		if move.kind == StrikeMove.Kind.DASH:
			reach += 1.2 # The step closes the distance.
	if lock.target and _player.global_position.distance_to(lock.target.global_position) <= reach + 1.2:
		return lock.target
	var wish := _player.camera_relative(_player.move_input)
	if wish.length_squared() < 0.01:
		wish = -_player.camera_rig.get_planar_basis().z
	var wish_yaw := atan2(wish.x, wish.z)
	var best: Node3D = null
	var best_score := INF
	for node in get_tree().get_nodes_in_group("strike_target"):
		var target := node as Node3D
		if target == null or target == _player:
			continue
		var offset := target.global_position - _player.global_position
		offset.y = 0.0
		var dist := offset.length()
		if dist > reach or dist < 0.05:
			continue
		var off_angle := absf(wrapf(atan2(offset.x, offset.z) - wish_yaw, -PI, PI))
		if off_angle > deg_to_rad(assist_angle_degrees):
			continue
		var score := dist + off_angle * 1.5
		if score < best_score:
			best_score = score
			best = target
	return best


## Fist height (skeleton cm from the shoulder) that meets the target's head
## (low = 0) or body (low = 1), from this body's own shoulder: a short build
## reaches up, a tall one down. Targets are taken as an average adult.
func _aim_at_target(target: Node3D, low: float) -> float:
	if _skeleton == null:
		return lerpf(aim_high, aim_low, low)
	var unit := _skeleton.global_basis.get_scale().y
	var shoulder_bone := _skeleton.find_bone("mixamorig_RightArm")
	if unit < 1e-5 or shoulder_bone < 0:
		return lerpf(aim_high, aim_low, low)
	var shoulder := (_skeleton.global_transform * _skeleton.get_bone_global_pose(shoulder_bone).origin).y
	var goal := target.global_position.y + lerpf(1.52, 1.12, low)
	var centimetres := (goal - shoulder) / unit
	return clampf(centimetres, aim_low - 6.0, aim_high + 10.0)


## Strike direction: toward a target in range and in front if there is one,
## otherwise where the stick points, otherwise where the camera looks.
func _pick_aim_yaw() -> float:
	var wish := _player.camera_relative(_player.move_input)
	if wish.length_squared() < 0.01:
		wish = -_player.camera_rig.get_planar_basis().z
	var wish_yaw := atan2(wish.x, wish.z)
	var best := wish_yaw
	var best_score := INF
	var origin := _player.global_position
	for node in get_tree().get_nodes_in_group("strike_target"):
		var target := node as Node3D
		if target == null:
			continue
		var offset := target.global_position - origin
		offset.y = 0.0
		var dist := offset.length()
		var reach := assist_range + (hands.held.reach * 0.8 if hands.holding else 0.0)
		if dist > reach or dist < 0.05:
			continue
		var yaw := atan2(offset.x, offset.z)
		var off_angle := absf(wrapf(yaw - wish_yaw, -PI, PI))
		if off_angle > deg_to_rad(assist_angle_degrees):
			continue
		var score := dist + off_angle * 1.5
		if score < best_score:
			best_score = score
			best = yaw
	return best


func _update_strike(_delta: float) -> void:
	var m := seq.current
	if m.kind == StrikeMove.Kind.STOMP and not _player.is_on_floor() and seq.time > m.active_end - 0.002:
		seq.time = m.active_end - 0.002 # Live all the way down, until the ground.
	if m.kind == StrikeMove.Kind.THROW:
		_update_throw()
		return
	var t := seq.time
	if m.is_active(t):
		_sweep()
	elif t > m.active_end:
		_fist_valid = false
		if not _landed and not _whiff_checked and m.kind != StrikeMove.Kind.STOMP:
			_whiff_checked = true
			seq.mark_whiff(m.whiff_recover)
	if m.kind == StrikeMove.Kind.KO and not _ko_resolved and t > m.active_end:
		_resolve_ko_miss()
	if m.kind == StrikeMove.Kind.GRAB and seq.current == m and _grab_target != null and t >= m.windup + m.extend:
		_begin_throw()


## A grab held: the throw takes over at once (lift, then hurl).
func _begin_throw() -> void:
	var held := _grab_target
	seq.force(seq.throw_move)
	_begin(seq.throw_move)
	_grab_target = held
	strike_started.emit(seq.throw_move)


## The throw's hurl: lands on the held body at the extension's middle.
func _update_throw() -> void:
	var m := seq.current
	if _throw_done or seq.time < m.windup + m.extend * 0.5:
		return
	_throw_done = true
	var target := _grab_target as Node3D
	_grab_target = null
	if target == null or not is_instance_valid(target) or not target.has_method(&"take_strike"):
		return
	if target.global_position.distance_to(_player.global_position) > THROW_RANGE:
		return
	var facing := Vector3(sin(_aim_yaw), 0.0, cos(_aim_yaw)) if not is_nan(_aim_yaw) else _player.forward()
	var point := target.global_position + Vector3.UP * 1.1
	_deliver(target, m, point, (facing + Vector3.UP * 0.3).normalized(), null, -1, 1.0)


## Air attacks end on the ground: the stomp shakes it and both leave the body
## crouched and open (PlayerMoves.land_recovery). True if an air attack took
## the landing (Player then skips the roll / hard landing).
func on_landed(_impact: float) -> bool:
	if not striking:
		return false
	var m := seq.current
	var moves := _player.moves
	if m.kind == StrikeMove.Kind.STOMP:
		_stomp_shock(m)
		var whiffed := not _landed
		seq.time = m.recover_start
		_fist_valid = false
		if moves:
			moves.land_recovery(STOMP_RECOVERY + (m.whiff_recover if whiffed else 0.0))
		_player.camera_rig.add_trauma(0.3)
		FeelFx.dust(get_tree().current_scene, _player.global_position, Vector3.ZERO, 1.0)
		return true
	if m.kind == StrikeMove.Kind.AIR:
		seq.cancel()
		_fist_valid = false
		if moves:
			moves.land_recovery(AIR_LAND_RECOVERY)
		return true
	return false


## Vertical speed while a stomp runs: a brief hang as the leg rises, then a
## straight plunge. Other moves leave it alone.
func vertical_velocity(current: float) -> float:
	if not striking or seq.current.kind != StrikeMove.Kind.STOMP or _player.is_on_floor():
		return current
	if seq.time < seq.current.windup:
		return clampf(current, -1.0, 1.5)
	return -STOMP_SPEED


## The stomp's landing: everything standing close takes a share of it.
func _stomp_shock(m: StrikeMove) -> void:
	var shape := SphereShape3D.new()
	shape.radius = STOMP_SHOCK_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.exclude = [_player.get_rid()]
	query.transform = Transform3D(Basis.IDENTITY, _player.global_position + Vector3.UP * 0.4)
	var space := _player.get_world_3d().direct_space_state
	for hit in space.intersect_shape(query, 12):
		var target := _find_target(hit.collider)
		if target == null or _hit_ids.has(target.get_instance_id()):
			continue
		_hit_ids[target.get_instance_id()] = true
		var body := target as Node3D
		var away := body.global_position - _player.global_position
		away.y = 0.0
		away = away.normalized() if away.length_squared() > 1e-4 else _player.forward()
		var point := body.global_position + Vector3.UP * 0.5 - away * 0.2
		_deliver(target, m, point, (away + Vector3.UP * 0.4).normalized(), hit.collider, hit.shape, STOMP_SHOCK_SHARE)


func _resolve_ko_miss() -> void:
	_ko_resolved = true
	ko_spent = _nen.flow.consume_ko()


func _update_ryu() -> void:
	var want := {}
	var moves := _player.moves
	if moves and (moves.state == PlayerMoves.State.STEP or moves.state == PlayerMoves.State.AIR_DASH) and moves.step_aura:
		# The step pushes aura into the legs (ProgressHUD reads it as Ryu).
		want = {R.LEFT_LEG: 0.25, R.RIGHT_LEG: 0.25}
	elif striking:
		var m := seq.current
		if m.ryu > 0.0 and seq.time <= m.active_end:
			if m.limb == StrikeMove.Limb.HANDS:
				want = {R.LEFT_ARM: m.ryu * 0.5, R.RIGHT_ARM: m.ryu * 0.5}
			else:
				want = {m.region: m.ryu}
	elif guarding:
		# Both forearms, the lead arm a little more: it takes most blows.
		want = {GUARD_REGION: GUARD_RYU * 0.55, GUARD_REAR_REGION: GUARD_RYU * 0.45}
	if want.is_empty():
		_release_ryu()
		return
	if want != _ryu_request:
		_nen.flow.set_ryu_split(want)
		_ryu_request = want
	_ryu_owned = true


func _release_ryu() -> void:
	if _ryu_owned:
		_nen.flow.clear_ryu()
		_ryu_owned = false
		_ryu_request = {}


# --- Hit detection -----------------------------------------------------------

func _cache_skeleton() -> void:
	_pose = _player.animator.pose
	_skeleton = _pose.get_skeleton()


## World position of a fist's knuckles, as last posed.
func fist_position(side: int) -> Vector3:
	if _skeleton == null or not _pose.fists_ready:
		return _player.global_position + Vector3.UP * 1.4
	return _skeleton.global_transform * _pose.fists[side]


## World position of a kick contact point: 0 toes, 1 ankle, 2 mid-shin.
func foot_point(side: int, which: int) -> Vector3:
	if _skeleton == null or not _pose.fists_ready:
		return _player.global_position + Vector3.UP * 0.5
	return _skeleton.global_transform * _pose.feet[side * 3 + which]


## The points the current move hits with: the fist; the shin and foot of a
## kick; both hands of a grab.
func _limb_points(m: StrikeMove) -> PackedVector3Array:
	match m.limb:
		StrikeMove.Limb.FOOT:
			return PackedVector3Array([foot_point(m.side, 0), foot_point(m.side, 1), foot_point(m.side, 2)])
		StrikeMove.Limb.HANDS:
			return PackedVector3Array([(fist_position(0) + fist_position(1)) * 0.5])
	return PackedVector3Array([fist_position(m.side)])


## Sweeps hit spheres from where the striking limb's points were last frame
## to where they are now, so a fast fist or shin can't tunnel.
func _sweep() -> void:
	var m := seq.current
	if hands.holding and m.limb == StrikeMove.Limb.FIST:
		_sweep_object()
		return
	var now := _limb_points(m)
	var before := _prev_points if _fist_valid and _prev_points.size() == now.size() else now
	_prev_points = now
	_fist_valid = true
	var radius := fist_radius
	if m.limb == StrikeMove.Limb.FOOT:
		radius = FOOT_RADIUS
	elif m.limb == StrikeMove.Limb.HANDS:
		radius = HANDS_RADIUS
	var shape := SphereShape3D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.exclude = [_player.get_rid()]
	var space := _player.get_world_3d().direct_space_state
	var travel := 0.0
	for i in now.size():
		travel = maxf(travel, before[i].distance_to(now[i]))
	var steps := clampi(ceili(travel / sweep_step), 1, 8)
	for i in range(1, steps + 1):
		var f := float(i) / steps
		for k in now.size():
			var at := before[k].lerp(now[k], f)
			query.transform = Transform3D(Basis.IDENTITY, at)
			var hits := space.intersect_shape(query, 8)
			hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return _shape_distance(a, at) < _shape_distance(b, at))
			for hit in hits:
				_on_contact(hit, at)
			if seq.current != m or not m.is_active(seq.time):
				return


## Sweeps spheres along the held object, from where its points were last
## frame to where they are now: the stave's reach, and no tunnelling.
func _sweep_object() -> void:
	var object := hands.held
	var samples := [0.25, 0.55, 0.8, 1.0] if object.kind == HeldObject.Kind.STICK else [0.0]
	var now := PackedVector3Array()
	for k: float in samples:
		now.append(object.point_along(k))
	var before := _prev_points if _fist_valid and _prev_points.size() == now.size() else now
	_prev_points = now
	_fist_valid = true
	var shape := SphereShape3D.new()
	shape.radius = maxf(object.radius * 2.5, 0.06)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.exclude = [_player.get_rid(), object.get_rid()]
	var space := _player.get_world_3d().direct_space_state
	var travel := 0.0
	for i in now.size():
		travel = maxf(travel, before[i].distance_to(now[i]))
	var steps := clampi(ceili(travel / sweep_step), 1, 10)
	for step in range(1, steps + 1):
		var f := float(step) / steps
		for i in range(now.size() - 1, -1, -1):
			var at := before[i].lerp(now[i], f)
			query.transform = Transform3D(Basis.IDENTITY, at)
			for hit in space.intersect_shape(query, 8):
				_on_contact(hit, at)
				if not hands.holding:
					return
			if seq.current == null or not seq.current.is_active(seq.time):
				return


func _shape_distance(hit: Dictionary, at: Vector3) -> float:
	var body := hit.collider as CollisionObject3D
	if body == null:
		return INF
	var owner_id := body.shape_find_owner(hit.shape)
	var node := body.shape_owner_get_owner(owner_id) as Node3D
	return node.global_position.distance_to(at) if node else INF


func _on_contact(hit: Dictionary, at: Vector3) -> void:
	var collider: Object = hit.collider
	var target := _find_target(collider)
	var key: int = target.get_instance_id() if target else collider.get_instance_id()
	if _hit_ids.has(key):
		return
	var rigid := collider as RigidBody3D
	if target == null and rigid == null:
		return # Walls and floors: the sweep just passes on.
	var m := seq.current
	if m.kind == StrikeMove.Kind.GRAB and target == null:
		return # Hands close on bodies, not on crates.
	_hit_ids[key] = true
	var facing := Vector3(sin(_aim_yaw), 0.0, cos(_aim_yaw)) if not is_nan(_aim_yaw) else _player.visual.global_basis.z
	var direction := (facing + Vector3.UP * 0.12).normalized()
	if m.kind == StrikeMove.Kind.AXE_KICK or m.kind == StrikeMove.Kind.STOMP:
		direction = (facing * 0.6 + Vector3.DOWN).normalized() # Down from above.
	var object := hands.held if hands.holding and m.limb == StrikeMove.Limb.FIST else null
	var radius := fist_radius if m.limb != StrikeMove.Limb.FOOT else FOOT_RADIUS
	var point := at - facing * radius * 0.5 if object == null else at
	if target:
		_deliver(target, m, point, direction, collider, hit.shape, 1.0)
	else:
		_push_prop(rigid, m, point, direction, collider, hit.shape)


## Builds the Strike the current move lands with (density of the striking
## limb or held object, Ko charge, counter) and the receiver contract fields.
func _make_strike(m: StrikeMove, point: Vector3, direction: Vector3, collider: Object, shape_index: int,
		share: float) -> Strike:
	var is_ko := m.kind == StrikeMove.Kind.KO
	var density := _nen.density(m.region)
	if m.limb == StrikeMove.Limb.HANDS:
		density = (_nen.density(R.LEFT_ARM) + _nen.density(R.RIGHT_ARM)) * 0.5
	var object := hands.held if hands.holding and m.limb == StrikeMove.Limb.FIST else null
	if object:
		density = hands.strike_density(density)
	var charge := 0.0
	if is_ko and not _ko_resolved:
		_ko_resolved = true
		charge = _nen.flow.consume_ko()
		ko_spent = charge
	var strike := Strike.new()
	strike.attacker = _player
	strike.move = m
	strike.ko_charge = charge
	strike.base_damage = m.damage * share * ((0.35 + 0.65 * charge) if is_ko else 1.0) * (object.damage_scale if object else 1.0)
	if object and hands.coat > 0.4:
		strike.caption = "SHU"
	strike.attacker_density = density
	strike.strength = _nen.strength_multiplier
	strike.impulse = DamageModel.impulse(m.impulse * share * ((0.4 + 0.6 * charge) if is_ko else 1.0), density, strike.strength)
	strike.direction = direction
	strike.point = point
	strike.collider = collider
	strike.shape = shape_index
	strike.take_contract(m)
	if m.kind == StrikeMove.Kind.AXE_KICK or m.kind == StrikeMove.Kind.STOMP:
		strike.knockback = Vector3(direction.x, 0.0, direction.z).normalized() * m.knock_forward + Vector3.UP * m.knock_up
	if _clock < _counter_until and m.kind != StrikeMove.Kind.THROW:
		strike.counter = true
		strike.base_damage *= COUNTER_DAMAGE
		strike.caption = "COUNTER"
	return strike


## The current move lands on `target` (anything with take_strike): the blow,
## its feel, and what follows (a grab's hold, a counter, a parry by them).
func _deliver(target: Node, m: StrikeMove, point: Vector3, direction: Vector3, collider: Object, shape_index: int,
		share: float) -> void:
	_landed = true
	var strike := _make_strike(m, point, direction, collider, shape_index, share)
	last_strike = strike
	var result: DamageModel.Result = target.take_strike(strike)
	var power := clampf(result.damage / 60.0, 0.0, 1.0) if result else 0.0
	if result and result.blocked and result.outcome != GuardState.Outcome.PARRY:
		FeelFx.guard_sparks(get_tree().current_scene, strike.point, -strike.direction, result.defender_density)
	struck.emit(target, result)
	if strike.counter and result and result.damage > 0.0:
		_counter_until = -INF
		counter_landed.emit(target)
	var parried_by_them := result != null and result.outcome == GuardState.Outcome.PARRY
	var broke_free := result != null and result.has_meta(&"grab_break")
	if m.kind == StrikeMove.Kind.GRAB:
		if broke_free:
			on_grab_broken(target as Node3D)
		elif not parried_by_them:
			_grab_target = target
			grabbed.emit(target)
	if not parried_by_them and not broke_free:
		_feedback(m, strike, power, strike.ko_charge)
	NenSfx.strike_landed(strike, result, power)
	var object := hands.held if hands.holding and m.limb == StrikeMove.Limb.FIST else null
	if object:
		_object_took(object, m, strike, collider)
	if parried_by_them:
		# Receivers call on_parried on the attacker; idempotent if they did.
		on_parried(target as Node3D)


## A blow on a loose prop: pushed (or handed to the machine that simulates it).
func _push_prop(rigid: RigidBody3D, m: StrikeMove, point: Vector3, direction: Vector3, collider: Object, shape_index: int) -> void:
	_landed = true
	var strike := _make_strike(m, point, direction, collider, shape_index, 1.0)
	# Multiplayer: a prop the host simulates is pushed there (prop_push_hook).
	if not (prop_push_hook.is_valid() and prop_push_hook.call(rigid, strike.direction * strike.impulse, strike.point)):
		rigid.apply_impulse(strike.direction * strike.impulse, strike.point - rigid.global_position)
	var power := clampf(strike.impulse / 120.0, 0.0, 1.0)
	struck.emit(rigid, null)
	_feedback(m, strike, power, strike.ko_charge)
	NenSfx.strike_landed(strike, null, power)
	var object := hands.held if hands.holding and m.limb == StrikeMove.Limb.FIST else null
	if object:
		_object_took(object, m, strike, collider)


## The held object took the blow it dealt: a bare one may snap; a coated one
## holds, and the use trains Shu.
func _object_took(object: HeldObject, m: StrikeMove, strike: Strike, collider: Object) -> void:
	var force := sqrt(maxf(strike.strength, 0.0)) * m.damage / 8.0
	var coat := hands.coat
	if object.take_impact(HeldObject.hardness_of(collider), force, strike.point, strike.direction):
		_player.camera_rig.add_trauma(0.12)
	elif coat > 0.05:
		NenSfx.play(&"hit_reinforced", strike.point, -10.0, 1.35)
		_nen.report_shu_use(clampf(force, 0.0, 1.0))


func _find_target(collider: Object) -> Node:
	var node := collider as Node
	while node:
		if node.has_method("take_strike"):
			return node
		node = node.get_parent()
	return null


func _feedback(m: StrikeMove, strike: Strike, power: float, ko_charge: float) -> void:
	var is_ko := m.kind == StrikeMove.Kind.KO
	var stop := m.hit_stop * (0.85 + 0.6 * power)
	if is_ko:
		stop = m.hit_stop + 0.04 * ko_charge
	if m.heavy:
		stop += 0.02
	if strike.counter:
		stop += 0.03
	hit_stop(clampf(stop, 0.045, 0.16))
	var rig := _player.camera_rig
	rig.add_trauma(m.trauma * ((0.5 + 0.5 * ko_charge) if is_ko else (0.6 + 0.6 * power)))
	# The view is knocked along the blow, harder for heavies and Ko.
	rig.punch(strike.direction, (0.25 + 0.5 * power) * (1.6 if m.heavy else 1.0) + (0.8 * ko_charge if is_ko else 0.0))
	rig.kick_fov(m.fov_kick * ((0.4 + 0.6 * ko_charge) if is_ko else (0.7 + 0.5 * power)))
	var size := clampf(0.5 + power * 0.8, 0.5, 1.3) + (1.4 * ko_charge if is_ko else 0.0)
	HitEffect.spawn(get_tree().current_scene, strike.point, -strike.direction, size, is_ko and ko_charge > 0.3)


## Freezes the world for a few real-time milliseconds. Goes through the
## coordinator so it composes with other time effects (Foresight's slow-down).
## Public so other attacks (an Aura Shot landing) share the same feel.
func hit_stop(seconds: float) -> void:
	TimeScaleCoordinator.request(HIT_STOP_KEY, HIT_STOP_SCALE)
	_hit_stop_until_msec = maxi(_hit_stop_until_msec, Time.get_ticks_msec() + int(seconds * 1000.0))
