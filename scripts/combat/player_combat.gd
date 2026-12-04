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
## Held objects (HeldObjectHands): with a stave in hand the strikes are
## swings, swept along the stave (its reach) instead of at the fist, at the
## object's density (DamageModel.object_density: hardness, plus Shu's coat
## carrying the arm's aura). A bare stave snaps on a real blow; a coated one
## holds. Guard + strike (or throw) throws what is in hand.

signal struck(target: Object, result: DamageModel.Result)
signal hurt(result: DamageModel.Result)
signal strike_started(move: StrikeMove)

const R := AuraFlow.Region
## Ryu share pulled into the lead forearm while guarding.
const GUARD_RYU := 0.5
const GUARD_REGION := AuraFlow.Region.LEFT_ARM
const GUARD_REAR_REGION := AuraFlow.Region.RIGHT_ARM
## Engine time scale during hit-stop.
const HIT_STOP_SCALE := 0.04
## Key of the hit-stop request in TimeScaleCoordinator.
const HIT_STOP_KEY := &"hit_stop"

## Multiplayer hooks (set by scripts/net/, unset offline).
## A strike on a remote player's puppet (Player.remote) goes to its owner's
## machine instead: `func(puppet: Player, strike: Strike) -> DamageModel.Result`
## returns the expected result for the attacker's feedback (no side effects).
static var remote_strike_hook: Callable
## A blow on a loose prop that another machine simulates:
## `func(rigid: RigidBody3D, impulse: Vector3, point: Vector3) -> bool`
## returns true if it took the push over.
static var prop_push_hook: Callable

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
## Seconds the hands stay up after a strike before relaxing.
@export var ready_hold := 1.6
@export_group("Health")
@export var max_health := 100.0
@export var health_regen := 4.0
@export var regen_delay := 3.0

var seq := StrikeSequencer.new()
var guarding := false
## Loose props in hand (pick up, swing, throw) and Shu over them.
var hands: HeldObjectHands
var health := 100.0
## Charge spent by the current Ko strike (0 when none).
var ko_spent := 0.0

var _player: Player
var _nen: NenController
var _skeleton: Skeleton3D
var _pose: ProceduralPose
var _prev_fist := Vector3.ZERO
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


func _ready() -> void:
	_player = get_parent() as Player
	_nen = _player.nen
	health = max_health
	process_mode = Node.PROCESS_MODE_ALWAYS
	hands = HeldObjectHands.new()
	hands.name = "Hands"
	add_child(hands)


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
	hands.physics_update(delta)
	if Input.is_action_just_pressed("attack") and Time.get_ticks_msec() > _suppress_until_msec and not hands.takes_attack():
		seq.press()
	guarding = Input.is_action_pressed("guard") and not hands.throwing

	var started := seq.step(delta, _nen.flow.ko_charge)
	if started:
		_begin(started)
		strike_started.emit(started)
	if seq.current:
		_update_strike()
		_ready_timer = ready_hold
	else:
		_ready_timer = maxf(0.0, _ready_timer - delta)
		_fist_valid = false
	_update_ryu()

	_regen_wait = maxf(0.0, _regen_wait - delta)
	if _regen_wait <= 0.0:
		health = minf(max_health, health + health_regen * delta)


## Drops any strike in progress (ledge grab, teleport).
func cancel() -> void:
	if seq.current and seq.current.kind == StrikeMove.Kind.KO and not _ko_resolved:
		_resolve_ko_miss()
	seq.cancel()
	_fist_valid = false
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
	var u := (seq.time - m.windup * 0.6) / (m.windup * 0.4 + m.extend)
	if u <= 0.0 or u >= 1.0:
		return 0.0
	return m.lunge_speed * sin(u * PI)


## Pushes the fighting and technique state into the procedural pose.
func apply_pose(pose: ProceduralPose) -> void:
	var flow := _nen.flow
	pose.guard = 1.0 if guarding and not striking else 0.0
	pose.fight = 1.0 if striking or _ready_timer > 0.0 else 0.0
	var ko_live := flow.ko_charge > 0.02 and not (striking and seq.current.kind == StrikeMove.Kind.KO)
	pose.ko = 1.0 if ko_live else 0.0
	pose.ko_charge = flow.ko_charge if ko_live else _ko_charge_at_start
	pose.en = 1.0 if (flow.en_held or flow.en_radius > 0.3) and not striking and not guarding else 0.0
	pose.en_open = clampf(flow.en_radius / flow.stats.en_max_radius, 0.0, 1.0)
	pose.gyo = flow.gyo_strength
	pose.strike_move = seq.current
	pose.strike_time = seq.time
	pose.strike_aim = _aim_height
	# Ken: a steady, grounded version of the Ren stance (fists at the hips),
	# without Ren's strain tremble until the endurance starts to give.
	if hands.throwing:
		pose.guard = 0.0
		pose.fight = 0.0
	if _nen.ken_active:
		pose.ren = 0.72
		pose.tremble = 0.85 * smoothstep(0.6, 1.0, _nen.aura.ken_fatigue)


## Resolves a strike landing on the player. The region comes from where it
## hit; a guard facing the blow catches head and body shots on the lead
## forearm. While Ko is charging the rest of the body is nearly bare, so this
## hurts far more then (DamageModel on the live AuraFlow densities).
func receive_strike(strike: Strike) -> DamageModel.Result:
	if _player.remote and remote_strike_hook.is_valid(): # Multiplayer (see remote_strike_hook).
		return remote_strike_hook.call(_player, strike)
	var region := region_at(strike.point)
	var blocked := false
	var forward := _player.visual.global_basis.z
	if guarding and not striking and forward.dot(-strike.direction) > 0.3 and region != R.LEFT_LEG and region != R.RIGHT_LEG:
		blocked = true
		region = GUARD_REGION
	# A Nen shield (HatsuEffects) hardens the whole body on top of the aura.
	var effects := NenEffects.find(_player)
	var defence := effects.defence_scale() if effects else 1.0
	if effects:
		effects.notify_struck(strike)
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density, _nen.density(region) * defence,
		strike.strength, blocked)
	result.region = region
	health = maxf(0.0, health - result.damage)
	_regen_wait = regen_delay
	var push := strike.direction * strike.impulse / _player.body_mass
	_player.velocity += Vector3(push.x, 0.0, push.z)
	_player.camera_rig.add_trauma(clampf(result.damage / 40.0, 0.1, 0.7))
	hurt.emit(result)
	return result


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
	_aim_yaw = _pick_aim_yaw()
	var pitch := rad_to_deg(_player.camera_rig.pitch)
	_aim_height = lerpf(aim_high, aim_low, clampf(inverse_lerp(-10.0, -40.0, pitch), 0.0, 1.0))
	if move.kind == StrikeMove.Kind.KO:
		_ko_charge_at_start = _nen.flow.ko_charge
		_ko_resolved = false
	else:
		_ko_charge_at_start = 0.0
		_ko_resolved = true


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


func _update_strike() -> void:
	var m := seq.current
	var t := seq.time
	if m.is_active(t):
		_sweep()
	elif t > m.active_end:
		_fist_valid = false
	if m.kind == StrikeMove.Kind.KO and not _ko_resolved and t > m.active_end:
		_resolve_ko_miss()


func _resolve_ko_miss() -> void:
	_ko_resolved = true
	ko_spent = _nen.flow.consume_ko()


func _update_ryu() -> void:
	var want := {}
	if striking:
		var m := seq.current
		if m.ryu > 0.0 and seq.time <= m.active_end:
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


## Sweeps the hit sphere from last frame's fist to this frame's.
func _sweep() -> void:
	if hands.holding:
		_sweep_object()
		return
	var m := seq.current
	var fist := fist_position(m.side)
	var from := _prev_fist if _fist_valid else fist
	_prev_fist = fist
	_fist_valid = true
	var steps := clampi(ceili(from.distance_to(fist) / sweep_step), 1, 8)
	var shape := SphereShape3D.new()
	shape.radius = fist_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.exclude = [_player.get_rid()]
	var space := _player.get_world_3d().direct_space_state
	for i in range(1, steps + 1):
		var at := from.lerp(fist, float(i) / steps)
		query.transform = Transform3D(Basis.IDENTITY, at)
		var hits := space.intersect_shape(query, 8)
		hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return _shape_distance(a, at) < _shape_distance(b, at))
		for hit in hits:
			_on_contact(hit, at)
		if seq.current == null or not seq.current.is_active(seq.time):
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
	_hit_ids[key] = true

	var m := seq.current
	var is_ko := m.kind == StrikeMove.Kind.KO
	var density := _nen.density(m.region)
	var object := hands.held if hands.holding else null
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
	strike.base_damage = m.damage * ((0.35 + 0.65 * charge) if is_ko else 1.0) * (object.damage_scale if object else 1.0)
	if object and hands.coat > 0.4:
		strike.caption = "SHU"
	strike.attacker_density = density
	strike.strength = _nen.strength_multiplier
	strike.impulse = DamageModel.impulse(m.impulse * ((0.4 + 0.6 * charge) if is_ko else 1.0), density, strike.strength)
	var facing := Vector3(sin(_aim_yaw), 0.0, cos(_aim_yaw)) if not is_nan(_aim_yaw) else _player.visual.global_basis.z
	strike.direction = (facing + Vector3.UP * 0.12).normalized()
	strike.point = at - facing * fist_radius * 0.5 if object == null else at
	strike.collider = collider
	strike.shape = hit.shape

	var power := 0.0
	var result: DamageModel.Result = null
	if target:
		result = target.take_strike(strike)
		power = clampf(result.damage / 60.0, 0.0, 1.0)
		struck.emit(target, result)
	else:
		# Multiplayer: a prop the host simulates is pushed there (prop_push_hook).
		if not (prop_push_hook.is_valid() and prop_push_hook.call(rigid, strike.direction * strike.impulse, strike.point)):
			rigid.apply_impulse(strike.direction * strike.impulse, strike.point - rigid.global_position)
		power = clampf(strike.impulse / 120.0, 0.0, 1.0)
		struck.emit(rigid, null)
	_feedback(m, strike, power, charge)
	NenSfx.strike_landed(strike, result, power)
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
	hit_stop(clampf(stop, 0.045, 0.13))
	var rig := _player.camera_rig
	rig.add_trauma(m.trauma * ((0.5 + 0.5 * ko_charge) if is_ko else (0.6 + 0.6 * power)))
	rig.kick_fov(m.fov_kick * ((0.4 + 0.6 * ko_charge) if is_ko else (0.7 + 0.5 * power)))
	var size := clampf(0.5 + power * 0.8, 0.5, 1.3) + (1.4 * ko_charge if is_ko else 0.0)
	HitEffect.spawn(get_tree().current_scene, strike.point, -strike.direction, size, is_ko and ko_charge > 0.3)


## Freezes the world for a few real-time milliseconds. Goes through the
## coordinator so it composes with other time effects (Foresight's slow-down).
## Public so other attacks (an Aura Shot landing) share the same feel.
func hit_stop(seconds: float) -> void:
	TimeScaleCoordinator.request(HIT_STOP_KEY, HIT_STOP_SCALE)
	_hit_stop_until_msec = maxi(_hit_stop_until_msec, Time.get_ticks_msec() + int(seconds * 1000.0))
