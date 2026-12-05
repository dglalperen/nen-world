extends SceneTree
## The Hatsu range (free training): the list and its stepping, the numbers
## (HatsuRangeStats), and a session on a real body: sandbox-only gating, a
## preset worn and the type following it, the mastery override (never saved),
## the targets (a guard that wears and breaks, a strafer that runs, stops when
## bound and is knocked off its line), contacts read into the readout's
## numbers, the saved design guarded against a vow, and everything put back
## when the range closes or free training is left. Run headless:
##   godot --headless --path . -s tests/test_hatsu_range.gd
## Never touches saved files (Settings.autotest, Progress.autotest).

const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")

var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame
	root.get_node("Settings").autotest = true
	root.get_node("Progress").set(&"autotest", true)
	_test_catalog()
	_test_stats()
	await _test_session()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


# --- The list -----------------------------------------------------------------------

func _test_catalog() -> void:
	var C := HatsuRangeCatalog
	var presets := HatsuPresets.all().size()
	var without := C.entries(false)
	var with := C.entries(true)
	_check(without.size() == presets + NenType.COUNT, "every preset plus one random design per type (%d)" % without.size())
	_check(with.size() == without.size() + 1 and int(with[0].kind) == C.Kind.MINE, "My Hatsu comes first when there is one")
	var groups := C.by_type(without)
	var grouped_ok := true
	for t: int in NenType.LIST_ORDER:
		var idx: Array = groups.get(t, [])
		grouped_ok = grouped_ok and not idx.is_empty() and int(without[idx[idx.size() - 1]].kind) == C.Kind.RANDOM
		for i: int in idx:
			grouped_ok = grouped_ok and int(without[i].type) == t
	_check(grouped_ok, "grouped by type, each type's random design last")
	_check(C.step(-1, 10, 1) == 0 and C.step(-1, 10, -1) == 9, "stepping from nothing: forward the first, back the last")
	_check(C.step(9, 10, 1) == 0 and C.step(0, 10, -1) == 9 and C.step(4, 10, 1) == 5, "stepping wraps round")
	var lamp := C.index_of_preset(without, &"lamplighter")
	_check(lamp >= 0 and int(without[lamp].type) == NenType.Type.EMITTER, "Lamplighter is listed under Emission")
	var own := HatsuDesign.composed("Haru's Lantern", [P.make_move("Lamp", &"shot", [&"impact"])])
	var copy := C.design_for(with[0], own, RandomNumberGenerator.new())
	_check(copy != null and copy != own and copy.ability_name == own.ability_name, "My Hatsu is worn as a copy, never the design itself")
	_check(C.design_for(with[0], null, RandomNumberGenerator.new()) == null, "no design of one's own: nothing to wear")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var random_entry: Dictionary = without[groups[NenType.Type.CONJURER][(groups[NenType.Type.CONJURER] as Array).size() - 1]]
	var rolled := C.design_for(random_entry, null, rng)
	_check(rolled != null and rolled.validate(NenType.Type.CONJURER).is_empty(), "a random design is valid for its type")
	_check(C.type_for(without[lamp], NenType.Type.ENHANCER) == NenType.Type.EMITTER and C.type_for(with[0], NenType.Type.ENHANCER) == NenType.Type.ENHANCER,
		"the type follows a preset; one's own ability keeps one's own type")
	_check(C.mastery_at(0) < 0.0 and is_equal_approx(C.mastery_at(3), P.MASTERY_BASE) and C.mastery_at(5) == 1.0 and C.mastery_at(1) == 0.0,
		"mastery stops: yours, 0, 0.25, as written, 0.75, 1")
	_check(is_equal_approx(C.fit(own, NenType.Type.EMITTER), 1.0) and C.fit(own, NenType.Type.CONJURER) < 1.0,
		"fit is the affinity for the design's category")


# --- The numbers --------------------------------------------------------------------

func _test_stats() -> void:
	var s := HatsuRangeStats.new()
	s.press()
	s.add_ap(3.0) # gathering a charge
	var c1 := s.cast(0, "Bolt", "Charged", 10.0, 0.0, 1.0)
	_check(is_equal_approx(float(c1.gather), 3.0) and is_equal_approx(HatsuRangeStats.ap_of(c1), 13.0), "a cast's AP: the lump plus what gathering it cost")
	s.add_ap(2.0) # upkeep while it is out
	_check(is_equal_approx(HatsuRangeStats.ap_of(c1), 15.0) and is_equal_approx(float(s.totals.ap), 15.0), "upkeep counts to the cast out and to the session")
	var k1 := s.contact(0, 11, "dummy", false, 20.0, 1.4)
	_check(is_equal_approx(float(c1.contact_time), 0.4) and bool(c1.hit) and int(s.totals.hits) == 1, "time to contact and a hit")
	s.contact(0, 11, "dummy", false, 5.0, 1.6)
	_check(int(s.totals.contacts) == 1 and is_equal_approx(float(k1.damage), 25.0) and int(k1.touches) == 2,
		"touches of one cast on one body a moment apart are one contact")
	_check(is_equal_approx(s.damage_per_ap(), 25.0 / 15.0), "damage per AP over the session (%.2f)" % s.damage_per_ap())
	var c2 := s.cast(1, "Plate", "Riposte", 6.0, 0.6, 3.0)
	s.contact(1, 99, "yourself", true, 0.0, 3.1)
	_check(not bool(c2.hit) and int(s.totals.hits) == 1 and float(c2.contact_time) >= 0.0, "reaching oneself is a contact but not a hit")
	_check(HatsuRangeStats.was_hidden(c2) and int(s.totals.hidden) == 1 and int(s.totals.seen) == 1, "hidden and seen casts are counted")
	s.add_lump(0, 1.5)
	_check(is_equal_approx(float(c1.lump), 11.5) and is_equal_approx(float(c2.lump), 6.0), "a price paid after the cast (a tapped shot's snap) goes to that move's newest cast")
	var bind := s.effect_on(s.last_contact, &"bind", 1, 2.0, 3.1)
	_check(is_equal_approx(HatsuRangeStats.held(bind, 4.0), 0.9), "an effect still holding counts up")
	HatsuRangeStats.effect_off(bind, 4.3)
	_check(is_equal_approx(HatsuRangeStats.held(bind, 9.0), 1.2), "an effect let go keeps how long it really held")
	HatsuRangeStats.knocked(s.last_contact, 0.8)
	HatsuRangeStats.knocked(s.last_contact, 0.5)
	_check(is_equal_approx(float(s.last_contact.knockback), 0.8), "knockback keeps the furthest the body went")
	s.add_damage({}, 4.0)
	_check(is_equal_approx(float(s.totals.damage), 29.0), "damage a lasting effect does later joins the session")
	for i in 10:
		s.cast(2, "Tap", "On Press", 1.0, 0.0, 10.0 + i)
	_check(s.casts.size() == HatsuRangeStats.HISTORY and int(s.totals.casts) == 12, "the list keeps the last few casts, the session counts all")
	s.reset()
	_check(int(s.totals.casts) == 0 and s.casts.is_empty() and s.last_contact.is_empty() and s.damage_per_ap() == 0.0, "reset clears everything")


# --- A session on a real body ------------------------------------------------------

func _test_session() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 1, 120)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(20, -0.5, 10)
	world.add_child(floor_body)
	var player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	player.name = "Player"
	world.add_child(player)
	for i in 10:
		await physics_frame
	var nen = player.nen
	var store: Node = root.get_node("Progress")
	_check(nen.progress == store.data and nen.progress.sandbox, "free training (sandbox) progress")
	var range_script: GDScript = load("res://scripts/hatsu/range/hatsu_range.gd")
	var hr = range_script.call(&"ensure", self)
	await process_frame
	_check(hr != null and hr.panel != null and hr.readout != null, "the range lives under the root with its panel and readout")

	# The player's own sealed ability, and a type of their own.
	nen.set_nen_type(NenType.Type.ENHANCER)
	nen.type_known = false
	var own := HatsuDesign.composed("Haru's Knuckle", [P.make_move("Knit", &"strike", [&"impact", &"heal"])])
	own.sealed_at = 1
	nen.apply_design(own, true)
	nen.progress.set_move_mastery(own.moves[0], 0.62)
	await _frames(2)
	var saved_dict: Dictionary = nen.progress.hatsu_design.duplicate(true)
	var saved_mastery: Dictionary = nen.progress.hatsu_mastery.duplicate(true)
	var own_object = nen.design

	# --- Gating
	nen.progress.sandbox = false
	_check(not hr.available() and hr.refusal() != "" and not hr.begin(), "outside free training the range refuses to open")
	hr.panel.open()
	await process_frame
	_check(hr.panel.is_open(), "(the panel itself only opens when asked)")
	hr.panel.close()
	await process_frame
	nen.progress.sandbox = true
	_check(hr.available(), "in free training it opens")
	_check(not paused, "closing the panel unpauses the game")

	# --- A preset on
	hr.refresh_entries()
	_check(int(hr.entries[0].kind) == HatsuRangeCatalog.Kind.MINE, "My Hatsu is listed")
	var lamp := HatsuRangeCatalog.index_of_preset(hr.entries, &"lamplighter")
	hr.apply_entry(lamp)
	await _frames(3)
	_check(hr.active and nen.design != null and nen.design.ability_name == "Lamplighter", "applying a preset wears it at once")
	_check(nen.nen_type == NenType.Type.EMITTER and nen.type_known, "the type follows the design and is revealed")
	_check(nen.progress.hatsu_design == saved_dict, "the saved design is untouched")
	_check(hr.grounds != null and is_instance_valid(hr.grounds) and hr.grounds.targets().size() == 3, "the range is laid out with its three targets")
	_check(hr.grounds.wall != null and hr.grounds.props.size() >= 5, "a wall and loose props (crates, staves, stones)")

	# --- Mastery override
	var h = nen.hatsu
	_check(h != null and h.has_method(&"mastery_of"), "the composed Hatsu is in hand")
	_check(is_equal_approx(h.mastery_of(0), P.MASTERY_BASE), "mastery 'yours': a preset in free training plays as written")
	hr.set_mastery_stop(1)
	_check(is_equal_approx(h.mastery_of(0), 0.0), "the slider at novice: every move at mastery 0")
	hr.set_mastery_stop(5)
	_check(is_equal_approx(h.mastery_of(0), 1.0), "the slider at mastered: every move at mastery 1")
	_check(nen.progress.hatsu_mastery.get(NenProgress.move_key(nen.design.moves[0]), -1.0) != 1.0,
		"the override is never written into the saved mastery")

	# --- Keep my type
	hr.set_keep_type(true)
	await _frames(2)
	_check(nen.nen_type == NenType.Type.ENHANCER and nen.design.ability_name == "Lamplighter", "keep my type: the design stays, the type is mine")
	_check(is_equal_approx(nen.hatsu.mastery_of(0), 1.0), "the override follows the design onto a re-worn copy")
	hr.set_keep_type(false)
	await _frames(1)
	_check(nen.nen_type == NenType.Type.EMITTER, "and back to following the design")

	# --- Stepping
	var at: int = hr.entry_index
	hr.step(1)
	await _frames(2)
	_check(hr.entry_index == at + 1 and nen.design.ability_name == String(hr.entries[at + 1].name) or int(hr.entries[at + 1].kind) == HatsuRangeCatalog.Kind.RANDOM,
		"] steps to the next design")
	hr.step(-1)
	await _frames(2)
	_check(hr.entry_index == at and nen.design.ability_name == "Lamplighter", "[ steps back")

	# --- A real cast is counted
	hr.reset_stats()
	hr.set_mastery_stop(0)
	nen.aura.set_mode(AuraState.Mode.TEN)
	await _frames(2)
	h = nen.hatsu
	nen.hatsu_cast(0)
	nen.hatsu_cast_release(0)
	await _frames(3)
	_check(int(hr.stats.totals.casts) == 1 and HatsuRangeStats.ap_of(hr.stats.casts[0]) > 0.0,
		"a cast is counted with the AP it took (%.1f)" % (HatsuRangeStats.ap_of(hr.stats.casts[0]) if not hr.stats.casts.is_empty() else -1.0))
	_check(hr.stats.casts[0].name == HatsuParts.move_name(nen.design.moves[0]) and hr.stats.casts[0].trigger == "On Press",
		"with its move and trigger [%s / %s]" % [hr.stats.casts[0].name, hr.stats.casts[0].trigger])
	_check(is_equal_approx(nen.aura.reserve, nen.aura.stats.reserve_max), "endless aura refills the reserve")

	# --- A contact on the dummy: damage, a held effect, its real length
	var dummy = hr.grounds.dummy
	await _frames(2)
	var contact := HatsuContact.new()
	contact.target = dummy
	contact.caster = player
	contact.point = dummy.global_position + Vector3.UP * 1.15
	contact.direction = (dummy.global_position - player.global_position).normalized()
	contact.move = P.make_move("Test", &"shot", [&"impact", &"bind"])
	h._on_contact(contact, 0)
	var lc: Dictionary = hr.stats.last_contact
	_check(not lc.is_empty() and lc.target == "dummy" and float(lc.damage) > 0.0, "a contact reads the damage the dummy took (%.1f)" % float(lc.get("damage", -1.0)))
	var bind_entry := {}
	for e: Dictionary in lc.get("effects", []):
		if e.id == &"bind":
			bind_entry = e
	_check(not bind_entry.is_empty() and int(bind_entry.level) == P.DEFAULT_LEVEL and float(bind_entry.end) < 0.0, "a lasting effect is listed with its level, still holding")
	_check(float(lc.knockback) < 0.0, "a bolted dummy reports no knockback distance")
	NenEffects.find(dummy).clear(&"bind")
	await _frames(1)
	_check(float(bind_entry.end) >= 0.0 and HatsuRangeStats.held(bind_entry, 99.0) >= 0.0, "when it lets go, how long it held is kept")

	# --- Strikes are fists, not Hatsu
	var before := float(hr.stats.totals.damage)
	var fist := Strike.new()
	fist.attacker = player
	fist.base_damage = 6.0
	fist.direction = contact.direction
	fist.point = contact.point
	dummy.take_strike(fist)
	player.combat.struck.emit(dummy, dummy.last_result)
	await _frames(2)
	_check(is_equal_approx(float(hr.stats.totals.damage), before), "a fist on a target isn't counted as Hatsu damage")

	# --- The strafer: runs, stops when bound, slides off its line when shoved
	var strafer = hr.grounds.strafer
	var t0: float = strafer.track_t()
	await _frames(40)
	_check(absf(strafer.track_t() - t0) > 0.05, "the moving target runs its track (%.2f -> %.2f)" % [t0, strafer.track_t()])
	NenEffects.of(strafer).apply(&"bind", 1.0, 2.0, player)
	await _frames(20)
	var t1: float = strafer.track_t()
	await _frames(20)
	_check(absf(strafer.track_t() - t1) < 0.01, "bound, it stops dead")
	NenEffects.find(strafer).clear(&"bind")
	var shove := HatsuContact.new()
	shove.target = strafer
	shove.caster = player
	shove.point = strafer.global_position + Vector3.UP * 1.1
	shove.direction = Vector3(1, 0, 0)
	shove.move = P.make_move("Shove", &"shot", [&"knockback"])
	h._on_contact(shove, 0)
	await _frames(15)
	_check(float(hr.stats.last_contact.knockback) > 0.1, "a knockback slides it off its line, and the distance is read (%.2f m)" % float(hr.stats.last_contact.knockback))
	await _frames(150)
	_check(strafer.knockback_offset() < 0.15, "and it settles back onto the rails (%.2f m)" % strafer.knockback_offset())

	# --- The guard: blocks from the front, wears, breaks
	var guard = hr.grounds.guard
	await _frames(40) # It turns to face the player.
	var to_guard: Vector3 = (guard.global_position - player.global_position)
	to_guard.y = 0.0
	var outcomes := []
	for i in 40:
		var blow := Strike.new()
		blow.attacker = player
		blow.base_damage = 8.0
		blow.guard_wear = 0.3
		blow.direction = to_guard.normalized()
		blow.point = guard.global_position + Vector3.UP * 1.2
		var result: DamageModel.Result = guard.take_strike(blow)
		outcomes.append(result.outcome)
		if result.outcome == GuardState.Outcome.BREAK:
			break
	_check(outcomes[0] == GuardState.Outcome.BLOCK and outcomes.has(GuardState.Outcome.BREAK),
		"the guard blocks blows from the front, wears, and breaks (%d blows)" % outcomes.size())
	var behind := Strike.new()
	behind.attacker = player
	behind.base_damage = 8.0
	behind.direction = -to_guard.normalized()
	behind.point = guard.global_position + Vector3.UP * 1.2
	await _frames(int(GuardState.BROKEN_TIME * 60.0) + 30)
	_check(guard.take_strike(behind).outcome == GuardState.Outcome.HIT, "a blow from behind goes round the raised guard")

	# --- The saved design is guarded against a vow's penalty
	nen.progress.hatsu_design = {}
	await _frames(2)
	_check(nen.progress.hatsu_design == saved_dict, "a range design saving itself (a broken vow) is put back")

	# --- The panel
	hr.panel.open()
	await process_frame
	_check(paused and hr.panel.is_open() and hr.panel._items.size() >= hr.entries.size() + 7, "the panel pauses and lists every design, switches and actions")
	var lantern := HatsuRangeCatalog.index_of_preset(hr.entries, &"lantern_volley")
	for i in hr.panel._items.size():
		if hr.panel._items[i].kind == &"entry" and int(hr.panel._items[i].index) == lantern:
			hr.panel._activate(i)
	_check(nen.design.ability_name == "Lantern Volley" and hr.panel.is_open(), "Enter on a design wears it and keeps the panel open")
	hr.panel.close()
	await _frames(2)
	_check(not paused, "closed, the game runs again")

	# --- Closing the range puts everything back
	nen.progress.set_move_mastery(nen.design.moves[0], 0.7) # A key only a preset brought in.
	hr.set_mastery_stop(2)
	var preset_key := NenProgress.move_key(nen.design.moves[0])
	hr.end()
	for i in 6:
		await physics_frame
	_check(not hr.active and nen.design == own_object, "closing the range gives back the design worn before")
	_check(nen.progress.hatsu_design == saved_dict, "the saved design is as it was")
	_check(nen.nen_type == NenType.Type.ENHANCER and not nen.type_known, "the type and whether it was known are as they were")
	var overrides_clear := true
	for child in player.get_children():
		if &"mastery_override" in child:
			overrides_clear = overrides_clear and float(child.get(&"mastery_override")) < 0.0
	_check(overrides_clear and is_equal_approx(nen.hatsu.mastery_of(0), 0.62), "the mastery override is gone; one's own mastery reads again")
	_check(not nen.progress.hatsu_mastery.has(preset_key) and nen.progress.hatsu_mastery.get(NenProgress.move_key(own.moves[0]), 0.0) == saved_mastery.get(NenProgress.move_key(own.moves[0])),
		"mastery keys only a preset brought in are dropped; one's own stay")
	_check(hr.grounds == null and world.get_node_or_null(^"HatsuRangeGrounds") == null, "the range's targets and props are freed")

	# --- Leaving free training ends a session
	hr.apply_entry(lamp)
	await _frames(2)
	_check(hr.active, "a new session")
	store.call(&"start_free_training")
	await _frames(4)
	_check(not hr.active and nen.nen_type == NenType.Type.ENHANCER, "a new start (Progress replaced) closes the range and gives the type back")
	_check(world.get_node_or_null(^"HatsuRangeGrounds") == null, "and frees the range")
	hr.queue_free()
	world.queue_free()
	await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
