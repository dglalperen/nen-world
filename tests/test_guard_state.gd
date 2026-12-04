extends SceneTree
## Unit tests for GuardState (parry window, wear, break, recovery). Run headless:
##   godot --headless --path . --script res://tests/test_guard_state.gd

const O := GuardState.Outcome

var _failures := 0
var _checks := 0


func _initialize() -> void:
	var g := GuardState.new()
	_check(g.resolve(0.3, 0.0) == O.HIT, "no guard: a hit")
	g.set_guarding(true, 1.0)
	_check(g.resolve(0.3, 1.05) == O.PARRY, "a blow just after raising is parried")
	_check(is_equal_approx(g.meter, 1.0), "a parry costs nothing")
	_check(g.resolve(0.3, 1.3) == O.BLOCK and g.meter < 1.0, "later blows are blocked and wear the guard")

	g.set_guarding(false, 1.4)
	g.set_guarding(true, 1.5)
	_check(not g.in_parry_window(1.52), "re-raising at once gives no new parry window")
	g.set_guarding(false, 1.6)
	g.set_guarding(true, 2.3)
	_check(g.in_parry_window(2.35), "after the re-arm time a new window opens")

	var dense := GuardState.new()
	var bare := GuardState.new()
	dense.set_guarding(true, 0.0)
	bare.set_guarding(true, 0.0)
	dense.resolve(0.3, 1.0, 3.0)
	bare.resolve(0.3, 1.0, 0.5)
	_check(dense.meter > bare.meter, "a Ryu guard wears slower than a bare one")

	var b := GuardState.new()
	b.set_guarding(true, 0.0)
	var outcome := O.BLOCK
	var t := 1.0
	while outcome == O.BLOCK and t < 10.0:
		outcome = b.resolve(0.35, t)
		t += 0.1
	_check(outcome == O.BREAK, "a worn guard breaks")
	_check(b.is_broken(t) and not b.guarding, "a broken guard drops")
	b.set_guarding(true, t + 0.1)
	_check(not b.guarding, "a broken guard can't be raised")
	_check(b.resolve(0.1, t + 0.2) == O.HIT, "blows land while it's broken")
	b.step(1.0, t + 0.3)
	_check(b.meter == 0.0, "no recovery while broken")
	b.step(1.0, t + GuardState.BROKEN_TIME + 0.5)
	_check(b.meter > 0.3, "recovers once the break is over")

	var u := GuardState.new()
	u.set_guarding(true, 0.0)
	_check(u.resolve(0.2, 0.05, 1.0, true) == O.HIT, "unblockable blows ignore even a parry window")

	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
