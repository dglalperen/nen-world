extends HatsuTechnique
## Emission's basic technique, "Aura Shot": gather aura between the palms,
## then thrust it away from the body.
##
## Hold V: the body turns to the aim, the hands come together in front of the
## chest, palms facing, and a ball of aura gathers between them (AuraShot).
## It grows and churns as it fills; the hands part to make room for it. The
## aura is paid as it builds (AuraShotModel.gather_cost), and walking slows.
## Release: a two-palm thrust; the ball leaves the hands along the camera's aim
## and flies until it hits something or comes apart. Let go too early and it
## just falls apart in the palms.
##
## Canon: aura weakens once it leaves the body. The shot's density decays with
## the distance it flies, much more slowly for an Emitter than for anyone
## trying the category from further round the hexagon (AuraShotModel).
##
## Forms (HatsuForms): "shot" is the above, its density, reach and gathering
## tuned by the design. "seeker" throws a slow, heavy-looking ball that turns
## after the nearest target ahead and holds together for seconds rather than
## metres. "mine" throws the ball to stick where it lands: it arms, and goes
## off when something comes near, or when V is pressed again.
##
## The pose is an FK overlay on ProceduralPose (the arm IK only takes over for
## strikes and guard), shared with the composed shot carriers (EmissionHands).

enum State { IDLE, GATHERING, THRUST }

## Seconds after a throw before the next gather can start.
const COOLDOWN := 0.45
## Seconds the palm thrust takes from snap to relaxed.
const THRUST_TIME := 0.5
## Top-speed factor while gathering.
const GATHER_SPEED := 0.5
## Backward shove (m/s) of a full throw at full affinity.
const RECOIL := 3.0

var _state := State.IDLE
var _charge := 0.0
var _cooldown := 0.0
var _shot: AuraShot
var _shots: Array[AuraShot] = []
var _thrust_time := 0.0
var _hands: EmissionHands
var _aim_yaw := NAN
## The design's form and what it tunes (plain values without a design).
var _form := &"shot"
var _gather_scale := 1.0
var _density_scale := 1.0
var _reach_scale := 1.0
var _seek_rate := 0.0
var _half_life := 0.0
var _blast_radius := 2.6
var _blast_damage := 10.5

## Seeker: share of a shot's speed it flies at. Mine: the same, lobbed.
const SEEKER_SPEED := 0.36
const MINE_SPEED := 0.75

func _ready() -> void:
	_hands = EmissionHands.new(player)


func on_design_changed() -> void:
	cancel()
	_form = form()
	var gain := design.condition_multiplier() if design else 1.0
	_gather_scale = tuned(&"gather", 0.7, 1.3, 1.0)
	_density_scale = tuned(&"density", 0.75, 1.25, 1.0) * gain
	_reach_scale = tuned(&"reach", 0.65, 1.35, 1.0) * sqrt(gain)
	_seek_rate = 0.0
	_half_life = 0.0
	if _form == &"seeker":
		_gather_scale = 0.85
		_density_scale = lerpf(0.55, 0.95, design.param(&"density")) * gain
		_seek_rate = lerpf(1.2, 4.2, design.param(&"tracking"))
		_half_life = lerpf(1.8, 5.0, design.param(&"persistence")) * power() * sqrt(gain)
	elif _form == &"mine":
		_density_scale = gain
		_blast_radius = lerpf(1.6, 4.0, design.param(&"blast"))
		_blast_damage = lerpf(6.0, 15.0, design.param(&"yield"))


func _concealable() -> Array[Node]:
	var nodes: Array[Node] = []
	if is_instance_valid(_shot):
		nodes.append(_shot)
	for shot in _shots:
		if is_instance_valid(shot):
			nodes.append(shot)
	return nodes


## The balls write their own alpha (instance transparency alone leaves them
## showing under In): tell each how much of it is seen.
func _apply_visibility(v: float) -> void:
	super(v)
	for node in _concealable():
		(node as AuraShot).visibility = v


func technique_name() -> String:
	return HatsuForms.form_name(_form)


func _status_text() -> String:
	var armed := _armed_mine()
	if armed and _state == State.IDLE:
		return "Mine armed: press to set it off"
	match _state:
		State.GATHERING:
			if _charge >= 1.0:
				return "Gathered · release to fire"
			return "Gathering %d%%" % roundi(_charge * 100.0)
		State.THRUST:
			return "Released"
	if _cooldown > 0.0:
		return "Recovering"
	return "Hold to gather, release to fire"


func _press() -> void:
	var armed := _armed_mine()
	if armed:
		# One mine at a time: pressing again sets it off from afar.
		armed.detonate()
		player.camera_rig.kick_fov(1.5)
		return
	if _state == State.GATHERING or _cooldown > 0.0:
		return
	_state = State.GATHERING
	_charge = 0.0
	_shot = AuraShot.create(get_tree().current_scene, player, power())
	_shot.hold_at(_palm_point(), 0.0)
	_sync_hands()
	_hands.set_overlay(true)


func _hold(delta: float) -> void:
	if _state != State.GATHERING:
		return
	_charge = minf(1.0, _charge + AuraShotModel.charge_rate(power()) * _gather_scale * delta)


func _release() -> void:
	if _state != State.GATHERING:
		return
	if _shot == null or not is_instance_valid(_shot):
		_state = State.IDLE
		return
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
	match _state:
		State.GATHERING:
			_face_aim(delta)
			if is_instance_valid(_shot):
				_shot.hold_at(_palm_point(), _charge)
		State.THRUST:
			_thrust_time += delta
			if _thrust_time < THRUST_TIME * 0.5:
				_face_yaw(_aim_yaw, delta)
			if _thrust_time >= THRUST_TIME:
				_state = State.IDLE
	_sync_hands()
	if _state == State.IDLE and _hands.overlay_on and _hands.at_rest():
		_hands.set_overlay(false)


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
	return AuraShotModel.gather_cost(_charge, power())


func speed_multiplier() -> float:
	return lerpf(1.0, GATHER_SPEED, _hands.w_gather if _hands else 0.0)


## 0..1 gathered (for tests and the HUD).
var charge: float:
	get: return _charge


## The ball in flight most recently thrown (null if none).
var last_shot: AuraShot:
	get: return _shots.back() if not _shots.is_empty() and is_instance_valid(_shots.back()) else null


func _fire() -> void:
	var from := _shot.global_position
	var direction := _hands.aim_direction(from)
	_shot.density_scale = _density_scale
	_shot.reach_scale = _reach_scale
	_shot.seek_rate = _seek_rate
	_shot.half_life = _half_life
	if design:
		_shot.caption = design.ability_name.to_upper() if not design.ability_name.is_empty() else _shot.caption
	match _form:
		&"seeker":
			_shot.speed_scale = SEEKER_SPEED
		&"mine":
			_shot.speed_scale = MINE_SPEED
			_shot.mine = true
			_shot.blast_radius = _blast_radius
			_shot.blast_damage = _blast_damage
	_shot.fire(direction)
	NenSfx.shot_fired(_shot, _charge * power())
	_shots.append(_shot)
	_shot = null
	_state = State.THRUST
	_thrust_time = 0.0
	_cooldown = COOLDOWN
	_aim_yaw = atan2(direction.x, direction.z)
	var force := _charge * minf(potency(), 1.3)
	var back := Vector3(-direction.x, 0.0, -direction.z).normalized()
	player.velocity += back * RECOIL * force * (0.5 if _form == &"seeker" else 1.0)
	player.camera_rig.add_trauma(0.12 + 0.22 * force)
	player.camera_rig.kick_fov(2.0 + 4.0 * force)
	_charge = 0.0
	_sync_hands()


## The mine lying armed, if there is one.
func _armed_mine() -> AuraShot:
	for shot in _shots:
		if is_instance_valid(shot) and shot.is_armed():
			return shot
	return null


## Hands the pose what this frame's state is.
func _sync_hands() -> void:
	_hands.gathering = _state == State.GATHERING
	_hands.charge = _charge
	_hands.thrust_u = _thrust_time / THRUST_TIME if _state == State.THRUST else -1.0


## Midpoint between the palms, a little forward, where the ball sits.
func _palm_point() -> Vector3:
	return _hands.palm_point(AuraShotModel.radius(_charge))


func _face_aim(_delta: float) -> void:
	_hands.face_aim()


func _face_yaw(yaw: float, _delta: float) -> void:
	_hands.face_yaw(yaw)
