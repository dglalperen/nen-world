extends SceneTree
## The in-game Hatsu guide (HatsuGuide): every preset has a "how to play it"
## line and a full guide, every move says how to cast it, the words carry no
## raw part ids, every condition and vow shows with its penalty, the input
## glyphs follow a rebind, the cast strip reads plainly, and the guide page
## (HatsuGuidePage) lays out and scrolls. Run headless:
##   godot --headless --path . -s tests/test_hatsu_guide.gd
## Never touches saved files (Settings.autotest, Progress.autotest).

const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")

## Loaded in _initialize: the guide names the HUD's HatsuBar, which names
## autoloads, and a -s script compiles before autoloads exist.
var HatsuGuide: GDScript
var HatsuGuidePage: GDScript

var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame
	var settings: Node = root.get_node("Settings")
	settings.autotest = true
	root.get_node("Progress").set(&"autotest", true)
	settings.reset_all_bindings()
	HatsuGuide = load("res://scripts/hatsu/guide/hatsu_guide.gd")
	HatsuGuidePage = load("res://scripts/hatsu/guide/hatsu_guide_page.gd")
	_test_presets()
	_test_kite_warden()
	_test_rules()
	_test_glyphs(settings)
	_test_page()
	await _test_panel()
	await _test_journal()
	settings.reset_all_bindings()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


## Snake-case part ids ("puppet_line", "after_strike") and StringName
## literals must never reach the player.
func _raw_ids(text: String) -> Array[String]:
	var out: Array[String] = []
	var re := RegEx.new()
	re.compile("[a-z]+_[a-z_]+")
	for m in re.search_all(text):
		out.append(m.get_string())
	if text.contains("&\""):
		out.append("&\"")
	return out


func _test_presets() -> void:
	var all_play := true
	var all_cast := true
	var clean := true
	var dirty: Array[String] = []
	for p: Dictionary in HatsuPresets.all():
		var play := String(p.get("play", ""))
		all_play = all_play and play.length() > 30
		var guide: Dictionary = HatsuGuide.build(p, int(p.type))
		all_cast = all_cast and (guide.moves as Array).size() == (p.moves as Array).size()
		for move: Dictionary in guide.moves:
			var cast: Array = (move.sections as Array)[0].lines
			all_cast = all_cast and String((move.sections as Array)[0].lead) == "How to cast it" and cast.size() >= 2
			for line: String in cast:
				all_cast = all_cast and not line.strip_edges().is_empty()
			all_cast = all_cast and not String(move.strip).is_empty() and not String(move.glyph).is_empty()
		var ids := _raw_ids(HatsuGuide.to_text(guide))
		if not ids.is_empty():
			clean = false
			dirty.append("%s: %s" % [p.name, ids])
		all_play = all_play and String(guide.play) == play
	_check(all_play, "every preset has a how-to-play line, and its guide carries it")
	_check(all_cast, "every preset move has a non-empty how-to-cast, a strip and a glyph")
	_check(clean, "no raw ids or snake_case part names in any preset guide %s" % [dirty])
	# A random design (no preset): still a full guide, still plain words.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var random_clean := true
	for t: int in NenType.LIST_ORDER:
		var d := HatsuPresets.random_design(t, rng)
		var g: Dictionary = HatsuGuide.build(d, t)
		random_clean = random_clean and _raw_ids(HatsuGuide.to_text(g)).is_empty() and (g.moves as Array).size() == d.moves.size()
	_check(random_clean, "random designs of every type read plainly too")


func _test_kite_warden() -> void:
	var guide: Dictionary = HatsuGuide.build(HatsuPresets.entry(&"kite_warden"), NenType.Type.MANIPULATOR, {"device": 0})
	var text: String = HatsuGuide.to_text(guide)
	print("----- Kite Warden, as the player reads it -----\n%s\n-----" % text)
	var warden: Dictionary = guide.moves[0]
	var kite: Dictionary = guide.moves[1]
	var warden_text: String = HatsuGuide.to_text({"moves": [warden]})
	var kite_text: String = HatsuGuide.to_text({"moves": [kite]})
	_check(warden_text.contains("loose object") and warden_text.contains("crate") and warden_text.contains("10 m"),
		"Warden says it needs a loose object (crate...) within about 10 m")
	_check(warden_text.contains("tap") and warden_text.contains("Tap again to call it off"), "Warden is a tap, and a tap calls it off")
	_check(kite_text.contains("hold") and kite_text.contains("Let go to hurl"), "Kite String is hold to latch, let go to hurl")
	_check(kite_text.contains("Command") and kite_text.contains("Holds about"), "Kite String's Command is listed with how long it holds")
	_check(warden_text.contains("Useless without loose objects nearby"), "the honest weakness: useless without loose objects")
	_check(String(warden.strip).begins_with("tap") and String(kite.strip).begins_with("hold, let go"),
		"the strip reads tap / hold, let go [%s | %s]" % [warden.strip, kite.strip])
	var strip: Array = HatsuGuide.cast_strip(HatsuPresets.design(&"kite_warden"), 0)
	_check(strip.size() == 2 and strip[0].glyph == "1" and strip[1].glyph == "2" and String(strip[0].text).contains("crate"),
		"the cast strip: 1 and 2 with what to aim at")
	var relay: String = HatsuGuide.to_text({"moves": [HatsuGuide.build(HatsuPresets.entry(&"lamplighter"), NenType.Type.EMITTER).moves[1]]})
	_check(relay.contains("A mark must land first") and relay.contains("Wick"), "a relay says a mark must land first, and names the marking move")
	var mine: String = HatsuGuide.to_text({"moves": [HatsuGuide.build(HatsuPresets.entry(&"lantern_volley"), NenType.Type.EMITTER).moves[2]]})
	_check(mine.contains("Gyo"), "a mine warns that Gyo shows it")
	var far: Dictionary = HatsuGuide.build(HatsuPresets.entry(&"kite_warden"), NenType.Type.TRANSMUTER)
	_check(String((far.facts as Array)[1]).contains("40%"), "worn by the opposite type, the fit reads 40%% [%s]" % (far.facts as Array)[1])
	var none: Dictionary = HatsuGuide.build(HatsuPresets.entry(&"sleepwalker"), NenType.Type.EMITTER)
	_check(HatsuGuide.to_text(none).contains("Only a Specialist"), "Specialization worn by a non-Specialist says it won't form")


func _test_rules() -> void:
	var d := HatsuPresets.design(&"iron_vine")
	d.conditions.append({"id": &"vow_no_gyo", "level": 0})
	d.conditions.append({"id": &"vow_unmoving", "level": 2})
	d.conditions.append({"id": &"chant", "level": 1})
	d.conditions.append({"id": &"zetsu_after", "level": 1})
	var guide: Dictionary = HatsuGuide.build(d, NenType.Type.CONJURER)
	var text: String = HatsuGuide.to_text(guide)
	var all_named := true
	for c in d.conditions:
		all_named = all_named and text.contains(HatsuConditions.condition_name(StringName(c.id)))
	_check((guide.rules as Array).size() == 4 and all_named, "every condition and vow on the design is listed by name")
	_check(text.contains("Penalty sworn: Sealed for 3 minutes") and text.contains("Penalty sworn: The ability is lost"),
		"each vow shows the penalty sworn")
	_check(text.contains("Breaks it: using Gyo") and text.contains("Breaks it: walking or running"), "each vow says what breaks it")
	_check(text.contains("a full chant (1.2 s)") and text.contains("won't start"), "a precondition says what it asks and that the move won't start without it")
	_check(text.contains("Paid on every use: 10 s of zetsu"), "a cost says what every use takes")
	var worth := true
	for r: Dictionary in guide.rules:
		worth = worth and String((r.lines as Array).back()).contains("strength on its own")
	_check(worth, "each rule says how much strength it adds")
	_check(String((guide.general as Array)[0]).contains("%d%% stronger" % roundi((d.condition_multiplier() - 1.0) * 100.0)),
		"the total gain of its limits is stated")
	var general := "\n".join(guide.general)
	_check(general.contains("Distance from your type") and general.contains("Memory") and general.contains("Mastery") and general.contains("Being read"),
		"the general rules: distance, memory, mastery, being read")
	_check(_raw_ids(text).is_empty(), "rules carry no raw ids %s" % [_raw_ids(text)])


func _test_glyphs(settings: Node) -> void:
	var KB: int = settings.Device.KEYBOARD_MOUSE
	var PAD: int = settings.Device.CONTROLLER
	var d := HatsuPresets.design(&"kite_warden")
	var cast := func(device: int) -> String:
		return String(((HatsuGuide.build(d, NenType.Type.MANIPULATOR, {"device": device}).moves[0] as Dictionary).sections[0].lines[0]))
	_check((cast.call(KB) as String).contains("1") and (cast.call(KB) as String).contains("D-pad ←+X"),
		"keys: move 1 on 1, with the pad chord beside it [%s]" % cast.call(KB))
	_check((cast.call(PAD) as String).begins_with("Its input: D-pad ←+X"), "pad: d-pad left + X first [%s]" % cast.call(PAD))
	var k := InputEventKey.new()
	k.physical_keycode = KEY_K
	k.keycode = KEY_K
	settings.bind(&"hatsu_select_1", 0, k)
	_check((cast.call(KB) as String).begins_with("Its input: K"), "rebinding move 1 to K shows K at once [%s]" % cast.call(KB))
	_check(HatsuGuide.cast_strip(d, KB)[0].glyph == "K", "the cast strip follows the rebind too")
	settings.reset_all_bindings()


func _test_page() -> void:
	var page: RefCounted = HatsuGuidePage.new()
	page.use_fonts(HatsuInk.new())
	var guide: Dictionary = HatsuGuide.build(HatsuPresets.entry(&"kite_warden"), NenType.Type.MANIPULATOR)
	page.layout(guide, 360.0)
	_check(page.rows.size() > 30 and page.content_height() > 800.0, "the page lays the guide out in rows (%d rows, %.0f px)" % [page.rows.size(), page.content_height()])
	var small := true
	for r: Dictionary in page.rows:
		small = small and int(r.get("size", UiStyle.MIN_SIZE)) >= UiStyle.MIN_SIZE
	_check(small, "no text on the page below UiStyle.MIN_SIZE")
	page.scroll_by(99999.0, 400.0)
	_check(is_equal_approx(page.target_scroll(), page.content_height() - 400.0), "scrolling stops at the end")
	page.scroll_by(-99999.0, 400.0)
	_check(page.target_scroll() == 0.0, "and at the top")
	page.scroll_by(120.0, 400.0)
	page.layout(guide, 360.0)
	_check(is_equal_approx(page.target_scroll(), 120.0), "laying out the same guide again keeps its place")
	page.layout(HatsuGuide.build(HatsuPresets.entry(&"handshake"), NenType.Type.MANIPULATOR), 360.0)
	_check(page.target_scroll() == 0.0, "a new guide starts at the top")


## The range panel's guide sheet, instanced headless (no player, no
## session): it reads the design under the cursor, a random entry says it
## is read once worn, and the wheel reads on.
func _test_panel() -> void:
	var hr: Node = load("res://scripts/hatsu/range/hatsu_range.gd").new()
	hr.name = "HatsuRangeGuideTest"
	root.add_child(hr)
	await process_frame
	var panel: Node = hr.get(&"panel")
	panel.call(&"open")
	await process_frame
	var items: Array = panel.get(&"_items")
	var entries: Array = hr.get(&"entries")
	var kite := -1
	var random := -1
	for i in items.size():
		if items[i].kind != &"entry":
			continue
		var e: Dictionary = entries[int(items[i].index)]
		if e.id == &"kite_warden":
			kite = i
		if int(e.kind) == HatsuRangeCatalog.Kind.RANDOM and random < 0:
			random = i
	panel.set(&"_cursor", kite)
	for f in 3:
		await process_frame
	var text := String(panel.call(&"guide_text"))
	_check(text.contains("Warden") and text.contains("crate"), "the range panel's guide sheet reads the design under the cursor")
	var page: RefCounted = panel.get(&"_guide")
	var sheet: Control = panel.get(&"_guide_sheet")
	_check(sheet.visible and page.call(&"scrolls", float(panel.call(&"_guide_view_h"))), "the guide sheet is shown and Kite Warden's guide scrolls")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.factor = 1.0
	panel.call(&"_on_guide_input", wheel)
	_check(float(page.call(&"target_scroll")) > 0.0, "the wheel over the guide reads on")
	panel.set(&"_cursor", random)
	for f in 2:
		await process_frame
	_check(String(panel.call(&"guide_text")).contains("rolled when you wear it"), "a random entry says it is read once worn")
	panel.call(&"close")
	await process_frame
	hr.queue_free()
	await process_frame


## The journal's guide spread: its two pages are made in the journal's own
## fonts (overview left, moves right) and read on together.
func _test_journal() -> void:
	var j: Node = load("res://scripts/ui/journal.gd").new()
	root.add_child(j)
	await process_frame
	var jp: GDScript = load("res://scripts/ui/journal_hatsu_page.gd")
	var pages: Array = jp.call(&"guide_pages", j)
	_check(pages.size() == 2 and int(pages[0].get(&"part")) == 1 and int(pages[1].get(&"part")) == 2,
		"the journal guide spread has an overview page and a moves page")
	var guide: Dictionary = HatsuGuide.build(HatsuPresets.entry(&"oathkeeper"), NenType.Type.MANIPULATOR)
	var rects: Array = jp.call(&"guide_rects")
	for i in 2:
		pages[i].call(&"layout", guide, (rects[i] as Rect2).size.x)
	jp.call(&"scroll_guide", j, 90.0)
	_check(float(pages[1].call(&"target_scroll")) > 0.0, "↑ ↓ read the moves page on")
	j.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
