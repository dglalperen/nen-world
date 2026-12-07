extends SceneTree
## Unit tests for the Isle of Slips' slip gameplay: the spawner's picks
## (matching source, copy limits through can_make, seeded layout, a fake
## catalog), every SlipSource kind's can_take with skill dicts, takes going
## through Island (and failing the second time), tasks and trials granting
## on completion, the market swap, beasts granting their slip on defeat, the
## HUD and case panel building and working, and the case key's binding.
## Run headless:
##   godot --headless --path . -s tests/test_island_slips.gd
## Exits with code 1 if any check fails. Settings.autotest is on, so neither
## the island nor its guide is saved; no scene change.

var _failures := 0
var _checks := 0
var island: Node
var world: Node3D
# Loaded at run time: these scripts name autoloads (Settings), and a -s
# script compiles before autoloads exist.
var Source: GDScript
var Spawner: GDScript
var Beast: GDScript
var Hud: GDScript
var CasePanel: GDScript
var Skills: GDScript
var StrikeS: GDScript
var Lock: GDScript


func _initialize() -> void:
	root.get_node("Settings").autotest = true
	Source = load("res://scripts/island/slips/slip_source.gd")
	Spawner = load("res://scripts/island/slips/slip_spawner.gd")
	Beast = load("res://scripts/island/slips/slip_beast.gd")
	Hud = load("res://scripts/island/ui/island_hud.gd")
	CasePanel = load("res://scripts/island/ui/island_case_panel.gd")
	Skills = load("res://scripts/island/slips/island_skills.gd")
	StrikeS = load("res://scripts/combat/strike.gd")
	Lock = load("res://scripts/combat/lock_on.gd")
	island = root.get_node("Island")
	await process_frame
	island.change_scenes = false
	island.go_to_island("")
	island.request_arrive("you", "Haru")
	island.request_arrive("rival:0", "Kesa")
	island.state.step(IslandRules.ARRIVAL_GRACE + 1.0)
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	await process_frame

	_test_binding()
	_test_spawner_picks()
	_test_fake_catalog()
	await _test_can_take()
	await _test_take_twice()
	await _test_tasks_and_trials()
	await _test_market()
	await _test_beast()
	await _test_spawner_fills()
	await _test_hud()

	world.queue_free()
	island.return_to_valley(IslandRules.Outcome.LEFT)
	for i in 4:
		await process_frame
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


# --- Helpers ----------------------------------------------------------------------------

func _skills(extra := {}) -> Dictionary:
	var s: Dictionary = Skills.base("you")
	s.merge(extra, true)
	return s


func _source(kind: StringName, id: StringName, at := Vector3.ZERO) -> Node3D:
	var s: Node3D = Source.new()
	s.source = kind
	s.place = &"market" if kind == &"market" else &""
	s.set_slip(id)
	s.position = at
	world.add_child(s)
	return s


func _first(src: StringName) -> StringName:
	var ids := SlipCatalog.ids_of(SlipCatalog.Kind.TREASURE, src)
	return ids[0] if not ids.is_empty() else &""


func _held(visitor: String, id: StringName) -> int:
	return island.state.case_of(visitor).count(id)


func _clear_case(visitor: String) -> void:
	var c: SlipCase = island.state.case_of(visitor)
	for id in c.drop_all():
		island.state.copies_out[id] = maxi(0, int(island.state.copies_out.get(id, 1)) - 1)


# --- Tests ------------------------------------------------------------------------------

func _test_binding() -> void:
	_check(InputMap.has_action(&"island_case"), "the case key exists")
	var keys := []
	var pads := []
	for e in InputMap.action_get_events(&"island_case"):
		if e is InputEventKey:
			keys.append((e as InputEventKey).physical_keycode)
		elif e is InputEventJoypadButton:
			pads.append((e as InputEventJoypadButton).button_index)
	_check(keys == [KEY_I], "I opens the case (%s)" % str(keys))
	_check(pads.has(JOY_BUTTON_MISC1) and pads.has(JOY_BUTTON_TOUCHPAD), "pad: Share / touchpad (%s)" % str(pads))
	for action in InputMap.get_actions():
		if action == &"island_case" or String(action).begins_with("ui_"):
			continue
		for e in InputMap.action_get_events(action):
			if e is InputEventKey and (e as InputEventKey).physical_keycode == KEY_I:
				_check(false, "I is also bound to %s" % action)


func _test_spawner_picks() -> void:
	var sp: Node = Spawner.new()
	world.add_child(sp)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for src: StringName in [&"hidden", &"felt", &"sealed", &"market", &"task", &"trial", &"drift", &"beast"]:
		var bad := []
		var seen := {}
		for i in 60:
			var id: StringName = sp.pick(src, rng)
			if id == &"":
				bad.append("none")
				continue
			seen[id] = true
			if SlipCatalog.entry(id).source != src:
				bad.append(id)
		_check(bad.is_empty() and not seen.is_empty(), "%s: picks only %s slips (%d kinds) %s" % [src, src, seen.size(), str(bad)])
	# can_make: the legendary sealed slip, once made, is never picked again.
	var legend := &"founders_brush"
	_check(SlipCatalog.entry(legend).source == &"sealed" and SlipCatalog.entry(legend).copies == 1, "the Founder's Brush: one sealed copy")
	_check(island.request_grant("rival:0", legend, &"sealed"), "a rival holds the only Brush")
	var picked_legend := false
	for i in 200:
		picked_legend = picked_legend or sp.pick(&"sealed", rng) == legend
	_check(not picked_legend, "can_make: a slip with no copy left is never picked")
	# Waiting copies count: two sealed sources never both show the last copy.
	var mask := &"hollow_mask" # 2 copies
	island.state.copies_out[mask] = 1
	var a: Node3D = sp.make_source(&"sealed", &"", Transform3D(Basis.IDENTITY, Vector3(40, 0, 0)))
	a.set_slip(mask)
	var free_left: int = sp._free_copies(SlipCatalog.entry(mask))
	_check(free_left == 0, "a copy waiting in a source is not free to place again (%d)" % free_left)
	for i in 100:
		if sp.pick(&"sealed", rng) == mask:
			_check(false, "the mask was offered twice")
			break
	island.state.copies_out.erase(mask)
	# Seeded: the same site picks the same slip on a resumed island.
	var other: Node = Spawner.new()
	world.add_child(other)
	var at := Vector3(12, 0, -30)
	var same := true
	for src: StringName in [&"hidden", &"felt", &"drift"]:
		same = same and sp.pick(src, sp._site_rng(at)) == other.pick(src, other._site_rng(at))
	_check(same, "a site's pick follows the island seed and the site's position")
	_clear_case("rival:0")
	sp.queue_free()
	other.queue_free()


func _test_fake_catalog() -> void:
	var sp: Node = Spawner.new()
	sp.catalog.assign([
		{"id": &"fake_a", "name": "Test A", "kanji": "甲", "kind": SlipCatalog.Kind.TREASURE, "rarity": 0, "copies": 3, "source": &"felt", "register": true},
		{"id": &"fake_b", "name": "Test B", "kanji": "乙", "kind": SlipCatalog.Kind.TREASURE, "rarity": 3, "copies": 1, "source": &"felt", "register": true},
		{"id": &"fake_c", "name": "Test C", "kanji": "丙", "kind": SlipCatalog.Kind.TREASURE, "rarity": 0, "copies": 3, "source": &"hidden", "register": true},
	])
	world.add_child(sp)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var counts := {}
	for i in 400:
		var id: StringName = sp.pick(&"felt", rng)
		counts[id] = int(counts.get(id, 0)) + 1
	# The real state can't make fake ids: can_make refuses them, so nothing.
	_check(counts.keys() == [&""], "fake ids the island can't make are refused (%s)" % str(counts))
	sp.queue_free()


func _test_can_take() -> void:
	var hidden := _source(&"hidden", _first(&"hidden"), Vector3(0, 0, 0))
	var felt := _source(&"felt", _first(&"felt"), Vector3(10, 0, 0))
	var sealed := _source(&"sealed", &"hollow_mask", Vector3(20, 0, 0))
	var market := _source(&"market", _first(&"market"), Vector3(30, 0, 0))
	var drift := _source(&"drift", _first(&"drift"), Vector3(40, 5, 0))
	var task := _source(&"task", _first(&"task"), Vector3(50, 0, 0))
	await process_frame
	_check(hidden.available() and hidden.is_in_group(&"slip_source"), "a source waits in group slip_source")
	_check(not hidden.can_take(_skills()), "hidden: plain sight can't take it")
	_check(hidden.can_take(_skills({"gyo": true})), "hidden: Gyo can")
	_check(hidden._veil != null and hidden._veil.is_in_group(&"in_hidden"), "hidden: veiled with In (GyoVision reveals it)")
	_check(not felt.can_take(_skills({"gyo": true})), "felt: Gyo doesn't feel what's buried")
	_check(felt.can_take(_skills({"en": true})), "felt: En does")
	felt._sensed["you"] = felt._time
	_check(felt.can_take(_skills()), "felt: a fresh En reading still lets you dig")
	_check(not sealed.can_take(_skills()), "sealed: no Ko, no slip")
	_check(not sealed.can_take(_skills({"ko": true, "power": 0.1})), "sealed: a weak Ko doesn't tear a rare seal (needs %.1f)" % sealed.seal_power())
	_check(sealed.can_take(_skills({"ko": true, "power": 0.9})), "sealed: a strong Ko does")
	_check(sealed.is_in_group(&"strike_target"), "sealed: the chest takes strikes")
	var weak = StrikeS.new()
	weak.base_damage = 10.0
	weak.ko_charge = 0.0
	var r = sealed.take_strike(weak)
	_check(sealed.sealed and r.blocked, "sealed: a plain blow rings off")
	var ko = StrikeS.new()
	ko.base_damage = 10.0
	ko.ko_charge = 0.9
	sealed.take_strike(ko)
	_check(not sealed.sealed and sealed.can_take(_skills()), "sealed: a Ko blow tears it; then anyone can take it")
	_check(not market.can_take(_skills()), "market: nothing to offer, no trade")
	_check(market.can_take(_skills({"offer": &"river_pearl"})), "market: a trade treasure buys it")
	_check(not market.can_take(_skills({"offer": _first(&"felt")})), "market: a register treasure held once is no offer")
	_check(drift.can_take(_skills()), "drift: anyone who reaches it")
	_check(not task.can_take(_skills()), "task: not before it's done")
	for s in [hidden, felt, sealed, market, drift, task]:
		s.queue_free()
	await process_frame


func _test_take_twice() -> void:
	var id := _first(&"hidden")
	var before := _held("you", id)
	var s := _source(&"hidden", id)
	var got := []
	s.taken.connect(func(v: String, sid: StringName) -> void: got.append([v, sid]))
	await process_frame
	_check(not s.take("you", _skills()), "take refuses without Gyo")
	_check(s.take("you", _skills({"gyo": true})), "take with Gyo succeeds")
	_check(_held("you", id) == before + 1, "the slip is in the case (through Island)")
	_check(got == [["you", id]], "taken signal names the taker and slip")
	_check(not s.available() and not s.take("you", _skills({"gyo": true})), "a second take fails: the source is empty")
	_check(not s.take("rival:0", _skills({"gyo": true, "visitor": "rival:0"})), "and fails for a rival too")
	s.queue_free()
	_clear_case("you")
	await process_frame


func _test_tasks_and_trials() -> void:
	# Task: show the board a slip that En found.
	var reward := _first(&"task")
	var task := _source(&"task", reward)
	task.task = Source.TASKS[1]
	await process_frame
	task.report("you", _skills(), 0.1)
	_check(task.available() and task.progress_of("you") == 0.0, "task: no En slip yet, nothing done")
	island.request_grant("you", _first(&"felt"), &"felt")
	task.report("you", _skills(), 0.1)
	_check(not task.available() and _held("you", reward) == 1, "task: done, the reward is granted")
	task.queue_free()
	# Trial: hold Ren in the circle.
	var trial := _source(&"trial", &"stone_tea", Vector3(0, 0, 20))
	await process_frame
	_check(trial.trial == &"ren", "trial follows the slip: Stone Tea is a Ren trial")
	_check(Source.trial_for(SlipCatalog.entry(&"marrow_flute")) == &"ryu" and Source.trial_for(SlipCatalog.entry(&"turning_water")) == &"shu"
		and Source.trial_for(SlipCatalog.entry(&"dawn_lantern")) == &"hatsu", "Ryu, Shu and Hatsu trials read from the catalog")
	var inside := Vector3(1, 0, 20)
	var need: float = trial.need()
	trial.report("you", _skills({"ren": true}), need * 0.5, inside)
	_check(absf(trial.progress_of("you") - 0.5) < 0.01 and not trial.can_take(_skills()), "trial: half held, half done")
	trial.report("you", _skills({"ren": true}), need * 0.5, Vector3(9, 0, 20))
	_check(trial.progress_of("you") < 0.5, "trial: outside the circle it drains")
	for i in 30:
		trial.report("you", _skills({"ren": true}), need / 10.0, inside)
	_check(not trial.available() and _held("you", &"stone_tea") == 1, "trial: held long enough, Stone Tea granted")
	trial.queue_free()
	_clear_case("you")
	await process_frame


func _test_market() -> void:
	island.request_grant("you", &"river_pearl", &"market")
	var want := &"salt_needle"
	var m := _source(&"market", want)
	await process_frame
	var offer: StringName = Source.offer_for(island.local_case())
	_check(offer == &"river_pearl", "the offer is the spare trade treasure (%s)" % offer)
	_check(m.take("you", _skills({"offer": offer})), "trading at the stall succeeds")
	_check(_held("you", want) == 1 and _held("you", &"river_pearl") == 0, "the pearl is gone, the needle is in the case")
	_check(island.state.case_of(Source.MARKET_VISITOR) == null and int(island.state.copies_out.get(&"river_pearl", 0)) == 0,
		"the pearl is spent (its copy freed), with no stall visitor")
	m.queue_free()
	_clear_case("you")
	await process_frame


func _test_beast() -> void:
	var b: Node = Beast.new()
	b.carried = &"ember_seed"
	world.add_child(b)
	b.global_position = Vector3(0, 0.3, 40)
	await physics_frame
	await physics_frame
	_check(b.is_in_group(&"slip_beast") and b.is_in_group(&"strike_target") and b.has_method(&"take_strike"), "a beast is a slip_beast and a strike target")
	_check(Lock.GROUPS.has(&"slip_beast"), "beasts can be locked on")
	var winner := []
	b.defeated.connect(func(v: String) -> void: winner.append(v))
	var s = StrikeS.new()
	s.base_damage = 12.0
	s.direction = Vector3.FORWARD
	var r = b.take_strike(s)
	_check(r.damage > 0.0 and b.health < b.max_health, "a strike hurts it (%.1f)" % r.damage)
	b.hit(10000.0, "you")
	_check(winner == ["you"], "defeated names who beat it")
	_check(_held("you", &"ember_seed") == 1, "its slip is granted to the victor")
	_check(not b.is_in_group(&"slip_beast"), "a defeated beast leaves the hunt")
	b.hit(10.0, "rival:0")
	_check(winner.size() == 1, "no second defeat")
	_check(Beast.activity() >= 0.55 and Beast.activity() <= 1.0, "activity follows the hour")
	_clear_case("you")
	b.queue_free()
	await process_frame


func _test_spawner_fills() -> void:
	var markers: Array[Node3D] = []
	for i in 4:
		var m := Marker3D.new()
		m.add_to_group(&"slip_site")
		m.set_meta(&"source", [&"hidden", &"felt", &"sealed", &"trial"][i])
		m.set_meta(&"place", &"meadow")
		m.position = Vector3(-30 + i * 8, 0, 10)
		world.add_child(m)
		markers.append(m)
	var zone := Marker3D.new()
	zone.add_to_group(&"beast_zone")
	zone.set_meta(&"place", &"forest_edge")
	zone.set_meta(&"radius", 16.0)
	zone.position = Vector3(0, 0, -30)
	world.add_child(zone)
	var sp: Node = Spawner.new()
	world.add_child(sp)
	await process_frame
	await process_frame
	_check(sp.sources.size() == 4, "a source at every slip site (%d)" % sp.sources.size())
	var ok := true
	for s in sp.sources:
		ok = ok and s.available() and SlipCatalog.entry(s.slip_id).source == s.source
	_check(ok, "each filled with a slip of its own source")
	_check(sp.beasts.size() == 2, "beasts in the zone (%d)" % sp.beasts.size())
	var bad: Array = sp.beasts.filter(func(b: Node) -> bool: return SlipCatalog.entry(b.carried).source != &"beast")
	_check(bad.is_empty(), "beasts carry beast slips")
	var drift = sp.spawn_drift()
	_check(drift != null and drift.source == &"drift" and drift.global_position.y > 2.0, "a drift slip rides the wind")
	# Refill after a take.
	var first = sp.sources[0]
	var taken = first.slip_id
	first.take("you", _skills({"gyo": true, "en": true, "ko": true, "power": 1.0}))
	_check(not first.available() and sp._refill.has(first), "a taken source waits to refill")
	sp._refill[first] = 0.0
	await process_frame
	_check(first.available(), "and refills")
	_check(sp._refill.is_empty() or not sp._refill.has(first), "refill timer cleared (was %s)" % taken)
	sp.queue_free()
	for m in markers:
		m.queue_free()
	zone.queue_free()
	_clear_case("you")
	await process_frame


func _test_hud() -> void:
	var hud: Node = Hud.new()
	world.add_child(hud)
	await process_frame
	_check(hud.panel != null and hud.is_in_group(&"island_hud"), "the HUD builds with its case panel")
	island.request_grant("you", &"listening_pot", &"hidden")
	island.request_grant("you", SlipCatalog.working_for(&"census"), &"felt")
	await process_frame
	_check(hud.toasts().size() >= 2, "gained slips toast (%d)" % hud.toasts().size())
	var c: SlipCase = island.local_case()
	var loose_before := c.loose.size()
	hud._tap()
	_check(c.loose.size() == loose_before - 1 and c.count(&"listening_pot", true) + c.count(SlipCatalog.working_for(&"census"), true) == 1,
		"a tap pockets the slip nearest to dissolving")
	hud._tap()
	hud.panel.open()
	await process_frame
	_check(hud.panel.is_open() and paused, "the case opens and pauses")
	var census := SlipCatalog.working_for(&"census")
	var rows: Array = hud.panel.choices_for(census)
	_check(rows.size() == 1 + SlipCatalog.register().size(), "census offers every treasure or one register slip")
	var ferry: Array = hud.panel.choices_for(SlipCatalog.working_for(&"ferry"))
	_check(not ferry.is_empty(), "ferry lists walked places (or says none)")
	var pocket := c.pockets.find(census)
	hud.panel._cursor = pocket
	hud.panel._activate()
	_check(hud.panel._choosing == census, "a working opens the chooser")
	hud.panel._choice = 0
	hud.panel._confirm_choice()
	await process_frame
	_check(not hud.panel.is_open() and not paused, "using it closes the case and unpauses")
	_check(hud.card().get("kind", &"") == &"census", "the census card shows")
	# Every census row fits its card (each column once lost its last row).
	var n_rows: int = hud._census_ids(hud.card().data).size()
	for screen: Vector2 in [Vector2(1600, 900), Vector2(1280, 720), Vector2(1100, 620)]:
		var lay: Dictionary = hud.card_layout(screen)
		var per := ceili(n_rows / float(lay.cols))
		var last := 78.0 + (per - 1) * float(lay.row)
		_check(last <= (lay.rect as Rect2).size.y - 8.0 and (lay.rect as Rect2).end.x <= screen.x,
			"census: all %d rows fit at %s (%d cols)" % [n_rows, screen, lay.cols])
	_check(c.count(census) == 0, "the working is spent")
	hud.panel.open()
	hud.panel.page = CasePanel.Page.REGISTER
	for i in 3:
		await process_frame
	hud.panel.close()
	hud._on_won("rival:0")
	await process_frame
	_check(not hud._win.is_empty() and not hud._win.modal, "a rival's win shows a banner, not a modal")
	hud._on_died("you")
	for i in 3:
		await process_frame
	_check(not hud._death.is_empty(), "the death card shows")
	hud.queue_free()
	_clear_case("you")
	await process_frame


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
