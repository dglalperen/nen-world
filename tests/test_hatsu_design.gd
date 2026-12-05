extends SceneTree
## Unit tests for a user's own Hatsu: HatsuDesign (memory capacity, the
## strength conditions give, validation, saving), the HatsuForms and
## HatsuConditions catalogs, and the runtime condition checks on fake states.
## Run headless:
##   godot --headless --path . -s tests/test_hatsu_design.gd
## Exits with code 1 if any check fails.

const T := NenType.Type
const C = preload("res://scripts/hatsu/hatsu_conditions.gd")

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_forms_catalog()
	_test_capacity_grows_with_distance()
	_test_capacity_grows_with_tunables()
	_test_multiplier_diminishes()
	_test_vows_weigh_more()
	_test_validate()
	_test_round_trip()
	_test_conditions_catalog()
	_test_preconditions()
	_test_vows_broken()
	_test_color_saved()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _design(category: int, form: StringName, conditions: Array = []) -> HatsuDesign:
	var d := HatsuDesign.new()
	d.ability_name = "Test"
	d.category = category
	d.form = form
	d.params = HatsuForms.default_params(form)
	for c: Dictionary in conditions:
		d.conditions.append(c)
	return d


func _test_forms_catalog() -> void:
	var every := true
	var all_described := true
	for category in NenType.COUNT:
		var list := HatsuForms.forms(category)
		every = every and list.size() >= 2 and list.size() <= 3
		for form in list:
			all_described = all_described and HatsuForms.category_of(form) == category \
				and not HatsuForms.form_name(form).is_empty() and not HatsuForms.form_description(form).is_empty() \
				and not HatsuForms.params(form).is_empty()
			for p in HatsuForms.params(form):
				all_described = all_described and p.has("id") and p.has("label") and p.has("description") and p.cost > 0.0
	_check(every, "every category has two or three forms")
	_check(all_described, "every form is named, described and has costed tunables")
	_check(HatsuForms.default_form(T.ENHANCER) == &"surge" and HatsuForms.default_form(T.SPECIALIST) == &"foresight",
		"the basic technique is each category's first form")
	_check(HatsuForms.value({"might": 2.0}, &"might") == 1.0 and HatsuForms.value({}, &"might") == 0.5,
		"tunable values are clamped and default to 0.5")


func _test_capacity_grows_with_distance() -> void:
	var d := _design(T.EMITTER, &"shot")
	var own := d.capacity_used(T.EMITTER)
	_check(own > 0.0 and own < HatsuDesign.CAPACITY, "an Emitter's basic shot fits easily (%.0f)" % own)
	var last := own
	var growing := true
	for user: int in [T.MANIPULATOR, T.SPECIALIST, T.CONJURER]:
		var cost := d.capacity_used(user)
		growing = growing and cost > last
		last = cost
	_check(growing, "the further the user's type round the hexagon, the more it costs")
	_check(is_equal_approx(d.capacity_used(T.ENHANCER), d.capacity_used(T.MANIPULATOR)),
		"the cost depends on distance, not direction")


func _test_capacity_grows_with_tunables() -> void:
	var d := _design(T.ENHANCER, &"surge")
	var base := d.capacity_used(T.ENHANCER)
	d.params[&"might"] = 1.0
	_check(d.capacity_used(T.ENHANCER) > base, "pushing a tunable up costs capacity")
	var plain := _design(T.EMITTER, &"shot").capacity_used(T.EMITTER)
	var seeker := _design(T.EMITTER, &"seeker").capacity_used(T.EMITTER)
	_check(seeker > plain, "a more complex form costs more at the same tuning")
	for p in HatsuForms.params(&"surge"):
		d.params[p.id] = 1.0
	_check(d.capacity_used(T.ENHANCER) <= HatsuDesign.CAPACITY, "an Enhancer can max out a Surge")
	_check(d.capacity_used(T.MANIPULATOR) > HatsuDesign.CAPACITY,
		"but a maxed Surge is beyond a Manipulator's capacity")


func _test_multiplier_diminishes() -> void:
	_check(is_equal_approx(_design(T.ENHANCER, &"surge").condition_multiplier(), 1.0),
		"no conditions, no gain")
	var one := _design(T.ENHANCER, &"surge", [{"id": &"low_aura", "level": 1}]).condition_multiplier()
	var two := _design(T.ENHANCER, &"surge", [{"id": &"low_aura", "level": 1},
		{"id": &"chant", "level": 1}]).condition_multiplier()
	var strict := _design(T.ENHANCER, &"surge", [{"id": &"low_aura", "level": 2}]).condition_multiplier()
	_check(one > 1.0 and two > one, "each condition adds strength")
	_check(strict > one, "a stricter level gives more")
	var first_gain := HatsuDesign.multiplier_for(0.4) - HatsuDesign.multiplier_for(0.0)
	var later_gain := HatsuDesign.multiplier_for(2.4) - HatsuDesign.multiplier_for(2.0)
	_check(later_gain < first_gain, "with diminishing returns")
	_check(HatsuDesign.multiplier_for(100.0) <= 1.0 + HatsuDesign.MAX_CONDITION_GAIN,
		"and a ceiling no pile of rules gets past")
	var doubled := _design(T.ENHANCER, &"surge", [{"id": &"chant", "level": 1}, {"id": &"chant", "level": 1}])
	_check(is_equal_approx(doubled.condition_multiplier(), _design(T.ENHANCER, &"surge",
		[{"id": &"chant", "level": 1}]).condition_multiplier()), "a duplicate condition counts once")


func _test_vows_weigh_more() -> void:
	# The Oath of Ground and Rooted-throughout bind the same thing; sworn as a
	# vow it is worth more, and more again the heavier the penalty.
	var condition := C.weight(&"stillness", 1)
	var sealed := C.weight(&"vow_unmoving", 0)
	var lost := C.weight(&"vow_unmoving", 2)
	_check(sealed > condition, "a vow outweighs the plain condition (%.2f > %.2f)" % [sealed, condition])
	_check(lost > sealed, "and the heavier the penalty sworn, the more it gives")
	var by_vow := _design(T.ENHANCER, &"surge", [{"id": &"vow_unmoving", "level": 2}]).condition_multiplier()
	var by_condition := _design(T.ENHANCER, &"surge", [{"id": &"stillness", "level": 1}]).condition_multiplier()
	_check(by_vow > by_condition, "so the design is stronger for it")


func _test_validate() -> void:
	var good := _design(T.EMITTER, &"shot", [{"id": &"chant", "level": 0}])
	_check(good.validate(T.EMITTER).is_empty(), "a sound design validates: %s" % [good.validate(T.EMITTER)])
	var unnamed := _design(T.EMITTER, &"shot")
	unnamed.ability_name = "  "
	_check(_mentions(unnamed.validate(T.EMITTER), "name"), "a design needs a name")
	var long := _design(T.EMITTER, &"shot")
	long.ability_name = "x".repeat(HatsuDesign.MAX_NAME_LENGTH + 1)
	_check(_mentions(long.validate(T.EMITTER), "too long"), "and not too long a one")
	var special := _design(T.SPECIALIST, &"foresight")
	_check(_mentions(special.validate(T.EMITTER), "Specialist"), "Specialization is for Specialists")
	_check(special.validate(T.SPECIALIST).is_empty(), "who can build it")
	var full := _design(T.ENHANCER, &"surge")
	for p in HatsuForms.params(&"surge"):
		full.params[p.id] = 1.0
	_check(_mentions(full.validate(T.MANIPULATOR), "capacity"), "an over-full design is refused")
	var wrong := _design(T.EMITTER, &"surge")
	_check(_mentions(wrong.validate(T.EMITTER), "not a form"), "a form must belong to its category")
	var clash := _design(T.EMITTER, &"shot", [{"id": &"stillness", "level": 0}, {"id": &"vow_unmoving", "level": 0}])
	_check(_mentions(clash.validate(T.EMITTER), "same thing"), "conflicting conditions are refused")
	var cling := _design(T.TRANSMUTER, &"cling", [{"id": &"vow_unmoving", "level": 0}])
	_check(_mentions(cling.validate(T.TRANSMUTER), "without moving"), "a moving form can't swear not to move")
	var cling_ok := _design(T.TRANSMUTER, &"cling", [{"id": &"stillness", "level": 0}])
	_check(cling_ok.validate(T.TRANSMUTER).is_empty(), "but may start still")
	var many := _design(T.EMITTER, &"shot", [{"id": &"chant", "level": 0}, {"id": &"low_aura", "level": 0},
		{"id": &"blood_price", "level": 0}, {"id": &"zetsu_after", "level": 0}, {"id": &"after_strike", "level": 0}])
	_check(_mentions(many.validate(T.EMITTER), "at most"), "too many conditions are refused")
	var unknown := _design(T.EMITTER, &"shot", [{"id": &"nonsense", "level": 0}])
	_check(_mentions(unknown.validate(T.EMITTER), "Unknown"), "unknown conditions are refused")
	var bad_param := _design(T.EMITTER, &"shot")
	bad_param.params[&"wings"] = 0.5
	_check(_mentions(bad_param.validate(T.EMITTER), "no tunable"), "unknown tunables are refused")


func _test_round_trip() -> void:
	var d := _design(T.CONJURER, &"pillar", [{"id": &"chant", "level": 2}, {"id": &"vow_no_gyo", "level": 1}])
	d.ability_name = "Pale Column"
	d.params[&"force"] = 0.8
	d.sealed_at = 1700000000
	d.broken = {"id": "vow_no_gyo", "penalty": C.Penalty.SEAL, "until": 1700000180}
	var data := d.to_dict()
	var back := HatsuDesign.from_dict(data)
	_check(back.to_dict() == data, "to_dict / from_dict round-trips")
	_check(back.form == &"pillar" and back.ability_name == "Pale Column" and back.category == T.CONJURER,
		"name, category and form survive")
	_check(is_equal_approx(back.param(&"force"), 0.8) and back.condition_level(&"chant") == 2,
		"tunables and condition levels survive")
	_check(is_equal_approx(back.condition_multiplier(), d.condition_multiplier())
		and is_equal_approx(back.capacity_used(T.EMITTER), d.capacity_used(T.EMITTER)),
		"so do its strength and its cost")
	_check(back.is_sealed() and back.broken.get("until") == 1700000180, "sealed state and a broken vow survive")
	# Saved through a format that turns StringNames to Strings (JSON-like).
	var json := JSON.parse_string(JSON.stringify(data)) as Dictionary
	var from_json := HatsuDesign.from_dict(json)
	_check(from_json.form == &"pillar" and from_json.condition_level(&"vow_no_gyo") == 1
		and is_equal_approx(from_json.param(&"force"), 0.8), "and it survives a JSON trip")
	var empty := HatsuDesign.from_dict({})
	_check(not empty.is_sealed() and empty.conditions.is_empty(), "an empty dict gives a blank draft")


func _test_conditions_catalog() -> void:
	var kinds := {}
	var sound := true
	for c in C.catalog():
		kinds[c.kind] = true
		sound = sound and not c.name.is_empty() and not c.description.is_empty() and c.levels.size() >= 2
		for l: Dictionary in c.levels:
			sound = sound and l.weight > 0.0 and l.has("label")
			if c.kind == C.Kind.VOW:
				sound = sound and l.penalty != C.Penalty.NONE
	_check(sound, "every condition is named, described and has weighted levels; vows carry penalties")
	_check(kinds.size() == 3, "preconditions, costs and vows are all offered")
	var rising := true
	for c in C.catalog():
		for i in range(1, c.levels.size()):
			rising = rising and c.levels[i].weight > c.levels[i - 1].weight
	_check(rising, "severities are listed mildest first")


func _test_preconditions() -> void:
	_check(C.refusal(&"after_strike", 1, {"since_strike": 1.0}).is_empty(), "a fresh hit allows Follow-through")
	_check(not C.refusal(&"after_strike", 1, {"since_strike": 2.0}).is_empty(), "a stale one doesn't")
	_check(not C.refusal(&"after_strike", 0, {}).is_empty(), "nor does never having hit")
	_check(C.refusal(&"stillness", 0, {"planar_speed": 0.2}).is_empty(), "Rooted: standing is still")
	_check(not C.refusal(&"stillness", 0, {"planar_speed": 3.0}).is_empty(), "running isn't")
	_check(C.ends_when_unmet(&"stillness", 1) and not C.ends_when_unmet(&"stillness", 0),
		"only the strict level ends it on moving")
	_check(C.refusal(&"low_aura", 1, {"aura_ratio": 0.3}).is_empty(), "low aura allows Last Reserves")
	_check(not C.refusal(&"low_aura", 1, {"aura_ratio": 0.8}).is_empty(), "a full reserve doesn't")
	_check(C.refusal(&"struck_first", 1, {"since_struck": 2.0}).is_empty(), "a blow taken allows Answer Only")
	_check(not C.refusal(&"struck_first", 1, {"since_struck": 9.0}).is_empty(), "an old one doesn't")
	_check(not C.refusal(&"chant", 1, {"chanted": 0.5}).is_empty(), "a half-spoken name isn't enough")
	_check(C.refusal(&"chant", 1, {"chanted": 1.3}).is_empty(), "a spoken one is")
	_check(not C.refusal(&"blood_price", 1, {"health": 10.0}).is_empty(), "too wounded to pay the price")
	_check(C.refusal(&"blood_price", 1, {"health": 80.0}).is_empty(), "healthy enough to")
	_check(C.refusal(&"session_uses", 1, {"uses": 2}).is_empty(), "uses left today")
	_check(not C.refusal(&"session_uses", 1, {"uses": 3}).is_empty(), "none left")
	_check(C.refusal(&"vow_no_gyo", 0, {"gyo": true, "active": true}).is_empty(), "vows never refuse")
	_check(C.refusal(&"zetsu_after", 2, {}).is_empty(), "a cost doesn't refuse")


func _test_vows_broken() -> void:
	_check(C.is_broken(&"vow_no_gyo", 0, {"active": true, "gyo": true}), "Gyo while active breaks the Blind Oath")
	_check(not C.is_broken(&"vow_no_gyo", 0, {"active": false, "gyo": true}), "Gyo while it rests doesn't")
	_check(C.is_broken(&"vow_no_ren", 1, {"active": true, "ren": true}), "Ren while active breaks the Quiet Oath")
	_check(C.is_broken(&"vow_unmoving", 2, {"active": true, "planar_speed": 4.0}), "running breaks the Oath of Ground")
	_check(not C.is_broken(&"vow_unmoving", 2, {"active": true, "planar_speed": 0.3}), "a sway doesn't")
	_check(C.is_broken(&"vow_retaliate", 0, {"starting": true, "since_struck": INF}), "an unprovoked use breaks the Oath of Answer")
	_check(not C.is_broken(&"vow_retaliate", 0, {"starting": true, "since_struck": 2.0}), "an answer keeps it")
	_check(not C.is_broken(&"vow_retaliate", 0, {"starting": false, "since_struck": INF}), "it is judged only on use")
	_check(not C.is_broken(&"chant", 0, {"active": true}), "plain conditions are never 'broken'")
	_check(C.penalty(&"vow_no_gyo", 0).penalty == C.Penalty.SEAL
		and C.penalty(&"vow_no_gyo", 1).penalty == C.Penalty.BURNOUT
		and C.penalty(&"vow_no_gyo", 2).penalty == C.Penalty.LOSS, "vow levels are their penalties")


## The ability's colour (HatsuTint) is saved with the design; an old save
## without one derives it; per-move colours ride beside the moves; JSON
## (net profiles, save files) keeps it.
func _test_color_saved() -> void:
	var old := HatsuDesign.composed("Haru's Taffy", [HatsuParts.make_move("Stretch", &"tether", [&"pull"], &"elastic")])
	var plain := old.to_dict()
	_check(not plain.has("color"), "an unchosen colour is not written (old format stays as it was)")
	var loaded := HatsuDesign.from_dict(plain)
	_check(loaded.color.a == 0.0, "a save without a colour loads as derived (AUTO)")
	var derived := loaded.aura_color()
	_check(derived.r > derived.g and derived.b > derived.g, "the derived colour of an elastic design is violet-pink (%s)" % derived)
	old.color = Color(0.56, 0.92, 0.86)
	var data := old.to_dict()
	_check(str(data.get("color", "")) == "#" + Color(0.56, 0.92, 0.86).to_html(false), "a chosen colour is saved as #rrggbb")
	var back := HatsuDesign.from_dict(data)
	_check(back.color.is_equal_approx(Color(Color(0.56, 0.92, 0.86).to_html(false))), "the chosen colour loads back")
	_check(back.to_dict() == data, "a design with a colour round-trips")
	var json: Dictionary = JSON.parse_string(JSON.stringify(data))
	_check(HatsuDesign.from_dict(json).color.is_equal_approx(back.color), "the colour survives JSON (saves, net profiles)")
	old.moves.append(HatsuParts.make_move("Snap", &"shot", [&"impact"], &"plain"))
	old.moves[1]["tint"] = Color(1.0, 0.72, 0.38)
	var with_move := old.to_dict()
	_check(with_move.has("move_tints") and str(with_move.move_tints[0]) == "" and str(with_move.move_tints[1]).begins_with("#"),
		"a move's own colour is saved beside the moves")
	var mback := HatsuDesign.from_dict(with_move)
	_check(mback.moves[1].has("tint") and not mback.moves[0].has("tint"), "a move's own colour loads back onto that move only")
	_check(HatsuTint.of_move(mback.moves[1], mback).is_equal_approx(HatsuTint.luminous(mback.moves[1].tint)),
		"a move's own colour wins over the design's")
	_check(HatsuTint.of_move(mback.moves[0], mback).is_equal_approx(HatsuTint.luminous(mback.color)),
		"a move without one takes the design's")
	var junk := HatsuDesign.from_dict({"name": "X", "color": "not a colour", "move_tints": 5})
	_check(junk.color.a == 0.0, "a broken colour in saved data falls back to derived")


func _mentions(problems: Array[String], text: String) -> bool:
	for p in problems:
		if p.contains(text):
			return true
	return false


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", label)
