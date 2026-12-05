extends SceneTree
## Unit tests for the player's moveset and defence: kick, grab, air and dash
## moves in the StrikeSequencer, their frame data and receiver contract
## (StrikeMove, Strike), whiff recovery, the grab break-out (Grapple), the
## kick poses (CombatPose.Leg, no snapping), and the player's guard on a real
## Player body: parry, counter window, block wear, break, grabs. Run headless:
##   godot --headless --path . --script res://tests/test_moveset.gd
## Exits with code 1 if any check fails.

const DT := 1.0 / 60.0
const R := AuraFlow.Region
const O := GuardState.Outcome
const K := StrikeMove.Kind

var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame
	var settings: Node = root.get_node("Settings")
	settings.autotest = true
	_test_ids_and_contract()
	_test_frame_data_order()
	_test_kick_regions()
	_test_kick_from_neutral_and_strings()
	_test_axe_kick_inputs()
	_test_grab_press_and_chord()
	_test_air_and_dash_context()
	_test_whiff_recovery()
	_test_kinds_round_trip()
	_test_strike_contract()
	_test_grapple()
	_test_leg_poses_start_and_end_at_stance()
	_test_leg_poses_are_continuous()
	await _test_player_guard()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_ids_and_contract() -> void:
	var seq := StrikeSequencer.new()
	var want := {&"low_kick": seq.low_kick, &"roundhouse": seq.roundhouse, &"axe_kick": seq.axe_kick,
		&"dash_strike": seq.dash_strike, &"air_strike": seq.air_strike, &"air_stomp": seq.air_stomp,
		&"grab": seq.grab, &"throw": seq.throw_move}
	for id: StringName in want:
		_check((want[id] as StrikeMove).id == id, "move id %s" % id)
	var ids := {}
	for m in seq.all_moves():
		ids[m.id] = true
	_check(ids.size() == seq.all_moves().size(), "every move has its own id")
	_check(seq.low_kick.strike_kind == &"kick" and seq.roundhouse.strike_kind == &"kick" and seq.axe_kick.strike_kind == &"kick",
		"kicks are Strike.kind kick")
	_check(seq.grab.unblockable and seq.throw_move.unblockable and seq.grab.strike_kind == &"grab", "grab and throw are unblockable grabs")
	_check(not seq.jab.unblockable and not seq.roundhouse.unblockable, "strikes and kicks can be blocked")
	_check(seq.air_strike.strike_kind == &"air" and seq.air_stomp.strike_kind == &"air", "air moves are Strike.kind air")
	_check(seq.throw_move.knock_forward > 4.0 and seq.throw_move.knock_up > 2.0, "the throw launches forward and up")


func _test_frame_data_order() -> void:
	var seq := StrikeSequencer.new()
	_check(seq.low_kick.active_start < seq.roundhouse.active_start and seq.roundhouse.active_start < seq.axe_kick.active_start,
		"low kick is faster than roundhouse, roundhouse faster than axe (%.2f / %.2f / %.2f)" % [
			seq.low_kick.active_start, seq.roundhouse.active_start, seq.axe_kick.active_start])
	_check(seq.low_kick.active_start <= seq.jab.active_start * 1.3, "the low kick comes nearly as fast as a jab")
	_check(seq.roundhouse.reach > seq.low_kick.reach, "the roundhouse reaches further than the low kick")
	_check(seq.axe_kick.knockdown_damage > 0.0 and seq.axe_kick.heavy, "the axe kick is a heavy that floors")
	_check(seq.axe_kick.guard_wear >= 0.5, "the axe kick tears through a guard (wear %.2f)" % seq.axe_kick.guard_wear)
	_check(seq.low_kick.guard_wear > seq.jab.guard_wear, "a low kick wears a guard more than a jab")
	_check(seq.grab.active_start > seq.jab.active_start * 1.5, "the grab is slow to start (%.2f s)" % seq.grab.active_start)
	_check(seq.axe_kick.whiff_recover > seq.roundhouse.whiff_recover and seq.roundhouse.whiff_recover > 0.0
		and seq.heavy.whiff_recover > 0.0, "heavies and kicks are punished on a miss")
	_check(seq.jab.whiff_recover == 0.0, "a missed jab costs nothing extra")


func _test_kick_regions() -> void:
	var seq := StrikeSequencer.new()
	_check(seq.low_kick.region == R.RIGHT_LEG and seq.roundhouse.region == R.RIGHT_LEG, "kicks pull Ryu into the right leg")
	_check(seq.jab.region == R.LEFT_ARM and seq.cross.region == R.RIGHT_ARM, "punches still use the arms")
	_check(seq.low_kick.is_kick and not seq.jab.is_kick, "is_kick tells kicks apart")


func _test_kick_from_neutral_and_strings() -> void:
	var seq := StrikeSequencer.new()
	seq.press_kick()
	_check(seq.step(DT, 0.0) == seq.low_kick, "a kick from neutral is the low kick")
	_step(seq, 1.5)
	seq.press_kick()
	_check(seq.step(DT, 0.0, false, false, true) == seq.roundhouse, "stepping forward into a kick throws the roundhouse")
	_step(seq, 1.5)
	# Jab, cross, kick: the punch-punch-kick string.
	var thrown: Array = []
	for p in ["s", "s", "k"]:
		if p == "s":
			seq.press()
		else:
			seq.press_kick()
		var m := seq.step(DT, 0.0)
		thrown.append(m)
		_step(seq, m.duration * 0.9)
	_check(thrown == [seq.jab, seq.cross, seq.roundhouse], "jab, cross, kick strings into the roundhouse")
	seq.press_kick()
	var after := seq.step(DT, 0.0)
	_check(after == seq.axe_kick, "a kick after the roundhouse is the axe kick")
	_step(seq, 2.0)
	seq.press_kick()
	var low := seq.step(DT, 0.0)
	_step(seq, low.duration * 0.9)
	seq.press()
	_check(seq.step(DT, 0.0) == seq.cross, "a low kick then strike follows with the cross")


func _test_axe_kick_inputs() -> void:
	var seq := StrikeSequencer.new()
	seq.press_kick(true)
	_check(seq.step(DT, 0.0) == seq.axe_kick, "guard + kick from neutral is the axe kick")
	seq.cancel()
	_step(seq, 1.0)
	seq.press_kick()
	_check(seq.step(DT, 0.9) == seq.low_kick, "Ko charge keeps a kick a kick (PlayerCombat puts the Ko in the leg)")


func _test_grab_press_and_chord() -> void:
	var seq := StrikeSequencer.new()
	seq.press_grab()
	_check(seq.step(DT, 0.0) == seq.grab, "a grab press grabs")
	seq.cancel()
	_step(seq, 1.0)
	seq.press()
	_check(seq.step(DT, 0.0) == seq.jab, "the chord's first half starts a jab")
	_step(seq, 0.03)
	seq.press_grab()
	var turned := seq.step(DT, 0.0)
	_check(turned == seq.grab, "the second half within the chord window turns it into the grab")
	seq.cancel()
	_step(seq, 1.0)
	seq.press()
	seq.step(DT, 0.0)
	_step(seq, 0.2)
	seq.press_grab()
	_check(seq.current == seq.jab, "too late for a chord: the jab keeps going (the grab is buffered)")
	seq.force(seq.throw_move)
	_check(seq.current == seq.throw_move and seq.time == 0.0, "force() starts the throw at once")


func _test_air_and_dash_context() -> void:
	var seq := StrikeSequencer.new()
	seq.press()
	_check(seq.step(DT, 0.0, true) == seq.air_strike, "a strike in the air is the air strike")
	seq.cancel()
	seq.press_kick()
	_check(seq.step(DT, 0.0, true) == seq.air_stomp, "a kick in the air is the stomp")
	seq.cancel()
	seq.press(true)
	_check(seq.step(DT, 0.0, true) == seq.air_stomp, "a heavy in the air is the stomp too")
	seq.cancel()
	seq.press()
	_check(seq.step(DT, 0.0, false, true) == seq.dash_strike, "a strike out of the aura step is the dash strike")
	seq.cancel()
	seq.press_kick()
	_check(seq.step(DT, 0.0, false, true) == seq.dash_strike, "so is a kick")
	seq.cancel()
	seq.press_grab()
	_check(seq.step(DT, 0.0, false, true) == seq.grab, "a grab out of a step stays a grab")


func _test_whiff_recovery() -> void:
	var seq := StrikeSequencer.new()
	seq.press_kick(true)
	var axe := seq.step(DT, 0.0)
	_step(seq, axe.active_end + 0.01)
	seq.mark_whiff(axe.whiff_recover)
	_check(is_equal_approx(seq.length, axe.duration + axe.whiff_recover), "a whiff lengthens the move")
	_step(seq, axe.recover * 0.5)
	_check(seq.in_whiff_recovery(), "in whiff recovery after the extension")
	var pose_t := seq.pose_time()
	_check(pose_t < seq.time and pose_t > axe.recover_start, "the pose's recovery is stretched, not frozen (%.2f < %.2f)" % [pose_t, seq.time])
	# Where a landed axe kick could chain, the missed one can't yet.
	var landed := StrikeSequencer.new()
	landed.press_kick(true)
	landed.step(DT, 0.0)
	var chain_at := axe.recover_start + axe.recover * StrikeSequencer.CHAIN_AT + 0.01
	landed.time = chain_at
	seq.time = chain_at
	_check(landed.can_start() and not seq.can_start(), "a whiff pushes back the next strike (chains at %.2f s, not %.2f)" % [
		axe.recover_start + (axe.recover + axe.whiff_recover) * StrikeSequencer.CHAIN_AT, chain_at])


func _test_kinds_round_trip() -> void:
	var seq := StrikeSequencer.new()
	var ok := true
	for kind in K.values():
		var m := seq.move_of_kind(kind)
		ok = ok and m != null and m.kind == kind
	_check(ok, "every StrikeMove.Kind maps to its move (puppets, PvP hits)")


func _test_strike_contract() -> void:
	var seq := StrikeSequencer.new()
	var s := Strike.new()
	s.direction = Vector3(0, 0.1, 1).normalized()
	s.take_contract(seq.throw_move)
	_check(s.kind == &"grab" and s.unblockable, "take_contract copies kind and unblockable")
	_check(s.knockback.z > 4.0 and s.knockback.y > 2.0, "knockback goes along the blow and up (%s)" % s.knockback)
	var k := Strike.new()
	k.take_contract(seq.roundhouse)
	_check(k.kind == &"kick" and is_equal_approx(k.guard_wear, seq.roundhouse.guard_wear) and not k.unblockable,
		"a roundhouse hands over kick, its wear, blockable")
	var none := Strike.new()
	none.take_contract(null)
	_check(none.kind == &"punch" and not none.counter, "no move keeps the defaults")


func _test_grapple() -> void:
	var g := Grapple.new()
	var a := RefCounted.new()
	_check(g.on_grabbed(a, 1.0, true), "pressing as the hands land breaks the grab at once")
	_check(g.refuses_throw(a, 1.3), "and that grabber's throw is refused")
	_check(not g.refuses_throw(a, 1.0 + Grapple.REFUSE_TIME + 0.1), "not forever")
	var h := Grapple.new()
	_check(not h.on_grabbed(a, 5.0, false), "a passive body is held")
	_check(h.is_held(5.1), "while held")
	_check(h.try_break(5.0 + Grapple.BREAK_WINDOW * 0.5, true), "a press inside the window gets free")
	var late := Grapple.new()
	late.on_grabbed(a, 2.0, false)
	_check(not late.try_break(2.0 + Grapple.BREAK_WINDOW + 0.05, true), "a press after the window is too late")
	_check(not late.refuses_throw(a, 2.4), "so the throw lands")
	late.release()
	_check(not late.is_held(2.4), "released after the throw")


func _test_leg_poses_start_and_end_at_stance() -> void:
	var seq := StrikeSequencer.new()
	var stance := CombatPose.STANCE_LEG
	for m in [seq.low_kick, seq.roundhouse, seq.axe_kick, seq.air_strike, seq.air_stomp]:
		var first: CombatPose.Leg = CombatPose.strike(m, 0.0, 4.0, 0.0).leg
		var last: CombatPose.Leg = CombatPose.strike(m, m.duration, 4.0, 0.0).leg
		var near := func(a: CombatPose.Leg, b: CombatPose.Leg) -> bool:
			return absf(a.flex - b.flex) + absf(a.knee - b.knee) + absf(a.abduct - b.abduct) + absf(a.roll - b.roll) < 0.5
		_check(first != null and near.call(first, stance), "%s starts from the stance leg" % m.id)
		_check(last != null and near.call(last, stance), "%s ends on the stance leg" % m.id)
	_check(CombatPose.strike(seq.jab, 0.1, 4.0, 0.0).leg == null, "punches don't pose a leg")
	var head: CombatPose.Leg = CombatPose.strike(seq.roundhouse, seq.roundhouse.windup + seq.roundhouse.extend, 6.0, 0.0).leg
	var body: CombatPose.Leg = CombatPose.strike(seq.roundhouse, seq.roundhouse.windup + seq.roundhouse.extend, -24.0, 0.0).leg
	_check(head.flex > body.flex + 15.0, "aiming high lifts the roundhouse to the head (%.0f vs %.0f deg)" % [head.flex, body.flex])
	var raised: CombatPose.Leg = CombatPose.strike(seq.axe_kick, seq.axe_kick.windup, 4.0, 0.0).leg
	var chopped: CombatPose.Leg = CombatPose.strike(seq.axe_kick, seq.axe_kick.windup + seq.axe_kick.extend, 4.0, 0.0).leg
	_check(raised.flex > 120.0 and chopped.flex < 40.0, "the axe kick rises high then chops down (%.0f -> %.0f)" % [raised.flex, chopped.flex])


## No snapping: between two frames 1/120 s apart, no joint goal jumps more
## than a fast limb could move.
func _test_leg_poses_are_continuous() -> void:
	var seq := StrikeSequencer.new()
	for m in [seq.low_kick, seq.roundhouse, seq.axe_kick, seq.air_strike, seq.air_stomp]:
		var worst := 0.0
		var step := 1.0 / 120.0
		var prev: CombatPose.Leg = CombatPose.strike(m, 0.0, 4.0, 0.0).leg
		var t := step
		while t <= m.duration:
			var now: CombatPose.Leg = CombatPose.strike(m, t, 4.0, 0.0).leg
			worst = maxf(worst, maxf(absf(now.flex - prev.flex), maxf(absf(now.knee - prev.knee), absf(now.roll - prev.roll))))
			prev = now
			t += step
		# The snap of a kick is fast (a roundhouse knee opens at ~3000 deg/s),
		# but a pop between poses would be far bigger.
		_check(worst < 32.0, "%s leg moves without pops (largest step %.1f deg / 8 ms)" % [m.id, worst])


# --- On a real body ------------------------------------------------------------

func _test_player_guard() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.5, 0)
	world.add_child(floor_body)
	# Untyped: a -s script compiles before the autoloads Player depends on.
	var player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	world.add_child(player)
	for i in 10:
		await physics_frame
	var combat = player.combat
	var attacker := Parrier.new()
	world.add_child(attacker)
	attacker.global_position = player.global_position + player.forward() * 1.0

	# Parry: guard raised just now.
	combat.guard.reset()
	combat.guarding = true
	combat.guard.set_guarding(true, combat._clock)
	var parried_by: Array = []
	combat.parried.connect(func(a: Node3D) -> void: parried_by.append(a))
	var health: float = combat.health
	var r: DamageModel.Result = combat.receive_strike(_blow(player, attacker, 10.0, 0.3))
	_check(r.outcome == O.PARRY and r.damage == 0.0, "a guard raised just before the blow parries it")
	_check(is_equal_approx(combat.health, health), "a parry costs no health")
	_check(attacker.parried_by == player, "the attacker's on_parried is called with the player")
	_check(parried_by.size() == 1, "PlayerCombat emits parried")
	_check(combat.in_counter_window(), "a parry opens the counter window")
	combat._clock += combat.COUNTER_WINDOW + 0.05
	_check(not combat.in_counter_window(), "the counter window closes after %.1f s" % combat.COUNTER_WINDOW)

	# Block: guard held a while (past the parry window).
	combat._clock += 1.0
	var before: float = combat.guard.meter
	var b: DamageModel.Result = combat.receive_strike(_blow(player, attacker, 10.0, 0.3))
	_check(b.outcome == O.BLOCK and b.blocked, "a held guard blocks")
	_check(combat.guard.meter < before, "a blocked blow wears the guard (%.2f -> %.2f)" % [before, combat.guard.meter])

	# Break: wear it through.
	var broke := [false]
	combat.guard_broken.connect(func() -> void: broke[0] = true)
	var outcome: int = O.BLOCK
	var tries := 0
	while outcome == O.BLOCK and tries < 20:
		combat.guarding = true
		combat._clock += 0.05
		outcome = combat.receive_strike(_blow(player, attacker, 4.0, 0.45)).outcome
		tries += 1
	_check(outcome == O.BREAK, "worn through, the guard breaks (after %d blows)" % tries)
	_check(broke[0] and combat.guard_is_broken(), "guard_broken is emitted and the guard can't be raised")
	_check(combat._stagger_left > 0.3 and combat._reel_left > 0.3, "a broken guard staggers and reels the player")

	# Grabs ignore the guard; a pressing body is let go of by nobody here
	# (no input in a headless test), so the grab holds.
	combat.guard.reset()
	combat._stagger_left = 0.0
	combat._clock += 2.0
	combat.guarding = true
	combat.guard.set_guarding(true, combat._clock - 1.0)
	var grab := _blow(player, attacker, 2.0, 0.0)
	grab.move = combat.seq.grab
	grab.take_contract(grab.move)
	var g: DamageModel.Result = combat.receive_strike(grab)
	_check(g.outcome == O.HIT and not g.blocked, "a grab goes through a raised guard")
	_check(combat.grapple.is_held(combat._clock), "the player is held")
	combat._clock += 0.1
	combat.grapple.try_break(combat._clock, true)
	var throw := _blow(player, attacker, 11.0, 0.0)
	throw.move = combat.seq.throw_move
	throw.take_contract(throw.move)
	var thrown: DamageModel.Result = combat.receive_strike(throw)
	_check(thrown.has_meta(&"grab_break") and thrown.damage == 0.0, "after breaking free the throw is refused")

	# Opponent parries the player: staggered.
	combat._stagger_left = 0.0
	player.on_parried(attacker)
	_check(combat._stagger_left >= combat.PARRIED_STAGGER - 0.01, "parried by an opponent, the player is staggered")

	# Kicks pull Ryu into the leg.
	combat._stagger_left = 0.0
	combat._reel_left = 0.0
	combat.guarding = false
	combat.seq.cancel()
	combat.seq.press_kick()
	for i in 6:
		await physics_frame
	var leg := player.nen.flow.share.get(R.RIGHT_LEG, 0.0) as float
	var rest := AuraFlow.BASE_SHARE.get(R.RIGHT_LEG, 0.0) as float
	_check(combat.striking and combat.seq.current.is_kick, "a kick press throws a kick on the body")
	_check(leg > rest, "the kick pulls Ryu into the kicking leg (share %.2f > %.2f)" % [leg, rest])
	world.queue_free()
	# Let the hit sounds the blows started finish, so nothing is held at exit.
	await create_timer(1.5).timeout


func _blow(player: Node3D, attacker: Node3D, damage: float, wear: float) -> Strike:
	var s := Strike.new()
	s.attacker = attacker
	s.base_damage = damage
	s.attacker_density = 1.0
	s.strength = 1.0
	s.impulse = 0.0
	s.direction = -player.forward()
	s.point = player.global_position + Vector3.UP * 1.3 + player.forward() * 0.2
	s.guard_wear = wear
	return s


func _step(seq: StrikeSequencer, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		seq.step(DT, 0.0)
		t += DT


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


## A stand-in attacker that records being parried.
class Parrier extends Node3D:
	var parried_by: Node3D = null

	func on_parried(by: Node3D) -> void:
		parried_by = by
