extends SceneTree
## Unit tests for the Hatsu builder's pure editing logic (HatsuDraft):
## starting drafts (blank, preset, from a classic design), changing a move's
## parts without losing choices, refusals and the problems a change brings,
## moves added / removed / reordered, the per-part breakdown, tunables,
## preset fit and the gallery order, spatial navigation, and the ability's
## colour (Auto, a swatch, the fine-tune, saving and reopening).
## Run headless:
##   godot --headless --path . -s tests/test_builder_draft.gd
## Exits with code 1 if any check fails.

const T := NenType.Type
const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")
const D = preload("res://scripts/hatsu/ui/hatsu_draft.gd")

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_starts()
	_test_classic_copy()
	_test_part_changes()
	_test_refusals_and_problems()
	_test_slot_problems()
	_test_moves()
	_test_rows_and_tunables()
	_test_presets()
	_test_names_and_categories()
	_test_nav()
	_test_color()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_starts() -> void:
	var blank := D.blank(T.EMITTER)
	_check(blank.is_composed() and blank.moves.size() == 1 and P.carrier_of(blank.moves[0]) == &"", "a blank draft is one empty move")
	_check(blank.category == T.EMITTER, "a blank draft starts in the user's category")
	_check(P.trigger_of(blank.moves[0]) == &"press" and P.property_of(blank.moves[0]) == &"plain", "an empty move is plain, on press")
	var preset := D.from_preset(&"iron_vine", T.CONJURER)
	_check(preset.moves.size() == 2 and preset.ability_name == "Iron Vine" and not preset.is_sealed(), "a preset draft is a fresh copy")
	preset.moves[0]["name"] = "Changed"
	_check(String(HatsuPresets.entry(&"iron_vine").moves[0].name) == "Vine", "editing a preset draft leaves the preset alone")
	_check(D.from_preset(&"nonsense", T.ENHANCER).moves.size() == 1, "an unknown preset gives a blank draft")


func _test_classic_copy() -> void:
	var classic := HatsuDesign.new()
	classic.ability_name = "Old Shot"
	classic.category = T.EMITTER
	classic.form = &"shot"
	classic.params = {&"reach": 0.9, &"density": 0.2}
	classic.conditions.append({"id": &"stillness", "level": 0})
	classic.sealed_at = 123
	var copy := D.editable_copy(classic, T.EMITTER)
	_check(copy.is_composed() and copy.moves.size() == 1 and P.carrier_of(copy.moves[0]) == &"shot", "a classic form becomes its carrier")
	_check(copy.sealed_at == 0 and copy.ability_name == "Old Shot" and copy.conditions.size() == 1, "the copy keeps name and conditions, unsealed")
	_check(is_equal_approx(P.param_value(copy.moves[0], P.KIND_CARRIER, &"reach"), 0.9), "shared tunables carry over")
	_check(P.move_problems(copy.moves[0]).is_empty(), "the converted move is sound: %s" % [P.move_problems(copy.moves[0])])
	_check(classic.moves.is_empty() and classic.sealed_at == 123, "the original is untouched")
	var rewind := HatsuDesign.new()
	rewind.category = T.SPECIALIST
	rewind.form = &"rewind"
	var r := D.editable_copy(rewind, T.SPECIALIST)
	_check(P.move_problems(r.moves[0]).is_empty(), "a self carrier gets an effect it can carry")
	var composed := HatsuPresets.design(&"grey_tide")
	composed.sealed_at = 5
	var c := D.editable_copy(composed, T.EMITTER)
	_check(c.moves.size() == 2 and c.sealed_at == 0, "a composed design copies as it is, unsealed")


func _test_part_changes() -> void:
	var move := P.make_move("", &"tether", [&"bind", {"id": &"seal", "level": 2}], &"heavy", &"press", {&"carrier": {&"reach": 1.0}, &"bind": {&"grip": 0.9}})
	D.set_carrier(move, &"shot")
	_check(P.carrier_of(move) == &"shot" and not (move.params as Dictionary).has(&"carrier"), "a new carrier drops the old carrier's tunables")
	_check(P.effects_of(move).size() == 2 and P.property_of(move) == &"heavy", "effects and property survive a carrier change")
	D.set_effect(move, 0, &"slow")
	_check(D.effect_at(move, 0) == &"slow" and D.level_of(move, 0) == 1 and not (move.params as Dictionary).has(&"bind"),
		"replacing an effect keeps its depth and drops its tunables")
	D.set_effect(move, 2, &"mark")
	_check(P.effects_of(move).size() == 3 and D.effect_at(move, 2) == &"mark", "an effect slot past the end adds one")
	_check(D.set_level(move, 1, 7) == 2 and D.set_level(move, 1, -3) == 0, "depth clamps to Light..Deep")
	D.remove_effect(move, 0)
	_check(P.effects_of(move).size() == 2 and D.effect_at(move, 0) == &"seal", "removing an effect shifts the rest up")
	D.set_trigger(move, &"charge")
	D.set_param(move, P.KIND_TRIGGER, &"gather", 0.8)
	_check(is_equal_approx(P.param_value(move, P.KIND_TRIGGER, &"gather"), 0.8), "tunables are set per part")
	D.set_trigger(move, &"delay")
	_check(not (move.params as Dictionary).has(&"trigger"), "a new trigger drops the old trigger's tunables")
	D.set_param(move, P.KIND_CARRIER, &"reach", 3.0)
	_check(is_equal_approx(P.param_value(move, P.KIND_CARRIER, &"reach"), 1.0), "tunables clamp to 0..1")


func _test_refusals_and_problems() -> void:
	var move := P.make_move("", &"shot", [&"impact", &"mark"])
	_check(not D.refusal(move, P.KIND_CARRIER, &"foresight", 0, T.EMITTER).is_empty(), "Specialist carriers are refused to an Emitter")
	_check(D.refusal(move, P.KIND_CARRIER, &"foresight", 0, T.SPECIALIST).is_empty(), "and allowed to a Specialist")
	_check(not D.refusal(move, P.KIND_EFFECT, &"drain", 2, T.CONJURER).is_empty(), "Specialist effects are refused too")
	_check(not D.refusal(move, P.KIND_EFFECT, &"mark", 0, T.EMITTER).is_empty(), "an effect the move already carries is refused")
	_check(D.refusal(move, P.KIND_EFFECT, &"mark", 1, T.EMITTER).is_empty(), "choosing the effect a slot already holds is fine")
	var full := P.make_move("", &"shot", [&"impact", &"mark", &"slow"])
	_check(not D.refusal(full, P.KIND_EFFECT, &"stun", 3, T.EMITTER).is_empty(), "a fourth effect is refused")
	_check(not D.new_problems(move, P.KIND_CARRIER, &"strike").is_empty() == false, "Laden Blows can carry impact and mark")
	var heal := P.make_move("", &"shot", [&"heal"])
	_check(not D.new_problems(heal, P.KIND_CARRIER, &"mine").is_empty(), "a mine that would mend is a new problem")
	_check(D.new_problems(heal, P.KIND_CARRIER, &"seeker").is_empty(), "a seeker can mend: no new problem")
	_check(not D.new_problems(move, P.KIND_TRIGGER, &"proximity").is_empty(), "a shot can't lie in wait")
	_check(not D.new_problems(move, P.KIND_EFFECT, &"heal", 0).is_empty() == false, "replacing impact with heal on a shot is fine")
	var pull := P.make_move("", &"tether", [&"pull"])
	_check(not D.new_problems(pull, P.KIND_EFFECT, &"knockback", 1).is_empty(), "pull and knockback together is a new problem")
	var body := P.make_move("", &"body", [&"shield"])
	_check(not D.new_problems(body, P.KIND_PROPERTY, &"mist").is_empty(), "mist on the body is a new problem")
	var empty := D.blank_move()
	_check(D.new_problems(empty, P.KIND_CARRIER, &"shot").is_empty(), "choosing a carrier for an empty move brings no problem")


func _test_slot_problems() -> void:
	var move := P.make_move("", &"mine", [&"heal", &"impact"], &"plain", &"after_strike")
	_check(not D.slot_problem(move, P.KIND_EFFECT, 0, T.EMITTER).is_empty(), "the heal slot on a mine is marked")
	_check(D.slot_problem(move, P.KIND_EFFECT, 1, T.EMITTER).is_empty(), "the impact slot is not")
	_check(not D.slot_problem(move, P.KIND_TRIGGER, 0, T.EMITTER).is_empty(), "a trigger the carrier can't take is marked")
	_check(not D.slot_problem(D.blank_move(), P.KIND_CARRIER, 0, T.EMITTER).is_empty(), "an empty carrier is marked")
	_check(not D.slot_problem(D.blank_move(), P.KIND_EFFECT, 0, T.EMITTER).is_empty(), "a move doing nothing is marked")
	var rewind := P.make_move("", &"rewind", [&"heal"], &"edged")
	_check(not D.slot_problem(rewind, P.KIND_PROPERTY, 0, T.SPECIALIST).is_empty(), "a property on a state of mind is marked")
	var drain := P.make_move("", &"shot", [&"drain"])
	_check(not D.slot_problem(drain, P.KIND_EFFECT, 0, T.EMITTER).is_empty(), "a Specialist effect is marked for a non-Specialist")


func _test_moves() -> void:
	var design := HatsuPresets.design(&"anvil_fall")
	_check(D.add_move(design) == 1 and design.moves.size() == 2, "a move is added")
	_check(D.add_move(design) == 2 and D.add_move(design) == -1, "never more than three")
	D.set_carrier(design.moves[2], &"seeker")
	_check(D.shift_move(design, 2, -1) == 1 and P.carrier_of(design.moves[1]) == &"seeker", "a move moves earlier")
	_check(D.shift_move(design, 1, -1) == 0 and design.category == T.EMITTER, "the first move decides the category")
	_check(D.shift_move(design, 0, -1) == 0, "the first move can't move earlier")
	_check(D.remove_move(design, 0) and design.category == T.ENHANCER, "removing the first move hands the category on")
	D.remove_move(design, 1)
	_check(not D.remove_move(design, 0) and design.moves.size() == 1, "the last move can't be removed")


func _test_rows_and_tunables() -> void:
	var design := HatsuPresets.design(&"iron_vine")
	var move := design.moves[0]
	var rows := D.part_rows(design, move, T.CONJURER)
	_check(rows.size() == 5, "a row per part (carrier, property, two effects, trigger): %d" % rows.size())
	var total := 0.0
	var heaviest := 0
	for r in rows:
		total += float(r.capacity)
		if r.heaviest:
			heaviest += 1
	_check(absf(total - P.move_capacity(move, T.CONJURER)) < 0.01, "the rows add up to the move's capacity")
	_check(heaviest == 1, "exactly one part is the dearest")
	var far := D.part_rows(design, move, T.EMITTER)
	var said := false
	for r in far:
		if String(r.why).contains("far from your type"):
			said = true
	_check(said, "far parts say why they cost more")
	var heavy_row: Dictionary = {}
	for r in rows:
		if r.id == &"heavy":
			heavy_row = r
	_check(not heavy_row.is_empty() and absf(float(heavy_row.strength) - NenType.affinity(T.CONJURER, T.TRANSMUTER)) < 0.01,
		"a property's strength is the Transmutation affinity")
	var deep := P.make_move("", &"one_point", [{"id": &"impact", "level": 2}])
	var deep_rows := D.part_rows(null, deep, T.ENHANCER)
	var impact_row: Dictionary = deep_rows[1]
	_check(String(impact_row.why).contains("Deep") and float(impact_row.strength) > 1.3, "a Deep effect says so and hits harder")
	var tunables := D.tunables(move, T.CONJURER)
	var parts := {}
	for t in tunables:
		parts[t.part_key] = true
		if not (float(t.value) >= 0.0 and float(t.value) <= 1.0 and float(t.per_point) >= 0.0):
			_check(false, "tunable values and prices are sane")
	_check(parts.has(P.KIND_CARRIER) and parts.has(&"bind") and parts.has(&"seal"), "tunables of carrier and effects are listed")
	var empty := D.tunables(D.blank_move(), T.ENHANCER)
	_check(empty.is_empty(), "an empty move has nothing to tune")


func _test_presets() -> void:
	var anvil := HatsuPresets.entry(&"anvil_fall")
	# One Point and Impact (Enhancement 1.0), Heavy (Transmutation 0.8), Repulsion (Emission 0.8).
	_check(is_equal_approx(D.preset_fit(anvil, T.ENHANCER), 0.9), "fit is the mean affinity of the parts: %.2f" % D.preset_fit(anvil, T.ENHANCER))
	_check(D.preset_fit(anvil, T.CONJURER) < 0.7, "and fits a Conjurer less")
	_check(D.preset_locked(HatsuPresets.entry(&"debt_collector"), T.EMITTER), "a preset with Specialist parts is locked to an Emitter")
	_check(not D.preset_locked(HatsuPresets.entry(&"debt_collector"), T.SPECIALIST), "but not to a Specialist")
	for nen_type in NenType.COUNT:
		var list := D.gallery(nen_type)
		_check(list.size() == HatsuPresets.all().size(), "the gallery shows every preset (%s)" % NenType.USER_NAMES[nen_type])
		var ok := true
		for i in range(1, list.size()):
			if D.preset_locked(list[i - 1], nen_type) and not D.preset_locked(list[i], nen_type):
				ok = false
		_check(ok, "locked presets come last (%s)" % NenType.USER_NAMES[nen_type])
		_check(list[0].type == nen_type, "a preset written for the type comes first (%s)" % NenType.USER_NAMES[nen_type])


func _test_names_and_categories() -> void:
	var design := HatsuPresets.design(&"stone_bell")
	design.ability_name = "  "
	_check(D.effective_name(design) == "Bell Tower", "a blank name falls back to the first move's")
	design.ability_name = "Mine"
	_check(D.effective_name(design) == "Mine", "a written name stands")
	_check(D.effective_name(D.blank(T.ENHANCER)) == "Unnamed", "an empty draft is unnamed")
	var spans := D.categories(HatsuPresets.design(&"iron_vine"))
	_check(spans.has(T.CONJURER) and spans.has(T.TRANSMUTER) and spans.has(T.EMITTER), "categories gathers carriers, properties and effects")
	var anvil_spans: Array = D.categories(HatsuPresets.design(&"anvil_fall"))
	_check(anvil_spans == [T.ENHANCER, T.TRANSMUTER, T.EMITTER],
		"One Point, Heavy, Impact, Repulsion draw on three categories in hexagon order")


func _test_nav() -> void:
	var grid: Array = []
	for row in 3:
		for col in 3:
			grid.append(Rect2(col * 100, row * 50, 90, 40))
	_check(D.nav(grid, 4, Vector2i.RIGHT) == 5 and D.nav(grid, 4, Vector2i.LEFT) == 3, "left and right stay in the row")
	_check(D.nav(grid, 4, Vector2i.DOWN) == 7 and D.nav(grid, 4, Vector2i.UP) == 1, "up and down stay in the column")
	_check(D.nav(grid, 5, Vector2i.RIGHT) == 5, "no wrap past the edge")
	var ragged: Array = [Rect2(0, 0, 90, 40), Rect2(100, 0, 90, 40), Rect2(200, 0, 90, 40), Rect2(0, 60, 90, 40)]
	_check(D.nav(ragged, 2, Vector2i.DOWN) == 3, "down from a short column finds the row below")
	_check(D.nav([], 0, Vector2i.DOWN) == -1, "an empty grid has nothing")


func _test_color() -> void:
	var draft := D.from_preset(&"rubber_snare", T.TRANSMUTER)
	var state := D.color_state(draft)
	_check(int(state.index) == D.COLOR_AUTO and draft.color.a <= 0.0, "a new draft's colour is Auto")
	var auto := HatsuTint.of_design(draft)
	_check(auto.is_equal_approx(HatsuTint.default_for_design(draft)), "Auto shows the colour derived from its moves")
	_check(not draft.to_dict().has("color"), "Auto is saved as no colour at all")
	# A swatch.
	var gum := 4
	var shown := D.apply_color(draft, gum)
	var swatch := HatsuTint.luminous(HatsuTint.PALETTE[gum].color)
	_check(draft.color.a > 0.0 and shown.is_equal_approx(swatch) and HatsuTint.of_design(draft).is_equal_approx(swatch),
		"picking a swatch sets the design's colour to it")
	_check(int(D.color_state(draft).index) == gum, "the swatch is recognised when the draft is reopened")
	_check(D.color_name(gum) == String(HatsuTint.PALETTE[gum].name) and D.color_name(D.COLOR_AUTO) == "Auto", "choices are named")
	# The fine-tune.
	var lum_ok := true
	var changed := 0
	for hue: float in [-0.5, -0.24, -0.02, 0.02, 0.3, 0.5]:
		for bright: float in [-1.0, -0.4, 0.0, 0.5, 1.0]:
			for index: int in [D.COLOR_AUTO, 0, 1, 3, gum, 6, 11]:
				var c := D.apply_color(draft, index, hue, bright)
				if HatsuTint.luma(c) < HatsuTint.MIN_LUMA - 1e-4 or c.s > HatsuTint.MAX_SAT + 1e-4:
					lum_ok = false
				if not c.is_equal_approx(D.color_base(draft, index)):
					changed += 1
	_check(lum_ok, "every fine-tuned colour stays luminous (luma and saturation within bounds)")
	_check(changed > 150, "the fine-tune changes the colour (%d of 210 differ from the base)" % changed)
	var tuned := D.apply_color(draft, gum, 0.1, -0.3)
	_check(not tuned.is_equal_approx(swatch) and draft.color.is_equal_approx(tuned), "a tuned swatch is written to the design")
	_check(int(D.color_state(draft).index) == D.COLOR_OWN, "a tuned colour reopens as a colour of one's own")
	D.apply_color(draft, D.COLOR_AUTO, 0.1, 0.0)
	_check(draft.color.a > 0.0, "Auto fine-tuned becomes a chosen colour")
	D.apply_color(draft, D.COLOR_AUTO)
	_check(draft.color.a <= 0.0, "back to Auto clears the colour again")
	# Saving and reopening.
	D.apply_color(draft, 2, 0.04, 0.2)
	var kept := draft.color
	var data := draft.to_dict()
	_check(data.has("color") and String(data.color).begins_with("#"), "a chosen colour is saved as #rrggbb")
	var back := HatsuDesign.from_dict(data)
	var close := absf(back.color.r - kept.r) < 0.005 and absf(back.color.g - kept.g) < 0.005 and absf(back.color.b - kept.b) < 0.005
	_check(close and back.color.a > 0.0, "a chosen colour survives saving and loading")
	var copy := D.editable_copy(back, T.TRANSMUTER)
	_check(copy.color.is_equal_approx(back.color), "reopening a sealed design for rewriting keeps its colour")
	var old_save := draft.to_dict()
	old_save.erase("color")
	var old := HatsuDesign.from_dict(old_save)
	_check(old.color.a <= 0.0 and int(D.color_state(old).index) == D.COLOR_AUTO, "an old save without a colour opens as Auto")
	_check(HatsuTint.luma(HatsuTint.of_design(old)) >= HatsuTint.MIN_LUMA - 1e-4, "an old save still gets a luminous derived colour")
	var classic := HatsuDesign.new()
	classic.category = T.EMITTER
	classic.form = &"shot"
	classic.color = HatsuTint.PALETTE[7].color
	var converted := D.editable_copy(classic, T.EMITTER).color
	_check(converted.a > 0.0 and absf(converted.r - classic.color.r) < 0.005 and absf(converted.g - classic.color.g) < 0.005
		and absf(converted.b - classic.color.b) < 0.005, "a classic design converted to moves keeps its colour")
	# The builder (drawing and input) at least compiles with all this.
	var builder := load("res://scripts/hatsu/ui/hatsu_builder.gd") as GDScript
	_check(builder != null and builder.can_instantiate(), "the builder script compiles")
	var swatch_script := load("res://scripts/hatsu/ui/hatsu_swatch.gd") as GDScript
	_check(swatch_script != null and swatch_script.can_instantiate(), "the swatch script compiles")


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("  %s  %s" % ["ok  " if ok else "FAIL", label])
