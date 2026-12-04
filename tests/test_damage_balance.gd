extends SceneTree
## The damage table: every player move against every stance, through the real
## AuraFlow densities and NenStats, pinned to the ranges the game is tuned
## for (100 health for the player, 120..240 for opponents). DamageModel's
## rules are in its header; this file proves the numbers stay sane while the
## Nen logic holds (the density contest, Ko on a bare spot, a Zetsu body, a
## Ryu guard shrugging off a Ryu fist). Prints the table with the old linear
## model alongside. Run headless:
##   godot --headless --path . --script res://tests/test_damage_balance.gd

const DT := 1.0 / 60.0
const R := AuraFlow.Region

var _failures := 0
var _checks := 0
## A fully trained Enhancer at full Ren (NenStats defaults: Ren ceiling 3.5).
var _stats := NenStats.new()


func _initialize() -> void:
	_test_baselines()
	_test_table()
	_test_nen_logic_holds()
	_test_partner_blows_on_the_player()
	_test_bout_length()
	_test_soft_cap()
	_test_impact_stop()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


# --- Densities from the live flow ------------------------------------------------

## Density of `region` after `requests` (region -> Ryu share) settle at
## `intensity` (1 Ten, ren_ceiling Ren).
func _density(region: int, intensity: float, ryu := {}, stats: NenStats = null) -> float:
	var flow := AuraFlow.new(stats if stats else _stats)
	if not ryu.is_empty():
		flow.set_ryu_split(ryu)
	for i in 120:
		flow.step(DT, intensity, true)
	return flow.density(region)


func _ko_density(intensity: float, stats: NenStats = null) -> float:
	var flow := AuraFlow.new(stats if stats else _stats)
	flow.ko_region = R.RIGHT_ARM
	flow.ko_held = true
	for i in 600:
		flow.step(DT, intensity, true)
	return flow.density(R.RIGHT_ARM)


func _ko_bare(intensity: float) -> float:
	var flow := AuraFlow.new(_stats)
	flow.ko_region = R.RIGHT_ARM
	flow.ko_held = true
	for i in 600:
		flow.step(DT, intensity, true)
	return flow.density(R.TORSO)


func _strength(intensity: float, stats: NenStats = null) -> float:
	var aura := AuraState.new(stats if stats else _stats)
	aura.intensity = intensity
	return aura.physical_multiplier * aura.physical_multiplier


## The pre-rework linear model, for the printed comparison only.
static func _old(base: float, a: float, d: float, strength := 1.0, blocked := false) -> float:
	return base * sqrt(strength) * (0.5 + a) / (0.5 + d) * (0.5 if blocked else 1.0)


# --- Checks ----------------------------------------------------------------------

func _test_baselines() -> void:
	_check(is_equal_approx(DamageModel.resolve(6.0, 1.0, 1.0).damage, 6.0), "a Ten jab on Ten is the jab's base")
	_check(is_equal_approx(DamageModel.resolve(10.0, 0.0, 1.0).damage, 10.0 / 3.0), "below a Ten fist the contest stays linear (Zetsu fist on Ten = 1/3)")
	_check(is_equal_approx(DamageModel.resolve(10.0, 1.0, 0.0).damage, 30.0), "the defence side is linear: a Zetsu body takes 3x")


## Moves (rows) x stances (columns), printed, with every cell pinned.
func _test_table() -> void:
	var ren := _stats.ren_ceiling
	var ten_body := _density(R.TORSO, 1.0)
	var ren_body := _density(R.TORSO, ren)
	var ken_body := 1.0 + _stats.ken_output * (ren - 1.0)
	var guard := _density(R.LEFT_ARM, 1.0, {R.LEFT_ARM: 0.5 * 0.55, R.RIGHT_ARM: 0.5 * 0.45})
	var zetsu := 0.0
	var ko_bare := _ko_bare(1.0)
	var defenders := {"Ten": [ten_body, false], "Ren": [ren_body, false], "Ken": [ken_body, false],
		"Ryu guard": [guard, true], "Zetsu": [zetsu, false], "Ko-bare": [ko_bare, false]}

	var moves: Array[StrikeMove] = [StrikeMove.jab(), StrikeMove.cross(), StrikeMove.hook(),
		StrikeMove.heavy_straight(), StrikeMove.uppercut()]
	# Agent A's new moves, when they exist (kicks and so on).
	for id: StringName in [&"low_kick", &"roundhouse", &"axe_kick", &"dash_strike", &"air_strike", &"air_stomp"]:
		var probe := StrikeMove.new()
		if probe.has_method(id):
			var m: Variant = probe.call(id)
			if m is StrikeMove:
				moves.append(m)
	var worst := 0.0
	var header := "%-22s" % "move / stance"
	for name: String in defenders:
		header += "%17s" % name
	print(header)
	for m: StrikeMove in moves:
		for stance: String in ["Ten", "Ten+Ryu", "Ren+Ryu"]:
			var intensity := ren if stance == "Ren+Ryu" else 1.0
			var region := m.region
			var a := _density(region, intensity, {region: m.ryu} if stance != "Ten" else {})
			var strength := _strength(intensity)
			var line := "%-22s" % ("%s %s" % [_move_name(m), stance])
			for name: String in defenders:
				var d: float = defenders[name][0]
				var blocked: bool = defenders[name][1]
				var r := DamageModel.resolve(m.damage, a, d, strength, blocked)
				worst = maxf(worst, r.damage / m.damage)
				line += "%17s" % ("%.0f (was %.0f)" % [r.damage, _old(m.damage, a, d, strength, blocked)])
			print(line)
	# Ko rows.
	for intensity: float in [1.0, ren]:
		var ko := StrikeMove.ko()
		var a := _ko_density(intensity)
		var strength := _strength(intensity)
		var line := "%-22s" % ("ko full %s" % ("Ren" if intensity > 1.0 else "Ten"))
		for name: String in defenders:
			var r := DamageModel.resolve(ko.damage, a, defenders[name][0], strength, defenders[name][1])
			worst = maxf(worst, r.damage / ko.damage)
			line += "%17s" % ("%.0f (was %.0f)" % [r.damage, _old(ko.damage, a, defenders[name][0], strength, defenders[name][1])])
		print(line)
	_check(worst <= DamageModel.MULT_CEILING + 0.001, "no cell passes the ceiling (%.2fx base)" % worst)

	var jab := StrikeMove.jab()
	var heavy := StrikeMove.heavy_straight()
	var ryu_jab := DamageModel.resolve(jab.damage, _density(R.LEFT_ARM, 1.0, {R.LEFT_ARM: jab.ryu}), ten_body)
	_check(_in(ryu_jab.damage, 8.0, 13.0), "a Ryu jab on Ten: 8..13 (%.1f, was %.1f)" % [ryu_jab.damage, _old(6.0, ryu_jab.attacker_density, ten_body)])
	var ryu_heavy := DamageModel.resolve(heavy.damage, _density(R.RIGHT_ARM, 1.0, {R.RIGHT_ARM: heavy.ryu}), ten_body)
	_check(_in(ryu_heavy.damage, 20.0, 32.0), "a Ryu heavy on Ten: 20..32 (%.1f)" % ryu_heavy.damage)
	var ren_fist := _density(R.RIGHT_ARM, ren, {R.RIGHT_ARM: heavy.ryu})
	var ren_heavy := DamageModel.resolve(heavy.damage, ren_fist, ten_body, _strength(ren))
	var was := _old(heavy.damage, ren_fist, ten_body, _strength(ren))
	_check(was > 400.0, "the old model put a Ren heavy at %.0f" % was)
	_check(_in(ren_heavy.damage, 35.0, 65.0), "a Ren-fuelled heavy on Ten now: 35..65 (%.1f)" % ren_heavy.damage)
	var into_ren := DamageModel.resolve(heavy.damage, ren_fist, ren_body, _strength(ren))
	var into_ken := DamageModel.resolve(heavy.damage, ren_fist, ken_body, _strength(ren))
	_check(into_ren.damage < ren_heavy.damage * 0.5, "the same heavy into a Ren body: less than half (%.1f)" % into_ren.damage)
	_check(into_ken.damage < ren_heavy.damage * 0.7, "and into Ken: a wall that holds (%.1f)" % into_ken.damage)
	var ko_ren := DamageModel.resolve(16.0, _ko_density(ren), ko_bare, _strength(ren))
	_check(_in(ko_ren.damage, 90.0, 115.0), "a full Ko under Ren on a bare spot: 90..115, devastating (%.1f)" % ko_ren.damage)
	var ko_ten_bare := DamageModel.resolve(16.0, _ko_density(1.0), ko_bare)
	_check(ko_ten_bare.damage > ryu_heavy.damage * 2.5, "a Ten Ko on a bare spot dwarfs a Ryu heavy (%.1f)" % ko_ten_bare.damage)
	var ko_ten := DamageModel.resolve(16.0, _ko_density(1.0), ten_body)
	_check(ko_ten.damage > ryu_heavy.damage, "a Ko on Ten still out-hits a Ryu heavy (%.1f vs %.1f)" % [ko_ten.damage, ryu_heavy.damage])


func _test_nen_logic_holds() -> void:
	var fist := _density(R.RIGHT_ARM, 1.0, {R.RIGHT_ARM: 0.55})
	var guard := _density(R.LEFT_ARM, 1.0, {R.LEFT_ARM: 0.5 * 0.55, R.RIGHT_ARM: 0.5 * 0.45})
	var plain := DamageModel.resolve(10.0, 1.0, 1.0)
	var into_guard := DamageModel.resolve(10.0, fist, guard)
	_check(into_guard.damage < plain.damage * 0.7, "a Ryu-dense forearm takes a Ryu fist at less than a plain exchange (%.1f vs %.1f)" % [into_guard.damage, plain.damage])
	var blocked := DamageModel.resolve(10.0, fist, guard, 1.0, true)
	_check(blocked.damage < plain.damage * 0.4, "and a Ryu guard blocking it shrugs it off (%.1f)" % blocked.damage)
	var on_zetsu := DamageModel.resolve(10.0, fist, 0.0)
	var on_ten := DamageModel.resolve(10.0, fist, 1.0)
	var on_ken := DamageModel.resolve(10.0, fist, 2.4)
	_check(on_zetsu.damage > on_ten.damage * 2.0 and on_ten.damage > on_ken.damage, "the same fist: Zetsu > Ten > Ken (%.0f / %.0f / %.0f)" % [on_zetsu.damage, on_ten.damage, on_ken.damage])
	var ryu := DamageModel.resolve(10.0, fist, 1.0)
	_check(ryu.damage > plain.damage * 1.4, "Ryu in the fist still pays (%.1f vs %.1f)" % [ryu.damage, plain.damage])
	var more := DamageModel.resolve(10.0, fist * 2.0, 1.0)
	_check(more.damage > ryu.damage and more.damage < ryu.damage * 1.5, "twice the aura in the fist: more, with diminishing returns (%.1f)" % more.damage)
	_check(ryu.ratio > 3.0, "ratio stays the raw contest for Gyo and the logs (%.2f)" % ryu.ratio)


## Tsumugi, the wanderers and Oboro hit the player (100 health): every blow
## lands in a sane range and a bout takes many clean hits.
func _test_partner_blows_on_the_player() -> void:
	var player_torso := 1.0
	for level in [OpponentTier.Level.NOVICE, OpponentTier.Level.STEADY, OpponentTier.Level.ADEPT]:
		var profile := OpponentTier.profile(level)
		var arm := _density(R.LEFT_ARM, 1.0, {R.LEFT_ARM: profile.strike_ryu}, profile.stats)
		var jab := DamageModel.resolve(OpponentMoves.DAMAGE[OpponentBrain.Move.JAB], arm, player_torso)
		var ren := lerpf(1.0, profile.stats.ren_ceiling, 0.75)
		var rarm := _density(R.RIGHT_ARM, ren, {R.RIGHT_ARM: profile.strike_ryu}, profile.stats)
		var heavy := DamageModel.resolve(OpponentMoves.DAMAGE[OpponentBrain.Move.HEAVY], rarm, player_torso, _strength(ren, profile.stats))
		print("partner %s: jab %.1f  heavy %.1f" % [OpponentTier.NAMES[level], jab.damage, heavy.damage])
		_check(_in(jab.damage, 2.5, 9.0), "%s jab on the player: 2.5..9 (%.1f)" % [OpponentTier.NAMES[level], jab.damage])
		_check(_in(heavy.damage, 5.0, 20.0), "%s Ren heavy on the player: 5..20 (%.1f)" % [OpponentTier.NAMES[level], heavy.damage])


## How many clean blows a bout takes: the novice yields at 20% of its pool.
func _test_bout_length() -> void:
	var novice := OpponentTier.profile(OpponentTier.Level.NOVICE)
	var to_yield := novice.max_health * (1.0 - novice.yield_at)
	var body := _density(R.TORSO, 1.0, {}, novice.stats)
	var heavy := StrikeMove.heavy_straight()
	var hit := DamageModel.resolve(heavy.damage, _density(R.RIGHT_ARM, 1.0, {R.RIGHT_ARM: heavy.ryu}), body)
	var jab := DamageModel.resolve(6.0, _density(R.LEFT_ARM, 1.0, {R.LEFT_ARM: 0.45}), body)
	_check(to_yield / hit.damage >= 3.0, "a novice takes at least 3 clean Ryu heavies (%.1f)" % (to_yield / hit.damage))
	_check(to_yield / jab.damage >= 8.0, "and at least 8 clean Ryu jabs (%.1f)" % (to_yield / jab.damage))


func _test_impact_stop() -> void:
	var O := GuardState.Outcome
	var light := FeelFx.impact_stop(0.05, 6.0, O.HIT)
	var heavy := FeelFx.impact_stop(0.085, 30.0, O.HIT, true)
	var block := FeelFx.impact_stop(0.085, 4.0, O.BLOCK, true)
	var broken := FeelFx.impact_stop(0.085, 30.0, O.BREAK, true)
	_check(heavy > light and broken >= heavy and block < light + 0.01, "hit-stop: a clean heavy holds longer than a jab, a block is short, a break longest (%.3f %.3f %.3f %.3f)" % [light, heavy, block, broken])
	_check(heavy <= 0.16, "and never long enough to feel like a stall")


func _test_soft_cap() -> void:
	_check(is_equal_approx(DamageModel.soft_cap(2.0), 2.0), "the cap leaves ordinary blows alone")
	_check(DamageModel.soft_cap(100.0) <= DamageModel.MULT_CEILING and DamageModel.soft_cap(8.0) < DamageModel.MULT_CEILING, "and holds the extremes at the ceiling")
	var a := DamageModel.soft_cap(DamageModel.MULT_KNEE)
	var b := DamageModel.soft_cap(DamageModel.MULT_KNEE + 0.01)
	_check(absf((b - a) / 0.01 - 1.0) < 0.02, "with no kink at the knee")


func _move_name(m: StrikeMove) -> String:
	var id: Variant = m.get(&"id")
	if id is StringName and id != &"":
		return String(id)
	return ["jab", "cross", "ko", "hook", "heavy", "uppercut"][m.kind] if m.kind < 6 else "kind %d" % m.kind


static func _in(v: float, lo: float, hi: float) -> bool:
	return v >= lo and v <= hi


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
