extends SceneTree
## Unit tests for AuraFlow (Ryu, Ko, Gyo, En). Run headless:
##   godot --headless --path . --script res://tests/test_aura_flow.gd
## Exits with code 1 if any check fails.

const DT := 1.0 / 60.0
const R := AuraFlow.Region

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_rest_is_even_ten()
	_test_ryu_moves_aura_over_time()
	_test_ryu_is_capped_by_skill()
	_test_ryu_split()
	_test_ko_leaves_the_rest_bare()
	_test_gyo_gathers_in_the_eyes()
	_test_en_grows_and_costs_with_radius()
	_test_unavailable_drops_everything()
	_test_drain_reaches_the_reserve()
	_test_ko_strike_spends_reserve()
	_test_bone_regions()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_rest_is_even_ten() -> void:
	var flow := AuraFlow.new()
	var total := 0.0
	for region: int in AuraFlow.BASE_SHARE:
		total += AuraFlow.BASE_SHARE[region]
	_check(is_equal_approx(total, 1.0), "base shares sum to 1")
	_run(flow, 1.0)
	var even := true
	for region: int in flow.share:
		even = even and absf(flow.density(region) - 1.0) < 0.001
	_check(even, "at rest every region has Ten density 1")
	_check(is_zero_approx(flow.drain_per_second()), "plain Ten costs nothing extra")


func _test_ryu_moves_aura_over_time() -> void:
	var flow := AuraFlow.new()
	flow.set_ryu(R.RIGHT_ARM, 0.5)
	_run(flow, 0.05)
	var early := flow.density(R.RIGHT_ARM)
	_run(flow, 1.0)
	var late := flow.density(R.RIGHT_ARM)
	_check(early > 1.0 and early < late * 0.6, "Ryu takes time to flow (%.1f -> %.1f)" % [early, late])
	_check(late > 5.0, "half the aura in one arm is a big reinforcement (%.1f)" % late)
	_check(flow.density(R.TORSO) < 0.6, "the torso gives up aura for it (%.2f)" % flow.density(R.TORSO))
	_check(_sum(flow) > 0.999 and _sum(flow) < 1.001, "Ryu conserves the total")
	flow.clear_ryu()
	_run(flow, 1.5)
	_check(absf(flow.density(R.RIGHT_ARM) - 1.0) < 0.05, "clearing Ryu lets the aura settle back")


func _test_ryu_is_capped_by_skill() -> void:
	var flow := AuraFlow.new()
	flow.set_ryu(R.LEFT_LEG, 1.0)
	_check(is_equal_approx(flow.ryu_amount, flow.stats.ryu_max_focus), "Ryu focus is capped by skill")


func _test_ryu_split() -> void:
	var flow := AuraFlow.new()
	flow.set_ryu_split({R.LEFT_ARM: 0.3, R.RIGHT_ARM: 0.25})
	_run(flow, 1.5)
	_check(flow.density(R.LEFT_ARM) > 3.0 and flow.density(R.RIGHT_ARM) > 2.5, "a split guard reinforces both forearms (%.1f, %.1f)" % [flow.density(R.LEFT_ARM), flow.density(R.RIGHT_ARM)])
	_check(flow.ryu_region == R.LEFT_ARM and is_equal_approx(flow.ryu_amount, 0.55), "ryu_region is the main focus, ryu_amount the total")
	_check(_sum(flow) > 0.999 and _sum(flow) < 1.001, "a split conserves the total")
	flow.set_ryu_split({R.LEFT_LEG: 0.6, R.RIGHT_LEG: 0.6})
	_check(is_equal_approx(flow.ryu_amount, flow.stats.ryu_max_focus), "a split above skill is scaled down to fit")
	_check(is_equal_approx(flow.ryu_focus[R.LEFT_LEG], flow.ryu_focus[R.RIGHT_LEG]), "scaling keeps the proportions")


func _test_ko_leaves_the_rest_bare() -> void:
	var flow := AuraFlow.new()
	flow.ko_held = true
	_run(flow, 0.4)
	_check(flow.ko_charge > 0.2 and flow.ko_charge < 0.6, "Ko charges up gradually (%.2f)" % flow.ko_charge)
	_run(flow, 2.0)
	_check(is_equal_approx(flow.ko_charge, 1.0), "Ko reaches full charge")
	_check(flow.density(R.RIGHT_ARM) > 10.0, "full Ko fist is over 10x Ten (%.1f)" % flow.density(R.RIGHT_ARM))
	_check(flow.density(R.TORSO) < 0.05 and flow.density(R.HEAD) < 0.05, "the rest of the body is bare")
	var charge := flow.consume_ko()
	_check(is_equal_approx(charge, 1.0) and flow.ko_charge == 0.0, "consume_ko returns and clears the charge")
	_run(flow, 1.0)
	_check(flow.density(R.TORSO) > 0.9, "aura returns to the body after the strike")


func _test_gyo_gathers_in_the_eyes() -> void:
	var flow := AuraFlow.new()
	flow.gyo = true
	_run(flow, 1.0)
	_check(flow.gyo_strength > 0.95, "Gyo strength reaches 1")
	_check(flow.density(R.EYES) > 10.0, "eyes are heavily reinforced (%.1f)" % flow.density(R.EYES))
	_check(flow.density(R.TORSO) < 0.95, "Gyo thins the rest slightly")
	_check(is_equal_approx(flow.drain_per_second(), flow.stats.gyo_cost), "Gyo costs its upkeep")


func _test_en_grows_and_costs_with_radius() -> void:
	var flow := AuraFlow.new()
	flow.en_held = true
	_run(flow, 1.0)
	var r1 := flow.en_radius
	var c1 := flow.drain_per_second()
	_run(flow, 1.0)
	var c2 := flow.drain_per_second()
	_check(is_equal_approx(r1, flow.stats.en_expand_rate), "En spreads at its expand rate")
	_check(c2 > c1 * 2.0, "En cost rises steeply with radius (%.2f -> %.2f)" % [c1, c2])
	_run(flow, 10.0)
	_check(is_equal_approx(flow.en_radius, flow.stats.en_max_radius), "En stops at its max radius")
	flow.en_held = false
	_run(flow, 1.0)
	_check(flow.en_radius == 0.0, "En collapses quickly when let go")


func _test_unavailable_drops_everything() -> void:
	var flow := AuraFlow.new()
	flow.gyo = true
	flow.en_held = true
	flow.ko_held = true
	_run(flow, 1.0)
	_run(flow, 1.5, false)
	_check(not flow.gyo and not flow.en_held and not flow.ko_held, "closed nodes cancel every technique")
	_check(flow.en_radius == 0.0 and flow.ko_charge == 0.0, "En and Ko fade out")


func _test_drain_reaches_the_reserve() -> void:
	var aura := AuraState.new()
	var flow := AuraFlow.new(aura.stats)
	flow.en_held = true
	for i in 600:
		flow.step(DT, aura.intensity, true)
		aura.technique_drain = flow.drain_per_second()
		aura.step(DT)
	_check(aura.reserve < aura.stats.reserve_max - 20.0, "holding a wide En drains the reserve (%.0f)" % aura.reserve)
	aura.set_mode(AuraState.Mode.ZETSU)
	var before := aura.reserve
	aura.step(1.0)
	_check(aura.reserve > before, "technique drain doesn't apply in Zetsu")


func _test_ko_strike_spends_reserve() -> void:
	var aura := AuraState.new()
	_check(aura.spend(10.0) and is_equal_approx(aura.reserve, 90.0), "spend takes a lump of aura")
	_check(not aura.spend(500.0) and aura.is_exhausted, "overspending exhausts the body")


func _test_bone_regions() -> void:
	var ok := AuraFlow.region_for_bone("mixamorig_RightHandIndex2") == R.RIGHT_ARM \
		and AuraFlow.region_for_bone("mixamorig_LeftForeArm") == R.LEFT_ARM \
		and AuraFlow.region_for_bone("mixamorig_LeftUpLeg") == R.LEFT_LEG \
		and AuraFlow.region_for_bone("mixamorig_RightToeBase") == R.RIGHT_LEG \
		and AuraFlow.region_for_bone("mixamorig_Head") == R.HEAD \
		and AuraFlow.region_for_bone("mixamorig_Neck") == R.HEAD \
		and AuraFlow.region_for_bone("mixamorig_Spine2") == R.TORSO \
		and AuraFlow.region_for_bone("mixamorig_LeftShoulder") == R.LEFT_ARM
	_check(ok, "bones map to body regions")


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
