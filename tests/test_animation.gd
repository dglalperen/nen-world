extends SceneTree
## Unit tests for the procedural combat animation (round 6): CombatPose's
## strike timeline (anticipation, snap, overshoot, settle; hips before
## shoulders; arcs; foot pivots; the charged heavy, Ko-kicks and leaping
## kicks), ReactionPoses' new whole-body tracks (launched tumble, tech roll,
## kip-up, roll-away, wall splat), ProceduralPose's reaction springs
## (take_hit), and StrikeTrail's strength rules. Pure data, no rendering.
## Run headless:
##   godot --headless --path . --script res://tests/test_animation.gd

const K := StrikeMove.Kind

var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame
	var settings: Node = root.get_node_or_null("Settings")
	if settings:
		settings.autotest = true
	_test_every_move_starts_and_ends_in_stance()
	_test_no_pops_in_any_move()
	_test_hips_lead_shoulders()
	_test_overshoot_then_settle()
	_test_arcs()
	_test_foot_pivots()
	_test_guard_hand_stays_up()
	_test_heavy_charge()
	_test_ko_kick_is_bigger()
	_test_flying_kick()
	_test_tumble_track()
	_test_get_ups_and_tech()
	_test_wall_splat_track()
	_test_takeover_all()
	_test_take_hit_springs()
	_test_trail_strength()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _moves() -> Array:
	var seq := StrikeSequencer.new()
	return [seq.jab, seq.cross, seq.ko, seq.hook, seq.heavy, seq.uppercut, seq.low_kick, seq.roundhouse,
		seq.axe_kick, seq.dash_strike, seq.air_strike, seq.air_stomp, seq.grab, seq.throw_move]


func _body_gap(a: CombatPose.Body, b: CombatPose.Body) -> float:
	return absf(a.twist - b.twist) + absf(a.hip_yaw - b.hip_yaw) + absf(a.lean - b.lean) + absf(a.side - b.side) \
		+ absf(a.crouch - b.crouch) + a.shift.distance_to(b.shift)


func _test_every_move_starts_and_ends_in_stance() -> void:
	# Blended out at both ends: nothing snaps in or out of a strike.
	for m: StrikeMove in _moves():
		var first: Dictionary = CombatPose.strike(m, 0.0, 4.0, 0.5)
		var last: Dictionary = CombatPose.strike(m, m.duration, 4.0, 0.5)
		_check(float(first.blend) < 0.01 and float(last.blend) < 0.01, "%s fades in from and out to the stance" % m.id)
		var end_body: CombatPose.Body = last.body
		_check(_body_gap(end_body, CombatPose.FIGHT_BODY) < 2.0, "%s settles back on the fighting stance" % m.id)


## No snapping: a pop is a frame-to-frame jump that stands out from both
## its neighbours (an isolated discontinuity), as opposed to the snap itself,
## which is fast for several frames in a row. Sampled at 1/120 s, with every
## modifier on too.
func _test_no_pops_in_any_move() -> void:
	var step := 1.0 / 120.0
	for mods: Dictionary in [{}, {"charge": 1.0, "ko": 1.0, "flying": true}]:
		for m: StrikeMove in _moves():
			var arm_steps: Array[float] = []
			var body_steps: Array[float] = []
			var prev: Dictionary = CombatPose.strike(m, 0.0, 4.0, 0.5, mods)
			var t := step
			while t <= m.duration + step:
				var now: Dictionary = CombatPose.strike(m, t, 4.0, 0.5, mods)
				var w := minf(float(now.blend), float(prev.blend))
				arm_steps.append((now.arm as CombatPose.Arm).offset.distance_to((prev.arm as CombatPose.Arm).offset) * w)
				body_steps.append(_body_gap(now.body, prev.body) * w)
				prev = now
				t += step
			var tag := "%s%s" % [m.id, " (charged, Ko, leaping)" if not mods.is_empty() else ""]
			var arm_pop := _worst_pop(arm_steps)
			var body_pop := _worst_pop(body_steps)
			_check(arm_pop < 3.0, "%s: the fist moves without pops (worst isolated jump %.1f cm)" % [tag, arm_pop])
			_check(body_pop < 4.0, "%s: the body moves without pops (worst isolated jump %.1f)" % [tag, body_pop])


## How far the largest step exceeds both of its neighbours (0 = smooth).
func _worst_pop(steps: Array[float]) -> float:
	var worst := 0.0
	for i in range(1, steps.size() - 1):
		worst = maxf(worst, steps[i] - 1.8 * maxf(steps[i - 1], steps[i + 1]))
	return worst


## Signed distance (cm) of `p` off the chord a->b in the plane of axes
## (u, v) of the arm's frame (x out, y up, z forward).
func _off_chord(a: Vector3, b: Vector3, p: Vector3, u: int, v: int) -> float:
	var d := Vector2(b[u] - a[u], b[v] - a[v])
	var q := Vector2(p[u] - a[u], p[v] - a[v])
	return d.cross(q) / maxf(d.length(), 0.001)


func _test_hips_lead_shoulders() -> void:
	var seq := StrikeSequencer.new()
	for m: StrikeMove in [seq.cross, seq.heavy, seq.roundhouse]:
		var start: CombatPose.Body = CombatPose.strike(m, 0.0, 4.0, 0.0).body
		var full: CombatPose.Body = CombatPose.strike(m, m.windup + m.extend, 4.0, 0.0).body
		var mid: CombatPose.Body = CombatPose.strike(m, m.windup * 0.9, 4.0, 0.0).body
		var wind: CombatPose.Body = CombatPose.strike(m, m.windup * 0.5, 4.0, 0.0).body
		var hips := inverse_lerp(wind.hip_yaw, full.hip_yaw, mid.hip_yaw)
		var chest := inverse_lerp(wind.twist, full.twist, mid.twist)
		_check(hips > chest + 0.03, "%s: the hips turn over before the shoulders (%.2f vs %.2f of the way)" % [m.id, hips, chest])
		_check(start != null, "%s: posed" % m.id)


func _test_overshoot_then_settle() -> void:
	var seq := StrikeSequencer.new()
	var m := seq.cross
	var at_ext: CombatPose.Arm = CombatPose.strike(m, m.windup + m.extend, 4.0, 0.0).arm
	var peak := 0.0
	var t := m.windup
	while t < m.windup + m.extend:
		var a: CombatPose.Arm = CombatPose.strike(m, t, 4.0, 0.0).arm
		peak = maxf(peak, a.offset.z)
		t += 0.002
	_check(peak > at_ext.offset.z + 0.3, "the cross overshoots its line and settles back (%.1f > %.1f cm)" % [peak, at_ext.offset.z])


func _test_arcs() -> void:
	var seq := StrikeSequencer.new()
	for spec: Array in [[seq.hook, 2, 0, "the hook swings out round a level arc"],
			[seq.uppercut, 2, 1, "the uppercut scoops under the line before it rises"]]:
		var m: StrikeMove = spec[0]
		var a: Vector3 = (CombatPose.strike(m, m.windup, 4.0, 0.0).arm as CombatPose.Arm).offset
		var b: Vector3 = (CombatPose.strike(m, m.windup + m.extend, 4.0, 0.0).arm as CombatPose.Arm).offset
		var most := 0.0
		for i in range(1, 20):
			var p: Vector3 = (CombatPose.strike(m, m.windup + m.extend * i / 20.0, 4.0, 0.0).arm as CombatPose.Arm).offset
			var off := _off_chord(a, b, p, spec[1], spec[2])
			most = off if absf(off) > absf(most) else most
		_check(absf(most) > 3.0, "%s (%.1f cm off the straight line)" % [spec[3], most])
	var jab := seq.jab
	var ja: Vector3 = (CombatPose.strike(jab, jab.windup, 4.0, 0.0).arm as CombatPose.Arm).offset
	var jb: Vector3 = (CombatPose.strike(jab, jab.windup + jab.extend, 4.0, 0.0).arm as CombatPose.Arm).offset
	var jm: Vector3 = (CombatPose.strike(jab, jab.windup + jab.extend * 0.4, 4.0, 0.0).arm as CombatPose.Arm).offset
	_check(absf(_off_chord(ja, jb, jm, 2, 0)) < 2.0, "the jab goes straight down the line")


func _test_foot_pivots() -> void:
	var seq := StrikeSequencer.new()
	var cross: Dictionary = CombatPose.strike(seq.cross, seq.cross.windup + seq.cross.extend, 4.0, 0.0)
	var hook: Dictionary = CombatPose.strike(seq.hook, seq.hook.windup + seq.hook.extend, 4.0, 0.0)
	var jab: Dictionary = CombatPose.strike(seq.jab, seq.jab.windup + seq.jab.extend, 4.0, 0.0)
	_check(float(cross.pivot) > 0.4 and int(cross.pivot_side) == 1, "the rear foot pivots on the cross (%.2f)" % float(cross.pivot))
	_check(float(hook.pivot) > 0.4 and int(hook.pivot_side) == 0, "the lead foot pivots on the hook")
	_check(float(jab.pivot) == 0.0, "the jab keeps both feet still")


func _test_guard_hand_stays_up() -> void:
	# The off hand stays at the chin (above the shoulder line, in front) at
	# the moment of impact for every blow thrown by one limb.
	for m: StrikeMove in _moves():
		if m.limb == StrikeMove.Limb.HANDS or m.kind == K.KO or m.kind == K.STOMP:
			continue
		var off: CombatPose.Arm = CombatPose.strike(m, m.windup + m.extend, 4.0, 0.0).off
		_check(off.offset.y > 5.0 and off.offset.z > 10.0, "%s: the guard hand stays up (%.0f up, %.0f forward)" % [m.id, off.offset.y, off.offset.z])


func _test_heavy_charge() -> void:
	var seq := StrikeSequencer.new()
	var m := seq.heavy
	var plain: CombatPose.Body = CombatPose.strike(m, 0.0, 4.0, 0.0).body
	var charged: CombatPose.Body = CombatPose.strike(m, 0.0, 4.0, 0.0, {"charge": 1.0}).body
	_check(charged.twist < plain.twist - 15.0 and charged.crouch > plain.crouch + 5.0,
		"a charged heavy is released from the coil: wound further, sunk deeper")
	var coil := CombatPose.heavy_charge_body(1.0)
	_check(coil.tremble > 0.4 and CombatPose.heavy_charge_body(0.3).tremble == 0.0, "the coil trembles only near full charge")
	_check(CombatPose.HEAVY_CHARGE_REAR.offset.z < 0.0, "the rear fist is drawn back behind the shoulder")


func _test_ko_kick_is_bigger() -> void:
	var seq := StrikeSequencer.new()
	var m := seq.roundhouse
	var at := m.windup + m.extend
	var plain: Dictionary = CombatPose.strike(m, at, 4.0, 0.0)
	var ko: Dictionary = CombatPose.strike(m, at, 4.0, 0.0, {"ko": 1.0})
	_check((ko.leg as CombatPose.Leg).flex > (plain.leg as CombatPose.Leg).flex + 5.0, "a Ko-kick reaches higher")
	_check((ko.body as CombatPose.Body).hip_yaw > (plain.body as CombatPose.Body).hip_yaw + 10.0, "and turns the hip over further")
	var wind: CombatPose.Body = CombatPose.strike(m, m.windup * 0.9, 4.0, 0.0, {"ko": 1.0}).body
	_check(wind.tremble > 0.2, "the Ko held in the leg strains during the chamber")


func _test_flying_kick() -> void:
	var seq := StrikeSequencer.new()
	var m := seq.roundhouse
	var up: Dictionary = CombatPose.strike(m, m.windup + m.extend, 4.0, 0.0, {"flying": true})
	var down: Dictionary = CombatPose.strike(m, m.duration, 4.0, 0.0, {"flying": true})
	var punch: Dictionary = CombatPose.strike(seq.cross, 0.2, 4.0, 0.0, {"flying": true})
	_check(float(up.lift) > 15.0 and float(up.tuck) > 0.8, "a leaping kick leaves the ground, the standing leg tucked (%.0f cm)" % float(up.lift))
	_check(float(down.lift) < 0.5 and float(down.tuck) < 0.01, "and lands before its recovery ends")
	_check(float(punch.lift) == 0.0, "a punch never leaps")


func _test_tumble_track() -> void:
	var hh := 100.0
	var start: Array = ReactionPoses.sample_tumble(0.0, hh)
	var end: Array = ReactionPoses.sample_tumble(1.0, hh)
	var lying: Array = ReactionPoses.sample_knockdown(1.0, 0.0, hh)
	_check(absf(float(start[0])) < 0.5 and absf(float(start[1]) - hh) < 0.5, "a launch starts upright")
	_check(absf(fposmod(float(end[0]), 360.0) - fposmod(float(lying[0]), 360.0)) < 0.5 and absf(float(end[1]) - float(lying[1])) < 0.5,
		"the tumble ends exactly in the knockdown's lying pose (%.0f deg)" % float(end[0]))
	var worst := 0.0
	var prev := start
	for i in range(1, 121):
		var now: Array = ReactionPoses.sample_tumble(i / 120.0, hh)
		worst = maxf(worst, absf(float(now[0]) - float(prev[0])))
		prev = now
	_check(worst < 9.0, "the tumble turns smoothly (largest %.1f deg per 1/120 of the arc)" % worst)


func _test_get_ups_and_tech() -> void:
	var hh := 100.0
	var lying: Array = ReactionPoses.sample_knockdown(1.0, 0.0, hh)
	for style in [0, 1, 2]:
		var first: Array = ReactionPoses.sample_knockdown(1.0, 0.001, hh, style)
		var last: Array = ReactionPoses.sample_knockdown(1.0, 1.0, hh, style)
		var near_lying := true
		for j in lying.size():
			near_lying = near_lying and absf(float(first[j]) - float(lying[j])) < 3.0
		var standing := absf(fposmod(float(last[0]) + 1.0, 360.0) - 1.0) < 0.5 and absf(float(last[1]) - hh) < 0.5
		_check(near_lying and standing, "get-up style %d starts lying and ends standing" % style)
	var kip: Array = ReactionPoses.sample_knockdown(1.0, 0.5, hh, 1)
	_check(float(kip[1]) > 30.0, "the kip-up springs the hips off the floor mid-way (%.0f cm)" % float(kip[1]))
	var roll: Array = ReactionPoses.sample_knockdown(1.0, 0.5, hh, 2)
	_check(float(roll[0]) < -200.0, "the roll-away goes back over the shoulders")


func _test_wall_splat_track() -> void:
	var a: Array = ReactionPoses.sample_splat(0.0)
	var hit: Array = ReactionPoses.sample_splat(0.08)
	var slump: Array = ReactionPoses.sample_splat(0.55)
	var b: Array = ReactionPoses.sample_splat(1.0)
	_check(float(a[0]) == 0.0 and float(b[0]) == 0.0 and float(b[1]) >= 99.0, "the splat starts and ends standing")
	_check(float(hit[6]) > 40.0 and float(hit[5]) < 0.0, "on impact the arms fly out and the back arches")
	_check(float(slump[1]) < 70.0, "then the body slides down the wall into a slump (hips %.0f cm)" % float(slump[1]))


func _test_takeover_all() -> void:
	_check(ReactionPoses.takeover_all(0, 0, 0, 0.5) > 0.99, "a tumble owns the body")
	_check(ReactionPoses.takeover_all(0, 0, 0, 0.0, 0.5) > 0.99, "the tech roll owns the body")
	_check(ReactionPoses.takeover_all(0, 0, 0, 0.0, 0.0, 0.5) > 0.99, "a wall slump owns the body")
	_check(ReactionPoses.takeover_all(0, 0, 0, 0.0, 0.0, 0.0) == 0.0, "nothing does at rest")
	_check(ReactionPoses.takeover_all(0, 0, 0, 0.0, 0.99, 0.0) < 0.05, "the tech hands the body back as it stands")


func _test_take_hit_springs() -> void:
	var pose := ProceduralPose.new()
	pose.take_hit(Vector3(-1, 0, -0.3), 1.0, AuraFlow.Region.HEAD, K.ROUNDHOUSE)
	_check(absf(pose._spin_vel) > 100.0, "a roundhouse to the head spins the body")
	pose.take_hit(Vector3(0, 0, -1), 0.6, AuraFlow.Region.LEFT_LEG, K.LOW_KICK)
	_check(pose._buckle_vel > 100.0 and pose._buckle_side == 0, "a low kick buckles the knee it hit")
	pose.take_hit(Vector3(0, 0, -1), 1.0, AuraFlow.Region.TORSO, K.HEAVY)
	_check(pose._stagger_p > 0.0 and pose._stagger_dir.y < 0.0, "a hard clean blow staggers it back along the push")
	pose.take_hit(Vector3(0, 0, -1), 0.5, AuraFlow.Region.LEFT_ARM, K.HEAVY, true)
	_check(pose._guard_push_vel > 3.0, "a heavy on the guard shoves the forearms back")
	var light := ProceduralPose.new()
	light.take_hit(Vector3(0, 0, -1), 0.2, AuraFlow.Region.HEAD, K.JAB)
	_check(light._stagger_p == 0.0 and light._spin_vel == 0.0, "a jab only flinches (no stagger, no spin)")
	for i in 240:
		pose._step_springs(1.0 / 60.0)
	_check(pose._spin == 0.0 and pose._buckle == 0.0 and pose._guard_push == 0.0 and pose._stagger_p == 0.0,
		"every reaction rings out and settles to exactly zero")
	pose.free()
	light.free()


func _test_trail_strength() -> void:
	var seq := StrikeSequencer.new()
	var pose := ProceduralPose.new()
	_check(StrikeTrail.limb_strength(pose, 0) == 0.0, "no strike, no trail")
	pose.strike_move = seq.jab
	pose.strike_time = seq.jab.windup + seq.jab.extend * 0.5
	var jab := StrikeTrail.limb_strength(pose, 0)
	_check(jab > 0.0 and StrikeTrail.limb_strength(pose, 1) == 0.0, "the jab trails the lead fist only")
	pose.strike_time = 0.0
	_check(StrikeTrail.limb_strength(pose, 0) == 0.0, "nothing during the anticipation")
	pose.strike_move = seq.heavy
	pose.strike_time = seq.heavy.windup + seq.heavy.extend * 0.5
	var heavy := StrikeTrail.limb_strength(pose, 1)
	pose.strike_move = seq.ko
	pose.ko_charge = 1.0
	pose.strike_time = seq.ko.windup + seq.ko.extend * 0.5
	var ko := StrikeTrail.limb_strength(pose, 1)
	_check(jab < heavy and heavy < ko, "subtle on a jab, fuller on a heavy, thickest with Ko (%.2f < %.2f < %.2f)" % [jab, heavy, ko])
	pose.strike_move = seq.roundhouse
	pose.ko_charge = 0.0
	pose.strike_time = seq.roundhouse.windup + seq.roundhouse.extend * 0.5
	var kick := StrikeTrail.limb_strength(pose, 3)
	pose.strike_ko = 1.0
	var ko_kick := StrikeTrail.limb_strength(pose, 3)
	_check(kick > 0.0 and ko_kick > kick + 0.5 and StrikeTrail.limb_strength(pose, 1) == 0.0,
		"a kick trails its shin, thicker with Ko in the leg (%.2f -> %.2f)" % [kick, ko_kick])
	pose.free()
