extends BtCarrier
## The Body carrier: the aura works on the user's own body. Each use gathers
## inward and then pulses out through the body; every pulse is a contact on
## the user (target = the player), so the move's effects work on them: heal
## closes wounds, shield hardens the skin, a surge... Several pulses can be
## tuned in, each re-gathered from the last.
##
## The look, in beats:
## - Gathering (anticipation): the shoulders lift with a breath in, the body
##   curls a little round its middle, the hands come in to cup the space in
##   front of the solar plexus and the aura is drawn in there from all round
##   (wisps streaming in, a dense knot of smoke building, a hot heart of
##   light; One Point's look at the size of the chest), all in the
##   ability's colour (aura_tint()), opened by its cast flash in the hands.
## - The pulse: the knot is pushed into the body at once. The chest lifts
##   and opens, the arms are thrown down and out with the fingers splayed,
##   the head comes up; light runs up the limbs under the skin (SurgeVisual),
##   a pressure wave and a ring of dust leave the feet.
## - Follow-through: the glow sinks back into the skin and the body settles,
##   or the hands come back in for the next pulse.

## Seconds of the first gathering at the slowest and quickest tuning; later
## pulses re-gather in REGATHER of that.
const GATHER_SLOW := 0.8
const GATHER_FAST := 0.32
const REGATHER := 0.6
## Seconds the pulse's look takes to run through the body.
const PULSE_TIME := 0.55
## Seconds to settle after the last pulse.
const SETTLE := 0.45
## AP per pulse at the middle of the focus tuning.
const PULSE_COST := 6.0

enum Phase { IDLE, GATHER, PULSE, SETTLE }

var _phase := Phase.IDLE
var _t := 0.0
var _gather_time := 0.5
var _pulses_left := 0
var _pulses_total := 1
var _pulse_index := 0
var _charge := 1.0
var _core: OnePointVisual
var _surge: SurgeVisual
var _detail: Node3D
## Pose weights (set in tick, eased in the pose layer).
var _g := 0.0
var _p := 0.0
var _pose_g := 0.0
var _pose_p := 0.0
var _overlay := Callable(self, "_pose_layer")
var _overlay_on := false
var _ik: LimbIK


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"focus", "label": "Focus", "description": "How much of the aura each pulse carries into the body.", "cost": 14.0, "default": 0.5},
		{"id": &"pulses", "label": "Pulses", "description": "How many times it gathers and pulses through the body in one use (1 to 4).", "cost": 12.0, "default": 0.0},
		{"id": &"gather", "label": "Gathering", "description": "How quickly the aura is drawn in before each pulse.", "cost": 8.0, "default": 0.5},
	]


func _begin(charge: float) -> void:
	if _phase != Phase.IDLE and _phase != Phase.SETTLE:
		return
	_charge = clampf(charge, 0.0, 1.0) if charge > 0.0 else 1.0
	_pulses_total = 1 + roundi(param(&"pulses") * 3.0)
	_pulses_left = _pulses_total
	_pulse_index = 0
	_gather_time = windup(lerpf(GATHER_SLOW, GATHER_FAST, param(&"gather")))
	_ensure_visuals()
	_start_gather(_gather_time)
	_set_overlay(true)
	# The tell: the colour flares in the cupped hands as the aura is called in.
	cast_flash(_core_point(), 0.6)


func _start_gather(seconds: float) -> void:
	_phase = Phase.GATHER
	_t = 0.0
	_gather_time = seconds
	_core.flash(0.25 * shown())
	HatsuSfx.carrier(self, &"form", null, shown(), 1.0 + 0.05 * _pulse_index)


func _tick(delta: float) -> void:
	if _phase == Phase.IDLE:
		if _overlay_on and _pose_g < 0.01 and _pose_p < 0.01:
			_set_overlay(false)
		return
	_t += delta
	match _phase:
		Phase.GATHER:
			var k := clampf(_t / _gather_time, 0.0, 1.0)
			_g = k * k * (3.0 - 2.0 * k)
			_p = maxf(0.0, _p - delta / 0.25)
			_core.charge = _g * shown() * visibility()
			_core.wake()
			if k >= 1.0:
				_pulse()
		Phase.PULSE:
			var k := clampf(_t / PULSE_TIME, 0.0, 1.0)
			# Sharp attack, long fall: the push goes through, then sinks in.
			_p = BtPose.ease_out(k / 0.12) if k < 0.12 else 1.0 - pow((k - 0.12) / 0.88, 1.6) * 0.75
			_g = maxf(0.0, _g - delta / 0.12)
			_surge.surge = clampf((1.0 - k) * 1.2, 0.0, 1.0) * 0.9 * shown() * visibility()
			_surge.wake()
			if k >= 1.0:
				if _pulses_left > 0:
					_start_gather(_gather_time * REGATHER)
				else:
					_phase = Phase.SETTLE
					_t = 0.0
		Phase.SETTLE:
			var k := clampf(_t / SETTLE, 0.0, 1.0)
			_p = 0.25 * (1.0 - k)
			_g = 0.0
			_surge.surge = 0.0
			if k >= 1.0:
				_phase = Phase.IDLE
				_p = 0.0


## The knot is pushed into the body: one contact on the user.
func _pulse() -> void:
	_pulses_left -= 1
	_pulse_index += 1
	var cost := PULSE_COST * lerpf(0.6, 1.6, param(&"focus"))
	var strength := lerpf(0.55, 1.0, param(&"focus")) * lerpf(0.6, 1.0, _charge)
	if not pay(cost):
		strength *= 0.3 # Spent: only a weak pulse gets through.
	_phase = Phase.PULSE
	_t = 0.0
	_core.charge = 0.0
	_core.flash(1.0)
	var vis := visibility()
	_surge.flash(0.9 * shown() * vis)
	if player.is_on_floor() and vis > 0.2:
		_surge.land_shock(0.0, 0.35 + 0.35 * strength * shown())
	else:
		player.camera_rig.add_trauma(0.12)
	player.camera_rig.kick_fov(2.0 + 2.0 * strength)
	HatsuSfx.carrier(self, &"contact", player, clampf(strength * shown(), 0.0, 1.0))
	var chest := _chest()
	touch(player, chest, Vector3.UP, player.visual.global_basis.z, strength)


func _release() -> void:
	pass


func _cancel() -> void:
	_phase = Phase.IDLE
	_g = 0.0
	_p = 0.0
	_pose_g = 0.0
	_pose_p = 0.0
	_pulses_left = 0
	if _core:
		_core.charge = 0.0
	if _surge:
		_surge.surge = 0.0
	_set_overlay(false)


func _is_active() -> bool:
	return _phase != Phase.IDLE


func _status_text() -> String:
	match _phase:
		Phase.GATHER:
			return "Drawing the aura in %d%%%s" % [roundi(_g * 100.0), _count_text()]
		Phase.PULSE:
			return "Pulse%s" % _count_text()
	return "Press to pulse the aura through the body"


func _count_text() -> String:
	return " (%d/%d)" % [_pulse_index + (1 if _phase == Phase.GATHER else 0), _pulses_total] if _pulses_total > 1 else ""


# --- Look ------------------------------------------------------------------------------

func _ensure_visuals() -> void:
	if _core:
		return
	_core = OnePointVisual.new()
	_core.player = player
	_core.size = 1.7
	_core.tint = aura_tint()
	_core.anchor = _core_point
	add_child(_core)
	HatsuProperty.dress(_core.glow_material(), property, aura_tint())
	if property != &"plain":
		_detail = HatsuProperty.make_detail(_core, property, 0.22, aura_tint())
	_surge = SurgeVisual.new()
	_surge.player = player
	_surge.tint = aura_tint()
	add_child(_surge)
	if concealment > 0.0 or HatsuProperty.visibility(property) < 0.999:
		on_concealment_changed()


## The middle of the chest, as drawn.
func _chest() -> Vector3:
	return player.global_position + Vector3.UP * 1.15


## Where the knot gathers: in the cupped hands, before the solar plexus.
func _core_point() -> Vector3:
	var forward: Vector3 = player.visual.global_basis.z
	return player.global_position + Vector3.UP * 1.24 + forward * 0.36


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
	_pose_g = lerpf(_pose_g, _g, 1.0 - exp(-14.0 * delta))
	_pose_p = lerpf(_pose_p, _p, 1.0 - exp(-(30.0 if _p > _pose_p else 9.0) * delta))
	var g := _pose_g
	var p := _pose_p
	if g < 0.002 and p < 0.002:
		return
	var tremor := BtPose.tremor(g * g, 1.2)
	# Breath in and a curl round the middle while gathering; the chest thrown
	# up and open by the pulse.
	pose.add_rotation("Spine", Vector3.RIGHT, 3.0 * g - 2.0 * p)
	pose.add_rotation("Spine1", Vector3.RIGHT, 5.0 * g - 6.0 * p)
	pose.add_rotation("Spine2", Vector3.RIGHT, 7.0 * g - 18.0 * p + tremor)
	pose.add_rotation("Neck", Vector3.RIGHT, 9.0 * g - 12.0 * p)
	pose.add_rotation("Head", Vector3.RIGHT, 7.0 * g - 7.0 * p - tremor * 0.5)
	pose.add_crouch(10.0 * g + 4.0 * p)
	var combat: PlayerCombat = player.combat
	if combat and (combat.striking or combat.guarding):
		return
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		# Shoulders rise with the breath in, then drop and set with the pulse.
		pose.add_rotation(prefix + "Shoulder", Vector3.BACK, (5.0 * g - 6.0 * p) * s)
		# The pulse throws the arms down and out, fingers splayed.
		pose.add_rotation(prefix + "Arm", Vector3.BACK, 40.0 * p * s)
		pose.add_rotation(prefix + "Arm", Vector3.RIGHT, 12.0 * p)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -10.0 * p)
		pose.add_rotation(prefix + "Hand", Vector3.BACK, -14.0 * p * s)
	if p > 0.01:
		BtPose.close_hands(pose, -0.25 * p)
	_cup_hands(pose, g)


## The hands come in to cup the knot in front of the solar plexus: palms
## facing each other, fingers curved round it.
func _cup_hands(pose: ProceduralPose, g: float) -> void:
	if g < 0.01:
		return
	if _ik == null:
		_ik = LimbIK.new(pose.get_skeleton())
	if not _ik.valid:
		return
	var xf := _ik.skeleton_transform()
	var unit := 1.0 / xf.basis.get_scale().x
	var core := _ik.to_skeleton(_core_point())
	var w := g * g * (3.0 - 2.0 * g)
	# A lingering fighting stance would pull the hands off the knot.
	for side in 2:
		var held: CombatPose.Arm = pose._frame.arms[side]
		held.weight *= 1.0 - w
	var t := Time.get_ticks_msec() * 0.001
	var breathe := sin(t * 3.0) * 0.01 * unit
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var limb := LimbIK.Limb.LEFT_ARM if side == 0 else LimbIK.Limb.RIGHT_ARM
		var goal := core + Vector3(s * (0.13 * unit + breathe), -0.01 * unit, -0.03 * unit)
		var fingers := Vector3(-s * 0.35, 0.25, 0.9).normalized()
		var palm := Vector3(-s, 0.1, 0.0).normalized()
		var turned := _ik.reach(pose, limb, goal, Vector3(s * 1.0, -1.0, -0.4), w, fingers, palm)
		_ik.curl_fingers(pose, side, turned, [28.0, 34.0, 40.0, 46.0, 12.0], w)
