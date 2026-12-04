extends SceneTree
## Unit tests for the pure logic behind the body-side Hatsu: the Aura Shot's
## numbers (AuraShotModel) and the shared time-scale rule
## (TimeScaleCoordinator). Run headless:
##   godot --headless --path . --script res://tests/test_hatsu_body.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_retention_halves()
	_test_affinity_shortens_reach()
	_test_density_grows_with_charge()
	_test_shot_beats_ten_near_and_fades_far()
	_test_gather_cost_and_rate()
	_test_radius_and_speed_grow()
	_test_time_scale_resolve()
	_test_time_scale_requests()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_retention_halves() -> void:
	_check(is_equal_approx(AuraShotModel.retention(0.0, 1.0), 1.0), "a shot keeps all its aura at the palms")
	var half := AuraShotModel.half_distance(1.0)
	_check(is_equal_approx(AuraShotModel.retention(half, 1.0), 0.5), "an Emitter's shot halves after the half distance")
	_check(is_equal_approx(AuraShotModel.retention(half * 2.0, 1.0), 0.25), "and quarters after twice that")
	var previous := 1.0
	var falling := true
	for d in range(1, 40):
		var r := AuraShotModel.retention(float(d), 1.0)
		falling = falling and r < previous
		previous = r
	_check(falling, "retention falls steadily with distance")
	var reach := AuraShotModel.max_range(1.0)
	_check(is_equal_approx(AuraShotModel.retention(reach, 1.0), AuraShotModel.FIZZLE_BELOW), "the ball dissolves exactly at max range")


func _test_affinity_shortens_reach() -> void:
	var emitter := AuraShotModel.retention(10.0, 1.0)
	var enhancer := AuraShotModel.retention(10.0, NenType.affinity(NenType.Type.ENHANCER, NenType.Type.EMITTER))
	var conjurer := AuraShotModel.retention(10.0, NenType.affinity(NenType.Type.CONJURER, NenType.Type.EMITTER))
	_check(emitter > enhancer and enhancer > conjurer, "aura leaves the body worse the further the user is from Emission (%.2f > %.2f > %.2f)" % [emitter, enhancer, conjurer])
	_check(AuraShotModel.max_range(1.0) > AuraShotModel.max_range(0.6) * 1.6, "an Emitter reaches much further than a 60% user")
	_check(AuraShotModel.retention(5.0, 0.0) == 0.0, "no affinity, no shot")


func _test_density_grows_with_charge() -> void:
	var weak := AuraShotModel.launch_density(AuraShotModel.MIN_CHARGE, 1.0)
	var full := AuraShotModel.launch_density(1.0, 1.0)
	_check(weak > 1.0, "even a small ball is denser than plain Ten (%.2f)" % weak)
	_check(is_equal_approx(full, 1.0 + AuraShotModel.DENSITY_GAIN), "a full ball carries Ten plus the full gain")
	_check(is_equal_approx(AuraShotModel.launch_density(1.0, 0.8), full * 0.8), "an 80% user's ball is 80% as dense")


func _test_shot_beats_ten_near_and_fades_far() -> void:
	var near := DamageModel.resolve(AuraShotModel.BASE_DAMAGE, AuraShotModel.density_at(1.0, 1.0, 3.0), 1.0)
	var far := DamageModel.resolve(AuraShotModel.BASE_DAMAGE, AuraShotModel.density_at(1.0, 1.0, 25.0), 1.0)
	var jab := DamageModel.resolve(6.0, 1.0, 1.0)
	_check(near.damage > jab.damage * 4.0, "a full shot at 3 m hits far harder than a jab (%.0f)" % near.damage)
	# DamageModel compresses dense offence (diminishing returns above 1.5), so
	# the ball's thinning costs less damage than it did: still a clear fall.
	_check(far.damage < near.damage * 0.7, "the same shot at 25 m has lost a good part of its bite (%.0f)" % far.damage)
	var guarded := DamageModel.resolve(AuraShotModel.BASE_DAMAGE, AuraShotModel.density_at(1.0, 1.0, 3.0), 3.0)
	_check(guarded.damage < near.damage * 0.5, "a Ryu-guarded region takes much less of it")
	_check(AuraShotModel.impulse_at(1.0, 1.0, 20.0) < AuraShotModel.impulse_at(1.0, 1.0, 2.0), "knock-back fades with distance too")


func _test_gather_cost_and_rate() -> void:
	var emitter_time := 1.0 / AuraShotModel.charge_rate(1.0)
	var conjurer_time := 1.0 / AuraShotModel.charge_rate(0.6)
	_check(is_equal_approx(emitter_time, AuraShotModel.CHARGE_TIME), "an Emitter gathers a full ball in CHARGE_TIME")
	_check(conjurer_time > emitter_time * 1.2, "a less adept user gathers more slowly")
	var paid := AuraShotModel.gather_cost(0.5, 1.0) * emitter_time
	_check(is_equal_approx(paid, AuraShotModel.FULL_COST), "a full gather costs FULL_COST in total")
	_check(AuraShotModel.gather_cost(1.0, 1.0) == AuraShotModel.HOLD_COST, "holding a full ball costs only the hold cost")


func _test_radius_and_speed_grow() -> void:
	_check(AuraShotModel.radius(0.0) < AuraShotModel.radius(0.5) and AuraShotModel.radius(0.5) < AuraShotModel.radius(1.0), "the ball grows with charge")
	_check(is_equal_approx(AuraShotModel.radius(1.0), AuraShotModel.RADIUS_MAX), "a full ball is RADIUS_MAX")
	_check(AuraShotModel.speed(1.0) > AuraShotModel.speed(0.2), "a fuller ball is thrown faster")


func _test_time_scale_resolve() -> void:
	_check(TimeScaleCoordinator.resolve({}) == 1.0, "no requests: normal time")
	_check(is_equal_approx(TimeScaleCoordinator.resolve({&"foresight": 0.35}), 0.35), "one request sets the scale")
	_check(is_equal_approx(TimeScaleCoordinator.resolve({&"foresight": 0.35, &"hit_stop": 0.04}), 0.04), "the slowest request wins (hit-stop inside Foresight)")
	_check(is_equal_approx(TimeScaleCoordinator.resolve({&"a": 0.0}), TimeScaleCoordinator.MIN_SCALE), "never exactly zero")
	_check(TimeScaleCoordinator.resolve({&"a": 3.0}) == 1.0, "nobody speeds time up past 1")


func _test_time_scale_requests() -> void:
	TimeScaleCoordinator.clear()
	TimeScaleCoordinator.request(&"foresight", 0.35)
	_check(is_equal_approx(Engine.time_scale, 0.35), "a request drives Engine.time_scale")
	TimeScaleCoordinator.request(&"hit_stop", 0.04)
	_check(is_equal_approx(Engine.time_scale, 0.04), "a hit-stop on top freezes harder")
	TimeScaleCoordinator.release(&"hit_stop")
	_check(is_equal_approx(Engine.time_scale, 0.35), "releasing the hit-stop returns to Foresight, not to 1")
	TimeScaleCoordinator.release(&"foresight")
	_check(is_equal_approx(Engine.time_scale, 1.0), "releasing everything restores normal time")
	TimeScaleCoordinator.release(&"never_asked")
	_check(is_equal_approx(Engine.time_scale, 1.0), "releasing an unknown key changes nothing")


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
