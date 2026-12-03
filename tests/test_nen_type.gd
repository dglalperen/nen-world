extends SceneTree
## Unit tests for NenType (the hexagon and affinities). Run headless:
##   godot --headless --path . --script res://tests/test_nen_type.gd
## Exits with code 1 if any check fails.

const T := NenType.Type

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_check(NenType.affinity(T.ENHANCER, T.ENHANCER) == 1.0, "own category is 100%")
	_check(NenType.affinity(T.ENHANCER, T.TRANSMUTER) == 0.8 and NenType.affinity(T.ENHANCER, T.EMITTER) == 0.8,
		"Enhancer's neighbours (Transmutation, Emission) are 80%")
	_check(NenType.affinity(T.ENHANCER, T.CONJURER) == 0.6 and NenType.affinity(T.ENHANCER, T.MANIPULATOR) == 0.6,
		"two steps away (Conjuration, Manipulation) is 60%")
	_check(NenType.affinity(T.EMITTER, T.CONJURER) == 0.4, "opposite (Emitter vs Conjuration) is 40%")
	_check(NenType.affinity(T.TRANSMUTER, T.MANIPULATOR) == 0.4, "opposite (Transmuter vs Manipulation) is 40%")
	var others_locked := true
	for t: int in NenType.LIST_ORDER:
		if t != T.SPECIALIST:
			others_locked = others_locked and NenType.affinity(t, T.SPECIALIST) == 0.0
	_check(others_locked, "only Specialists can use Specialization")
	_check(NenType.affinity(T.SPECIALIST, T.SPECIALIST) == 1.0, "Specialists have their own category")
	_check(NenType.affinity(T.SPECIALIST, T.CONJURER) == 0.8 and NenType.affinity(T.SPECIALIST, T.MANIPULATOR) == 0.8,
		"Specialists sit between Conjuration and Manipulation")
	_check(NenType.affinity(T.SPECIALIST, T.ENHANCER) == 0.4, "Specialists are weakest at Enhancement")
	var symmetric := true
	for a: int in NenType.LIST_ORDER:
		for b: int in NenType.LIST_ORDER:
			if a != T.SPECIALIST and b != T.SPECIALIST:
				symmetric = symmetric and NenType.affinity(a, b) == NenType.affinity(b, a)
	_check(symmetric, "affinity is symmetric outside Specialization")
	_check(NenType.USER_NAMES.size() == 6 and NenType.KANJI.size() == 6 and NenType.DIVINATION.size() == 6,
		"every type has a name, kanji and divination sign")

	var stats := NenStats.new()
	stats.nen_type = T.ENHANCER
	var enhancer := AuraState.new(stats)
	var stats2 := NenStats.new()
	stats2.nen_type = T.CONJURER
	var conjurer := AuraState.new(stats2)
	enhancer.intensity = 3.0
	conjurer.intensity = 3.0
	_check(enhancer.physical_multiplier > conjurer.physical_multiplier,
		"Enhancers reinforce the body better (%.2f vs %.2f)" % [enhancer.physical_multiplier, conjurer.physical_multiplier])
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
