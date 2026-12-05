extends BtCarrier
## The Strike carrier: the next few blows carry the ability. Press and the
## aura is driven down the arms into both fists, which stay lit with it for a
## while; every blow that lands spends one charge into what it hit (a contact
## at the knuckles), until the charges are spent or the time runs out.
##
## The look, in beats:
## - Ignition (anticipation): the fists come together before the chest,
##   knuckles meeting, the shoulders hunch round them; then they are torn
##   apart to the sides and light on the instant (a cast flash in the
##   ability's colour and a knot of smoke on each, wisps drawn in), with a
##   fine shake through the arms.
## - Armed: each fist carries a churning knot (One Point's look, smaller, in
##   the property's dress) that thins as charges are spent; a fast fist drags
##   a wake of smoke behind it.
## - A blow lands: the knot bursts into the target (flash, spray of smoke, a
##   thump), then the fist slowly re-gathers what charge is left.
## - Spent or expired: the knots gutter out.

## Seconds of the ignition, and when in it the fists light.
const IGNITE_TIME := 0.42
const IGNITE_AT := 0.22
## Seconds the knots take to gutter out.
const FADE_TIME := 0.45
## AP per charged blow at the middle of the density tuning. 2.5 -> 3.2:
## the cheapest damage per AP of any carrier by far in the duel sim (each
## blow carries the move's whole effect on top of the fist's own), which
## kept Enhancement's random designs the strongest of the six types.
const BLOW_COST := 3.2
## A fist moving faster than this (m/s) drags a wake.
const WAKE_SPEED := 2.5

enum Phase { IDLE, IGNITE, ARMED, FADE }

var _phase := Phase.IDLE
var _t := 0.0
var _time_left := 0.0
var _blows := 0
var _blows_total := 3
var _fists: Array[OnePointVisual] = []
var _wakes: Array[GPUParticles3D] = []
var _details: Array[Node3D] = []
var _prev_fist: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _bound := false
var _level := 0.0
var _fade_from := 0.0
## Pose weights: the ignition's clench (0..1..0) and the armed hold.
var _clench := 0.0
var _armed_w := 0.0
var _pose_clench := 0.0
var _pose_armed := 0.0
var _tear := 0.0
var _overlay := Callable(self, "_pose_layer")
var _overlay_on := false
var _ik: LimbIK


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"blows", "label": "Blows", "description": "How many landed blows it lasts for (1 to 5).", "cost": 14.0, "default": 0.5},
		{"id": &"linger", "label": "Linger", "description": "How long the fists stay charged before it fades.", "cost": 8.0, "default": 0.5},
		{"id": &"density", "label": "Density", "description": "How much of the ability each blow carries.", "cost": 14.0, "default": 0.5},
	]


func _ready() -> void:
	if player.combat:
		_bound = true
		player.combat.struck.connect(_on_struck)


func _begin(_charge: float) -> void:
	if _phase == Phase.IGNITE:
		return
	var total := 1 + roundi(param(&"blows") * 4.0)
	var cost := BLOW_COST * total * lerpf(0.6, 1.5, param(&"density"))
	if not pay(cost):
		NenSfx.play(&"ko_fizzle", player, -8.0, 0.8)
		return
	_blows_total = total
	_blows = total
	_time_left = lerpf(4.0, 14.0, param(&"linger"))
	_phase = Phase.IGNITE
	_t = 0.0
	_ensure_visuals()
	_set_overlay(true)
	HatsuSfx.carrier(self, &"form", null, shown())


func _tick(delta: float) -> void:
	if _phase == Phase.IDLE:
		if _overlay_on and _pose_clench < 0.01 and _pose_armed < 0.01:
			_set_overlay(false)
		return
	_t += delta
	var target_level := 0.0
	match _phase:
		Phase.IGNITE:
			_clench = BtPose.bump(_t / IGNITE_AT * 0.5) if _t < IGNITE_AT else 0.0
			_tear = clampf((_t - IGNITE_AT) / (IGNITE_TIME - IGNITE_AT), 0.0, 1.0) if _t >= IGNITE_AT else 0.0
			_armed_w = _tear
			if _t >= IGNITE_AT and _level <= 0.0:
				_ignite()
			target_level = 1.0 if _t >= IGNITE_AT else 0.0
			if _t >= IGNITE_TIME:
				_phase = Phase.ARMED
				_tear = 0.0
		Phase.ARMED:
			_clench = 0.0
			_armed_w = 1.0
			_time_left -= delta
			target_level = _charge_level()
			if _time_left <= 0.0 or _blows <= 0:
				_phase = Phase.FADE
				_t = 0.0
				_fade_from = _level
				HatsuSfx.carrier(self, &"end", null, shown())
		Phase.FADE:
			var k := clampf(_t / FADE_TIME, 0.0, 1.0)
			_armed_w = 1.0 - k
			target_level = 0.0
			if k >= 1.0:
				_phase = Phase.IDLE
				_level = 0.0
				_armed_w = 0.0
				for fist in _fists:
					fist.charge = 0.0
				for wake in _wakes:
					wake.emitting = false
				return
	_level = target_level if _phase != Phase.FADE else _fade_from * (1.0 - clampf(_t / FADE_TIME, 0.0, 1.0))
	var vis := visibility()
	for side in _fists.size():
		_fists[side].charge = _level * 0.62 * shown() * vis
		_fists[side].wake()
	_step_wakes(delta, vis)


## The knots thin as the charges are spent (never quite out while any remain).
func _charge_level() -> float:
	return lerpf(0.45, 1.0, float(_blows) / float(maxi(_blows_total, 1))) if _blows > 0 else 0.0


func _ignite() -> void:
	_level = 1.0
	for fist in _fists:
		fist.flash(0.9 * shown() * visibility())
	# The tell, in the ability's colour, on both fists as they light.
	if player.combat:
		for side in 2:
			cast_flash(player.combat.fist_position(side), 0.42)
	else:
		cast_flash(player.global_position + Vector3.UP * 1.2 + player.visual.global_basis.z * 0.35, 0.55)
	player.camera_rig.add_trauma(0.08)
	player.camera_rig.kick_fov(1.5)
	NenSfx.play(&"ko_full", player, NenSfx.strength_db(shown(), 6.0) - 4.0, 1.1)


## A landed blow spends one charge into what it hit.
func _on_struck(target: Object, _result: DamageModel.Result) -> void:
	if _phase != Phase.ARMED and _phase != Phase.IGNITE or _blows <= 0 or not (target is Node3D):
		return
	var combat: PlayerCombat = player.combat
	var side: int = combat.seq.current.side if combat.seq.current else 1
	var at := combat.fist_position(side)
	var facing: Vector3 = player.visual.global_basis.z
	var direction := (facing + Vector3.UP * 0.12).normalized()
	_blows -= 1
	var strength := lerpf(0.6, 1.3, param(&"density"))
	touch(target as Node3D, at, -direction, direction, strength)
	if side < _fists.size():
		_fists[side].discharge(at, strength * shown() * visibility())
	player.camera_rig.add_trauma(0.1 + 0.1 * strength)
	HatsuSfx.carrier(self, &"contact", at, clampf(strength * shown(), 0.0, 1.0))


func _release() -> void:
	pass


func _cancel() -> void:
	_phase = Phase.IDLE
	_blows = 0
	_level = 0.0
	_clench = 0.0
	_armed_w = 0.0
	_pose_clench = 0.0
	_pose_armed = 0.0
	for fist in _fists:
		fist.charge = 0.0
	for wake in _wakes:
		wake.emitting = false
	_set_overlay(false)


func _is_active() -> bool:
	return _phase != Phase.IDLE


func _status_text() -> String:
	match _phase:
		Phase.IGNITE:
			return "Driving the aura into the fists"
		Phase.ARMED:
			return "Charged blows %d/%d · %.1f s" % [_blows, _blows_total, maxf(_time_left, 0.0)]
		Phase.FADE:
			return "The charge fades"
	return "Press to charge the next blows"


# --- Look ------------------------------------------------------------------------------

func _ensure_visuals() -> void:
	if not _fists.is_empty():
		return
	for side in 2:
		var fist := OnePointVisual.new()
		fist.player = player
		fist.fist = side
		fist.tint = aura_tint()
		fist.size = 0.85
		add_child(fist)
		HatsuProperty.dress(fist.glow_material(), property, aura_tint())
		if property != &"plain":
			var detail := HatsuProperty.make_detail(fist, property, 0.1, aura_tint())
			if detail:
				_details.append(detail)
		_fists.append(fist)
		_wakes.append(_make_wake())
	if concealment > 0.0 or HatsuProperty.visibility(property) < 0.999:
		on_concealment_changed()


## A wake of smoke shed in world space behind a fast fist.
func _make_wake() -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.05
	process.direction = Vector3.UP
	process.spread = 180.0
	process.initial_velocity_min = 0.05
	process.initial_velocity_max = 0.25
	process.gravity = Vector3(0, 0.35, 0)
	process.damping_min = 1.5
	process.damping_max = 3.0
	process.scale_min = 0.6
	process.scale_max = 1.2
	process.scale_curve = AuraVisual.curve_texture([Vector2(0, 0.5), Vector2(0.3, 1.0), Vector2(1, 1.6)])
	process.color = Color(HatsuTint.haze(aura_tint()), 0.38)
	process.color_ramp = AuraVisual.fade_ramp()
	process.angle_min = 0.0
	process.angle_max = 360.0
	var wake := GPUParticles3D.new()
	wake.amount = 48
	wake.lifetime = 0.45
	wake.local_coords = false
	wake.process_material = process
	wake.draw_pass_1 = AuraVisual.particle_quad(0.11, 1.2)
	wake.visibility_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wake.emitting = false
	wake.top_level = true
	add_child(wake)
	return wake


func _step_wakes(delta: float, vis: float) -> void:
	if player.combat == null:
		return
	for side in _wakes.size():
		var at: Vector3 = player.combat.fist_position(side)
		var speed := 0.0
		if _prev_fist[side].is_finite() and delta > 0.0:
			speed = at.distance_to(_prev_fist[side]) / delta
		_prev_fist[side] = at
		var wake := _wakes[side]
		wake.global_position = at
		wake.emitting = _level > 0.05 and speed > WAKE_SPEED and vis > 0.05
		wake.amount_ratio = clampf(speed / 9.0, 0.3, 1.0)


func _set_overlay(on: bool) -> void:
	if on == _overlay_on:
		return
	_overlay_on = on
	if on:
		player.animator.pose.add_overlay(_overlay)
	else:
		player.animator.pose.remove_overlay(_overlay)


func _exit_tree() -> void:
	_set_overlay(false)


## ProceduralPose overlay (skeleton space: +X left, +Y up, +Z forward).
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	_pose_clench = lerpf(_pose_clench, _clench, 1.0 - exp(-22.0 * delta))
	_pose_armed = lerpf(_pose_armed, _armed_w, 1.0 - exp(-10.0 * delta))
	var c := _pose_clench
	var a := _pose_armed
	if c < 0.002 and a < 0.002:
		return
	var tear := BtPose.bump(_tear)
	var tremor := BtPose.tremor(a, 1.4) * 1.6
	# Hunched round the fists, then the chest snaps open as they tear apart.
	pose.add_rotation("Spine1", Vector3.RIGHT, 4.0 * c - 3.0 * tear)
	pose.add_rotation("Spine2", Vector3.RIGHT, 8.0 * c - 7.0 * tear + 2.0 * a)
	pose.add_rotation("Neck", Vector3.RIGHT, 6.0 * c - 3.0 * tear)
	pose.add_crouch(6.0 * c + 4.0 * a + 4.0 * tear)
	var combat: PlayerCombat = player.combat
	if combat and (combat.striking or combat.guarding):
		return
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "Shoulder", Vector3.BACK, 7.0 * c * s - 4.0 * a * s)
		pose.add_rotation(prefix + "Shoulder", Vector3.UP, -6.0 * c * s)
		# Torn apart: the arms fling down and out, then settle into a ready hold.
		pose.add_rotation(prefix + "Arm", Vector3.BACK, (22.0 * tear + 10.0 * a) * s + tremor * s * 0.5)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -30.0 * a + tremor)
	BtPose.close_hands(pose, maxf(c, a))
	_meet_fists(pose, c)


## Ignition: the fists meet before the chest, knuckles together.
func _meet_fists(pose: ProceduralPose, c: float) -> void:
	if c < 0.01:
		return
	if _ik == null:
		_ik = LimbIK.new(pose.get_skeleton())
	if not _ik.valid:
		return
	var unit := 1.0 / _ik.skeleton_transform().basis.get_scale().x
	var forward: Vector3 = player.visual.global_basis.z
	var meet := _ik.to_skeleton(player.global_position + Vector3.UP * 1.22 + forward * 0.32)
	var w := c * c * (3.0 - 2.0 * c)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var limb := LimbIK.Limb.LEFT_ARM if side == 0 else LimbIK.Limb.RIGHT_ARM
		var goal := meet + Vector3(s * 0.075 * unit, 0.0, -0.06 * unit)
		_ik.reach(pose, limb, goal, Vector3(s, -0.6, -0.5), w, Vector3(-s, 0.0, 0.25).normalized(), Vector3(0, -1, 0.2).normalized())
