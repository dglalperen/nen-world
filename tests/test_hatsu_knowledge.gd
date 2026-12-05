extends SceneTree
## Unit tests for HatsuKnowledge (what one fighter knows of another's Hatsu):
## how seeing a move, being hit by it, hearing its name and reading it with
## Gyo teach its four facets; that In-hidden parts teach nothing unless Gyo
## pierces them; what knowledge is worth (brace, wear, break speed, the tell
## and counter thresholds, familiarity over bouts) and that the numbers stay
## modest; traps the observer does or doesn't know about; the words of the
## target read; saving, loading and the Book's bounds. Run headless:
##   godot --headless --path . --script res://tests/test_hatsu_knowledge.gd


var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame
	root.get_node("Settings").autotest = true
	_test_seeing_teaches_shape()
	_test_hits_teach_effects()
	_test_gyo_reveals_more()
	_test_hidden_teaches_nothing()
	_test_heard_names()
	_test_worth_is_modest()
	_test_wear_and_familiarity()
	_test_traps()
	_test_words()
	_test_bluffs()
	_test_save_and_bounds()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _line() -> Dictionary:
	return HatsuParts.make_move("Spindle Line", &"tether", [&"pull", {"id": &"bind", "level": 1}], &"adhesive", &"press")


func _mine() -> Dictionary:
	return HatsuParts.make_move("Moon in the Well", &"mine", [&"impact", &"mark"], &"plain", &"press")


func _riposte() -> Dictionary:
	return HatsuParts.make_move("Cocoon", &"field", [&"slow"], &"adhesive", &"on_hit")


func _test_seeing_teaches_shape() -> void:
	var k := HatsuKnowledge.new("you", "tsumugi")
	var line := _line()
	_check(k.read(line) == 0.0 and not k.known_any(), "nothing is known before anything is seen")
	_check(is_equal_approx(k.brace(line), 1.0), "an unknown move lands in full (brace 1)")
	k.observe(line, HatsuKnowledge.Seen.USED)
	_check(k.facet(line, HatsuKnowledge.Facet.CARRIER) > 0.5 and not k.knows(line, HatsuKnowledge.Facet.CARRIER), "seen once: its shape glimpsed, not yet known")
	_check(k.facet(line, HatsuKnowledge.Facet.CONDITIONS) == 0.0, "seeing it says nothing of its rules")
	var learnt := k.observe(line, HatsuKnowledge.Seen.USED)
	_check(learnt and k.knows(line, HatsuKnowledge.Facet.CARRIER), "seen twice: what it is is known (and observe says so)")
	_check(not k.knows(line, HatsuKnowledge.Facet.EFFECTS), "watching alone doesn't tell what it does to you")


func _test_hits_teach_effects() -> void:
	var k := HatsuKnowledge.new("you", "tsumugi")
	var line := _line()
	k.observe(line, HatsuKnowledge.Seen.HIT)
	_check(k.facet(line, HatsuKnowledge.Facet.EFFECTS) >= 0.69 and not k.knows(line, HatsuKnowledge.Facet.EFFECTS), "hit once: what it does is nearly known")
	k.observe(line, HatsuKnowledge.Seen.HIT)
	_check(k.knows(line, HatsuKnowledge.Facet.EFFECTS), "hit twice: what it does is known")
	_check(k.facet(line, HatsuKnowledge.Facet.CARRIER) < 1.0, "a hit teaches less of what it is than seeing it")
	_check(int(k.moves[HatsuKnowledge.key_of(line)].hits) == 2, "hits are counted")


func _test_gyo_reveals_more() -> void:
	var hit := HatsuKnowledge.new("you", "a")
	var read := HatsuKnowledge.new("you", "b")
	var line := _line()
	hit.observe(line, HatsuKnowledge.Seen.HIT)
	read.gyo_read(line, 1.0, 1.0)
	_check(read.read(line) > hit.read(line), "a second of Gyo on it reveals more than being hit (%.2f > %.2f)" % [read.read(line), hit.read(line)])
	_check(read.facet(line, HatsuKnowledge.Facet.CONDITIONS) > 0.4, "only Gyo reads its rules")
	read.gyo_read(line, 1.5, 1.0)
	_check(read.read(line) >= 0.99, "about two and a half seconds of full Gyo read all of it")
	var faint := HatsuKnowledge.new("you", "c")
	faint.gyo_read(line, 1.0, 0.3)
	_check(faint.read(line) < read.read(line) * 0.5, "a faint reading (far, unclear) learns slower")


func _test_hidden_teaches_nothing() -> void:
	var k := HatsuKnowledge.new("you", "oboro")
	var well := _mine()
	var hidden := InVeil.visibility(0.85, 0.0)
	_check(hidden < HatsuKnowledge.HIDDEN_BELOW, "a master's In leaves under %.2f showing to bare eyes (%.2f)" % [HatsuKnowledge.HIDDEN_BELOW, hidden])
	_check(not k.observe(well, HatsuKnowledge.Seen.USED, hidden) and k.read(well) == 0.0, "a move cast under In teaches nothing to eyes without Gyo")
	_check(k.gyo_read(well, 2.0, 1.0, hidden) == false and k.read(well) == 0.0, "nor does a Gyo too weak to pierce it")
	k.observe(well, HatsuKnowledge.Seen.HIT, hidden)
	_check(k.facet(well, HatsuKnowledge.Facet.EFFECTS) > 0.0 and k.facet(well, HatsuKnowledge.Facet.CARRIER) == 0.0 and k.facet(well, HatsuKnowledge.Facet.TRIGGER) == 0.0,
		"hit by a hidden move: the body feels what it did, never what did it")
	_check(k.facet(well, HatsuKnowledge.Facet.EFFECTS) <= HatsuKnowledge.TEACH[HatsuKnowledge.Seen.HIT][HatsuKnowledge.Facet.EFFECTS] * HatsuKnowledge.HIDDEN_FELT + 0.001, "and only half as clearly")
	var pierced := InVeil.visibility(0.85, 0.9)
	k.observe(well, HatsuKnowledge.Seen.USED, pierced)
	_check(k.facet(well, HatsuKnowledge.Facet.CARRIER) > 0.3, "Gyo that pierces the In sees it (visibility %.2f)" % pierced)


func _test_heard_names() -> void:
	var k := HatsuKnowledge.new("you", "tsumugi")
	var line := _line()
	k.observe(line, HatsuKnowledge.Seen.HEARD, 0.0)
	_check(k.facet(line, HatsuKnowledge.Facet.CONDITIONS) >= 0.5, "a spoken name is heard even through In: a rule given away")
	_check(k.facet(line, HatsuKnowledge.Facet.CARRIER) == 0.0, "but not what the name calls up")


func _test_worth_is_modest() -> void:
	var k := HatsuKnowledge.new("you", "tsumugi")
	var line := _line()
	_check(not k.tell_shown(line) and not k.counter_open(line) and not k.dodge_widened(line), "unknown: no tell highlight, no counter window")
	k.gyo_read(line, 3.0, 1.0)
	_check(k.tell_shown(line) and k.counter_open(line) and k.dodge_widened(line), "known: tell highlighted, counter window open, dodge widened")
	_check(k.brace(line) >= 0.8 - 0.001 and k.brace(line) < 0.85, "fully known it still lands at 80 %% (brace %.2f)" % k.brace(line))
	_check(k.break_speed(line) <= 1.4 + 0.001 and k.break_speed(line) > 1.3, "a known hold breaks ~1.4× faster (%.2f)" % k.break_speed(line))
	var partial := HatsuKnowledge.new("you", "x")
	partial.observe(line, HatsuKnowledge.Seen.USED)
	_check(not partial.tell_shown(line), "one glimpse is not enough to read its tell (edge %.2f)" % partial.edge(line))
	partial.observe(line, HatsuKnowledge.Seen.HIT)
	_check(partial.tell_shown(line), "seen and felt: the tell is readable (edge %.2f)" % partial.edge(line))


func _test_wear_and_familiarity() -> void:
	var k := HatsuKnowledge.new("tsumugi", "you")
	var line := _line()
	for i in 2:
		k.observe(line, HatsuKnowledge.Seen.USED)
	_check(is_equal_approx(k.wear(line), 0.0), "two uses in a bout: no wear yet")
	for i in 6:
		k.observe(line, HatsuKnowledge.Seen.USED)
	_check(is_equal_approx(k.wear(line), HatsuKnowledge.WEAR_MAX), "a move thrown again and again wears to its cap (%.2f)" % k.wear(line))
	_check(k.brace(line) >= 1.0 - HatsuKnowledge.MAX_BRACE - HatsuKnowledge.WEAR_MAX - 0.001, "brace never goes below %.2f" % (1.0 - HatsuKnowledge.MAX_BRACE - HatsuKnowledge.WEAR_MAX))
	k.start_bout()
	_check(is_equal_approx(k.wear(line), 0.0), "wear is forgotten between bouts")
	var other := _mine()
	var before := k.edge(other)
	for i in 6:
		k.start_bout()
	_check(k.edge(other) > before and k.edge(other) <= HatsuKnowledge.FAMILIARITY_EDGE + 0.001, "bouts fought sharpen even an unseen move, a little (%.2f)" % k.edge(other))
	_check(k.familiarity() > 0.7 and k.familiarity() < 1.0, "familiarity grows and saturates (%.2f after %d bouts)" % [k.familiarity(), k.bouts])


func _test_traps() -> void:
	var k := HatsuKnowledge.new("you", "oboro")
	k.trap_set(11, InVeil.visibility(0.85, 0.0))
	k.trap_set(12, 1.0)
	_check(not k.trap_known(11) and k.trap_known(12), "a trap laid under In isn't known; one laid in the open is")
	_check(is_equal_approx(k.trap_factor(11), 1.0 + HatsuKnowledge.SURPRISE) and is_equal_approx(k.trap_factor(12), 1.0),
		"an unknown trap lands +15 %%; a known one plain")
	_check(k.unknown_traps() == 1, "it can count the traps it hasn't found")
	k.trap_spotted(11)
	_check(k.trap_known(11) and k.unknown_traps() == 0, "found with Gyo: known")
	k.trap_gone(12)
	_check(not k.traps.has(12), "a sprung trap is forgotten")
	k.start_bout()
	_check(k.traps.is_empty(), "a new bout starts with no traps")


func _test_words() -> void:
	var k := HatsuKnowledge.new("you", "tsumugi")
	var line := _line()
	_check(k.summary(line) == "", "nothing known: no read over the target")
	k.observe(line, HatsuKnowledge.Seen.USED)
	k.observe(line, HatsuKnowledge.Seen.USED)
	var s := k.summary(line)
	_check(s.begins_with("Tether") and s.contains("???"), "known shape, unknown effects: '%s'" % s)
	k.gyo_read(line, 3.0, 1.0)
	s = k.summary(line)
	_check(s == "Tether · pulls, binds · on press", "fully read: '%s'" % s)
	_check(k.counter_hint(line) == "break it with Ren", "a known bind suggests breaking it with Ren")
	_check(HatsuKnowledge.counter_for(_riposte()) == "don't strike it", "a riposte: don't strike it")
	_check(HatsuKnowledge.counter_for(_mine()) == "watch the ground", "a mine: watch the ground")
	var d := HatsuDesign.composed("Raw Silk", [line])
	d.conditions.append({"id": &"chant", "level": 1})
	k.describe("Tsumugi", "紬", &"partner", d)
	_check(k.conditions.size() == 1 and k.conditions[0] == "Spoken Name", "the design's rules are named for the dossier")
	_check(k.facet_text(line, HatsuKnowledge.Facet.CONDITIONS) == "Spoken Name", "and read once the facet is known")


func _test_bluffs() -> void:
	var k := HatsuKnowledge.new("tsumugi", "you")
	k.tell_seen(false)
	_check(k.bluff_rate() == 0.0, "one tell says nothing about bluffing")
	k.tell_seen(true)
	k.tell_seen(true)
	_check(k.bluff_rate() > 0.6, "most tells empty: a bluffer (%.2f)" % k.bluff_rate())


func _test_save_and_bounds() -> void:
	var book := HatsuKnowledge.Book.new()
	var k := book.of("you", "wanderer:7")
	k.describe("Asami", "旅", &"wanderer")
	k.observe(_line(), HatsuKnowledge.Seen.HIT)
	k.start_bout()
	var back := HatsuKnowledge.from_dict(k.to_dict())
	_check(back.display_name == "Asami" and back.bouts == 1 and is_equal_approx(back.read(_line()), k.read(_line())),
		"a record survives saving and loading")
	_check(int(back.moves[HatsuKnowledge.key_of(_line())].uses) == 0, "per-bout wear is not saved")
	var dir := DirAccess.create_temp("hatsu_knowledge_test")
	var path := dir.get_current_dir().path_join("k.cfg") if dir else ""
	if path != "":
		book.persist = true
		book.path = path
		book.of("tsumugi", "you").observe(_mine(), HatsuKnowledge.Seen.USED)
		var peer := book.of("you", "peer:3")
		peer.kind = &"peer"
		peer.observe(_mine(), HatsuKnowledge.Seen.USED)
		book.save()
		var loaded := HatsuKnowledge.Book.new()
		loaded.path = path
		loaded.load_file()
		_check(loaded.find("you", "wanderer:7") != null and loaded.find("tsumugi", "you") != null,
			"the book keeps both ways: what you know of them, what they know of you")
		_check(loaded.find("you", "peer:3") == null, "other players' records are kept for the session only")
	else:
		_check(false, "temp dir for the save test")
	var big := HatsuKnowledge.Book.new()
	for i in HatsuKnowledge.Book.MAX_RECORDS + 10:
		big.of("you", "wanderer:%d" % i)
	_check(big.records.size() == HatsuKnowledge.Book.MAX_RECORDS and big.find("you", "wanderer:0") == null and big.find("you", "wanderer:%d" % (HatsuKnowledge.Book.MAX_RECORDS + 9)) != null,
		"the book is bounded: the least recently met are forgotten first")
	var many := HatsuKnowledge.new("you", "x")
	var carriers: Array = HatsuParts.CARRIERS.keys()
	for i in HatsuKnowledge.MAX_MOVES + 3:
		many.observe(HatsuParts.make_move("M%d" % i, carriers[i], [&"impact"]), HatsuKnowledge.Seen.USED)
	_check(many.moves.size() <= HatsuKnowledge.MAX_MOVES, "a record keeps at most %d moves" % HatsuKnowledge.MAX_MOVES)
	_check(book.subjects_of("you").size() >= 1 and book.subjects_of("you")[0].observer == "you", "subjects_of lists what an observer knows")
