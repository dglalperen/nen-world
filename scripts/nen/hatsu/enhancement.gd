extends HatsuTechnique
## Enhancement's basic technique, "Surge": pour aura into the body itself.
##
## Hold V: over a short ramp the body is reinforced through and through.
## Strength, speed and jump rise (scaled by affinity: an Enhancer gets all of
## it, a Conjurer 60%), and wounds close faster. It costs a steady stream of
## aura. Let go and the body eases back down.
##
## It should look like a body under pressure: the shroud is drawn in tight
## and brightens, the skin glows from within and the air around it wavers
## (SurgeVisual); the stance tenses (chest up, shoulders set and down, knees
## soft, hands closing); sprinting feet kick up dust and a hard landing
## cracks the air.
##
## Forms (HatsuForms): "surge" is the above, tuned by the design (might,
## swiftness, mending, economy). "one_point" pours everything into the right
## fist instead: hold V and the aura pools there (OnePointVisual), the rest of
## the body thins and slows; the next blow the right fist lands carries all of
## it at once and spends it, so it has to be gathered again.

## Seconds to reach full surge, and to let it go.
const RAMP_UP := 0.35
const RAMP_DOWN := 0.6
## Multiplier gains at full surge and full affinity (1 + gain × power).
const STRENGTH_GAIN := 1.5
const SPEED_GAIN := 0.4
const JUMP_GAIN := 0.55
## Extra combat health per second at full surge and affinity.
const REGEN := 12.0
## AP per second at full surge.
const COST := 7.0
## Landings faster than this (m/s) crack the air. A plain jump lands at ~9.
const LAND_SHOCK_SPEED := 8.0
## Planar speed (m/s) above which footfalls kick dust.
const DUST_SPEED := 5.0
## Strength of the pressure pulse when the surge clenches on (a landing shock is 0.35..1.3).
const ONSET_SHOCK := 0.4
## Radius (m) and impulse (N·s) of a landing shock on loose objects.
const SHOCK_RADIUS := 3.0
const SHOCK_IMPULSE := 40.0

var _held := false
var _ramp := 0.0
var _visual: SurgeVisual
var _overlay := Callable(self, "_pose_layer")
var _overlay_on := false
var _pose_w := 0.0
var _finger_bones := {}
## The design's form and the numbers it tunes (the constants without a design).
var _form := &"surge"
var _strength_gain := STRENGTH_GAIN
var _speed_gain := SPEED_GAIN
var _jump_gain := JUMP_GAIN
var _regen := REGEN
var _cost := COST
var _ramp_up := RAMP_UP
var _point: OnePointVisual
var _combat_bound := false

## One Point: strength of a right-fist blow at full gather and potency 1, the
## share of top speed the thinned body keeps, and its upkeep (AP/s).
const POINT_GAIN := 2.6
const POINT_SLOW := 0.82
const POINT_COST := 5.0


func _ready() -> void:
	player.landed.connect(_on_landed)


func on_design_changed() -> void:
	cancel()
	_form = form()
	_strength_gain = tuned(&"might", 0.9, 2.1, STRENGTH_GAIN)
	_speed_gain = tuned(&"swiftness", 0.2, 0.6, SPEED_GAIN)
	_jump_gain = tuned(&"swiftness", 0.3, 0.8, JUMP_GAIN)
	_regen = tuned(&"mending", 0.0, 24.0, REGEN)
	_cost = tuned(&"economy", 10.0, 4.0, COST)
	_ramp_up = RAMP_UP
	if _form == &"one_point":
		_strength_gain = POINT_GAIN * lerpf(0.6, 1.25, design.param(&"concentration"))
		_ramp_up = lerpf(0.9, 0.25, design.param(&"gather"))
		_cost = POINT_COST


func technique_name() -> String:
	return "One Point" if _form == &"one_point" else "Surge"


func _status_text() -> String:
	if _form == &"one_point":
		if _held:
			return "Fist charged: land a right" if _ramp >= 1.0 else "Gathering into the fist %d%%" % roundi(_ramp * 100.0)
		if _ramp > 0.0:
			return "Letting it go"
		return "Hold to gather everything into the right fist"
	if _held:
		return "Surge" if _ramp >= 1.0 else "Surging %d%%" % roundi(_ramp * 100.0)
	if _ramp > 0.0:
		return "Easing down"
	return "Hold to reinforce the body"


func _press() -> void:
	_held = true
	_bind_combat()
	if _form == &"one_point":
		_ensure_point()
		_point.flash(0.6 * _shown())
		player.camera_rig.add_trauma(0.06)
		_set_overlay(true)
		NenSfx.play(&"surge_on", player, NenSfx.strength_db(_shown(), 8.0) - 4.0, 1.12)
		return
	_ensure_visual()
	# The body clenches: a pulse of pressure off the skin and a ring of dust.
	if player.is_on_floor():
		_visual.land_shock(0.0, ONSET_SHOCK * _shown())
	else:
		_visual.flash(0.9 * _shown())
	player.camera_rig.add_trauma(0.1 + 0.1 * _shown())
	player.camera_rig.kick_fov(2.5 * _shown())
	_set_overlay(true)
	NenSfx.play(&"surge_on", player, NenSfx.strength_db(_shown(), 8.0))


func _release() -> void:
	_held = false
	if _ramp > 0.25:
		NenSfx.play(&"surge_off", player, NenSfx.strength_db(_ramp * _shown(), 8.0))


func tick(delta: float) -> void:
	var before := _ramp
	if _held:
		_ramp = minf(1.0, _ramp + delta / _ramp_up)
	else:
		_ramp = maxf(0.0, _ramp - delta / RAMP_DOWN)
	if _ramp <= 0.0 and before <= 0.0:
		if _overlay_on and _pose_w < 0.01:
			_set_overlay(false)
		return
	var w := surge
	if _form == &"one_point":
		if _point:
			_point.charge = w * _shown() * visibility()
			_point.wake()
		return
	var combat := player.combat
	if combat and w > 0.0:
		combat.health = minf(combat.max_health, combat.health + _regen * potency() * w * delta)
	if _visual:
		# The look follows the effect: a 60% Surge glows at 60%. Under In it
		# fades for the naked eye (Gyo sees it again).
		_visual.surge = w * _shown() * visibility()
		var planar := Vector2(player.velocity.x, player.velocity.z).length()
		_visual.footfalls_enabled = w > 0.4 and player.is_on_floor() and planar > DUST_SPEED
		_visual.footfall_strength = clampf((planar - DUST_SPEED) / 5.0, 0.0, 1.0) * _shown()
		_visual.wake()


func cancel() -> void:
	_held = false
	_ramp = 0.0
	_pose_w = 0.0
	if _visual:
		_visual.surge = 0.0
		_visual.footfalls_enabled = false
	if _point:
		_point.charge = 0.0
	_set_overlay(false)


func is_active() -> bool:
	return _held or _ramp > 0.0


## 0..1 eased surge (the ramp shaped so it bites, then settles).
var surge: float:
	get: return smoothstep(0.0, 1.0, _ramp)


func drain_per_second() -> float:
	return _cost * surge


func strength_multiplier() -> float:
	if _form == &"one_point":
		# Only the right fist has it: pushes and left-hand blows have nothing.
		return 1.0 + _strength_gain * potency() * surge if _right_fist_striking() else 1.0
	return 1.0 + _strength_gain * potency() * surge


func speed_multiplier() -> float:
	if _form == &"one_point":
		return lerpf(1.0, POINT_SLOW, surge)
	return 1.0 + _speed_gain * potency() * surge


func jump_multiplier() -> float:
	if _form == &"one_point":
		return 1.0
	return 1.0 + _jump_gain * potency() * surge


## How strongly the effect shows: potency, but a condition-boosted surge
## glows brighter only up to a point.
func _shown() -> float:
	return minf(potency(), 1.35)


func _right_fist_striking() -> bool:
	var combat := player.combat
	return combat != null and combat.striking and combat.seq.current != null \
		and combat.seq.current.region == AuraFlow.Region.RIGHT_ARM


func _ensure_point() -> void:
	if _point:
		return
	_point = OnePointVisual.new()
	_point.player = player
	add_child(_point)


func _bind_combat() -> void:
	if _combat_bound or player.combat == null:
		return
	_combat_bound = true
	player.combat.struck.connect(_on_struck)


## One Point: a right-fist blow that lands carries the whole gathered charge
## and spends it; it must be gathered again.
func _on_struck(_target: Object, _result: DamageModel.Result) -> void:
	if _form != &"one_point" or _ramp < 0.2 or nen.hatsu != self:
		return
	var combat := player.combat
	if combat.seq.current == null or combat.seq.current.region != AuraFlow.Region.RIGHT_ARM:
		return
	var w := surge * _shown()
	var at := combat.fist_position(1)
	if _point:
		_point.discharge(at, w)
	player.camera_rig.add_trauma(0.2 + 0.3 * w)
	player.camera_rig.kick_fov(3.0 * w)
	NenSfx.play(&"surge_land", at, NenSfx.strength_db(w, 9.0), 1.2)
	_ramp = 0.0


func _ensure_visual() -> void:
	if _visual:
		return
	_visual = SurgeVisual.new()
	_visual.player = player
	add_child(_visual)


func _on_landed(impact: float) -> void:
	if _form == &"one_point":
		return
	var w := surge
	if w < 0.3 or impact < LAND_SHOCK_SPEED or _visual == null:
		return
	var strength := clampf((impact - LAND_SHOCK_SPEED) / 5.0 + 0.35, 0.35, 1.3) * w * _shown()
	_visual.land_shock(impact, strength)
	_shove_loose_objects(strength)
	NenSfx.play(&"surge_land", player.global_position, NenSfx.strength_db(strength / 1.3, 9.0), 1.08 - 0.12 * strength)


## The landing's pressure wave pushes light things away along the ground.
func _shove_loose_objects(strength: float) -> void:
	var shape := SphereShape3D.new()
	shape.radius = SHOCK_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3.UP * 0.5)
	query.exclude = [player.get_rid()]
	var centre := player.global_position
	for hit in player.get_world_3d().direct_space_state.intersect_shape(query, 24):
		var rigid := hit.collider as RigidBody3D
		if rigid == null:
			continue
		var offset := rigid.global_position - centre
		var falloff := 1.0 - clampf(offset.length() / SHOCK_RADIUS, 0.0, 1.0)
		var direction := (Vector3(offset.x, 0.0, offset.z).normalized() + Vector3.UP * 0.5).normalized()
		rigid.apply_central_impulse(direction * SHOCK_IMPULSE * strength * falloff * falloff)


func _set_overlay(on: bool) -> void:
	if on == _overlay_on:
		return
	_overlay_on = on
	if on:
		player.animator.pose.add_overlay(_overlay)
	else:
		player.animator.pose.remove_overlay(_overlay)


## The tensed stance. Skeleton space: +X the character's left, +Y up, +Z forward.
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	_pose_w = lerpf(_pose_w, surge, 1.0 - exp(-10.0 * delta))
	var w := _pose_w
	if w < 0.001:
		return
	if _form == &"one_point":
		_point_pose(pose, w)
		return
	var t := Time.get_ticks_msec() * 0.001
	# A fine tremor of held tension, much smaller than Ren's.
	var tremor := (sin(t * 47.0) + 0.6 * sin(t * 71.0 + 1.3)) * 0.35 * w
	# Chest up and open; the lower back sets slightly forward, ready.
	pose.add_rotation("Spine", Vector3.RIGHT, 3.0 * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, -2.0 * w)
	pose.add_rotation("Spine2", Vector3.RIGHT, -6.0 * w + tremor)
	pose.add_rotation("Neck", Vector3.RIGHT, 5.0 * w)
	pose.add_rotation("Head", Vector3.RIGHT, 2.0 * w - tremor * 0.5)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		# Shoulders set: down and back.
		pose.add_rotation(prefix + "Shoulder", Vector3.BACK, -6.0 * s * w)
		pose.add_rotation(prefix + "Shoulder", Vector3.UP, 5.0 * s * w)
		# Arms flare a little off the ribs, elbows soft.
		pose.add_rotation(prefix + "Arm", Vector3.BACK, 9.0 * s * w)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -18.0 * w + tremor * s)
	# Bent knees with the hips lowered to match, so the feet stay planted.
	pose.add_crouch(7.0 * w)
	var combat := player.combat
	if combat == null or not (combat.striking or combat.guarding):
		_close_hands(pose, 0.85 * w)


## One Point's stance: the right fist chambered at the ribs and shaking
## with what is packed into it, the right shoulder drawn back, the left
## forearm up in front as a guard. Strikes and guard take the arms over.
func _point_pose(pose: ProceduralPose, w: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var tremor := (sin(t * 61.0) + 0.5 * sin(t * 89.0 + 0.4)) * 1.1 * w
	pose.add_rotation("Spine1", Vector3.UP, -5.0 * w)
	pose.add_rotation("Spine2", Vector3.UP, -9.0 * w)
	pose.add_rotation("Spine2", Vector3.RIGHT, 3.0 * w)
	pose.add_rotation("Neck", Vector3.UP, 8.0 * w)
	pose.add_crouch(8.0 * w)
	var combat := player.combat
	if combat and (combat.striking or combat.guarding):
		return
	pose.add_rotation("RightShoulder", Vector3.UP, 6.0 * w)
	pose.add_rotation("RightArm", Vector3.RIGHT, 28.0 * w)
	pose.add_rotation("RightArm", Vector3.BACK, -6.0 * w)
	pose.add_rotation("RightForeArm", Vector3.RIGHT, -100.0 * w + tremor)
	pose.add_rotation("RightHand", Vector3.BACK, tremor * 0.8)
	pose.add_rotation("LeftArm", Vector3.RIGHT, -38.0 * w)
	pose.add_rotation("LeftArm", Vector3.BACK, 10.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.RIGHT, -72.0 * w)
	pose.add_rotation("LeftForeArm", Vector3.UP, -20.0 * w)
	_close_hands(pose, w)


## Fingers curl around the knuckle line, as ProceduralPose closes a fist.
func _close_hands(pose: ProceduralPose, curl: float) -> void:
	var skeleton := pose.get_skeleton()
	if skeleton == null:
		return
	if _finger_bones.is_empty():
		for prefix: String in ["Left", "Right"]:
			_finger_bones[prefix] = [skeleton.find_bone("mixamorig_%sHandIndex1" % prefix),
				skeleton.find_bone("mixamorig_%sHandPinky1" % prefix)]
	for side in 2:
		var prefix := "Left" if side == 0 else "Right"
		var ends: Array = _finger_bones[prefix]
		if ends[0] < 0 or ends[1] < 0:
			continue
		var knuckles := (skeleton.get_bone_global_pose(ends[1]).origin - skeleton.get_bone_global_pose(ends[0]).origin).normalized()
		var sign := 1.0 if side == 0 else -1.0
		for finger: String in ProceduralPose.FINGERS:
			for j in 3:
				pose.add_rotation("%sHand%s%d" % [prefix, finger, j + 1], knuckles, sign * ProceduralPose.FINGER_CURL[j] * curl)
		for j in 3:
			pose.add_rotation("%sHandThumb%d" % [prefix, j + 1], knuckles, sign * ProceduralPose.THUMB_CURL[j] * curl)
