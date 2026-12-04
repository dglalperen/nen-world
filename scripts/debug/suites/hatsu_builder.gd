extends RefCounted
## The Hatsu builder driven with simulated keys and mouse, from a blank
## sheet: the journal's Hatsu entry opens it, a Conjurer takes the blank card,
## is refused Specialization in the carrier picker, takes Seeker Orb (far
## side of the hexagon) with a click, an effect with the keys, deepens it by
## clicking its pips, drags a tunable, adds a second move and lets it go
## again, takes a condition and swears a vow, types a name, holds the seal
## through the ceremony, and reviews the sealed ability. Then a classic
## single-form design saved before abilities were composed is loaded,
## reviewed as it was, and opened for a free rewrite as a one-move draft.
## Screenshots at every step.

var t
var player: Player
var builder: HatsuBuilder


func run(t_) -> void:
	t = t_
	player = t.player
	var nen := player.nen
	nen.set_nen_type(NenType.Type.CONJURER)
	nen.reveal_type()
	nen.apply_design(null)
	await t.wait(0.5)
	var journal: Journal = player.get_tree().root.get_node("NenJournal")
	journal.open()
	await t.wait(1.2)
	await t.shot("hb01_journal_hatsu_entry")
	await _event("hatsu")
	await t.wait(0.2)
	builder = player.get_tree().root.get_node_or_null(^"HatsuBuilder") as HatsuBuilder
	_check("the journal opens the builder", builder != null and builder.is_open(), "")
	if builder == null:
		return
	await t.wait(0.9)
	await t.shot("hb02_gallery")
	_check("the blank sheet is the first card", builder._card == 0 and builder._card_entry(0).is_empty(), str(builder._card))
	# Right and back: the cursor moves over the cards.
	await _tap("ui_right")
	await t.wait(0.3)
	await t.shot("hb03_gallery_card")
	await _tap("ui_left")
	await _event("ui_accept")
	await t.wait(0.6)
	_check("a blank sheet opens on the carrier picker", builder._step == HatsuBuilder.Step.MOVES and builder._zone == HatsuBuilder.Zone.PICK
		and builder._slot_kind() == &"carrier", "step %d zone %d" % [builder._step, builder._zone])
	await t.shot("hb04_blank_carrier_picker")
	# Specialization is sealed for a Conjurer.
	await _set_pick(&"rewind")
	await _event("ui_accept")
	await t.wait(0.25)
	await t.shot("hb05_specialization_refused")
	_check("specialization refused", HatsuParts.carrier_of(builder.draft().moves[0]) == &"", builder._note)
	# Seeker Orb, with a click.
	await _click_option(&"seeker")
	await t.wait(0.5)
	_check("seeker chosen, on to its effect", HatsuParts.carrier_of(builder.draft().moves[0]) == &"seeker"
		and builder._slot_kind() == &"effect", "")
	_check("the ability is Emission now", builder.draft().category == NenType.Type.EMITTER, str(builder.draft().category))
	await t.shot("hb06_effect_picker")
	# Binding, with the keys: walk the grid to it.
	await _walk_to(&"bind")
	await _event("ui_accept")
	await t.wait(0.4)
	_check("binding taken", HatsuDraft.effect_at(builder.draft().moves[0], 0) == &"bind", str(builder.draft().moves[0].effects))
	# Deep, by clicking its third pip.
	await _click_hit("level", builder._slot_index_of(&"effect", 0), 2)
	await t.wait(0.3)
	_check("Deep by the pips", HatsuDraft.level_of(builder.draft().moves[0], 0) == 2, "")
	await t.shot("hb07_effect_deep")
	# Tuning: drag the first tunable.
	await _to_slot(&"tuning")
	await _event("ui_accept")
	await t.wait(0.3)
	var track := builder._tune_track(0)
	await _drag(track.position + Vector2(track.size.x * 0.5, 6), track.position + Vector2(track.size.x * 0.95, 6))
	await t.wait(0.4)
	var tunables := builder._tunables()
	_check("a tunable dragged up", float(tunables[0].value) >= 0.85, "%.2f" % float(tunables[0].value))
	await t.shot("hb08_tuning_dragged")
	await _event("ui_cancel")
	# A second move from the strip, then let it go again.
	builder._zone = HatsuBuilder.Zone.STRIP
	builder._strip = 1
	await _event("ui_accept")
	await t.wait(0.5)
	_check("a second move", builder.draft().moves.size() == 2 and builder._move_i == 1, "")
	await _walk_to(&"slab")
	await _event("ui_accept")
	await t.wait(0.3)
	await _walk_to(&"impact")
	await _event("ui_accept")
	await t.wait(0.5)
	await t.shot("hb09_second_move")
	await _to_slot(&"remove")
	await _event("ui_accept")
	await t.wait(0.2)
	await t.shot("hb10_let_go_asked")
	_check("letting go asks twice", builder.draft().moves.size() == 2, "")
	await _event("ui_accept")
	await t.wait(0.4)
	_check("the move let go", builder.draft().moves.size() == 1 and builder._move_i == 0, "")
	t.log_line("draft: %s capacity %.1f" % [builder.draft().to_dict(), builder.draft().capacity_used(nen.nen_type)])
	await _to_slot(&"continue")
	await _event("ui_accept")
	await t.wait(0.6)
	await t.shot("hb11_binds")
	# A condition, made stricter, and the Oath of Ground at its heaviest.
	await _event("ui_accept")
	await _tap("ui_right")
	await t.wait(0.3)
	var catalog := HatsuConditions.catalog()
	var vow_index := -1
	for i in catalog.size():
		if catalog[i].id == &"vow_unmoving":
			vow_index = i
	while builder._bind_cursor < vow_index:
		await _tap("ui_down")
	await _event("ui_accept")
	await _tap("ui_right")
	await _tap("ui_right")
	await t.wait(0.5)
	await t.shot("hb12_vow_sworn")
	_check("vow sworn at its heaviest", builder.draft().condition_level(&"vow_unmoving") == 2, str(builder.draft().conditions))
	while builder._bind_cursor != 0:
		await _tap("ui_up")
	await _tap("ui_up")
	await _event("ui_accept")
	await t.wait(0.5)
	await t.shot("hb13_name_empty")
	await _type("Kite of Ash")
	await t.wait(0.4)
	_check("name typed", builder.draft().ability_name == "Kite of Ash", builder.draft().ability_name)
	await _key(KEY_ENTER)
	await t.wait(0.6)
	await t.shot("hb14_seal_summary")
	await _event("ui_accept")
	Input.action_press("ui_accept")
	await t.wait(0.55)
	await t.shot("hb15_seal_holding")
	await t.wait_until(func() -> bool: return builder._ceremony, 3.0)
	Input.action_release("ui_accept")
	var scroll := builder._scroll
	await t.wait(1.4)
	await t.shot("hb16_name_brushing")
	await t.wait_until(func() -> bool: return scroll._time >= scroll.roll_start() + HatsuSealScroll.ROLL_TIME * 0.55, 8.0)
	await t.shot("hb17_rolling_up")
	await t.wait_until(func() -> bool: return scroll._time >= scroll.stamped_at() + 0.12, 8.0)
	await t.shot("hb18_stamped_pulse")
	await t.wait_until(func() -> bool: return not builder.is_open(), 8.0)
	await t.wait(0.4)
	_check("sealed and applied", nen.design != null and nen.design.is_sealed() and nen.design.ability_name == "Kite of Ash"
		and nen.design.is_composed(), str(nen.design.to_dict() if nen.design else {}))
	_check("named", builder.named, "")
	await t.shot("hb19_back_in_journal")
	await _event("hatsu")
	await t.wait(1.0)
	await t.shot("hb20_review")
	_check("review mode", builder.mode == HatsuBuilder.Mode.REVIEW, str(builder.mode))
	await _event("ui_cancel")
	await t.wait(0.4)
	# --- A classic design saved before composition ------------------------------
	var classic := HatsuDesign.from_dict({"name": "Old Lantern", "category": NenType.Type.CONJURER, "form": "pillar",
		"params": {"force": 0.8, "height": 0.3}, "conditions": [{"id": "stillness", "level": 0}], "sealed_at": 1700000000})
	nen.apply_design(classic)
	await t.wait(0.3)
	await t.shot("hb21_journal_classic")
	await _event("hatsu")
	await t.wait(1.0)
	_check("a classic design reviews as it was", builder.is_open() and builder.mode == HatsuBuilder.Mode.REVIEW
		and not builder.draft().is_composed() and builder.draft().form == &"pillar", "")
	await t.shot("hb22_review_classic")
	var window := player.get_window()
	var saved := window.size
	window.size = Vector2i(1280, 720)
	await t.wait(0.6)
	await t.shot("hb23_review_classic_1280x720")
	window.size = saved
	await t.wait(0.4)
	await _event("ui_accept")
	await t.wait(0.6)
	_check("rewritten freely as a one-move draft", builder.mode == HatsuBuilder.Mode.REWRITE and builder.draft().is_composed()
		and HatsuParts.carrier_of(builder.draft().moves[0]) == &"pillar" and builder._step == HatsuBuilder.Step.MOVES, "")
	await t.shot("hb24_classic_rewrite")
	# Walk away from the rewrite: the classic stays.
	await _event("ui_cancel")
	await t.wait(0.2)
	_check("back from the moves to the gallery", builder._step == HatsuBuilder.Step.BEGIN, str(builder._step))
	await _event("ui_cancel")
	await t.wait(0.5)
	_check("the classic design kept", nen.design == classic and not builder.is_open(), "open %s" % builder.is_open())
	_check("review closed back to the journal", journal.is_open(), "")
	journal.close()
	await t.wait(0.6)
	_check("game unpaused", not player.get_tree().paused, "")
	nen.apply_design(null)


func _check(label: String, ok: bool, detail: String) -> void:
	t.log_line("%s %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[hatsu_builder] check failed: " + label)


func _to_slot(kind: StringName) -> void:
	if builder._zone == HatsuBuilder.Zone.PICK:
		await _event("ui_cancel")
	if builder._zone == HatsuBuilder.Zone.STRIP:
		await _tap("ui_down")
	var want := builder._slot_index_of(kind)
	var guard := 0
	while builder._slot != want and guard < 20:
		guard += 1
		await _tap("ui_down" if builder._slot < want else "ui_up")
	await t.wait(0.15)


## Puts the picker cursor on `id` (as hovering would).
func _set_pick(id: StringName) -> void:
	var options := builder._options()
	for i in options.size():
		if options[i].id == id:
			builder._zone = HatsuBuilder.Zone.PICK
			builder._pick = i
	await t.wait(0.2)


## Walks the picker cursor to `id` with the arrow keys.
func _walk_to(id: StringName) -> void:
	var options := builder._options()
	var target := -1
	for i in options.size():
		if options[i].id == id:
			target = i
	var guard := 0
	while target >= 0 and builder._pick != target and guard < 30:
		guard += 1
		var d: Vector2 = (options[target].rect as Rect2).get_center() - (options[builder._pick].rect as Rect2).get_center()
		if absf(d.y) > 4.0:
			await _tap("ui_down" if d.y > 0.0 else "ui_up")
		else:
			await _tap("ui_right" if d.x > 0.0 else "ui_left")
		builder._zone = HatsuBuilder.Zone.PICK
	await t.wait(0.2)


func _click_option(id: StringName) -> void:
	for o: Dictionary in builder._options():
		if o.id == id:
			await _click(_screen((o.rect as Rect2).get_center()))
			return
	_check("option %s offered" % id, false, "")


## Clicks the hit area of `kind` with these indices.
func _click_hit(kind: String, index: int, extra: int) -> void:
	for hit: Array in builder._hits:
		if hit[1] == kind and hit[2] == index and hit[3] == extra:
			await _click(_screen((hit[0] as Rect2).get_center()))
			return
	_check("hit %s %d %d drawn" % [kind, index, extra], false, "")


func _click(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)
	await player.get_tree().process_frame
	_mouse_button(at, true)
	await player.get_tree().process_frame
	_mouse_button(at, false)
	await player.get_tree().process_frame


## A pressed-and-released action event (what a key or button sends).
func _event(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	await player.get_tree().process_frame
	await player.get_tree().process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await player.get_tree().process_frame


## A direction tapped once (the builder polls directions).
func _tap(action: String) -> void:
	Input.action_press(action)
	for i in 3:
		await player.get_tree().process_frame
	Input.action_release(action)
	for i in 2:
		await player.get_tree().process_frame


func _key(code: Key, unicode := 0) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.unicode = unicode
		key.pressed = pressed
		Input.parse_input_event(key)
		await player.get_tree().process_frame


func _type(text: String) -> void:
	for c in text:
		var code := OS.find_keycode_from_string(c.to_upper()) if c != " " else KEY_SPACE
		await _key(code, c.unicode_at(0))


## Drags the mouse across the sheet from `from` to `to` (sheet coordinates).
func _drag(from: Vector2, to: Vector2) -> void:
	var a := _screen(from)
	var b := _screen(to)
	_mouse_button(a, true)
	await player.get_tree().process_frame
	for i in 9:
		var motion := InputEventMouseMotion.new()
		motion.position = a.lerp(b, (i + 1) / 9.0)
		motion.global_position = motion.position
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(motion)
		await player.get_tree().process_frame
	_mouse_button(b, false)
	await player.get_tree().process_frame


func _mouse_button(at: Vector2, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = at
	click.global_position = at
	click.pressed = pressed
	Input.parse_input_event(click)


func _screen(sheet_point: Vector2) -> Vector2:
	return builder._desk.position + sheet_point * builder._desk.scale
