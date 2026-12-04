extends RefCounted
## Moveset and defence playtest, driven through the real inputs:
## 1. kick poses from the side and front, each caught at anticipation, snap
##    and follow-through (low kick, roundhouse, axe kick), plus Ryu in the leg;
## 2. kicks on a training dummy (low kick to the legs, roundhouse, axe kick),
##    and the jab, cross, kick string;
## 3. a missed axe kick: whiff recovery, no step out of it;
## 4. the dash-in strike out of an aura step;
## 5. the air strike and the stomp from a jump, with its landing recovery;
## 6. grab and throw on a dummy (lift, hurl);
## 7. parry (white flash) with the counter that follows on a dummy;
## 8. guard wear on the meter, then a guard break (reeling, GUARD BROKEN).
## Screenshots freeze time so each key pose is caught exactly.
##   godot --path . -- --autotest=<dir> --suite=combat_moves

var t
var player: Player
var combat: PlayerCombat
var rig: CameraRig
var _started: Array[StringName] = []
var _last_struck: DamageModel.Result
var _counters := 0
var _grabbed := 0


func run(t_) -> void:
	t = t_
	player = t.player
	combat = player.combat
	rig = player.camera_rig
	combat.strike_started.connect(func(m: StrikeMove) -> void:
		_started.append(m.id)
		t.log_line("strike %s" % m.id))
	combat.struck.connect(_on_struck)
	combat.counter_landed.connect(func(_target: Object) -> void: _counters += 1)
	combat.grabbed.connect(func(_target: Object) -> void: _grabbed += 1)
	await _kick_poses()
	await _kicks_on_dummy()
	await _whiff()
	await _dash_strike()
	await _air_moves()
	await _grab_and_throw()
	await _parry_and_counter()
	await _guard_wear_and_break()
	Input.action_release("guard")
	combat.guard.reset()
	await t.wait(0.3)


func _check(ok: bool, label: String, detail := "") -> void:
	t.log_line("%s %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])


func _kick_poses() -> void:
	var spot := Vector3(2.0, 0, 11.0)
	# Camera yaws relative to where the body faces once the move is out:
	# the kicking (right) side, and three-quarters from the front.
	var side := PI * 0.5
	var front := -0.55
	player.teleport(spot, PI)
	rig.distance = 2.8
	rig.set_view(0.0, deg_to_rad(-10))
	await t.wait(0.8)
	await _throw("kick", &"low_kick", side)
	await _shot_at(0.05, "m01_low_kick_load")
	await _shot_at(0.15, "m02_low_kick_snap")
	await _shot_at(0.2, "m03_low_kick_follow")
	await t.wait(1.0)
	var rest_leg := player.nen.density(AuraFlow.Region.RIGHT_LEG)
	player.teleport(spot, PI)
	await t.wait(0.4)
	# Forward + kick from neutral: the roundhouse.
	Input.action_press("move_forward")
	await _throw("kick", &"roundhouse", side)
	Input.action_release("move_forward")
	await _shot_at(0.12, "m04_roundhouse_chamber")
	var leg_mid := player.nen.density(AuraFlow.Region.RIGHT_LEG)
	await _shot_at(0.25, "m05_roundhouse_extended")
	await _shot_at(0.42, "m06_roundhouse_rechamber")
	_check(leg_mid > rest_leg * 1.2, "a kick pulls Ryu into the kicking leg", "right leg %.2f -> %.2f" % [rest_leg, leg_mid])
	await t.wait(1.0)
	player.teleport(spot, PI)
	await t.wait(0.4)
	Input.action_press("move_forward")
	await _throw("kick", &"roundhouse", front)
	Input.action_release("move_forward")
	await _shot_at(0.25, "m07_roundhouse_front")
	await t.wait(1.0)
	player.teleport(spot, PI)
	await t.wait(0.4)
	Input.action_press("guard")
	await t.wait(0.1)
	await _throw("kick", &"axe_kick", side)
	Input.action_release("guard")
	await _shot_at(0.28, "m08_axe_kick_raised")
	await _shot_at(0.42, "m09_axe_kick_chop")
	await t.wait(1.6)


func _kicks_on_dummy() -> void:
	var dummy := _dummy(0)
	_stand_before(dummy, 1.0)
	rig.distance = 3.2
	await t.wait(1.0)
	_last_struck = null
	t.press_once("kick")
	await t.wait(0.5)
	var low_at := combat.last_strike.point.y - dummy.global_position.y if combat.last_strike else -1.0
	_check(_last_struck != null and low_at > 0.0 and low_at < 0.75, "the low kick lands low (legs / hips)",
		"%s at %.2f m" % [_region(_last_struck), low_at])
	await t.wait(0.6)
	_stand_before(dummy, 1.2)
	await t.wait(0.6)
	_started.clear()
	for action in ["attack", "attack", "kick"]:
		t.press_once(action)
		await t.wait(0.26 if action == "attack" else 0.12)
	await t.wait(0.12)
	await _freeze_shot("m10_string_roundhouse_on_dummy")
	_check(_started == [&"jab", &"cross", &"roundhouse"], "jab, cross, kick strings into the roundhouse", str(_started))
	await t.wait(1.2)
	_last_struck = null
	_stand_before(dummy, 1.0)
	await t.wait(0.6)
	Input.action_press("guard")
	await t.wait(0.05)
	t.press_once("kick")
	await t.wait(0.1)
	Input.action_release("guard")
	await t.wait_until(func() -> bool: return _last_struck != null, 1.0)
	await _freeze_shot("m11_axe_kick_on_dummy")
	_check(_last_struck != null and _last_struck.damage > 0.0, "the axe kick lands", "%.1f" % (_last_struck.damage if _last_struck else -1.0))
	await t.wait(2.0)


func _whiff() -> void:
	player.teleport(Vector3(2.0, 0, 11.0), PI)
	rig.set_view(deg_to_rad(-90), deg_to_rad(-8))
	await t.wait(0.5)
	Input.action_press("guard")
	await t.wait(0.05)
	t.press_once("kick")
	await t.wait(0.1)
	Input.action_release("guard")
	await t.wait_until(func() -> bool: return combat.seq.in_whiff_recovery(), 1.2)
	_check(combat.seq.in_whiff_recovery(), "a missed axe kick earns whiff recovery", "extra %.2f s" % combat.seq.whiff_extra)
	_check(not combat.can_dodge(), "no stepping out of a whiff")
	await _freeze_shot("m12_axe_whiff_recovery")
	await t.wait(1.2)


func _dash_strike() -> void:
	var dummy := _dummy(1)
	_stand_before(dummy, 2.8)
	rig.distance = 3.4
	await t.wait(0.8)
	var start := player.global_position
	Input.action_press("move_forward")
	await t.wait(0.05)
	t.press_once("dodge")
	await t.wait(0.08)
	Input.action_release("move_forward")
	_last_struck = null
	t.press_once("attack")
	await t.wait_until(func() -> bool: return combat.striking and combat.seq.current.id == &"dash_strike" and combat.seq.time > 0.1, 1.0)
	await _freeze_shot("m13_dash_strike")
	await t.wait(0.4)
	_check(_started.back() == &"dash_strike", "a strike out of the aura step is the dash-in strike", str(_started.back()))
	_check(_last_struck != null, "and it reaches a dummy 2.8 m away", "travelled %.2f m" % start.distance_to(player.global_position))
	await t.wait(1.0)


func _air_moves() -> void:
	player.teleport(Vector3(2.0, 0, 11.0), PI)
	rig.distance = 3.4
	rig.set_view(deg_to_rad(-90), deg_to_rad(-6))
	await t.wait(0.6)
	Input.action_press("jump") # Held: a full jump, not a hop.
	await t.wait(0.2)
	t.press_once("attack")
	await t.wait_until(func() -> bool: return combat.striking and combat.seq.time > 0.14, 1.0)
	await _freeze_shot("m14_air_strike")
	_check(_started.back() == &"air_strike", "a strike in the air is the air strike", str(_started.back()))
	Input.action_release("jump")
	await t.wait(1.4)
	Input.action_press("jump")
	await t.wait(0.3)
	t.press_once("kick")
	Input.action_release("jump")
	await t.wait_until(func() -> bool: return combat.striking and combat.seq.time > 0.12, 1.0)
	await _freeze_shot("m15_stomp_rising")
	await t.wait_until(func() -> bool: return player.velocity.y < -10.0 or player.is_on_floor(), 1.0)
	await _freeze_shot("m16_stomp_plunge")
	await t.wait_until(func() -> bool: return player.is_on_floor(), 1.5)
	await t.wait(0.06)
	await _freeze_shot("m17_stomp_landing")
	_check(player.moves.state == PlayerMoves.State.HARD_LAND, "the stomp ends on a punishable landing recovery",
		PlayerMoves.State.keys()[player.moves.state])
	await t.wait(1.4)


func _grab_and_throw() -> void:
	var dummy := _dummy(1)
	_stand_before(dummy, 0.85)
	rig.distance = 3.0
	rig.set_view(rig.yaw - deg_to_rad(60), deg_to_rad(-8))
	await t.wait(0.8)
	_grabbed = 0
	t.press_once("grab")
	await t.wait_until(func() -> bool: return combat.striking and combat.seq.current.id == &"grab" and combat.seq.time > 0.2, 1.0)
	await _freeze_shot("m18_grab_reach")
	await t.wait_until(func() -> bool: return combat.striking and combat.seq.current.id == &"throw" and combat.seq.time > 0.16, 1.0)
	await _freeze_shot("m19_throw_lift")
	await t.wait_until(func() -> bool: return not combat.striking or combat.seq.time > 0.3, 1.0)
	await _freeze_shot("m20_throw_hurl")
	_check(_grabbed == 1 and _started.has(&"throw"), "a grab that connects lifts and throws", "grabbed=%d" % _grabbed)
	await t.wait(2.0)


func _parry_and_counter() -> void:
	var dummy := _dummy(2)
	_stand_before(dummy, 1.0)
	rig.distance = 2.8
	rig.set_view(rig.yaw - deg_to_rad(70), deg_to_rad(-8))
	await t.wait(0.8)
	Input.action_press("guard")
	await t.wait(0.04)
	var r := combat.receive_strike(_blow(dummy, 10.0, 0.2))
	await t.wait(0.02)
	await _freeze_shot("m21_parry_flash")
	_check(r.outcome == GuardState.Outcome.PARRY and r.damage == 0.0, "a guard raised just before the blow parries",
		"outcome=%d dmg=%.1f" % [r.outcome, r.damage])
	_check(combat.in_counter_window(), "a parry opens the counter window")
	Input.action_release("guard")
	await t.wait(0.12)
	_counters = 0
	t.press_once("attack")
	await t.wait_until(func() -> bool: return _counters > 0, 0.7)
	await t.wait(0.05)
	await _freeze_shot("m22_counter_caption")
	_check(_counters == 1, "a strike inside the window lands as a COUNTER",
		"dmg %.1f" % (_last_struck.damage if _last_struck else -1.0))
	await t.wait(1.0)


func _guard_wear_and_break() -> void:
	var dummy := _dummy(2)
	_stand_before(dummy, 1.0)
	combat.guard.reset()
	Input.action_press("guard")
	await t.wait(0.5)
	t.log_line("guard density %.2f" % player.nen.density(PlayerCombat.GUARD_REGION))
	# Axe-kick-sized blows (wear 0.65).
	for i in 2:
		combat.receive_strike(_blow(dummy, 6.0, 0.65))
		await t.wait(0.25)
	await _freeze_shot("m23_guard_meter_worn")
	_check(combat.guard.meter < 0.8, "blocked blows wear the guard meter", "%.2f" % combat.guard.meter)
	var broke := false
	for i in 8:
		var r := combat.receive_strike(_blow(dummy, 6.0, 0.65))
		if r.outcome == GuardState.Outcome.BREAK:
			broke = true
			break
		await t.wait(0.2)
	await t.wait(0.15)
	await _freeze_shot("m24_guard_broken_reel")
	_check(broke and combat.guard_is_broken(), "worn through, the guard breaks")
	Input.action_release("guard")
	await t.wait(1.5)


func _blow(from: Node3D, damage: float, wear: float) -> Strike:
	var s := Strike.new()
	s.attacker = from
	s.base_damage = damage
	s.attacker_density = 1.0
	s.strength = 1.0
	s.impulse = 0.0
	s.direction = -player.forward()
	s.point = player.global_position + Vector3.UP * 1.35 + player.forward() * 0.25
	s.guard_wear = wear
	return s


func _on_struck(target: Object, result: DamageModel.Result) -> void:
	_last_struck = result
	if result:
		t.log_line("hit %s region=%s dmg=%.1f outcome=%d fist=%.2f def=%.2f" % [(target as Node).name,
			_region(result), result.damage, result.outcome, result.attacker_density, result.defender_density])


func _region(result: DamageModel.Result) -> String:
	return AuraFlow.REGION_NAMES.get(result.region, "?") if result else "-"


## Presses `action` with the camera behind the player, then swings the camera
## to `view_yaw` once the move `id` is out.
func _throw(action: String, id: StringName, view_yaw: float) -> void:
	rig.set_view(_behind_yaw(), deg_to_rad(-12))
	t.press_once(action)
	await t.wait_until(func() -> bool: return combat.striking and combat.seq.current.id == id and combat.seq.time < 0.07, 1.0)
	rig.set_view(wrapf(_behind_yaw() + view_yaw, -PI, PI), deg_to_rad(-6))
	t.log_line("view yaw %.2f (behind %.2f)" % [rig.yaw, _behind_yaw()])


## The camera yaw that looks over the player's shoulder (the rig looks along
## its -Z, so behind the player is the yaw of the player's forward).
func _behind_yaw() -> float:
	var f := player.forward()
	return atan2(-f.x, -f.z)


func _dummy(i: int) -> TrainingDummy:
	var dummies := player.get_tree().get_nodes_in_group("training_dummy")
	return dummies[i]


func _stand_before(dummy: TrainingDummy, dist: float) -> void:
	var front := dummy.global_basis.z
	front.y = 0.0
	front = front.normalized()
	var pos := dummy.global_position + front * dist
	pos.y = 0.0
	var facing := atan2(-front.x, -front.z)
	player.teleport(pos, facing)
	rig.set_view(facing + PI + deg_to_rad(25), deg_to_rad(-12))


func _shot_at(time: float, label: String) -> void:
	await t.wait_until(func() -> bool: return not combat.striking or combat.seq.time >= time, 1.5)
	t.log_line("%s: %s t=%.3f" % [label, combat.seq.current.id if combat.striking else &"-", combat.seq.time])
	await _freeze_shot(label)


func _freeze_shot(label: String) -> void:
	TimeScaleCoordinator.request(&"autotest_freeze", 0.0001)
	await t.shot(label)
	await player.get_tree().process_frame
	TimeScaleCoordinator.release(&"autotest_freeze")
