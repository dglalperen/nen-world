extends SceneTree
## Unit tests for the combat logic: DamageModel and StrikeSequencer. Run headless:
##   godot --headless --path . --script res://tests/test_combat.gd
## Exits with code 1 if any check fails.

const DT := 1.0 / 60.0
const R := AuraFlow.Region

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_ten_vs_ten_is_baseline()
	_test_ryu_fist_beats_ten()
	_test_ryu_guard_absorbs()
	_test_ko_on_bare_spot_devastates()
	_test_zetsu_body_is_vulnerable()
	_test_zetsu_fist_barely_hurts()
	_test_block_and_strength()
	_test_verdicts()
	_test_impulse_scales()
	_test_dummy_ryu_leaves_weak_spots()
	_test_ko_leaves_the_body_bare()
	_test_sequencer_alternates()
	_test_sequencer_buffers_during_recovery()
	_test_sequencer_combo_window_expires()
	_test_sequencer_ko_when_charged()
	_test_move_timing()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_ten_vs_ten_is_baseline() -> void:
	var r := DamageModel.resolve(10.0, 1.0, 1.0)
	_check(is_equal_approx(r.damage, 10.0), "Ten fist on Ten deals the base damage")
	_check(is_equal_approx(r.ratio, 1.0), "Ten vs Ten ratio is 1")


func _test_ryu_fist_beats_ten() -> void:
	var r := DamageModel.resolve(10.0, 4.0, 1.0)
	_check(r.damage > 25.0, "a Ryu-reinforced fist hits Ten far harder (%.1f)" % r.damage)


func _test_ryu_guard_absorbs() -> void:
	var into_guard := DamageModel.resolve(10.0, 4.0, 6.0)
	var into_ten := DamageModel.resolve(10.0, 4.0, 1.0)
	var plain := DamageModel.resolve(10.0, 1.0, 1.0)
	_check(into_guard.damage < plain.damage, "a Ryu punch into a Ryu guard does less than a plain exchange (%.1f)" % into_guard.damage)
	_check(into_guard.damage < into_ten.damage * 0.3, "the guard soaks most of a punch that would land on Ten")
	var tap := DamageModel.resolve(10.0, 1.0, 6.0)
	_check(tap.damage < 3.0, "a Ten punch into a Ryu guard barely registers (%.1f)" % tap.damage)


func _test_ko_on_bare_spot_devastates() -> void:
	var ko := DamageModel.resolve(10.0, 11.1, 0.0)
	var plain := DamageModel.resolve(10.0, 1.0, 1.0)
	_check(ko.damage > plain.damage * 15.0, "Ko on a bare spot devastates (%.0f×)" % (ko.damage / plain.damage))
	var ko_on_guard := DamageModel.resolve(10.0, 11.1, 6.6)
	_check(ko_on_guard.damage < ko.damage * 0.15, "the same Ko into a Ryu guard is mostly stopped")


func _test_zetsu_body_is_vulnerable() -> void:
	var on_zetsu := DamageModel.resolve(10.0, 1.0, 0.0)
	_check(on_zetsu.damage >= 29.9, "a Ten punch on a Zetsu body hurts 3× (%.1f)" % on_zetsu.damage)


func _test_zetsu_fist_barely_hurts() -> void:
	var r := DamageModel.resolve(10.0, 0.0, 1.0)
	_check(r.damage > 0.0 and r.damage < 4.0, "a Zetsu fist barely hurts a Ten body (%.1f)" % r.damage)


func _test_block_and_strength() -> void:
	var open := DamageModel.resolve(10.0, 1.0, 1.0)
	var blocked := DamageModel.resolve(10.0, 1.0, 1.0, 1.0, true)
	_check(is_equal_approx(blocked.damage, open.damage * DamageModel.BLOCK_FACTOR), "a blocked strike keeps BLOCK_FACTOR of its force")
	var strong := DamageModel.resolve(10.0, 1.0, 1.0, 4.0)
	_check(is_equal_approx(strong.damage, 20.0), "damage grows with the square root of strength")


func _test_verdicts() -> void:
	_check(DamageModel.resolve(1.0, 1.0, 0.3).verdict == DamageModel.Verdict.WEAK_SPOT, "thin aura reads as a weak spot")
	_check(DamageModel.resolve(1.0, 1.0, 1.0).verdict == DamageModel.Verdict.NORMAL, "Ten reads as normal")
	_check(DamageModel.resolve(1.0, 1.0, 5.0).verdict == DamageModel.Verdict.REINFORCED, "Ryu reads as reinforced")


func _test_impulse_scales() -> void:
	var ten := DamageModel.impulse(20.0, 1.0)
	_check(is_equal_approx(ten, 20.0), "Ten fist gives the base impulse")
	_check(DamageModel.impulse(20.0, 11.0) > ten * 2.5, "a Ko fist hits much harder")
	_check(is_equal_approx(DamageModel.impulse(20.0, 1.0, 2.0), 40.0), "impulse scales with strength")


## The dummy's game: Ryu on one region leaves the others thin.
func _test_dummy_ryu_leaves_weak_spots() -> void:
	var flow := AuraFlow.new()
	flow.set_ryu(R.HEAD, 0.45)
	_run(flow, 1.5)
	var head := DamageModel.resolve(10.0, 4.0, flow.density(R.HEAD))
	var torso := DamageModel.resolve(10.0, 4.0, flow.density(R.TORSO))
	_check(head.verdict == DamageModel.Verdict.REINFORCED, "the guarded head reads reinforced (d=%.2f)" % flow.density(R.HEAD))
	_check(torso.verdict == DamageModel.Verdict.WEAK_SPOT, "the torso left thin reads weak (d=%.2f)" % flow.density(R.TORSO))
	_check(torso.damage > head.damage * 4.0, "hitting the weak spot does several times more (%.1f vs %.1f)" % [torso.damage, head.damage])


## Ko pulls everything into the fist: hits taken meanwhile land on bare skin.
func _test_ko_leaves_the_body_bare() -> void:
	var ten := AuraFlow.new()
	var charging := AuraFlow.new()
	charging.ko_held = true
	_run(ten, 1.5)
	_run(charging, 1.5)
	var normal := DamageModel.resolve(10.0, 1.0, ten.density(R.TORSO))
	var during_ko := DamageModel.resolve(10.0, 1.0, charging.density(R.TORSO))
	_check(during_ko.damage > normal.damage * 2.5, "a hit taken while charging Ko hurts ~3× (%.1f vs %.1f)" % [during_ko.damage, normal.damage])
	_check(charging.density(R.RIGHT_ARM) > 9.0, "while the Ko fist itself is dense (%.1f)" % charging.density(R.RIGHT_ARM))


func _test_sequencer_alternates() -> void:
	var seq := StrikeSequencer.new()
	seq.press()
	var first := seq.step(DT, 0.0)
	_check(first == seq.jab, "first press throws a jab")
	_step(seq, first.duration + DT)
	seq.press()
	var second := seq.step(DT, 0.0)
	_check(second == seq.cross, "a press within the combo window throws the cross")
	_step(seq, second.duration + DT)
	seq.press()
	_check(seq.step(DT, 0.0) == seq.jab, "and then the jab again")


func _test_sequencer_buffers_during_recovery() -> void:
	var seq := StrikeSequencer.new()
	seq.press()
	var jab := seq.step(DT, 0.0)
	_step(seq, jab.active_end)
	seq.press()
	_check(seq.step(DT, 0.0) == null, "a press during the strike doesn't cut it short")
	var started: StrikeMove = null
	var waited := 0.0
	while started == null and waited < 1.0:
		started = seq.step(DT, 0.0)
		waited += DT
	_check(started == seq.cross, "the buffered press throws the cross")
	_check(waited < jab.recover, "chained before the recovery finished (%.2f s)" % waited)


func _test_sequencer_combo_window_expires() -> void:
	var seq := StrikeSequencer.new()
	seq.press()
	var jab := seq.step(DT, 0.0)
	_step(seq, jab.duration + StrikeSequencer.COMBO_WINDOW + 0.1)
	seq.press()
	_check(seq.step(DT, 0.0) == seq.jab, "after the window the string restarts with a jab")
	_check(seq.combo == 0, "and the combo count resets")


func _test_sequencer_ko_when_charged() -> void:
	var seq := StrikeSequencer.new()
	seq.press()
	_check(seq.step(DT, 0.8) == seq.ko, "a charged fist throws Ko")
	_check(seq.ko.side == 1 and seq.ko.region == R.RIGHT_ARM, "Ko is a right straight")


func _test_move_timing() -> void:
	for move: StrikeMove in [StrikeMove.jab(), StrikeMove.cross(), StrikeMove.ko()]:
		var ok := move.active_start > move.windup and move.active_end < move.recover_start and move.duration > move.active_end
		_check(ok, "strike %d has its live frames inside the extension" % move.kind)
	_check(StrikeMove.jab().duration < StrikeMove.cross().duration, "the jab is quicker than the cross")


func _step(seq: StrikeSequencer, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		seq.step(DT, 0.0)
		t += DT


func _run(flow: AuraFlow, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		flow.step(DT, 1.0, true)
		t += DT


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
