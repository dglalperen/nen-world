extends SceneTree
## Unit tests for Hatsu composed from parts: the HatsuParts catalog, potency
## per part by type, memory capacity of moves and composed designs,
## validation rules, saving round-trip, the plain sentence a move reads as,
## and the starter presets (HatsuPresets).
## Run headless:
##   godot --headless --path . -s tests/test_hatsu_compose.gd
## Exits with code 1 if any check fails.

const T := NenType.Type
const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_catalog()
	_test_potency()
	_test_param_value()
	_test_move_capacity()
	_test_design_capacity()
	_test_move_problems()
	_test_design_validate()
	_test_round_trip()
	_test_describe()
	_test_presets()
	_test_classic_untouched()
	_test_casting_tables()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_catalog() -> void:
	var all_named := true
	for kind: StringName in [P.KIND_CARRIER, P.KIND_PROPERTY, P.KIND_EFFECT, P.KIND_TRIGGER]:
		for id in P.ids(kind):
			var part := P.part(kind, id)
			var ok := not part.is_empty() and not String(part.name).is_empty() \
				and not String(part.description).is_empty() and float(part.cost) >= 0.0 and part.params is Array
			if not ok:
				print("    part without name/description/cost: %s %s" % [kind, id])
			all_named = all_named and ok
	_check(all_named, "every carrier, property, effect and trigger is named, described and costed")
	_check(P.ids(P.KIND_CARRIER).size() == P.CARRIERS.size() and P.ids(P.KIND_EFFECT).size() == P.EFFECTS.size(),
		"ids() lists the whole catalog")
	_check(P.part(P.KIND_CARRIER, &"nonsense").is_empty() and not P.has_part(P.KIND_EFFECT, &"nonsense"),
		"unknown parts are empty")
	_check(P.category_of(P.KIND_CARRIER, &"tether") == T.CONJURER and P.category_of(P.KIND_EFFECT, &"drain") == T.SPECIALIST
		and P.category_of(P.KIND_PROPERTY, &"edged") == T.TRANSMUTER and P.category_of(P.KIND_TRIGGER, &"press") == -1,
		"parts carry their category (triggers none)")
	var every_category := true
	for category in NenType.COUNT:
		every_category = every_category and not P.carriers_of(category).is_empty()
	_check(every_category, "every category has carriers")
	var triggers_ok := true
	for id in P.ids(P.KIND_CARRIER):
		var list := P.triggers_for(id)
		triggers_ok = triggers_ok and not list.is_empty() and list[0] == &"press"
	_check(triggers_ok, "every carrier can be used on a press")
	_check(P.part(P.KIND_TRIGGER, &"delay").params.size() == 1 and P.part(P.KIND_TRIGGER, &"charge").params.size() == 1,
		"timed and charged triggers have a tunable")


func _test_potency() -> void:
	var d := HatsuDesign.composed("Test", [P.make_move("", &"shot", [&"impact"])])
	_check(is_equal_approx(P.potency_of(d, P.KIND_CARRIER, &"shot", T.EMITTER), 1.0), "an Emitter's shot is at full strength")
	_check(is_equal_approx(P.potency_of(d, P.KIND_CARRIER, &"tether", T.EMITTER), 0.4), "an Emitter's chain (opposite) is at 40%")
	_check(is_equal_approx(P.potency_of(d, P.KIND_EFFECT, &"impact", T.EMITTER), 0.8), "impact (Enhancement) is at 80% for an Emitter")
	_check(is_equal_approx(P.potency_of(d, P.KIND_PROPERTY, &"edged", T.ENHANCER), 0.8), "properties go by Transmutation affinity")
	_check(is_equal_approx(P.potency_of(d, P.KIND_PROPERTY, &"plain", T.EMITTER), 1.0), "plain aura is never weakened")
	_check(P.potency_of(d, P.KIND_EFFECT, &"swap", T.ENHANCER) == 0.0 and P.potency_of(d, P.KIND_EFFECT, &"swap", T.SPECIALIST) == 1.0,
		"Specialization parts are a Specialist's alone")
	d.conditions.append({"id": &"chant", "level": 2})
	var gain := d.condition_multiplier()
	_check(gain > 1.0 and is_equal_approx(P.potency_of(d, P.KIND_CARRIER, &"shot", T.EMITTER), gain),
		"conditions multiply every part")
	var riposte := P.make_move("", &"field", [&"slow", {"id": &"bind", "level": 2}], &"plain", &"on_hit")
	var pots := P.move_potencies(null, riposte, T.EMITTER)
	_check(pots.has(&"slow") and pots.has(&"bind") and pots.has(&"carrier") and pots.has(&"property"),
		"move potencies cover every effect and the carrier")
	_check(is_equal_approx(pots[&"bind"], P.potency_of(null, P.KIND_EFFECT, &"bind", T.EMITTER) * 1.15),
		"a riposte's effects bite harder than affinity alone (the level is HatsuEffects' to apply)")
	_check(P.level_strength(0) < P.level_strength(P.DEFAULT_LEVEL) and is_equal_approx(P.level_strength(P.DEFAULT_LEVEL), 1.0)
		and P.level_strength(2) > 1.0, "effect levels: light weaker, firm as is, deep stronger")
	_check(is_equal_approx(P.param_cost(P.KIND_EFFECT, &"impact", {"cost": 0.5}), 0.5 * float(P.part(P.KIND_EFFECT, &"impact").cost) * P.SHARE_COST_SCALE)
		and is_equal_approx(P.param_cost(P.KIND_TRIGGER, &"charge", {"cost": 6.0}), 6.0 * P.PARAM_COST_SCALE),
		"tunable costs: shares of the part, or capacity points scaled down")


func _test_param_value() -> void:
	var move := P.make_move("", &"shot", [&"impact"], &"plain", &"delay", {&"trigger": {&"delay": 1.0}})
	_check(is_equal_approx(P.param_value(move, P.KIND_TRIGGER, &"delay"), 1.0), "a stored tunable is read")
	_check(is_equal_approx(P.delay_seconds(move), P.DELAY_RANGE.y), "the fuse at 1 is the longest")
	var unset := P.make_move("", &"shot", [&"impact"], &"plain", &"delay")
	_check(is_equal_approx(P.param_value(unset, P.KIND_TRIGGER, &"delay"), 0.3), "an unset tunable takes the part's default")
	_check(is_equal_approx(P.param_value(unset, &"impact", &"nonexistent"), 0.5), "an unknown tunable reads 0.5")
	var loose := {"carrier": &"shot", "effects": [{"id": &"impact", "level": 1}], "params": {"trigger": {"delay": 3.0}}, "trigger": &"delay"}
	_check(is_equal_approx(P.param_value(loose, P.KIND_TRIGGER, &"delay"), 1.0), "String keys work and values are clamped")


func _test_move_capacity() -> void:
	var shot := P.make_move("", &"shot", [&"impact"])
	var home := P.move_capacity(shot, T.EMITTER)
	var away := P.move_capacity(shot, T.CONJURER)
	_check(home > 0.0 and away > home, "a move costs more far from its parts' categories")
	var two := P.make_move("", &"shot", [&"impact", &"knockback"])
	_check(P.move_capacity(two, T.EMITTER) > home, "another effect costs capacity")
	var deep := P.make_move("", &"shot", [{"id": &"impact", "level": 2}])
	var light := P.make_move("", &"shot", [{"id": &"impact", "level": 0}])
	_check(P.move_capacity(deep, T.EMITTER) > home and home > P.move_capacity(light, T.EMITTER),
		"a deeper effect costs more")
	var edged := P.make_move("", &"shot", [&"impact"], &"edged")
	_check(P.move_capacity(edged, T.EMITTER) > home, "a property costs capacity, plain none")
	var charged := P.make_move("", &"shot", [&"impact"], &"plain", &"charge", {&"trigger": {&"gather": 1.0}})
	var slow := P.make_move("", &"shot", [&"impact"], &"plain", &"charge", {&"trigger": {&"gather": 0.0}})
	_check(P.move_capacity(charged, T.EMITTER) > P.move_capacity(slow, T.EMITTER), "pushing a tunable costs capacity")
	var breakdown := P.cost_breakdown(edged, T.EMITTER)
	var total := 0.0
	for e in breakdown:
		total += float(e.capacity)
	_check(breakdown.size() == 4 and is_equal_approx(total, P.move_capacity(edged, T.EMITTER)),
		"the cost breakdown lists every part and adds up")
	# The edged property is two steps from an Emitter: priced at DISTANCE_COST[2].
	var property_entry: Dictionary = breakdown[1]
	_check(property_entry.kind == P.KIND_PROPERTY and property_entry.distance == 2
		and is_equal_approx(property_entry.capacity, (property_entry.base + property_entry.tuning) * HatsuDesign.DISTANCE_COST[2]),
		"each part is priced by its own category's distance")


func _test_design_capacity() -> void:
	var one := HatsuDesign.composed("One", [P.make_move("a", &"shot", [&"impact"])])
	var two := HatsuDesign.composed("Two", [P.make_move("a", &"shot", [&"impact"]), P.make_move("b", &"shot", [&"impact"])])
	_check(is_equal_approx(two.capacity_used(T.EMITTER), 2.0 * one.capacity_used(T.EMITTER) + P.EXTRA_MOVE_COST),
		"each extra move adds its parts plus the cost of holding several")
	_check(one.category == T.EMITTER and one.form == &"" and one.is_composed(), "a composed design takes its first carrier's category")
	var heavy := HatsuDesign.composed("Heavy", [
		P.make_move("a", &"puppet", [&"seal", &"stun", &"impact"], &"electric", &"after_strike"),
		P.make_move("b", &"pillar", [&"bind", &"seal", &"stun"], &"heavy", &"proximity"),
		P.make_move("c", &"tether", [&"bind", &"seal", &"pull"], &"edged", &"on_hit"),
	])
	_check(heavy.capacity_used(T.EMITTER) > HatsuDesign.CAPACITY, "three heavy moves overflow a mind far from them")
	_check(_mentions(heavy.validate(T.EMITTER), "memory capacity"), "an over-full composed design is refused")


func _test_move_problems() -> void:
	_check(P.move_problems(P.make_move("", &"shot", [&"impact"])).is_empty(), "a simple shot is fine")
	_check(not P.move_problems(P.make_move("", &"shot", [])).is_empty(), "a move needs an effect")
	_check(not P.move_problems(P.make_move("", &"shot", [&"impact", &"bind", &"slow", &"stun"])).is_empty(),
		"a move holds at most three effects")
	_check(not P.move_problems(P.make_move("", &"shot", [&"impact", &"impact"])).is_empty(), "an effect twice is refused")
	_check(not P.move_problems(P.make_move("", &"nonsense", [&"impact"])).is_empty(), "an unknown carrier is refused")
	_check(not P.move_problems(P.make_move("", &"shot", [&"nonsense"])).is_empty(), "an unknown effect is refused")
	_check(not P.move_problems(P.make_move("", &"shot", [&"impact"], &"sparkly")).is_empty(), "an unknown property is refused")
	_check(not P.move_problems(P.make_move("", &"shot", [&"impact"], &"plain", &"whenever")).is_empty(), "an unknown trigger is refused")
	_check(not P.move_problems(P.make_move("", &"mine", [&"heal"])).is_empty(), "a mine can't heal")
	_check(not P.move_problems(P.make_move("", &"body", [&"impact"])).is_empty(), "the body can't hit itself")
	_check(P.move_problems(P.make_move("", &"body", [&"heal", &"shield"])).is_empty(), "the body can mend and harden itself")
	_check(not P.move_problems(P.make_move("", &"strike", [&"impact"], &"plain", &"after_strike")).is_empty(),
		"blows don't need a Follow-through")
	_check(not P.move_problems(P.make_move("", &"cling", [&"mark"], &"plain", &"charge")).is_empty(),
		"a carrier refuses triggers it can't take")
	_check(not P.move_problems(P.make_move("", &"tether", [&"pull", &"knockback"])).is_empty(),
		"throwing back and dragging in at once is refused")
	_check(not P.move_problems(P.make_move("", &"strike", [&"swap"])).is_empty(), "trading places on a punch does nothing")
	_check(not P.move_problems(P.make_move("", &"body", [&"heal"], &"mist")).is_empty(), "mist on the body is refused")
	_check(not P.move_problems(P.make_move("", &"rewind", [&"heal"], &"edged")).is_empty(), "a state of mind takes no property")
	_check(not P.move_problems(P.make_move("", &"puppet", [&"compel"], &"plain", &"after_strike")).is_empty(),
		"compelling a possessed body adds nothing")
	var out_of_range := P.make_move("", &"shot", [&"impact"], &"plain", &"delay", {&"trigger": {&"delay": 1.5}})
	_check(not P.move_problems(out_of_range).is_empty(), "a tunable outside 0..1 is refused")
	var every_effect_somewhere := true
	for id in P.ids(P.KIND_EFFECT):
		var somewhere := false
		for carrier in P.ids(P.KIND_CARRIER):
			somewhere = somewhere or id in P.effects_for(carrier)
		every_effect_somewhere = every_effect_somewhere and somewhere
	_check(every_effect_somewhere, "every effect fits some carrier")


func _test_design_validate() -> void:
	var good := HatsuDesign.composed("Snare", [P.make_move("Snap", &"tether", [&"pull", &"bind"], &"elastic")])
	_check(good.validate(T.CONJURER).is_empty(), "a simple composed design can be sealed: %s" % [good.validate(T.CONJURER)])
	var unnamed := HatsuDesign.composed("", [P.make_move("", &"shot", [&"impact"])])
	_check(_mentions(unnamed.validate(T.EMITTER), "no name"), "a composed design needs a name")
	var four := HatsuDesign.composed("Four", [P.make_move("a", &"shot", [&"impact"]), P.make_move("b", &"shot", [&"impact"]),
		P.make_move("c", &"shot", [&"impact"]), P.make_move("d", &"shot", [&"impact"])])
	_check(_mentions(four.validate(T.EMITTER), "at most 3 moves"), "at most three moves")
	var twins := HatsuDesign.composed("Twins", [P.make_move("Same", &"shot", [&"impact"]), P.make_move("same", &"seeker", [&"impact"])])
	_check(_mentions(twins.validate(T.EMITTER), "both called"), "moves need different names")
	var lonely := HatsuDesign.composed("Lonely", [P.make_move("Take", &"puppet", [&"slow"])])
	_check(_mentions(lonely.validate(T.MANIPULATOR), "medium"), "Possession without a mark or a touch is refused")
	var touched := HatsuDesign.composed("Touched", [P.make_move("Take", &"puppet", [&"slow"], &"plain", &"after_strike")])
	_check(touched.validate(T.MANIPULATOR).is_empty(), "Possession through a touch is fine: %s" % [touched.validate(T.MANIPULATOR)])
	var marked := HatsuDesign.composed("Marked", [P.make_move("Tag", &"shot", [&"mark"]), P.make_move("Take", &"puppet", [&"slow"])])
	_check(marked.validate(T.MANIPULATOR).is_empty(), "Possession of a marked body is fine: %s" % [marked.validate(T.MANIPULATOR)])
	var swap := HatsuDesign.composed("Swap", [P.make_move("Away", &"body", [&"swap"], &"plain", &"on_hit")])
	_check(_mentions(swap.validate(T.SPECIALIST), "marked"), "trading places from the body needs a mark")
	var drain := HatsuDesign.composed("Drain", [P.make_move("Sip", &"tether", [&"drain"])])
	_check(_mentions(drain.validate(T.CONJURER), "Only a Specialist"), "Specialization effects are refused to others")
	_check(drain.validate(T.SPECIALIST).is_empty(), "and allowed to a Specialist: %s" % [drain.validate(T.SPECIALIST)])
	var wrong_category := HatsuDesign.composed("Wrong", [P.make_move("a", &"shot", [&"impact"])])
	wrong_category.category = T.ENHANCER
	_check(_mentions(wrong_category.validate(T.EMITTER), "first move"), "the category follows the first move")
	var still := HatsuDesign.composed("Still", [P.make_move("Grip", &"cling", [&"mark"])])
	still.conditions.append({"id": &"vow_unmoving", "level": 0})
	_check(_mentions(still.validate(T.TRANSMUTER), "without moving"), "conditions are checked against the moves")
	var bound := HatsuDesign.composed("Bound", [P.make_move("Shot", &"shot", [&"impact"])])
	bound.conditions.append({"id": &"chant", "level": 1})
	bound.conditions.append({"id": &"vow_no_gyo", "level": 0})
	_check(bound.validate(T.EMITTER).is_empty() and bound.condition_multiplier() > 1.0, "composed designs take conditions and vows")


func _test_round_trip() -> void:
	var d := HatsuDesign.composed("Round Trip", [
		P.make_move("One", &"tether", [&"pull", {"id": &"bind", "level": 2}], &"elastic", &"charge", {&"trigger": {&"gather": 0.8}}),
		P.make_move("Two", &"field", [&"slow"], &"mist", &"delay", {&"trigger": {&"delay": 0.25}}),
	])
	d.conditions.append({"id": &"zetsu_after", "level": 1})
	d.sealed_at = 1234
	var data := d.to_dict()
	var json := JSON.parse_string(JSON.stringify(data)) as Dictionary
	var back := HatsuDesign.from_dict(json)
	_check(back.is_composed() and back.moves.size() == 2 and back.category == d.category and back.ability_name == d.ability_name,
		"moves survive saving through JSON")
	var m: Dictionary = back.moves[0]
	_check(m.carrier == &"tether" and m.property == &"elastic" and m.trigger == &"charge" and m.carrier is StringName,
		"carrier, property and trigger come back as ids")
	var effects: Array = m.effects
	_check(effects.size() == 2 and effects[1].id == &"bind" and int(effects[1].level) == 2, "effects and their depth come back")
	_check(is_equal_approx(P.param_value(m, P.KIND_TRIGGER, &"gather"), 0.8)
		and is_equal_approx(P.param_value(back.moves[1], P.KIND_TRIGGER, &"delay"), 0.25), "tunables come back")
	_check(is_equal_approx(back.capacity_used(T.CONJURER), d.capacity_used(T.CONJURER))
		and back.validate(T.CONJURER) == d.validate(T.CONJURER), "the copy costs and validates the same")
	_check(back.condition_level(&"zetsu_after") == 1 and back.sealed_at == 1234, "conditions and the seal survive")
	var classic := HatsuDesign.new()
	classic.ability_name = "Classic"
	classic.form = &"surge"
	_check(not classic.to_dict().has("moves") and not HatsuDesign.from_dict(classic.to_dict()).is_composed(),
		"a classic design saves no moves")


func _test_describe() -> void:
	var chain := P.make_move("", &"tether", [&"bind", &"drain"], &"edged")
	var text := P.describe(chain)
	_check(text.begins_with("An edged chain") and text.contains("latches onto") and text.contains("held fast")
		and text.contains("aura drawn into you") and text.ends_with("."), "a chain reads as a sentence: \"%s\"" % text)
	var body := P.describe(P.make_move("", &"body", [&"heal", &"shield"], &"plain", &"on_hit"))
	_check(body.begins_with("The instant you are struck") and body.contains("your wounds close"), "the body speaks of you: \"%s\"" % body)
	var strike := P.describe(P.make_move("", &"strike", [&"impact", &"heal"]))
	_check(strike.contains("struck hard") and strike.contains("your wounds close"), "mending on a blow mends you: \"%s\"" % strike)
	var fuse := P.describe(P.make_move("", &"mine", [&"stun"], &"electric", &"delay", {&"trigger": {&"delay": 0.0}}))
	_check(fuse.begins_with("0.4 s after it is set") and fuse.contains("crackling"), "a fuse says how long: \"%s\"" % fuse)
	var fist := P.describe(P.make_move("", &"one_point", [&"impact"], &"heavy"))
	_check(fist.begins_with("All of your aura") and fist.contains("heavy as wet stone"), "a property follows a possessive: \"%s\"" % fist)
	var all_fine := true
	for carrier in P.ids(P.KIND_CARRIER):
		var effects := P.effects_for(carrier)
		var line := P.describe(P.make_move("", carrier, effects.slice(0, 2)))
		all_fine = all_fine and line.length() > 20 and line.ends_with(".") and line.substr(0, 1) == line.substr(0, 1).to_upper()
	_check(all_fine, "every carrier describes itself")
	var bell := P.describe(P.make_move("", &"pillar", [&"impact", &"stun"], &"plain", &"proximity"))
	_check(bell.begins_with("Set where you aim, once someone steps near it"), "a set pillar says it is set and waits: \"%s\"" % bell)
	var tar := P.describe(P.make_move("", &"field", [&"slow"], &"adhesive", &"proximity"))
	_check(tar.begins_with("Set round you, once someone comes close"), "a close field set round you says so: \"%s\"" % tar)
	# Every carrier that can lie in wait really waits: by itself (the body-side
	# ones, BtCarrier; the mine, armed by nature) or set (HatsuParts.SET_TRAPS).
	var unhandled: Array[String] = []
	for carrier in P.ids(P.KIND_CARRIER):
		if not &"proximity" in P.triggers_for(carrier) or P.SET_TRAPS.has(carrier) or carrier == &"mine":
			continue
		if _base_of(P.carrier_script_path(carrier)) != "BtCarrier":
			unhandled.append(String(carrier))
	_check(unhandled.is_empty(), "every carrier that can lie in wait waits (unhandled: %s)" % ", ".join(unhandled))
	_check(not P.is_set_trap(P.make_move("", &"mine", [&"impact"], &"plain", &"proximity"))
		and P.is_set_trap(P.make_move("", &"bulwark", [&"knockback"], &"plain", &"proximity"))
		and P.set_trap_on_user(P.make_move("", &"bulwark", [&"knockback"], &"plain", &"proximity"))
		and not P.set_trap_on_user(P.make_move("", &"field", [&"slow"], &"plain", &"proximity", {&"carrier": {&"anchor": 0.8}})),
		"a rampart is set round you, a thrown field where you aim; a mine is not set")


## The class a carrier script finally extends (following path extends).
func _base_of(path: String) -> String:
	for i in 6:
		var source := FileAccess.get_file_as_string(path)
		var found := ""
		for line in source.split("\n"):
			if line.begins_with("extends "):
				found = line.substr(8).strip_edges()
				break
		if found.begins_with("\""):
			path = found.trim_prefix("\"").trim_suffix("\"")
			continue
		var named := _class_path(found)
		if named.is_empty() or found == "BtCarrier":
			return found
		path = named
	return ""


## The carrier-folder script that declares `class_name name` ("" if none).
func _class_path(name: String) -> String:
	var dir := "res://scripts/hatsu/compose/carriers/"
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd") and FileAccess.get_file_as_string(dir + file).begins_with("class_name %s\n" % name):
			return dir + file
	return ""


func _test_presets() -> void:
	var presets := HatsuPresets.all()
	_check(presets.size() >= 12, "at least twelve presets")
	var types := {}
	var carriers := {}
	var properties := {}
	var triggers := {}
	var effects := {}
	var ids := {}
	var all_valid := true
	for p in presets:
		types[p.type] = true
		ids[p.id] = true
		var d := HatsuPresets.design(p.id)
		var problems := d.validate(p.type)
		if not problems.is_empty():
			print("    preset %s: %s" % [p.id, problems])
		all_valid = all_valid and problems.is_empty() and not String(p.idea).is_empty()
		for m in d.moves:
			carriers[m.carrier] = true
			properties[m.property] = true
			triggers[m.trigger] = true
			for e in P.effects_of(m):
				effects[e.id] = true
	_check(all_valid, "every preset can be sealed by its own type")
	_check(types.size() == NenType.COUNT, "presets span all six types")
	_check(ids.size() == presets.size(), "preset ids are unique")
	_check(properties.size() == P.PROPERTIES.size(), "presets use every property")
	_check(triggers.size() == P.TRIGGERS.size(), "presets use every trigger")
	_check(effects.size() == P.EFFECTS.size(), "presets use every effect (%d of %d)" % [effects.size(), P.EFFECTS.size()])
	_check(carriers.size() >= 16, "presets use most carriers (%d of %d)" % [carriers.size(), P.CARRIERS.size()])
	_check(HatsuPresets.for_type(T.CONJURER)[0].type == T.CONJURER and HatsuPresets.design(&"nope") == null,
		"presets by type, unknown id is null")


## The classic single-form path is untouched by moves.
func _test_classic_untouched() -> void:
	var d := HatsuDesign.new()
	d.ability_name = "Plain Shot"
	d.category = T.EMITTER
	d.form = &"shot"
	d.params = HatsuForms.default_params(&"shot")
	_check(not d.is_composed() and d.validate(T.EMITTER).is_empty(), "a classic design still validates")
	_check(is_equal_approx(d.capacity_used(T.EMITTER), HatsuForms.capacity_cost(&"shot", d.params)),
		"a classic design is priced by its form")


## The fight-casting tables (HatsuParts "Casting in a fight") name real
## parts, and leave a move as written untouched.
func _test_casting_tables() -> void:
	var ok := true
	for id in P.RYU_OFFENCE + P.RYU_DEFENCE:
		ok = ok and P.EFFECTS.has(id)
	_check(ok, "the Ryu lean's offence and defence lists name real effects")
	var shared := false
	for id in P.RYU_OFFENCE:
		shared = shared or id in P.RYU_DEFENCE
	_check(not shared, "no effect is both offence and defence")
	ok = true
	for id in P.SHU_CARRIERS:
		ok = ok and P.CARRIERS.has(id) and P.CARRIERS[id] in [T.CONJURER, T.MANIPULATOR]
	_check(ok, "Shu reaches only conjured carriers and the props threads move")
	ok = true
	for id: StringName in P.CARRIERS:
		var move := P.make_move("T", id, [])
		ok = ok and P.is_trap(move) == (P.reach(id) == P.Reach.TRAP)
	_check(ok, "every trap-reach carrier counts as a trap on a press, and only those")
	_check(is_equal_approx(P.carrier_tempo(P.MASTERY_BASE), 1.0) and is_equal_approx(P.ryu_gain(&"impact", 0.0, 1.0), 1.0)
		and is_equal_approx(P.shu_gain(&"weapon", 0.0), 1.0), "a move as written, no lean, no Shu: every casting factor is 1")
	_check(P.cast_tell(1.0) < P.cast_tell(0.0) and P.CAST_BUFFER <= 0.2, "a master's tell is shorter; the buffer stays short")


func _mentions(problems: Array[String], text: String) -> bool:
	for p in problems:
		if p.contains(text):
			return true
	return false


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if ok:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)
