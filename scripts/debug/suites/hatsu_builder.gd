extends RefCounted
## The Hatsu builder, driven end to end with simulated input: the journal's
## Hatsu entry opens it, a Conjurer walks the hexagon (and is refused
## Specialization), takes Seeker Orb from Emission on the far side, shapes it with the keys and
## a mouse drag, over-fills the memory and pulls back, takes a condition and
## swears a vow, types a name, holds the seal through the ceremony, and
## reviews the sealed ability from the journal. Screenshots at every step.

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
	await t.shot("hb02_category_own_type")
	# Round the hexagon to Specialization: sealed for a Conjurer.
	await _tap("ui_right")
	await t.wait(0.5)
	await _event("ui_accept")
	await t.wait(0.25)
	await t.shot("hb03_specialization_refused")
	_check("specialization refused", builder._step == HatsuBuilder.Step.CATEGORY, "step %d" % builder._step)
	# Emission: the far side of the hexagon.
	await _tap("ui_right")
	await _tap("ui_right")
	await t.wait(0.5)
	await t.shot("hb04_category_emission")
	await _event("ui_accept")
	await t.wait(0.6)
	_check("emission chosen", builder._design.category == NenType.Type.EMITTER, "")
	await t.shot("hb05_form_list")
	await _tap("ui_down")
	await t.wait(0.4)
	await t.shot("hb06_form_seeker")
	await _event("ui_accept")
	await t.wait(0.6)
	_check("seeker chosen", builder._design.form == &"seeker", str(builder._design.form))
	await t.shot("hb07_shape")
	# Tracking up with the keys.
	await _hold("ui_right", 0.8)
	await _tap("ui_down")
	# Persistence down with a mouse drag along its track.
	var track: Rect2 = builder._param_track(1)
	await _drag(track.position + Vector2(track.size.x * 0.5, track.size.y * 0.5),
		track.position + Vector2(track.size.x * 0.2, track.size.y * 0.5))
	await t.wait(0.5)
	await t.shot("hb08_shape_tuned")
	t.log_line("shape: %s capacity %.1f" % [builder._design.params, builder._design.capacity_used(nen.nen_type)])
	# Everything pushed to the top: too much to hold.
	await _tap("ui_up")
	for i in 3:
		await _hold("ui_right", 1.6)
		await _tap("ui_down")
	await t.wait(0.4)
	await t.shot("hb09_over_capacity")
	_check("over capacity shows", builder._panel.is_over(), "%.1f" % builder._panel.capacity_used)
	await t.wait(0.15)
	await t.shot("hb09b_over_capacity_shake")
	# Pull back.
	for i in 3:
		await _tap("ui_up")
		await _hold("ui_left", 0.9)
	await t.wait(0.6)
	_check("back within capacity", not builder._panel.is_over(), "%.1f" % builder._panel.capacity_used)
	t.log_line("shape after pulling back: %s capacity %.1f" % [builder._design.params, builder._design.capacity_used(nen.nen_type)])
	await _event("ui_accept")
	await t.wait(0.6)
	await t.shot("hb10_binds")
	# A precondition, made stricter.
	await _event("ui_accept")
	await _tap("ui_right")
	await t.wait(0.4)
	await t.shot("hb11_condition_taken")
	# Down to the Oath of Ground, sworn at the heaviest price.
	var catalog := HatsuConditions.catalog()
	var vow_index := -1
	for i in catalog.size():
		if catalog[i].id == &"vow_unmoving":
			vow_index = i
	while builder._cursor[HatsuBuilder.Step.BINDS] < vow_index:
		await _tap("ui_down")
	await t.wait(0.3)
	await t.shot("hb12_vow_unsworn")
	await _event("ui_accept")
	await _tap("ui_right")
	await _tap("ui_right")
	await t.wait(0.5)
	await t.shot("hb13_vow_sworn")
	_check("vow sworn at its heaviest", builder._design.condition_level(&"vow_unmoving") == 2, str(builder._design.conditions))
	t.log_line("conditions: %s multiplier %.2f" % [builder._design.conditions, builder._design.condition_multiplier()])
	# Continue: up from the first row wraps to it.
	while builder._cursor[HatsuBuilder.Step.BINDS] != 0:
		await _tap("ui_up")
	await _tap("ui_up")
	await _event("ui_accept")
	await t.wait(0.5)
	await t.shot("hb14_name_empty")
	await _type("Kite of Ash")
	await t.wait(0.4)
	await t.shot("hb15_name_typed")
	_check("name typed", builder._design.ability_name == "Kite of Ash", builder._design.ability_name)
	await _key(KEY_ENTER)
	await t.wait(0.6)
	await t.shot("hb16_seal_summary")
	# Hold to seal.
	await _event("ui_accept")
	Input.action_press("ui_accept")
	await t.wait(0.55)
	await t.shot("hb17_seal_holding")
	await t.wait_until(func() -> bool: return builder._ceremony, 3.0)
	Input.action_release("ui_accept")
	var scroll := builder._scroll
	await t.wait(1.4)
	await t.shot("hb18_name_brushing")
	await t.wait_until(func() -> bool: return scroll._time >= scroll._brush_end() + 1.3, 8.0)
	await t.shot("hb19_name_brushed_sealed")
	await t.wait_until(func() -> bool: return scroll._time >= scroll.roll_start() + HatsuSealScroll.ROLL_TIME * 0.55, 8.0)
	await t.shot("hb20_rolling_up")
	await t.wait_until(func() -> bool: return scroll._time >= scroll.stamped_at() + 0.12, 8.0)
	await t.shot("hb21_stamped_pulse")
	await t.wait(0.45)
	await t.shot("hb22_pulse_spreading")
	await t.wait_until(func() -> bool: return not builder.is_open(), 8.0)
	await t.wait(0.4)
	_check("sealed and applied", nen.design != null and nen.design.is_sealed() and nen.design.ability_name == "Kite of Ash",
		str(nen.design.to_dict() if nen.design else {}))
	_check("named", builder.named, "")
	await t.shot("hb23_back_in_journal")
	# Review it from the journal.
	await _event("hatsu")
	await t.wait(1.0)
	await t.shot("hb24_review")
	_check("review mode", builder.mode == HatsuBuilder.Mode.REVIEW, str(builder.mode))
	# A smaller window: the sheet scales down to fit.
	var window := player.get_window()
	var saved := window.size
	window.size = Vector2i(1280, 720)
	await t.wait(0.6)
	await t.shot("hb25_review_1280x720")
	window.size = saved
	await t.wait(0.4)
	await _event("ui_cancel")
	await t.wait(0.5)
	_check("review closed back to the journal", not builder.is_open() and journal.is_open(), "")
	journal.close()
	await t.wait(0.6)
	_check("game unpaused", not player.get_tree().paused, "")
	nen.apply_design(null)


func _check(label: String, ok: bool, detail: String) -> void:
	t.log_line("%s %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[hatsu_builder] check failed: " + label)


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


func _hold(action: String, seconds: float) -> void:
	Input.action_press(action)
	await t.wait(seconds)
	Input.action_release(action)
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
