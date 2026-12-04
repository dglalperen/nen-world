extends SceneTree
## Unit tests for the Ryu split (AuraFlow.set_bias / bias / read_bias): the
## offence / defence lean on top of the automatic Ryu. Run headless:
##   godot --headless --path . --script res://tests/test_ryu_bias.gd
## Exits with code 1 if any check fails.

const DT := 1.0 / 60.0
const R := AuraFlow.Region

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_neutral_changes_nothing()
	_test_offence_thins_the_core()
	_test_defence_wraps_the_core()
	_test_strikes_carry_more_in_offence()
	_test_guard_thickens_in_defence()
	_test_skill_limits_reach_and_speed()
	_test_snap_points_and_percentages()
	_test_ko_overrides_the_split()
	_test_gates()
	_test_costs_nothing()
	_test_reading()
	_test_snapshot_carries_the_split()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_neutral_changes_nothing() -> void:
	var flow := AuraFlow.new()
	_check(flow.bias == 0.0 and flow.target_bias == 0.0, "a new flow starts even")
	var profile := AuraFlow.bias_profile(0.0)
	var same := true
	for region: int in AuraFlow.BASE_SHARE:
		same = same and is_equal_approx(profile[region], AuraFlow.BASE_SHARE[region])
	_check(same, "the neutral profile is the resting share")
	flow.set_ryu(R.RIGHT_ARM, 0.5)
	_run(flow, 1.5)
	var plain := AuraFlow.new()
	plain.set_ryu(R.RIGHT_ARM, 0.5)
	_run(plain, 1.5)
	_check(absf(flow.density(R.RIGHT_ARM) - plain.density(R.RIGHT_ARM)) < 0.0001, "at 50/50 Ryu works exactly as before")
	_check(is_equal_approx(flow.ryu_amount, 0.5), "ryu_amount is still the request")


func _test_offence_thins_the_core() -> void:
	var flow := AuraFlow.new()
	flow.set_bias(0.6)
	_run(flow, 2.0)
	_check(is_equal_approx(flow.bias, 0.6), "the bias reaches its target (%.2f)" % flow.bias)
	print("  offence 80/20 at rest: arm %.2f leg %.2f torso %.2f head %.2f" % [
		flow.density(R.RIGHT_ARM), flow.density(R.LEFT_LEG), flow.density(R.TORSO), flow.density(R.HEAD)])
	_check(flow.density(R.RIGHT_ARM) > 1.2 and flow.density(R.LEFT_LEG) > 1.15, "offence fills arms and legs")
	_check(flow.density(R.TORSO) < 0.75 and flow.density(R.HEAD) < 0.75, "offence thins torso and head")
	_check(flow.density(R.RIGHT_ARM) > flow.density(R.LEFT_LEG), "the fists take more than the legs")
	_check(_sum(flow) > 0.999 and _sum(flow) < 1.001, "the shares still sum to 1")
	_check(absf(flow.density(R.EYES) - 1.0) < 0.01, "the eyes are left alone")


func _test_defence_wraps_the_core() -> void:
	var flow := AuraFlow.new()
	flow.set_bias(-0.6)
	_run(flow, 2.0)
	print("  defence 20/80 at rest: arm %.2f leg %.2f torso %.2f head %.2f" % [
		flow.density(R.RIGHT_ARM), flow.density(R.LEFT_LEG), flow.density(R.TORSO), flow.density(R.HEAD)])
	_check(flow.density(R.TORSO) > 1.25 and flow.density(R.HEAD) > 1.25, "defence thickens torso and head")
	_check(flow.density(R.RIGHT_ARM) < 0.8 and flow.density(R.LEFT_LEG) < 0.8, "defence thins the limbs")
	_check(_sum(flow) > 0.999 and _sum(flow) < 1.001, "the shares still sum to 1")


func _test_strikes_carry_more_in_offence() -> void:
	var even := _strike_flow(0.0)
	var offence := _strike_flow(0.6)
	var defence := _strike_flow(-0.6)
	print("  cross (Ryu 0.55) at even / offence / defence: fist %.2f / %.2f / %.2f, torso %.2f / %.2f / %.2f" % [
		even.density(R.RIGHT_ARM), offence.density(R.RIGHT_ARM), defence.density(R.RIGHT_ARM),
		even.density(R.TORSO), offence.density(R.TORSO), defence.density(R.TORSO)])
	_check(offence.density(R.RIGHT_ARM) > even.density(R.RIGHT_ARM) * 1.12, "offence lands a denser fist")
	_check(defence.density(R.RIGHT_ARM) < even.density(R.RIGHT_ARM) * 0.85, "defence strikes carry less")
	_check(offence.density(R.TORSO) < even.density(R.TORSO) * 0.8, "striking in offence leaves the torso thinner")
	_check(defence.density(R.TORSO) > even.density(R.TORSO) * 1.3, "striking in defence keeps the torso covered")
	_check(_sum(offence) > 0.999 and _sum(offence) < 1.001 and _sum(defence) > 0.999 and _sum(defence) < 1.001,
		"strikes still conserve the total")
	var moved := 0.0
	var focus := offence.biased_focus(offence.ryu_focus, offence.bias)
	for region: int in focus:
		moved += focus[region]
	_check(moved <= offence.stats.ryu_max_focus * (1.0 + AuraFlow.BIAS_CAP_GAIN * 0.6) + 0.0001,
		"offence stays inside the leaned cap (%.3f)" % moved)


func _test_guard_thickens_in_defence() -> void:
	var guard := {R.LEFT_ARM: 0.55 * 0.55, R.RIGHT_ARM: 0.55 * 0.45}
	var densities := []
	for lean: float in [0.0, -0.6, 0.6]:
		var flow := AuraFlow.new()
		flow.set_bias(lean)
		_run(flow, 1.0)
		flow.set_ryu_split(guard)
		_run(flow, 1.5)
		densities.append([flow.density(R.LEFT_ARM), flow.density(R.TORSO), flow.density(R.HEAD)])
	print("  guard forearm / torso / head at even %s, defence %s, offence %s" % densities)
	_check(densities[1][0] > densities[0][0] * 1.06, "defence reinforces the guarding forearm")
	_check(densities[1][1] > densities[0][1] and densities[1][2] > densities[0][2], "defence wraps torso and head behind the guard")
	_check(densities[2][0] < densities[0][0] * 0.9, "offence lets the guard run thinner")


func _test_skill_limits_reach_and_speed() -> void:
	var novice := NenStats.new()
	novice.ryu_max_focus = 0.55 * 0.45
	novice.ryu_flow_rate = 7.0 * 0.3
	var master := NenStats.new()
	master.ryu_max_focus = minf(0.55 * 1.3, 0.8)
	master.ryu_flow_rate = 7.0 * 1.5
	var n := AuraFlow.new(novice)
	var f := AuraFlow.new()
	var m := AuraFlow.new(master)
	print("  bias limit novice %.1f, free %.1f, master %.1f; rate %.2f / %.2f / %.2f per s" % [
		n.bias_limit, f.bias_limit, m.bias_limit, n.bias_rate, f.bias_rate, m.bias_rate])
	_check(is_equal_approx(n.bias_limit, 0.2), "a novice leans no further than 60/40")
	_check(is_equal_approx(f.bias_limit, 0.6), "free training leans to 80/20")
	_check(is_equal_approx(m.bias_limit, 0.8), "a master leans to 90/10")
	for flow: AuraFlow in [n, m]:
		flow.set_bias(1.0)
	_check(is_equal_approx(n.target_bias, 0.2) and is_equal_approx(m.target_bias, 0.8), "set_bias clamps to the limit")
	_run(n, 0.2)
	_run(m, 0.2)
	_check(n.bias < 0.15 and m.bias > 0.5, "a novice's lean moves slowly, a master's fast (%.2f vs %.2f)" % [n.bias, m.bias])
	# A narrower limit later (stats re-derived) pulls the target back in.
	master.ryu_max_focus = 0.3
	_run(m, 1.0)
	_check(m.target_bias <= m.bias_limit + 0.0001 and m.bias <= m.bias_limit + 0.0001, "a smaller limit pulls the lean back in")


func _test_snap_points_and_percentages() -> void:
	var flow := AuraFlow.new()
	_check(is_equal_approx(flow.step_bias(1), 0.2) and is_equal_approx(flow.step_bias(1), 0.4), "each step is one 10% snap point")
	_check(flow.split_percent(flow.target_bias) == Vector2i(70, 30), "0.4 reads 70 / 30")
	flow.step_bias(1)
	flow.step_bias(1)
	_check(is_equal_approx(flow.target_bias, 0.6), "steps stop at the limit")
	for i in 6:
		flow.step_bias(-1)
	_check(is_equal_approx(flow.target_bias, -0.6) and AuraFlow.split_percent(-0.6) == Vector2i(20, 80), "down to 20 / 80")
	flow.set_bias(0.13)
	_check(is_equal_approx(flow.step_bias(1), 0.2), "a step from off the grid lands on it")
	_check(AuraFlow.split_percent(0.0) == Vector2i(50, 50), "neutral reads 50 / 50")


func _test_ko_overrides_the_split() -> void:
	var flow := AuraFlow.new()
	flow.set_bias(-0.6)
	flow.ko_held = true
	_run(flow, 3.0)
	_check(flow.density(R.TORSO) < 0.05 and flow.density(R.RIGHT_ARM) > 10.0, "a full Ko still empties everything, split or not")
	_check(_sum(flow) > 0.999 and _sum(flow) < 1.001, "Ko conserves the total")


func _test_gates() -> void:
	var flow := AuraFlow.new()
	flow.ryu_enabled = false
	flow.set_bias(0.6)
	_run(flow, 1.0)
	_check(flow.bias == 0.0 and absf(flow.density(R.TORSO) - 1.0) < 0.01, "without Ryu the split does nothing")
	flow.ryu_enabled = true
	_run(flow, 1.0)
	_check(is_equal_approx(flow.bias, 0.6), "learning Ryu lets the remembered lean flow")
	_run(flow, 2.0, false)
	_check(flow.bias == 0.0, "shut nodes relax the lean to even")
	_check(is_equal_approx(flow.target_bias, 0.6), "the chosen lean is remembered")
	_run(flow, 1.0)
	_check(is_equal_approx(flow.bias, 0.6), "and returns when the aura can move again")


func _test_costs_nothing() -> void:
	var flow := AuraFlow.new()
	flow.set_bias(0.6)
	_run(flow, 1.0)
	_check(is_zero_approx(flow.drain_per_second()), "the split costs nothing by itself")
	flow.set_ryu(R.RIGHT_ARM, 0.55)
	var leaned := flow.drain_per_second()
	var plain := AuraFlow.new()
	plain.set_ryu(R.RIGHT_ARM, 0.55)
	_check(is_equal_approx(leaned, plain.drain_per_second()), "nor does it make Ryu dearer")


func _test_reading() -> void:
	var flow := AuraFlow.new()
	flow.set_bias(0.6)
	_run(flow, 1.0)
	_check(is_equal_approx(AuraFlow.read_bias(flow, true, false, 3.0), 0.6), "Gyo reads the true split")
	var vague_err := 0.0
	var veiled_err := 0.0
	var half_err := 0.0
	var vague_sum := 0.0
	var samples := 200
	var steady := true
	var last := AuraFlow.read_bias(flow, false, false, 0.0)
	for i in samples:
		var t := i * 0.25
		var vague := AuraFlow.read_bias(flow, false, false, t)
		vague_sum += vague
		vague_err += absf(vague - 0.6)
		veiled_err = maxf(veiled_err, absf(AuraFlow.read_bias(flow, false, true, t)))
		half_err += absf(AuraFlow.read_bias(flow, true, true, t) - 0.6)
		var next := AuraFlow.read_bias(flow, false, false, t + DT)
		steady = steady and absf(next - vague) < 0.05
	print("  read error: vague %.2f, Gyo vs In %.2f, In without Gyo max |%.2f|" % [
		vague_err / samples, half_err / samples, veiled_err])
	_check(vague_err / samples > 0.25, "without Gyo the split is only a vague sense")
	_check(vague_sum / samples > 0.05, "but an offence lean still leans the guess")
	_check(half_err / samples > vague_err / samples * 0.4 and half_err / samples < vague_err / samples, "Gyo against In reads it blurred")
	_check(veiled_err <= 0.11, "In hides the split from eyes without Gyo (reads near neutral)")
	_check(steady, "the guess drifts; it doesn't flicker frame to frame")
	_check(AuraFlow.read_bias(null, true, false) == 0.0, "no flow reads neutral")


func _test_snapshot_carries_the_split() -> void:
	var s := NetSnapshot.new()
	s.bias = -0.6
	var bytes := s.encode()
	_check(bytes.size() == NetSnapshot.SIZE, "the split fits the snapshot (%d bytes)" % bytes.size())
	var back := NetSnapshot.decode(bytes)
	_check(back != null and absf(back.bias + 0.6) < 0.01, "the split survives the wire (%.3f)" % (back.bias if back else 0.0))
	var key := NetSnapshot.new().encode()
	var delta := NetSnapshot.pack_delta(bytes, key, 1, 1)
	_check(NetSnapshot.unpack(delta, {1: key}) == bytes, "a delta carries a changed split")
	var a := NetSnapshot.new()
	a.bias = 0.2
	var b := NetSnapshot.new()
	b.bias = 0.6
	_check(absf(NetSnapshot.blend(a, b, 0.5).bias - 0.4) < 0.001 and is_equal_approx(b.copy().bias, 0.6),
		"blend and copy keep the split")


func _strike_flow(lean: float) -> AuraFlow:
	var flow := AuraFlow.new()
	flow.set_bias(lean)
	_run(flow, 1.0)
	flow.set_ryu(R.RIGHT_ARM, 0.55)
	_run(flow, 1.5)
	return flow


func _sum(flow: AuraFlow) -> float:
	var total := 0.0
	for region: int in flow.share:
		total += flow.share[region]
	return total


func _run(flow: AuraFlow, seconds: float, available := true) -> void:
	var t := 0.0
	while t < seconds:
		flow.step(DT, 1.0, available)
		t += DT


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
