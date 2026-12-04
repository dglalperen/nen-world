extends SceneTree
## Unit tests for Ken (AuraState), In (InVeil), the Shu object rules
## (DamageModel) and how training shapes them (NenProgress.derive_stats).
## Run headless:
##   godot --headless --path . --script res://tests/test_ken_in_shu.gd
## Exits with code 1 if any check fails.

const DT := 1.0 / 60.0
const T := NenProgress.Technique
const Q := NenProgress.Quality

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_ken_is_steady_ren()
	_test_ken_needs_ten_or_ren()
	_test_ken_gives_out_and_recovers()
	_test_ken_ends_on_mode_change()
	_test_in_settles_and_hides()
	_test_in_pushed_and_disturbed()
	_test_in_visibility_and_gyo()
	_test_shu_object_rules()
	_test_training_shapes_ken_in_shu()
	_test_sandbox_base_stats()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_ken_is_steady_ren() -> void:
	var aura := AuraState.new()
	var bursts := [0]
	aura.ren_burst.connect(func(_s: float) -> void: bursts[0] += 1)
	_check(aura.begin_ken(), "Ken starts from Ten")
	_check(aura.ken and aura.mode == AuraState.Mode.REN, "Ken is a held Ren")
	_run(aura, 2.0)
	_check(bursts[0] == 0, "Ken doesn't burst like a Ren flare")
	_check(is_zero_approx(aura.ren_power), "Ken builds no Ren charge")
	var expected := aura.ken_intensity
	_check(absf(aura.intensity - expected) < 0.05, "Ken intensity settles at its own level (%.2f vs %.2f)" % [aura.intensity, expected])
	_check(aura.intensity > 1.2 and aura.intensity < aura.stats.ren_ceiling, "Ken sits between Ten and a full Ren")
	var before := aura.reserve
	_run(aura, 3.0)
	_check(aura.reserve < before, "Ken drains the reserve")


func _test_ken_needs_ten_or_ren() -> void:
	var aura := AuraState.new()
	aura.set_mode(AuraState.Mode.ZETSU)
	_check(not aura.begin_ken(), "no Ken from Zetsu")
	aura.set_mode(AuraState.Mode.REN)
	_check(aura.begin_ken() and aura.ken, "Ken from a Ren already up")


func _test_ken_gives_out_and_recovers() -> void:
	var stats := NenStats.new()
	stats.ken_endurance = 3.0
	stats.ken_recovery = 6.0
	var aura := AuraState.new(stats)
	var broke := [false]
	aura.ken_broke.connect(func() -> void: broke[0] = true)
	aura.begin_ken()
	_run(aura, 2.0)
	_check(aura.ken and aura.ken_left > 0.5 and aura.ken_left < 1.5, "the endurance runs down while held (%.2f s left)" % aura.ken_left)
	_run(aura, 1.5)
	_check(broke[0] and not aura.ken, "Ken gives out at the end of its endurance")
	_check(aura.mode == AuraState.Mode.TEN, "giving out drops back to Ten")
	_check(not aura.begin_ken(), "a spent Ken can't be raised at once")
	_run(aura, 6.5)
	_check(aura.ken_fatigue < 0.05, "out of Ken it comes back over ken_recovery (%.2f)" % aura.ken_fatigue)
	_check(aura.begin_ken(), "and can be raised again")


func _test_ken_ends_on_mode_change() -> void:
	var aura := AuraState.new()
	aura.begin_ken()
	aura.set_mode(AuraState.Mode.ZETSU)
	_check(not aura.ken, "Zetsu ends Ken")
	aura.set_mode(AuraState.Mode.TEN)
	aura.begin_ken()
	aura.end_ken()
	_check(not aura.ken and aura.mode == AuraState.Mode.TEN, "end_ken returns to Ten")


func _test_in_settles_and_hides() -> void:
	var veil := InVeil.new()
	_check(is_zero_approx(veil.strength), "In starts off")
	veil.held = true
	_step_veil(veil, veil.stats.in_settle_time * 0.5)
	var half := veil.strength
	_step_veil(veil, veil.stats.in_settle_time * 2.0)
	_check(half > 0.1 and half < veil.strength, "In settles over in_settle_time (%.2f then %.2f)" % [half, veil.strength])
	_check(absf(veil.strength - veil.stats.in_strength_max) < 0.01, "a settled In reaches its ceiling")
	_check(veil.drain_per_second() > 0.0, "holding In costs")
	veil.held = false
	_step_veil(veil, 1.0)
	_check(is_zero_approx(veil.strength) and is_zero_approx(veil.drain_per_second()), "let go, it's gone and free")


func _test_in_pushed_and_disturbed() -> void:
	var veil := InVeil.new()
	veil.held = true
	_step_veil(veil, 3.0)
	var settled := veil.strength
	_step_veil(veil, 1.0, 1.0)
	_check(veil.strength < settled * 0.4, "a full Ren tears it (%.2f)" % veil.strength)
	_step_veil(veil, 3.0)
	veil.disturb(0.55)
	_check(veil.strength < settled * 0.7, "a blow flares through it")
	_step_veil(veil, 1.0)
	_check(absf(veil.strength - settled) < 0.01, "and it closes again")
	var running := InVeil.new()
	running.held = true
	_step_veil(running, 3.0, 0.0, 1.0)
	_check(running.strength < settled and running.strength > settled * 0.7, "running loosens it a little")
	veil.step(DT, false, 0.0, 0.0)
	_check(not veil.held, "nodes shut (not available) drop it")


func _test_in_visibility_and_gyo() -> void:
	_check(is_equal_approx(InVeil.visibility(0.0, 0.0), 1.0), "no In: plainly seen")
	_check(InVeil.visibility(0.92, 0.0) < 0.1, "a deep In is invisible to plain eyes")
	_check(InVeil.visibility(0.92, 0.2) < 0.25, "a Gyo glance misses a deep In")
	_check(InVeil.visibility(0.92, 1.0) > 0.55, "full Gyo sees through it")
	_check(InVeil.visibility(0.45, 0.0) > 0.5, "a thin In still shows")


func _test_shu_object_rules() -> void:
	var bare := DamageModel.object_density(0.6, 0.0, 1.0, 1.0)
	var coated := DamageModel.object_density(0.6, 1.0, 1.0, 1.0)
	_check(is_equal_approx(bare, 0.6), "a bare stave strikes with its own hardness")
	_check(coated > 2.0 * bare, "Shu adds the arm's aura to it (%.2f)" % coated)
	_check(DamageModel.object_density(0.6, 1.0, 1.0, 3.0) > coated, "Ryu in the arm flows on into the object")
	var tough := DamageModel.object_toughness(0.55, 1.0, 1.0)
	_check(tough > 5.0 * 0.55, "Shu makes it far harder to break (%.2f)" % tough)
	var stress := DamageModel.object_stress(1.4, 1.1)
	_check(stress > 0.55 and stress < tough, "boards snap a bare stave, not a coated one")


func _test_training_shapes_ken_in_shu() -> void:
	var base := NenStats.new()
	var novice := _apprentice()
	var stats := novice.derive_stats(base)
	_check(stats.ken_endurance < 10.0, "a novice's Ken lasts seconds (%.1f s)" % stats.ken_endurance)
	_check(stats.in_strength_max < 0.7, "a novice's In is thin (%.2f)" % stats.in_strength_max)
	_check(stats.shu_coat_time > base.shu_coat_time, "a novice's Shu spreads slowly (%.2f s)" % stats.shu_coat_time)
	var master := _apprentice()
	for technique in [T.GYO, T.KEN, T.IN, T.SHU]:
		master.unlock(technique)
		master.proficiency[technique] = 1.0
	for quality in [Q.QUANTITY, Q.OUTPUT, Q.CONTROL]:
		master.experience[quality] = 1.0e6
	var m := master.derive_stats(base)
	_check(m.ken_endurance > 120.0, "a master's Ken lasts minutes (%.0f s)" % m.ken_endurance)
	_check(m.ken_output >= stats.ken_output, "Ken's defence rises with output and skill")
	_check(m.in_strength_max > 0.9, "a master's In is near total (%.2f)" % m.in_strength_max)
	_check(m.shu_density > stats.shu_density and m.shu_coat_time < stats.shu_coat_time, "a master's Shu is denser and quicker")


func _test_sandbox_base_stats() -> void:
	var base := NenStats.new()
	var stats := NenProgress.new().derive_stats(base)
	var same := stats.ken_endurance == base.ken_endurance and stats.in_strength_max == base.in_strength_max \
		and stats.shu_density == base.shu_density and stats.ken_cost == base.ken_cost
	_check(same, "sandbox: Ken, In and Shu at base stats")


func _apprentice() -> NenProgress:
	var progress := NenProgress.apprentice()
	progress.awaken(NenProgress.Awakening.SLOW)
	for technique in [T.TEN, T.ZETSU, T.REN]:
		progress.unlock(technique)
	return progress


func _run(aura: AuraState, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		aura.step(DT)
		t += DT


func _step_veil(veil: InVeil, seconds: float, push := 0.0, moving := 0.0) -> void:
	var t := 0.0
	while t < seconds:
		veil.step(DT, true, push, moving)
		t += DT


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
