extends EcCarrier
## Shot (Emission): a ball of aura gathered between the palms and thrust
## away along the aim; it reaches the first thing it strikes. The classic
## Aura Shot's ball (AuraShot) and hands (EmissionHands), delivering through
## contacts instead of dealing its own blow.
##
## Pressed (begin, hold() while held, release()): the ball gathers while
## held and is thrown on release; let go too early and it falls apart in
## the palms. Set off by a trigger (begin(amount) and release() at once, no
## hold): it snaps out at once, as full as `amount` (a charge's gathered
## share; 1 for the other triggers). A new ball may be gathered while
## earlier ones fly.
##
## Canon: off the body the ball frays with distance (AuraShotModel), much
## more slowly for an Emitter: the contact's strength is what arrived.
## Property: speed (heavy slow, elastic quick), adhesive sticks (clings to
## whom it hits, or waits on a surface as a small trap), mist fades it.

enum State { IDLE, GATHERING, THRUST }

const COOLDOWN := 0.3
const THRUST_TIME := 0.5
## Backward shove (m/s) of a full throw at full affinity.
const RECOIL := 3.0
## Share of a full gather's AP a trigger-fired ball costs up front (the
## trigger's own charging or arming paid the rest).
const SNAP_COST := 0.5
## Share of a classic ball's AP (AuraShotModel) a composed ball costs. It
## carries the move's effects instead of the classic shot's own heavy blow
## (AuraShotModel.BASE_DAMAGE): at the classic price a shot of Impact did
## a quarter of the damage per AP of Laden Blows and was the weakest
## Emission carrier in the duel sim (carrier:shot -0.35..-0.57). The Seeker
## Orb flies on the same ball and pays the same.
const BALL_COST := 0.5

var _hands: EmissionHands
var _state := State.IDLE
var _charge := 0.0
var _cooldown := 0.0
var _shot: AuraShot
var _shots: Array[AuraShot] = []
var _thrust_time := 0.0
## THRUST_TIME at this throw's tempo (windup()).
var _thrust_dur := THRUST_TIME
var _aim_yaw := NAN
var _held_frames := 0
var _amount := 1.0
var _used := false
var _done := false
var _fade_clock := 0.0


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"gather", "label": "Gathering", "description": "How quickly a ball fills between the palms (the aura pours in faster too).", "cost": 8.0, "default": 0.5},
		{"id": &"reach", "label": "Reach", "description": "How far it flies before it comes apart.", "cost": 12.0, "default": 0.5},
		{"id": &"velocity", "label": "Velocity", "description": "How fast it is thrown.", "cost": 8.0, "default": 0.5},
	]


func _ready() -> void:
	_hands = EmissionHands.new(player)


## Affinity for the ball's numbers (AuraShotModel clamps to 0..1).
func _power() -> float:
	return clampf(potency, 0.05, 1.0)


func begin(charge: float) -> void:
	if _on_press_again():
		return
	if _state == State.GATHERING or _cooldown > 0.0:
		return
	_used = true
	_state = State.GATHERING
	_charge = 0.0
	_amount = clampf(charge, 0.0, 1.0)
	_held_frames = 0
	_shot = AuraShot.create(scene_root(), player, _power())
	_shot.tint = aura_tint()
	_shot.hold_at(_hands.palm_point(AuraShotModel.radius(_charge)), _charge)
	_shot.dress(property)
	if concealment > 0.0 or visibility() < 0.999:
		refresh_visibility()
	_sync_hands()
	_hands.set_overlay(true)


## Seconds left of the cooldown between balls (the input buffer holds a
## press through it).
func ready_in() -> float:
	return _cooldown


## Override: a press while something of this carrier is out (a mine sets off).
func _on_press_again() -> bool:
	return false


func hold(delta: float) -> void:
	if _state != State.GATHERING:
		return
	_held_frames += 1
	# A master's ball fills sooner (windup at this use's tempo).
	var rate := AuraShotModel.charge_rate(_power()) * lerpf(0.7, 1.4, param(&"gather")) / windup(1.0)
	_charge = minf(1.0, _charge + rate * delta)


func release() -> void:
	if _state != State.GATHERING:
		return
	if _shot == null or not is_instance_valid(_shot):
		_state = State.IDLE
		return
	if _held_frames == 0:
		# Set off by a trigger, not a held input: it snaps out at once.
		_charge = maxf(_amount, AuraShotModel.MIN_CHARGE)
		nen.aura.spend(AuraShotModel.FULL_COST * SNAP_COST * BALL_COST * _charge)
		_shot.hold_at(_shot.global_position, _charge)
	if _charge < AuraShotModel.MIN_CHARGE:
		_shot.dissipate()
		_shot = null
		_state = State.IDLE
		_sync_hands()
		return
	_fire()


func tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	for i in range(_shots.size() - 1, -1, -1):
		if not is_instance_valid(_shots[i]):
			_shots.remove_at(i)
		else:
			_voice(_shots[i])
	match _state:
		State.GATHERING:
			_hands.face_aim()
			if is_instance_valid(_shot):
				_shot.hold_at(_hands.palm_point(AuraShotModel.radius(_charge)), _charge)
		State.THRUST:
			_thrust_time += delta
			if _thrust_time < _thrust_dur * 0.5:
				_hands.face_yaw(_aim_yaw)
			if _thrust_time >= _thrust_dur:
				_state = State.IDLE
	_sync_hands()
	if _state == State.IDLE and _hands.overlay_on and _hands.at_rest():
		_hands.set_overlay(false)
	# Shots fly off into the scene: keep In and mist on them.
	_fade_clock -= delta
	if _fade_clock <= 0.0 and visibility() < 0.999:
		_fade_clock = 0.25
		refresh_visibility()
	if _used and not _done and _state == State.IDLE and _shots.is_empty() and not _hands.overlay_on:
		_done = true
		finished.emit()


func cancel() -> void:
	if is_instance_valid(_shot):
		_shot.discard()
	_shot = null
	for shot in _shots:
		if is_instance_valid(shot):
			shot.discard()
	_shots.clear()
	_state = State.IDLE
	_charge = 0.0
	if _hands:
		_hands.reset()
		_hands.set_overlay(false)


func is_active() -> bool:
	return _state != State.IDLE or not _shots.is_empty()


func drain_per_second() -> float:
	if _state != State.GATHERING:
		return 0.0
	if _charge >= 1.0:
		return AuraShotModel.HOLD_COST * BALL_COST
	return AuraShotModel.gather_cost(_charge, _power()) * lerpf(0.7, 1.4, param(&"gather")) * BALL_COST


func status_text() -> String:
	match _state:
		State.GATHERING:
			return "Gathered · release to fire" if _charge >= 1.0 else "Gathering %d%%" % roundi(_charge * 100.0)
		State.THRUST:
			return "Released"
	if not _shots.is_empty():
		return "In flight"
	return ""


## 0..1 gathered (tests, HUD).
var charge: float:
	get: return _charge


## The ball most recently thrown (null if none).
var last_shot: AuraShot:
	get: return _shots.back() if not _shots.is_empty() and is_instance_valid(_shots.back()) else null


func _concealable() -> Array[Node]:
	var nodes: Array[Node] = []
	if is_instance_valid(_shot):
		nodes.append(_shot)
	for shot in _shots:
		if is_instance_valid(shot):
			nodes.append(shot)
	return nodes


## Override: tunes the ball for this carrier before it leaves the hands.
func _configure(shot: AuraShot) -> void:
	shot.reach_scale = lerpf(0.65, 1.4, param(&"reach")) * sqrt(maxf(potency, 0.1))
	shot.speed_scale = lerpf(0.8, 1.25, param(&"velocity"))


func _fire() -> void:
	var from := _shot.global_position
	var direction := _hands.aim_direction(from)
	_shot.deliver = true
	_shot.stick = HatsuProperty.sticks(property)
	_configure(_shot)
	_shot.speed_scale *= HatsuProperty.speed_scale(property)
	_shot.reached.connect(_on_reached.bind(_charge))
	_shot.fire(direction)
	# The tell: the ball leaves the palms in a crisp flash of its colour.
	cast_flash(from, 0.35 + 0.3 * _charge)
	NenSfx.shot_fired(_shot, _charge * _power())
	HatsuSfx.carrier(self, &"form", _shot, _charge)
	_shots.append(_shot)
	_shot = null
	_state = State.THRUST
	_thrust_time = 0.0
	_thrust_dur = windup(THRUST_TIME)
	_cooldown = COOLDOWN
	_aim_yaw = atan2(direction.x, direction.z)
	var force := _charge * minf(potency, 1.3)
	var back := Vector3(-direction.x, 0.0, -direction.z).normalized()
	player.velocity += back * RECOIL * force * _recoil_share()
	player.camera_rig.add_trauma(0.12 + 0.22 * force)
	player.camera_rig.kick_fov(2.0 + 4.0 * force)
	_charge = 0.0
	_sync_hands()


## A ball out in the world: a seeker's searching whistle in flight, a mine's
## setting thud, its low breath while armed and the intake as it trips.
func _voice(shot: AuraShot) -> void:
	if shot.get(&"phase") == AuraShot.Phase.FLYING:
		HatsuSfx.carrier_loop(self, 0.9, 1.0, shot, &"fly", shot)
	if not shot.mine:
		return
	var armed := shot.is_armed()
	var was := shot.has_meta(&"hatsu_armed")
	if armed:
		if not was:
			shot.set_meta(&"hatsu_armed", true)
			HatsuSfx.carrier(self, &"set", shot)
		HatsuSfx.carrier_loop(self, 0.8, 1.0, shot, &"loop", shot)
	elif was:
		shot.remove_meta(&"hatsu_armed")
		HatsuSfx.carrier(self, &"trip", shot.global_position)


func _recoil_share() -> float:
	return HatsuProperty.impact_scale(property)


func _on_reached(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, arrived: float,
		collider: Object, shape_index: int, launch_charge: float) -> void:
	if not is_instance_valid(target):
		return
	reach_full(target, point, normal, direction, arrived * lerpf(0.45, 1.0, launch_charge), collider, shape_index)


func _sync_hands() -> void:
	_hands.gathering = _state == State.GATHERING
	_hands.charge = _charge
	_hands.thrust_u = _thrust_time / _thrust_dur if _state == State.THRUST else -1.0


func _exit_tree() -> void:
	if _hands:
		_hands.set_overlay(false)
	super()
