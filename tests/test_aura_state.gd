extends SceneTree
## Unit tests for AuraState. Run headless:
##   godot --headless --path . --script res://tests/test_aura_state.gd
## Exits with code 1 if any check fails.

const DT := 1.0 / 60.0

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_ten_is_sustainable()
	_test_leaking_drains()
	_test_zetsu_hides_aura_and_recovers_faster()
	_test_ren_flares_and_drains()
	_test_ren_burst_signal()
	_test_exhaustion_cycle()
	_test_physical_multiplier()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_ten_is_sustainable() -> void:
	var aura := AuraState.new()
	_run(aura, 60.0)
	_check(is_equal_approx(aura.reserve, aura.stats.reserve_max), "Ten holds a full reserve for a minute")
	_check(absf(aura.intensity - 1.0) < 0.01, "Ten intensity settles at 1.0")


func _test_leaking_drains() -> void:
	var aura := AuraState.new()
	aura.set_mode(AuraState.Mode.LEAK)
	_run(aura, 10.0)
	_check(aura.reserve < aura.stats.reserve_max - 5.0, "leaking loses aura")
	_check(absf(aura.intensity - aura.stats.leak_intensity) < 0.02, "leaking shroud is faint")


func _test_zetsu_hides_aura_and_recovers_faster() -> void:
	var ten := AuraState.new()
	var zetsu := AuraState.new()
	ten.reserve = 20.0
	zetsu.reserve = 20.0
	zetsu.set_mode(AuraState.Mode.ZETSU)
	_run(ten, 2.0)
	_run(zetsu, 2.0)
	_check(zetsu.intensity < 0.01, "Zetsu shroud is gone within 2 s")
	_check(zetsu.reserve - 20.0 > (ten.reserve - 20.0) * 3.0, "Zetsu recovers several times faster than Ten")


func _test_ren_flares_and_drains() -> void:
	var aura := AuraState.new()
	aura.set_mode(AuraState.Mode.REN)
	aura.ren_drive = 1.0
	_run(aura, 0.25)
	var early := aura.intensity
	_run(aura, 1.25)
	_check(early > 1.2 and early < aura.intensity, "Ren builds up over time, not instantly")
	_check(aura.intensity > aura.stats.ren_ceiling - 0.2, "full Ren reaches the ceiling")
	_check(aura.reserve < aura.stats.reserve_max - 5.0, "Ren drains the reserve")
	aura.set_mode(AuraState.Mode.TEN)
	_run(aura, 2.0)
	_check(absf(aura.intensity - 1.0) < 0.05, "releasing Ren settles back to Ten")


func _test_ren_burst_signal() -> void:
	var aura := AuraState.new()
	var bursts: Array[float] = []
	aura.ren_burst.connect(func(strength: float) -> void: bursts.append(strength))
	aura.set_mode(AuraState.Mode.REN)
	aura.set_mode(AuraState.Mode.REN)
	_check(bursts.size() == 1 and is_equal_approx(bursts[0], 1.0), "entering Ren emits one burst at full strength")


func _test_exhaustion_cycle() -> void:
	var aura := AuraState.new()
	var events: Array[String] = []
	aura.exhausted.connect(func() -> void: events.append("exhausted"))
	aura.recovered.connect(func() -> void: events.append("recovered"))
	aura.set_mode(AuraState.Mode.REN)
	aura.ren_drive = 1.0
	_run(aura, 30.0, func() -> bool: return aura.is_exhausted)
	_check(aura.is_exhausted and aura.mode == AuraState.Mode.ZETSU, "running dry forces the nodes shut")
	_check(not aura.set_mode(AuraState.Mode.REN), "no Ren while exhausted")
	_check(not aura.set_mode(AuraState.Mode.TEN), "no Ten while exhausted")
	_run(aura, aura.stats.exhaustion_time + 0.1)
	_check(not aura.is_exhausted and aura.mode == AuraState.Mode.TEN, "recovers into Ten afterwards")
	_check(events == ["exhausted", "recovered"], "emits exhausted then recovered")


func _test_physical_multiplier() -> void:
	var aura := AuraState.new()
	_check(is_equal_approx(aura.physical_multiplier, 1.0), "Ten is the physical baseline")
	aura.intensity = aura.stats.ren_ceiling
	_check(aura.physical_multiplier > 2.0, "full Ren more than doubles strength")
	aura.intensity = 0.0
	_check(aura.physical_multiplier >= 0.85, "Zetsu leaves the bare body, not a cripple")


func _run(aura: AuraState, seconds: float, stop: Callable = Callable()) -> void:
	var t := 0.0
	while t < seconds:
		aura.step(DT)
		t += DT
		if stop.is_valid() and stop.call():
			return


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
