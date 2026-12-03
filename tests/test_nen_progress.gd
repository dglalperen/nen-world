extends SceneTree
## Unit tests for NenProgress (and the progression hooks in NenStats,
## AuraState and AuraFlow). Run headless:
##   godot --headless --path . -s tests/test_nen_progress.gd
## Exits with code 1 if any check fails.

const DT := 1.0 / 60.0
const T := NenProgress.Technique
const Q := NenProgress.Quality

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_sandbox_identity()
	_test_sandbox_never_grows()
	_test_apprentice_starts_closed()
	_test_prerequisites()
	_test_soft_caps()
	_test_strain_scaled_gains()
	_test_fatigue_and_rest()
	_test_proficiency()
	_test_awakening_paths()
	_test_derived_stats_grow()
	_test_novice_techniques()
	_test_save_round_trip()
	_test_signals()
	_test_dormant_body()
	_test_unstable_ten_leaks()
	_test_flow_progression_hooks()
	_test_stats_assign_keeps_type()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_sandbox_identity() -> void:
	var progress := NenProgress.new()
	var base := NenStats.new()
	base.nen_type = NenType.Type.EMITTER
	var derived := progress.derive_stats(base)
	_check(derived != base, "derive_stats returns a copy")
	var same := true
	for property in base.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			same = same and derived.get(property.name) == base.get(property.name)
	_check(same, "sandbox: every derived stat equals the base")
	var all_open := true
	for technique in NenProgress.TECHNIQUE_NAMES.size():
		all_open = all_open and progress.is_unlocked(technique) and progress.skill(technique) == 1.0
	_check(all_open, "sandbox: everything unlocked at proficiency 1")
	_check(progress.awakened, "sandbox counts as awakened")


func _test_sandbox_never_grows() -> void:
	var progress := NenProgress.new()
	var gain := progress.train(T.REN, Q.OUTPUT, 1.0, 60.0)
	_check(gain == 0.0 and progress.experience[Q.OUTPUT] == 0.0 and progress.fatigue == 0.0,
		"sandbox: training changes nothing")


func _test_apprentice_starts_closed() -> void:
	var progress := NenProgress.apprentice()
	_check(not progress.awakened, "an apprentice starts unawakened")
	_check(not progress.is_unlocked(T.TEN) and progress.skill(T.TEN) == 0.0, "nothing is learned at first")
	_check(not progress.can_learn(T.TEN), "nothing can be learned before the nodes open")
	_check(progress.train(-1, Q.QUANTITY, 1.0, 10.0) == 0.0, "an unawakened body doesn't train")


func _test_prerequisites() -> void:
	var progress := NenProgress.apprentice()
	progress.awaken(NenProgress.Awakening.SLOW)
	_check(progress.can_learn(T.TEN), "Ten is the first technique")
	_check(not progress.can_learn(T.REN), "Ren needs Ten")
	_check(not progress.unlock(T.GYO) and not progress.is_unlocked(T.GYO), "unlock refuses a technique out of order")
	_check(progress.unlock(T.TEN) and progress.is_unlocked(T.TEN), "Ten unlocks")
	_check(progress.skill(T.TEN) > 0.0 and progress.skill(T.TEN) < 0.1, "a new technique starts at low proficiency")
	progress.unlock(T.REN)
	_check(progress.can_learn(T.GYO) and progress.can_learn(T.EN), "Gyo and En open after Ten and Ren")
	_check(not progress.can_learn(T.KO), "Ko needs Zetsu and Gyo too")
	_check(progress.missing_prerequisites(T.KO) == ([T.ZETSU, T.GYO] as Array[int]), "missing prerequisites are listed")
	progress.unlock(T.ZETSU)
	progress.unlock(T.GYO)
	_check(progress.unlock(T.KO), "Ko unlocks once its prerequisites are met")
	_check(not progress.can_learn(T.RYU), "Ryu needs Ken")


func _test_soft_caps() -> void:
	var progress := _awake()
	var levels: Array[float] = []
	for i in 4:
		progress.fatigue = 0.0
		progress.train(-1, Q.OUTPUT, 1.0, 60.0)
		levels.append(progress.level(Q.OUTPUT))
	var first := levels[0]
	var last := levels[3] - levels[2]
	_check(first > 0.1, "the first minute at the limit moves a quality noticeably (%.2f)" % first)
	_check(last < first * 0.85 and last > 0.0, "later gains are smaller but real (%.3f vs %.3f)" % [last, first])
	progress.experience[Q.OUTPUT] = 1.0e6
	_check(progress.level(Q.OUTPUT) <= 1.0, "a quality never passes its cap")


func _test_strain_scaled_gains() -> void:
	var easy := _awake()
	var hard := _awake()
	var mid := _awake()
	_check(easy.train(-1, Q.QUANTITY, 0.2, 30.0) == 0.0, "strain far from the limit teaches nothing")
	var g_mid := mid.train(-1, Q.QUANTITY, 0.65, 30.0)
	var g_hard := hard.train(-1, Q.QUANTITY, 1.0, 30.0)
	_check(g_mid > 0.0 and g_hard > g_mid * 3.0, "gains rise steeply near the limit (%.2f vs %.2f)" % [g_hard, g_mid])
	_check(easy.fatigue == 0.0, "effortless practice doesn't tire")


func _test_fatigue_and_rest() -> void:
	var progress := _awake()
	var first := progress.train(-1, Q.OUTPUT, 1.0, 10.0)
	progress.train(-1, Q.OUTPUT, 1.0, 50.0)
	var tired := progress.fatigue
	var later := progress.train(-1, Q.OUTPUT, 1.0, 10.0)
	_check(tired > 0.4, "a minute at the limit tires (%.2f)" % tired)
	_check(later < first * 0.6, "a tired body gains less (%.2f vs %.2f)" % [later, first])
	var before_rest := progress.fatigue
	progress.rest(10.0, 0.1)
	_check(progress.fatigue < before_rest and progress.fatigue > before_rest - 0.1, "time passing rests slowly")
	progress.rest(40.0, 1.0)
	_check(progress.fatigue == 0.0, "meditating in Zetsu restores a tired body within a minute")
	var no_tire := _awake()
	no_tire.train(-1, Q.OUTPUT, 1.0, 10.0, false)
	_check(no_tire.fatigue == 0.0 and no_tire.experience[Q.OUTPUT] > 0.0, "train(tiring = false) grows without tiring")
	no_tire.tire(1.0, 10.0)
	_check(no_tire.fatigue > 0.05, "tire() adds the fatigue once")
	var zetsu := _awake()
	zetsu.unlock(T.TEN)
	zetsu.unlock(T.ZETSU)
	zetsu.train(T.ZETSU, Q.QUANTITY, 1.0, 20.0)
	_check(zetsu.fatigue == 0.0 and zetsu.experience[Q.QUANTITY] > 0.0, "recovering in Zetsu trains without tiring")


func _test_proficiency() -> void:
	var progress := _awake()
	progress.unlock(T.TEN)
	var start := progress.skill(T.TEN)
	progress.train(T.TEN, -1, 1.0, 30.0)
	var after := progress.skill(T.TEN)
	_check(after > start + 0.1, "practice at the limit raises proficiency (%.2f -> %.2f)" % [start, after])
	_check(progress.experience[Q.CONTROL] == 0.0, "quality -1 trains only the technique")
	for i in 40:
		progress.fatigue = 0.0
		progress.train(T.TEN, -1, 1.0, 60.0)
	_check(progress.skill(T.TEN) <= 1.0 and progress.skill(T.TEN) > 0.95, "proficiency approaches 1 and stops there")
	var locked := _awake()
	locked.train(T.GYO, Q.CONTROL, 1.0, 30.0)
	_check(locked.skill(T.GYO) == 0.0 and not locked.proficiency.has(T.GYO), "a locked technique gains no proficiency")


func _test_awakening_paths() -> void:
	var slow := NenProgress.apprentice()
	var forced := NenProgress.apprentice()
	slow.awaken(NenProgress.Awakening.SLOW)
	forced.awaken(NenProgress.Awakening.FORCED)
	var base := NenStats.new()
	var s := slow.derive_stats(base)
	var f := forced.derive_stats(base)
	_check(s.reserve_max < f.reserve_max, "a forced awakening holds more aura (%.0f vs %.0f)" % [f.reserve_max, s.reserve_max])
	_check(s.flare_rate > f.flare_rate and s.ryu_flow_rate > f.ryu_flow_rate, "a slow awakening controls better")
	_check(f.leak_rate > base.leak_rate and s.leak_rate < base.leak_rate, "before Ten a forced awakening gushes, a slow one seeps")
	forced.unlock(T.TEN)
	_check(forced.derive_stats(base).leak_rate < f.leak_rate, "finding Ten stops the gush")
	forced.awaken(NenProgress.Awakening.FORCED)
	_check(is_equal_approx(forced.experience[Q.QUANTITY], NenProgress.AWAKENING_GRANT[NenProgress.Awakening.FORCED][Q.QUANTITY]),
		"awakening twice grants nothing more")


func _test_derived_stats_grow() -> void:
	var base := NenStats.new()
	var novice := _awake()
	var master := _awake()
	for quality in 3:
		master.experience[quality] = 5000.0
	var n := novice.derive_stats(base)
	var m := master.derive_stats(base)
	_check(n.reserve_max < base.reserve_max and m.reserve_max > base.reserve_max * 1.8,
		"reserve: novice %.0f < base %.0f < master %.0f" % [n.reserve_max, base.reserve_max, m.reserve_max])
	_check(n.ren_ceiling < 2.0 and m.ren_ceiling > base.ren_ceiling, "Ren ceiling grows with output (%.1f -> %.1f)" % [n.ren_ceiling, m.ren_ceiling])
	_check(n.ren_cost > m.ren_cost, "Ren gets cheaper with training")
	_check(n.flare_rate < base.flare_rate and m.flare_rate > base.flare_rate, "control speeds the shroud")
	_check(base.reserve_max == 100.0 and base.ren_ceiling == 3.5, "derive_stats never modifies the base")


func _test_novice_techniques() -> void:
	var base := NenStats.new()
	var novice := _awake()
	for technique in [T.TEN, T.REN, T.ZETSU, T.GYO, T.EN, T.KO]:
		novice.unlock(technique)
	var master := _awake()
	for technique in [T.TEN, T.REN, T.ZETSU, T.GYO, T.EN, T.KO, T.KEN]:
		master.unlock(technique)
		master.proficiency[technique] = 1.0
	master.unlock(T.RYU)
	master.proficiency[T.RYU] = 1.0
	master.experience[Q.CONTROL] = 5000.0
	var n := novice.derive_stats(base)
	var m := master.derive_stats(base)
	_check(n.en_max_radius >= 2.0 and n.en_max_radius <= 3.5, "a novice's En reaches 2-3 m (%.1f)" % n.en_max_radius)
	_check(m.en_max_radius > base.en_max_radius, "a master's En reaches past 10 m (%.1f)" % m.en_max_radius)
	var n_cost := n.en_cost + n.en_cost_per_m2 * 2.5 * 2.5
	var m_cost := m.en_cost + m.en_cost_per_m2 * 2.5 * 2.5
	_check(n_cost > m_cost * 2.5, "a novice's En is expensive (%.2f vs %.2f AP/s at 2.5 m)" % [n_cost, m_cost])
	_check(n.gyo_ramp_time > 0.5 and m.gyo_ramp_time == 0.0, "a novice's Gyo has to be gathered; a master's is instant")
	_check(n.gyo_clarity < 0.65 and m.gyo_clarity > 0.99, "a novice's Gyo shows hidden aura faintly")
	_check(n.ko_charge_rate < base.ko_charge_rate * 0.5 and n.ko_spill > 0.5 and m.ko_spill == 0.0,
		"a novice's Ko charges slowly and spills")
	_check(n.ten_stability < 0.5 and m.ten_stability > 0.99, "a novice's Ten is unstable, a master's settled")
	_check(n.ryu_flow_rate < base.ryu_flow_rate * 0.6 and m.ryu_flow_rate > base.ryu_flow_rate, "Ryu flows faster with skill")
	_check(n.en_steadiness < 0.5 and m.en_steadiness == 1.0, "a novice's En wavers")


func _test_save_round_trip() -> void:
	var progress := _awake(NenProgress.Awakening.FORCED)
	progress.unlock(T.TEN)
	progress.unlock(T.REN)
	progress.train(T.REN, Q.OUTPUT, 0.9, 20.0)
	var file := ConfigFile.new()
	file.set_value("progress", "data", progress.to_dict())
	var text := file.encode_to_text()
	var loaded_file := ConfigFile.new()
	loaded_file.parse(text)
	var loaded := NenProgress.from_dict(loaded_file.get_value("progress", "data", {}))
	_check(not loaded.sandbox and loaded.awakening == NenProgress.Awakening.FORCED, "mode and awakening survive a save")
	_check(loaded.is_unlocked(T.REN) and not loaded.is_unlocked(T.GYO), "unlocked techniques survive a save")
	_check(is_equal_approx(loaded.skill(T.REN), progress.skill(T.REN)), "proficiency survives a save")
	_check(is_equal_approx(loaded.experience[Q.OUTPUT], progress.experience[Q.OUTPUT])
		and is_equal_approx(loaded.fatigue, progress.fatigue), "experience and fatigue survive a save")
	var base := NenStats.new()
	_check(is_equal_approx(loaded.derive_stats(base).ren_ceiling, progress.derive_stats(base).ren_ceiling),
		"a loaded progress derives the same stats")
	var grew := []
	loaded.quality_grew.connect(func(q: int, _v: float) -> void: grew.append(q))
	loaded.train(-1, Q.OUTPUT, 0.31, 0.01)
	_check(grew.is_empty(), "loading doesn't re-announce old growth")


func _test_signals() -> void:
	var progress := NenProgress.apprentice()
	var events := []
	progress.awakened_changed.connect(func(on: bool) -> void: events.append(["awake", on]))
	progress.technique_unlocked.connect(func(t: int) -> void: events.append(["unlock", t]))
	progress.quality_grew.connect(func(q: int, _v: float) -> void: events.append(["grew", q]))
	progress.proficiency_changed.connect(func(t: int, _v: float) -> void: events.append(["skill", t]))
	progress.awaken(NenProgress.Awakening.SLOW)
	progress.unlock(T.TEN)
	progress.unlock(T.TEN)
	progress.train(T.TEN, Q.CONTROL, 1.0, 5.0)
	var kinds := events.map(func(e: Array) -> String: return e[0])
	_check(kinds.count("awake") == 1 and kinds.count("unlock") == 1, "awaken and unlock signal once each")
	_check(kinds.has("grew") and kinds.has("skill"), "training signals growth")
	var count := events.size()
	progress.train(T.TEN, Q.CONTROL, 1.0, 0.001)
	_check(events.size() == count, "growth signals fire per whole percent, not every report")


func _test_dormant_body() -> void:
	var aura := AuraState.new()
	aura.force_mode(AuraState.Mode.DORMANT)
	_run(aura, 3.0)
	_check(aura.intensity < 0.02, "a dormant body shows no shroud")
	_run(aura, 120.0)
	_check(aura.reserve > 5.0 and aura.reserve < aura.stats.reserve_max - 5.0 and not aura.is_exhausted,
		"a dormant body seeps aura but never collapses (%.0f AP)" % aura.reserve)
	aura.reserve = 50.0
	aura.set_mode(AuraState.Mode.REN)
	aura.force_mode(AuraState.Mode.LEAK)
	aura.rest_mode = AuraState.Mode.LEAK
	aura.exhaustion_left = 0.01
	_run(aura, 0.1)
	_check(aura.mode == AuraState.Mode.LEAK, "after exhaustion the body falls back to its rest mode")


func _test_unstable_ten_leaks() -> void:
	var steady := AuraState.new()
	var shaky := AuraState.new()
	shaky.stats.ten_stability = 0.3
	steady.strain = 1.0
	shaky.strain = 1.0
	steady.reserve = 50.0
	shaky.reserve = 50.0
	_run(steady, 5.0)
	_run(shaky, 5.0)
	_check(steady.ten_leak == 0.0 and shaky.ten_leak > 0.5, "an unstable Ten leaks under strain")
	_check(shaky.reserve < steady.reserve - 2.0, "the leak costs aura")


func _test_flow_progression_hooks() -> void:
	var flow := AuraFlow.new()
	flow.stats.gyo_ramp_time = 0.8
	flow.stats.gyo_flow_rate = 4.0
	flow.gyo = true
	_step_flow(flow, 0.3)
	var early := flow.gyo_strength
	_step_flow(flow, 1.0)
	_check(early < 0.25 and flow.gyo_strength > 0.8, "a novice's Gyo takes about a second (%.2f -> %.2f)" % [early, flow.gyo_strength])
	var total := 0.0
	for region: int in flow.share:
		total += flow.share[region]
	_check(is_equal_approx(total, 1.0), "shares still add up with a separate eye rate")

	var ryu := AuraFlow.new()
	ryu.ryu_enabled = false
	ryu.set_ryu(AuraFlow.Region.RIGHT_ARM, 0.5)
	_step_flow(ryu, 1.0)
	_check(absf(ryu.density(AuraFlow.Region.RIGHT_ARM) - 1.0) < 0.01 and ryu.drain_per_second() == 0.0,
		"Ryu not learned: the aura doesn't move and costs nothing")

	var ko := AuraFlow.new()
	ko.stats.ko_spill = 0.8
	ko.ko_held = true
	_step_flow(ko, 5.0)
	_check(ko.ko_charge < 0.7 and is_equal_approx(ko.ko_charge, ko.ko_limit), "a spilling Ko can't be gathered whole")


func _test_stats_assign_keeps_type() -> void:
	var live := NenStats.new()
	live.nen_type = NenType.Type.CONJURER
	var other := NenStats.new()
	other.reserve_max = 42.0
	other.nen_type = NenType.Type.ENHANCER
	live.assign(other)
	_check(live.reserve_max == 42.0 and live.nen_type == NenType.Type.CONJURER, "assign copies stats but keeps the type")


func _awake(path := NenProgress.Awakening.SLOW) -> NenProgress:
	var progress := NenProgress.apprentice()
	progress.awaken(path)
	for quality in 3:
		progress.experience[quality] = 0.0
	progress._reported_level.clear()
	return progress


func _run(aura: AuraState, seconds: float) -> void:
	for i in int(seconds / DT):
		aura.step(DT)


func _step_flow(flow: AuraFlow, seconds: float) -> void:
	for i in int(seconds / DT):
		flow.step(DT, 1.0, true)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS ", label)
	else:
		_failures += 1
		print("FAIL ", label)
