extends SceneTree
## Unit tests for the Isle of Slips core: the slip catalog, a visitor's slip
## case (loose timers, eviction, pockets), the island's rules (copy limits,
## register win, arrival grace, yield vs death, barring, every working incl.
## latch and mirror, ferry to visited places only, serialization) and the
## Island autoload's API without changing scene. Run headless:
##   godot --headless --path . -s tests/test_island_core.gd
## Exits with code 1 if any check fails. Never touches the player's islands:
## Settings.autotest is on and saves go to a test folder erased at the end.

const TEST_DIR := "user://islands_test_core/"

var _failures := 0
var _checks := 0


func _initialize() -> void:
	root.get_node("Settings").autotest = true # never touch the player's files
	_test_catalog()
	_test_case_timers_and_eviction()
	_test_case_pockets_and_register()
	_test_case_round_trip()
	_test_copy_limits()
	_test_register_win()
	_test_grace()
	_test_yield_vs_death()
	_test_ferry_and_recall()
	_test_trace_glance_census()
	_test_lift_latch_mirror()
	_test_trade()
	_test_state_round_trip()
	_test_lethal_blows()
	await _test_session()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


# --- Helpers ---------------------------------------------------------------------------------

## A state with visitors already past their arrival grace.
func _island(names: Array) -> IslandState:
	var s := IslandState.create("test-isle", 7)
	for n in names:
		s.arrive(n, n.capitalize())
	s.step(IslandRules.ARRIVAL_GRACE + 1.0)
	return s


func _first_of_rarity(rarity: int) -> StringName:
	for e in SlipCatalog.all():
		if e.kind == SlipCatalog.Kind.TREASURE and e.register and e.rarity == rarity:
			return e.id
	return &""


func _w(effect: StringName) -> StringName:
	return SlipCatalog.working_for(effect)


## A market swap spends the offer (its copy freed) and makes the new slip;
## a refused swap moves nothing.
func _test_trade() -> void:
	var s := _island(["you"])
	var give := _first_of_rarity(0)
	var legend := _first_of_rarity(3)
	_check(not s.trade("you", give, legend, &"market"), "trade refused without the offered slip")
	s.grant("you", give, &"test")
	_check(s.trade("you", give, legend, &"market"), "trade swaps the offer for the stall's slip")
	_check(s.case_of("you").count(give) == 0 and s.case_of("you").count(legend) == 1, "the offer left, the new slip arrived")
	_check(int(s.copies_out.get(give, 0)) == 0, "the offer's copy is freed")
	s.grant("you", give, &"test")
	_check(not s.trade("you", give, legend, &"market"), "trade refused when the stall's slip is out of copies")
	_check(s.case_of("you").count(give) == 1, "a refused trade keeps the offer")
	_check(not s.trade("you", give, give, &"market"), "trading a slip for itself is refused")


# --- Catalog ---------------------------------------------------------------------------------

func _test_catalog() -> void:
	var all := SlipCatalog.all()
	_check(is_same(all, SlipCatalog.all()), "all() is cached (the same array each call)")
	var reg := SlipCatalog.register()
	_check(reg.size() >= 18 and reg.size() <= 22, "about 20 register treasures (%d)" % reg.size())
	var ids := {}
	var sources := {}
	var trade := 0
	var by_rarity := [0, 0, 0, 0]
	for e in all:
		_check(not ids.has(e.id), "unique id %s" % e.id)
		ids[e.id] = true
		for key in ["id", "name", "kanji", "kind", "rarity", "copies", "text", "found", "source", "register"]:
			_check(e.has(key), "%s has %s" % [e.id, key])
		var k: String = e.kanji
		_check(k.length() >= 1 and k.length() <= 2, "%s has one or two kanji" % e.id)
		_check(SlipCatalog.SOURCES.has(e.source), "%s comes from a known source" % e.id)
		_check(e.copies == SlipCatalog.COPIES_BY_RARITY[e.rarity], "%s copies follow its rarity" % e.id)
		if e.kind == SlipCatalog.Kind.TREASURE and e.register:
			sources[e.source] = int(sources.get(e.source, 0)) + 1
			by_rarity[e.rarity] += 1
		elif e.kind == SlipCatalog.Kind.TREASURE:
			trade += 1
	for src in SlipCatalog.SOURCES:
		_check(sources.get(src, 0) >= 1, "the register uses source %s" % src)
	_check(by_rarity[3] >= 1 and by_rarity[0] > by_rarity[2], "rarities spread (%s)" % str(by_rarity))
	_check(trade >= 3 and trade <= 5, "3-5 trade treasures (%d)" % trade)
	for effect in SlipCatalog.WORKINGS:
		var id := SlipCatalog.working_for(effect)
		_check(id != &"", "a working slip for %s" % effect)
		_check(SlipCatalog.entry(id).has("params"), "%s has params" % effect)
	_check(float(SlipCatalog.entry(_w(&"lift")).params.reach) > 0.0, "lift has a reach")
	_check(float(SlipCatalog.entry(_w(&"latch")).params.duration) > 0.0, "latch has a duration")
	_check(SlipCatalog.entry(&"no_such_slip").is_empty(), "unknown id: empty entry")


# --- SlipCase --------------------------------------------------------------------------------

func _test_case_timers_and_eviction() -> void:
	var c := SlipCase.new()
	var dissolved: Array[StringName] = []
	c.dissolved.connect(func(id: StringName) -> void: dissolved.append(id))
	_check(c.add_loose(&"a") == &"", "first loose slip pushes nothing out")
	c.tick(IslandRules.LOOSE_LIFE * 0.5)
	_check(c.count(&"a") == 1, "a loose slip lasts half its life")
	var gone := c.tick(IslandRules.LOOSE_LIFE * 0.5 + 0.01)
	_check(gone == [&"a"] and c.count(&"a") == 0, "and dissolves at LOOSE_LIFE")
	_check(dissolved == [&"a"], "dissolved emitted for the timeout")
	dissolved.clear()
	for i in IslandRules.LOOSE_MAX:
		c.add_loose(StringName("s%d" % i))
	var evicted := c.add_loose(&"newest")
	_check(evicted == &"s0", "one past LOOSE_MAX evicts the oldest (%s)" % evicted)
	_check(dissolved == [&"s0"], "the evicted slip emits dissolved")
	_check(c.loose.size() == IslandRules.LOOSE_MAX, "loose stays at LOOSE_MAX")
	var all := c.drop_loose()
	_check(all.size() == IslandRules.LOOSE_MAX and c.loose.is_empty(), "drop_loose clears every loose slip")


func _test_case_pockets_and_register() -> void:
	var c := SlipCase.new()
	var reg := SlipCatalog.register()
	c.add_loose(reg[0])
	c.add_loose(reg[1])
	var p := c.register_progress()
	_check((p.have as Array).is_empty(), "loose register slips don't count")
	_check(c.pocket(0), "pocket a loose slip")
	_check(c.free_pockets() == IslandRules.POCKETS - 1, "one pocket used")
	c.tick(IslandRules.LOOSE_LIFE + 1.0)
	_check(c.count(reg[0], true) == 1 and c.count(reg[1]) == 0, "pocketed slips don't dissolve; loose do")
	p = c.register_progress()
	_check(p.have == [reg[0]] and (p.missing as Array).size() == reg.size() - 1, "register counts the pocketed one")
	_check(c.unpocket(0) and c.loose.size() == 1 and c.loose[0].left == IslandRules.LOOSE_LIFE,
		"unpocket makes it loose with a fresh timer")
	_check(not c.unpocket(0), "unpocketing an empty pocket fails")
	for i in IslandRules.LOOSE_MAX - 1:
		c.add_loose(&"x")
	c.pocket(c.loose.size() - 1)
	c.add_loose(&"y")
	_check(c.loose.size() == IslandRules.LOOSE_MAX and not c.unpocket(c.pockets.find(&"x")),
		"unpocket refused while loose is full (would destroy a slip)")
	var full := SlipCase.new()
	for i in IslandRules.POCKETS:
		full.add_loose(&"z")
		full.pocket(0)
	full.add_loose(&"z")
	_check(full.free_pockets() == 0 and not full.pocket(0), "pocket fails when every pocket is full")
	var r := SlipCase.new()
	r.add_loose(&"q")
	r.pocket(0)
	r.add_loose(&"q")
	_check(r.remove(&"q") and r.count(&"q", true) == 0 and r.loose.size() == 1, "remove takes pocketed first")
	r.add_loose(&"w")
	r.pocket(r.loose.size() - 1)
	_check(r.remove(&"q", true) and r.count(&"q") == 0, "loose_first takes the loose copy")
	_check(not r.remove(&"nope"), "removing a slip not held fails")
	_check(r.drop_all() == [&"w"] and r.free_pockets() == IslandRules.POCKETS, "drop_all empties the case")


func _test_case_round_trip() -> void:
	var c := SlipCase.new()
	c.add_loose(&"a")
	c.add_loose(&"b")
	c.pocket(1)
	c.tick(10.0)
	var back := SlipCase.from_dict(c.to_dict())
	_check(back.pockets == c.pockets, "pockets round-trip")
	_check(back.loose.size() == 1 and back.loose[0].id == &"a", "loose round-trips")
	_near(back.loose[0].left, IslandRules.LOOSE_LIFE - 10.0, 0.001, "loose timer round-trips")
	var ser := ConfigFile.new()
	ser.set_value("t", "c", c.to_dict())
	var again := ConfigFile.new()
	again.parse(ser.encode_to_text())
	_check(SlipCase.from_dict(again.get_value("t", "c")).count(&"b", true) == 1, "survives ConfigFile text")


# --- IslandState: copies, win, grace, death --------------------------------------------------

func _test_copy_limits() -> void:
	var s := _island(["you", "rival:0"])
	var legend := _first_of_rarity(3)
	var common := _first_of_rarity(0)
	_check(s.grant("you", legend, &"sealed"), "the one legendary copy is made")
	_check(not s.can_make(legend) and not s.grant("rival:0", legend, &"sealed"), "no second legendary copy")
	_check(int(s.copies_out[legend]) == 1, "copies_out counts it")
	s.step(IslandRules.LOOSE_LIFE + 1.0)
	_check(s.copies_out.get(legend, 0) == 0 and s.can_make(legend), "dissolving frees the copy")
	for i in 6:
		_check(s.grant("rival:0" if i % 2 else "you", common, &"drift"), "common copy %d" % i)
	_check(not s.grant("you", common, &"drift"), "common capped at 6")
	s.case_of("you").pocket(0)
	s.transfer("you", "rival:0", common)
	_check(int(s.copies_out[common]) == 6, "a transfer keeps the copy count")
	s.grant("you", _w(&"recall"), &"market")
	s.use_working("you", _w(&"recall"), "")
	_check(s.copies_out.get(_w(&"recall"), 0) == 0, "spending frees the copy")
	s.died("rival:0")
	var held := 0
	for v in s.visitors:
		held += s.held_by(v, common)
	_check(int(s.copies_out.get(common, 0)) == held, "death frees the dead visitor's copies (%d out, %d held)" % [int(s.copies_out.get(common, 0)), held])
	_check(not s.grant("ghost", common, &"drift"), "no grants to someone not on the island")
	_check(not s.grant("you", &"no_such", &"drift"), "no grants of unknown slips")


func _test_register_win() -> void:
	var s := _island(["you", "rival:0"])
	var won: Array[String] = []
	s.island_won.connect(func(v: String) -> void: won.append(v))
	var reg := SlipCatalog.register()
	for i in reg.size():
		s.grant("you", reg[i], &"test")
		_check(s.pocket("you", s.case_of("you").loose.size() - 1), "pocket %s" % reg[i])
		if i == reg.size() - 2:
			_check(s.winner == "", "no winner with %d/%d" % [i + 1, reg.size()])
	_check(s.winner == "you" and won == ["you"], "the first full register wins the island")
	_check(not s.grant("rival:0", _first_of_rarity(0), &"drift"), "the won island makes nothing new")
	_check(not s.can_make(_w(&"recall")), "not even workings")
	s.grant("you", reg[0], &"test") # Refused, but pocketing more can't win twice.
	_check(won.size() == 1, "won only once")
	var loose_win := _island(["you"])
	for id in reg:
		loose_win.grant("you", id, &"test")
	_check(loose_win.winner == "", "holding the register loose does not win")


func _test_grace() -> void:
	var s := IslandState.create("grace", 1)
	s.arrive("you", "You")
	s.arrive("rival:0", "Rival")
	_check(s.in_grace("you"), "a fresh arrival is in grace")
	s.grant("you", _first_of_rarity(0), &"drift")
	s.pocket("you", 0)
	s.grant("rival:0", _w(&"lift"), &"beast")
	var r := s.use_working("rival:0", _w(&"lift"), "you", {"user_pos": Vector3.ZERO, "target_pos": Vector3(1, 0, 0)})
	_check(not r.ok and r.why == "grace", "nothing can be lifted in grace")
	_check(s.held_by("rival:0", _w(&"lift")) == 1, "a lift refused for grace isn't spent")
	s.died("you")
	_check(not s.is_barred("you") and s.is_present("you"), "a lethal blow in grace doesn't kill")
	_check(s.held_by("you", _first_of_rarity(0)) == 1, "and takes nothing")
	s.step(IslandRules.ARRIVAL_GRACE + 0.1)
	_check(not s.in_grace("you"), "grace ends after ARRIVAL_GRACE")
	s.leave("you")
	s.arrive("you", "You")
	_check(s.in_grace("you"), "coming back starts a fresh grace")


func _test_yield_vs_death() -> void:
	var s := _island(["you", "rival:0"])
	var a := _first_of_rarity(0)
	var b := _first_of_rarity(1)
	s.grant("you", a, &"drift")
	s.pocket("you", 0)
	s.grant("you", b, &"felt")
	var lost := []
	s.slip_lost.connect(func(v: String, id: StringName, why: StringName) -> void: lost.append([v, id, why]))
	s.yielded("you")
	_check(s.held_by("you", b) == 0 and s.held_by("you", a) == 1, "yield: loose dissolves, pocketed kept")
	_check(lost == [["you", b, &"yielded"]], "slip_lost says yielded")
	_check(not s.is_barred("you") and s.is_present("you"), "a yield doesn't bar")
	lost.clear()
	var died: Array[String] = []
	s.visitor_died.connect(func(v: String) -> void: died.append(v))
	s.died("you")
	_check(s.case_of("you").free_pockets() == IslandRules.POCKETS, "death: the whole case dissolves")
	_check(lost == [["you", a, &"died"]], "slip_lost says died")
	_check(s.is_barred("you") and died == ["you"], "death bars the visitor")
	_check(not s.arrive("you", "You"), "a barred visitor can't arrive again")
	_check(not s.grant("you", a, &"drift"), "nor be given slips")


# --- Workings --------------------------------------------------------------------------------

func _test_ferry_and_recall() -> void:
	var s := _island(["you"])
	var ferry := _w(&"ferry")
	s.grant("you", ferry, &"market")
	var r := s.use_working("you", ferry, "", {"place": &"forest_shrine"})
	_check(not r.ok and r.why == "not visited", "ferry refuses an unvisited place")
	_check(s.held_by("you", ferry) == 1, "and isn't spent")
	_check(s.visit("you", &"forest_shrine") and not s.visit("you", &"forest_shrine"), "visit is new once")
	r = s.use_working("you", ferry, "", {"place": &"forest_shrine"})
	_check(r.ok and r.to == &"forest_shrine" and s.held_by("you", ferry) == 0, "ferry to a visited place, spent")
	s.grant("you", ferry, &"market")
	r = s.use_working("you", ferry, "pier")
	_check(r.ok and r.to == &"pier", "the pier is visited on arrival (target string as place)")
	s.grant("you", _w(&"recall"), &"market")
	r = s.use_working("you", _w(&"recall"), "")
	_check(r.ok and r.to == IslandState.PIER, "recall goes to the pier")
	r = s.use_working("you", _w(&"recall"), "")
	_check(not r.ok and r.why == "not held", "a spent working is gone")
	r = s.use_working("you", _first_of_rarity(0), "")
	_check(not r.ok, "a treasure isn't a working")


func _test_trace_glance_census() -> void:
	var s := _island(["you", "rival:0"])
	s.visit("rival:0", &"marsh")
	s.grant("rival:0", _first_of_rarity(0), &"drift")
	s.pocket("rival:0", 0)
	s.grant("rival:0", _first_of_rarity(1), &"felt")
	s.grant("you", _w(&"trace"), &"drift")
	var r := s.use_working("you", _w(&"trace"), "rival:0")
	_check(r.ok and r.where == &"marsh" and r.place == &"marsh", "trace without a position names the place")
	_check(float(r.until) > s.clock, "trace lasts a while")
	s.grant("you", _w(&"trace"), &"drift")
	r = s.use_working("you", _w(&"trace"), "rival:0", {"target_pos": Vector3(3, 0, 4)})
	_check(r.ok and r.where == Vector3(3, 0, 4), "trace with a position gives the position")
	s.grant("you", _w(&"glance"), &"hidden")
	var reach := float(SlipCatalog.entry(_w(&"glance")).params.reach)
	r = s.use_working("you", _w(&"glance"), "rival:0", {"user_pos": Vector3.ZERO, "target_pos": Vector3(reach + 1.0, 0, 0)})
	_check(not r.ok and r.why == "out of reach" and s.held_by("you", _w(&"glance")) == 1, "glance out of reach: refused, kept")
	r = s.use_working("you", _w(&"glance"), "rival:0", {})
	_check(not r.ok and r.why == "out of reach", "glance without positions: refused")
	r = s.use_working("you", _w(&"glance"), "rival:0", {"user_pos": Vector3.ZERO, "target_pos": Vector3(2, 0, 0)})
	_check(r.ok and r.slips == {_first_of_rarity(0): 1} and r.pocketed == 1 and r.loose == 1,
		"glance reads the pocket counts (%s)" % str(r))
	s.grant("you", _w(&"glance"), &"hidden")
	r = s.use_working("you", _w(&"glance"), "you", {"user_pos": Vector3.ZERO, "target_pos": Vector3.ZERO})
	_check(not r.ok and r.why == "no target", "glance needs someone else")
	s.grant("you", _w(&"census"), &"felt")
	r = s.use_working("you", _w(&"census"), "", {"slip": _first_of_rarity(0)})
	_check(r.ok and r.copies == 6 and r.out == 1 and r.holders == 1 and r.pocketed == 1, "census on one slip (%s)" % str(r))
	s.grant("you", _w(&"census"), &"felt")
	r = s.use_working("you", _w(&"census"), "")
	_check(r.ok and (r.slips as Dictionary).size() >= SlipCatalog.register().size(), "census on every treasure")


func _test_lift_latch_mirror() -> void:
	var s := _island(["you", "rival:0"])
	var near := {"user_pos": Vector3.ZERO, "target_pos": Vector3(1, 0, 0)}
	var prize := _first_of_rarity(2)
	s.grant("rival:0", prize, &"sealed")
	s.pocket("rival:0", 0)
	s.grant("you", _w(&"lift"), &"beast")
	var r := s.use_working("you", _w(&"lift"), "rival:0",
		{"user_pos": Vector3.ZERO, "target_pos": Vector3(50, 0, 0)})
	_check(not r.ok and r.why == "out of reach", "lift needs reach")
	r = s.use_working("you", _w(&"lift"), "rival:0", near)
	_check(r.ok and r.taken == prize, "lift takes a pocketed slip")
	_check(s.held_by("rival:0", prize) == 0 and s.case_of("you").count(prize) == 1, "transferred, loose for the lifter")
	_check(int(s.copies_out[prize]) == 1, "a lift keeps the copy count")
	# Latch.
	s.pocket("you", s.case_of("you").loose.size() - 1)
	s.grant("you", _w(&"latch"), &"task")
	r = s.use_working("you", _w(&"latch"), "")
	_check(r.ok and float(r.until) > s.clock, "latch arms")
	s.grant("rival:0", _w(&"lift"), &"beast")
	r = s.use_working("rival:0", _w(&"lift"), "you", near)
	_check(r.ok and r.get("blocked") == "latched" and not r.has("taken"), "a latched case can't be lifted")
	_check(s.held_by("rival:0", _w(&"lift")) == 0 and s.held_by("you", prize) == 1, "the lift is spent, the slip stays")
	s.step(float(SlipCatalog.entry(_w(&"latch")).params.duration) + 1.0)
	s.grant("rival:0", _w(&"lift"), &"beast")
	r = s.use_working("rival:0", _w(&"lift"), "you", near)
	_check(r.ok and r.get("taken") == prize, "the latch wears off")
	# Mirror: the rival arms it; your lift turns back on you.
	var mine := _first_of_rarity(1)
	s.grant("you", mine, &"felt")
	s.pocket("you", s.case_of("you").loose.size() - 1)
	s.pocket("rival:0", s.case_of("rival:0").loose.size() - 1)
	s.grant("rival:0", _w(&"mirror"), &"trial")
	r = s.use_working("rival:0", _w(&"mirror"), "")
	_check(r.ok, "mirror arms")
	s.grant("you", _w(&"lift"), &"beast")
	r = s.use_working("you", _w(&"lift"), "rival:0", near)
	_check(r.ok and r.mirrored and r.by == "rival:0" and r.on == "you" and r.get("taken") == mine,
		"a mirrored lift takes from its user (%s)" % str(r))
	_check(s.held_by("you", mine) == 0 and s.held_by("rival:0", mine) == 1 and s.held_by("rival:0", prize) == 1,
		"the rival gains, keeps its own")
	s.grant("you", _w(&"glance"), &"hidden")
	r = s.use_working("you", _w(&"glance"), "rival:0", near)
	_check(r.ok and not r.mirrored and r.on == "rival:0", "the mirror is spent by one bounce")
	# Mirror on a glance shows the user's own case to the target.
	s.grant("rival:0", _w(&"mirror"), &"trial")
	s.use_working("rival:0", _w(&"mirror"), "")
	s.grant("you", _w(&"glance"), &"hidden")
	r = s.use_working("you", _w(&"glance"), "rival:0", near)
	_check(r.mirrored and r.on == "you", "a mirrored glance reads its user")
	var empty := _island(["you", "rival:0"])
	empty.grant("you", _w(&"lift"), &"beast")
	r = empty.use_working("you", _w(&"lift"), "rival:0", near)
	_check(r.ok and r.get("blocked") == "empty", "lifting an empty case finds nothing")


func _test_state_round_trip() -> void:
	var s := _island(["you", "rival:0", "rival:1"])
	s.visit("you", &"market")
	s.grant("you", _first_of_rarity(0), &"drift")
	s.pocket("you", 0)
	s.grant("you", _first_of_rarity(1), &"felt")
	s.grant("rival:0", _w(&"latch"), &"task")
	s.use_working("rival:0", _w(&"latch"), "")
	s.died("rival:1")
	s.leave("you")
	var cfg := ConfigFile.new()
	cfg.set_value("island", "state", s.to_dict())
	var parsed := ConfigFile.new()
	_check(parsed.parse(cfg.encode_to_text()) == OK, "state encodes as ConfigFile text")
	var back := IslandState.from_dict(parsed.get_value("island", "state"))
	_check(back.island_id == s.island_id and back.island_seed == s.island_seed, "id and seed")
	_near(back.clock, s.clock, 0.001, "clock")
	_check(back.barred == ["rival:1"] and not back.arrive("rival:1", "R"), "bans survive")
	_check(back.copies_out == s.copies_out, "copies recounted the same (%s vs %s)" % [back.copies_out, s.copies_out])
	_check(back.has_visited("you", &"market") and not back.is_present("you"), "visits and presence")
	_check(back.case_of("you").count(_first_of_rarity(0), true) == 1 and back.case_of("you").loose.size() == 1, "cases")
	_near(float(back.visitors["rival:0"].latch_until), float(s.visitors["rival:0"].latch_until), 0.001, "latch")
	_check(back.arrive("you", "You") and back.in_grace("you"), "resumed visitor arrives with grace")


# --- Lethal rule -----------------------------------------------------------------------------

func _test_lethal_blows() -> void:
	var island: Node = root.get_node("Island")
	var hit := func(move: StrikeMove, damage: float, blocked := false, ko := 0.0, kind := &"punch") -> bool:
		var st := Strike.new()
		st.move = move
		st.ko_charge = ko
		st.kind = kind
		var res := DamageModel.Result.new()
		res.damage = damage
		res.blocked = blocked
		return island.is_lethal_blow(st, res)
	_check(not hit.call(StrikeMove.jab(), 8.0), "a jab isn't lethal")
	_check(hit.call(StrikeMove.heavy_straight(), 8.0), "a clean heavy is lethal")
	_check(hit.call(StrikeMove.ko(), 8.0), "a Ko move is lethal")
	_check(hit.call(StrikeMove.jab(), 8.0, false, 0.5), "any Ko-charged blow is lethal")
	_check(not hit.call(StrikeMove.heavy_straight(), 8.0, true), "a blocked heavy isn't")
	_check(not hit.call(StrikeMove.heavy_straight(), 0.0), "a heavy doing nothing isn't")
	_check(hit.call(null, IslandRules.LETHAL_HIT_DAMAGE + 1.0), "a hard moveless blow (Hatsu impact) is")
	_check(not hit.call(null, IslandRules.LETHAL_HIT_DAMAGE - 1.0), "a light moveless blow isn't")
	_check(hit.call(null, 1.0, false, 0.0, &"hatsu"), "a Hatsu-kind strike is")
	_check(not island.is_lethal_blow(null, null), "a wall splat (no strike) never kills")


# --- Session ---------------------------------------------------------------------------------

func _test_session() -> void:
	var island: Node = root.get_node("Island")
	island.change_scenes = false
	island.save_dir = TEST_DIR
	island.death_beat = 0.0
	_check(not island.active and island.request_working("you", _w(&"recall")).ok == false, "off island: requests refused")
	var entered: Array[String] = []
	island.entered.connect(func(id: String) -> void: entered.append(id))
	island.go_to_island("test-core-a")
	_check(island.active and island.state != null and island.state.island_id == "test-core-a", "go_to_island starts the island")
	_check(entered == ["test-core-a"], "entered emitted")
	_check(island.request_arrive("you", "You") and island.local_case() != null, "the player arrives")
	_check(island.in_grace("you"), "with grace")
	_check(island.request_arrive("rival:0", "Rival"), "a rival arrives")
	island.state.step(IslandRules.ARRIVAL_GRACE + 1.0)
	var gained := []
	var changed := []
	island.slip_gained.connect(func(v: String, id: StringName, _s: StringName) -> void: gained.append([v, id]))
	island.case_changed.connect(func(v: String) -> void: changed.append(v))
	var common := _first_of_rarity(0)
	_check(island.request_grant("you", common, &"drift"), "request_grant")
	_check(gained == [["you", common]] and changed.has("you"), "slip_gained and case_changed re-emitted")
	_check(island.request_pocket("you", 0) and island.local_case().count(common, true) == 1, "request_pocket")
	_check(island.request_unpocket("you", 0) and island.request_pocket("you", 0), "request_unpocket")
	# Bodies fill the reach context; ferry moves the registered body.
	var me := Node3D.new()
	var them := Node3D.new()
	root.add_child(me)
	root.add_child(them)
	await process_frame # Children added during _initialize enter the tree next frame.
	me.global_position = Vector3(0, 0, 100)
	them.global_position = Vector3(2, 0, 100)
	island.register_body("you", me)
	island.register_body("rival:0", them)
	island.request_grant("you", _w(&"glance"), &"hidden")
	var r: Dictionary = island.request_working("you", _w(&"glance"), "rival:0")
	_check(r.ok, "glance in reach through registered bodies (%s)" % str(r))
	them.global_position = Vector3(200, 0, 100)
	island.request_grant("you", _w(&"glance"), &"hidden")
	r = island.request_working("you", _w(&"glance"), "rival:0")
	_check(not r.ok and r.why == "out of reach", "and out of reach when far")
	var spot := Transform3D(Basis.IDENTITY, Vector3(-22, 1, 98))
	island.register_place(&"market", "The Market", spot)
	island.request_grant("you", _w(&"ferry"), &"market")
	r = island.request_working("you", _w(&"ferry"), "", {"place": &"market"})
	_check(not r.ok, "ferry to the unvisited market refused")
	var visits := []
	island.place_visited.connect(func(v: String, p: StringName) -> void: visits.append([v, p]))
	_check(island.request_visit("you", &"market") and visits == [["you", &"market"]], "request_visit records it")
	me.global_position = Vector3(0, 0, 0)
	r = island.request_working("you", _w(&"ferry"), "", {"place": &"market"})
	_check(r.ok and me.global_position.is_equal_approx(spot.origin), "ferry moves the body to the place")
	island.request_grant("you", _w(&"recall"), &"market")
	r = island.request_working("you", _w(&"recall"))
	_check(r.ok and me.global_position.is_equal_approx(IslandLayout.place_point(&"pier")),
		"recall moves the body to the pier (layout point when unregistered)")
	# Yield and death through the local hook.
	island.request_grant("you", _first_of_rarity(1), &"felt")
	var yielded: Array[String] = []
	island.visitor_yielded.connect(func(v: String) -> void: yielded.append(v))
	var light := Strike.new()
	light.move = StrikeMove.jab()
	var res := DamageModel.Result.new()
	res.damage = 9.0
	island.local_struck(30.0, 100.0, light, res)
	_check(yielded.is_empty(), "a blow above 0 health does nothing")
	island.local_struck(0.0, 100.0, light, res)
	island.local_struck(0.0, 100.0, light, res)
	_check(yielded == ["you"], "a light blow to 0 yields, once per fall")
	_check(island.local_case().count(_first_of_rarity(1)) == 0 and island.local_case().count(common, true) == 1,
		"the yield took the loose slip, not the pocketed one")
	island.save_now()
	_check(FileAccess.file_exists(island.save_path("test-core-a")), "saved under the test folder")
	island.return_to_valley(IslandRules.Outcome.LEFT)
	_check(not island.active and island.state == null and island.last_outcome == IslandRules.Outcome.LEFT, "left by the pier")
	_check(island.arriving_from_island and island.last_reason != "", "valley gets the return point flag and reason")
	island.go_to_island()
	_check(island.active and island.state.island_id == "test-core-a", "resumes the current island")
	_check(island.state.case_of("you").count(common, true) == 1, "the case waited on the island")
	_check(island.request_arrive("you", "You"), "arrives again")
	island.state.step(IslandRules.ARRIVAL_GRACE + 1.0)
	var died: Array[String] = []
	island.visitor_died.connect(func(v: String) -> void: died.append(v))
	var heavy := Strike.new()
	heavy.move = StrikeMove.heavy_straight()
	island.local_struck(0.0, 100.0, heavy, res)
	_check(died == ["you"] and island.is_barred("you"), "a heavy at 0 health kills on the island")
	await process_frame
	await process_frame
	_check(not island.active and island.last_outcome == IslandRules.Outcome.DIED, "death returns to the valley with DIED")
	_check(island.is_barred_on("test-core-a"), "the ban is saved")
	island.go_to_island("test-core-a")
	var fresh: String = island.state.island_id
	_check(fresh != "test-core-a", "a barred player gets a fresh island (%s)" % fresh)
	_check(island.request_arrive("you", "You"), "and may arrive there")
	island.return_to_valley(IslandRules.Outcome.LEFT)
	me.queue_free()
	them.queue_free()
	island.erase_save("test-core-a")
	island.erase_save(fresh)
	if FileAccess.file_exists(TEST_DIR + "index.cfg"):
		DirAccess.remove_absolute(TEST_DIR + "index.cfg")
	DirAccess.remove_absolute(TEST_DIR)
	_check(not DirAccess.dir_exists_absolute(TEST_DIR), "test saves cleaned up")
	island.change_scenes = true
	island.save_dir = island.DEFAULT_SAVE_DIR
	island.death_beat = island.DEATH_BEAT
	await process_frame


func _near(a: float, b: float, tolerance: float, label: String) -> void:
	_check(absf(a - b) <= tolerance, "%s (%.4f vs %.4f)" % [label, a, b])


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: ", label)
