extends RefCounted
## The composed-Hatsu builder end to end, with simulated input, screenshots of
## every step at 1600×900 and 1280×720: an Emitter opens it from the journal,
## walks the presets gallery with the keys and starts from Grey Tide, adds a
## third move from the strip, builds it in the pickers (carrier, effect,
## depth, property with its swatches), makes it clash (a trigger the carrier
## can't take, a mine that would mend) and reads the problems, fixes them,
## tunes it, tries the draft on the dojo mat (uses it, switches moves, comes
## back to the scroll with the old design restored), swears a vow, types a
## name and holds the seal through the ceremony, then reviews it.

const SMALL := Vector2i(1280, 720)

var t
var player: Player
var builder: HatsuBuilder
var _big := Vector2i(1600, 900)


func run(t_) -> void:
	t = t_
	player = t.player
	var nen := player.nen
	_big = player.get_window().size
	nen.set_nen_type(NenType.Type.EMITTER)
	nen.reveal_type()
	nen.apply_design(null)
	await t.wait(0.5)
	var journal: Journal = player.get_tree().root.get_node("NenJournal")
	journal.open()
	await t.wait(1.0)
	await _event("hatsu")
	await t.wait(0.3)
	builder = player.get_tree().root.get_node_or_null(^"HatsuBuilder") as HatsuBuilder
	_check("the journal opens the builder", builder != null and builder.is_open(), "")
	if builder == null:
		return
	_check("a new design begins at the gallery", builder._step == HatsuBuilder.Step.BEGIN, "step %d" % builder._step)
	await t.wait(0.9)
	await _shots("c01_gallery")
	# Walk the cards with the keys to Grey Tide.
	var target := -1
	for i in builder._card_count():
		if builder._card_entry(i).get("id", &"") == &"grey_tide":
			target = i
	_check("Grey Tide is in the gallery", target >= 0, "")
	var guard := 0
	while builder._card != target and guard < 20:
		guard += 1
		var col := builder._card % HatsuBuilder.GALLERY_COLS
		var want_col := target % HatsuBuilder.GALLERY_COLS
		if builder._card / HatsuBuilder.GALLERY_COLS < target / HatsuBuilder.GALLERY_COLS:
			await _tap("ui_down")
		elif col < want_col:
			await _tap("ui_right")
		else:
			await _tap("ui_left")
	await t.wait(0.4)
	await _shots("c02_gallery_grey_tide")
	await _event("ui_accept")
	await t.wait(0.7)
	_check("started from Grey Tide", builder.preset_used == &"grey_tide" and builder._step == HatsuBuilder.Step.MOVES
		and builder.draft().moves.size() == 2, "%s %d" % [builder.preset_used, builder._step])
	await _shots("c03_moves_preset")
	# The second move, with Q/E.
	await _event("en")
	await t.wait(0.5)
	_check("E switches to the next move", builder._move_i == 1, str(builder._move_i))
	await t.shot("c04_moves_second")
	# Up to the strip, right to "add a move", accept.
	while builder._zone != HatsuBuilder.Zone.STRIP:
		await _tap("ui_up")
	while builder._strip_items()[builder._strip].kind != &"add":
		await _tap("ui_right")
	await t.wait(0.3)
	await t.shot("c05_strip_add")
	await _event("ui_accept")
	await t.wait(0.6)
	_check("a third move, its carrier picker open", builder.draft().moves.size() == 3 and builder._move_i == 2
		and builder._zone == HatsuBuilder.Zone.PICK and builder._slot_kind() == &"carrier", "")
	await _shots("c06_carrier_picker")
	# Specialization is sealed to an Emitter: refused, and said why.
	await _pick(&"foresight")
	await t.wait(0.2)
	_check("a Specialist carrier is refused", HatsuParts.carrier_of(builder.draft().moves[2]) == &"" and builder._note_left > 0.0, builder._note)
	await t.shot("c07_specialist_refused")
	# A mine, by mouse.
	await _click_option(&"mine")
	await t.wait(0.5)
	_check("mine chosen, on to its effect", HatsuParts.carrier_of(builder.draft().moves[2]) == &"mine" and builder._slot_kind() == &"effect", "")
	await _shots("c08_effect_picker")
	# Mending on a mine: allowed to choose, marked, and said why.
	await _click_option(&"heal")
	await t.wait(0.5)
	var problems := builder._move_problems()
	_check("a mending mine is a problem, shown", not problems.is_empty() and HatsuParts.has_effect(builder.draft().moves[2], &"heal"), str(problems))
	await _shots("c09_problem_shown")
	# Fix it: the effect row's picker, Repulsion instead.
	await _event("ui_accept")
	await t.wait(0.3)
	await _pick(&"knockback")
	await t.wait(0.4)
	# Deeper with the keys.
	await _tap("ui_right")
	await t.wait(0.3)
	_check("Repulsion at Deep", HatsuDraft.effect_at(builder.draft().moves[2], 0) == &"knockback" and HatsuDraft.level_of(builder.draft().moves[2], 0) == 2,
		str(builder.draft().moves[2].effects))
	# A trigger the mine can't take.
	await _to_slot(&"trigger")
	await _event("ui_accept")
	await t.wait(0.3)
	await t.shot("c10_trigger_picker")
	await _pick(&"after_strike")
	await t.wait(0.4)
	_check("a trigger the carrier can't take is shown as a problem", not builder._move_problems().is_empty(), str(builder._move_problems()))
	await t.shot("c11_trigger_problem")
	await _event("ui_accept")
	await t.wait(0.2)
	await _pick(&"proximity")
	await t.wait(0.4)
	_check("fixed: lying in wait", builder._move_problems().is_empty(), str(builder._move_problems()))
	# The property, with its living swatches.
	await _to_slot(&"property")
	await _event("ui_accept")
	await t.wait(0.6)
	await _shots("c12_property_swatches")
	await _pick(&"electric")
	await t.wait(0.3)
	# Rename the move.
	await _to_slot(&"name")
	await _event("ui_accept")
	await t.wait(0.2)
	await _type("Spark Bed")
	await _key(KEY_ENTER)
	await t.wait(0.3)
	_check("the move renamed", String(builder.draft().moves[2].name) == "Spark Bed", String(builder.draft().moves[2].name))
	# Tuning.
	await _to_slot(&"tuning")
	await _event("ui_accept")
	await t.wait(0.3)
	await _hold("ui_right", 0.7)
	await _tap("ui_down")
	await t.wait(0.3)
	await _shots("c13_tuning")
	await _event("ui_cancel")
	await t.wait(0.3)
	t.log_line("draft: %s capacity %.1f" % [builder.draft().to_dict(), builder.draft().capacity_used(NenType.Type.EMITTER)])
	# Three moves this far from home overfill the mind: the vessel boils over.
	_check("three moves overfill an Emitter's mind", builder._panel.is_over(), "%.1f" % builder._panel.capacity_used)
	await t.wait(0.3)
	await _shots("c13b_over_capacity")
	# Pull back: plain aura, a Light shove, nothing tuned up; the Lamplighter on press.
	await _to_slot(&"property")
	await _event("ui_accept")
	await t.wait(0.2)
	await _pick(&"plain")
	await _to_slot(&"effect")
	await _tap("ui_left")
	await _tap("ui_left")
	for i in builder._tunables().size():
		builder._set_tunable(i, 0.0)
	await _event("ko")
	await t.wait(0.2)
	_check("Q goes back a move", builder._move_i == 1, str(builder._move_i))
	await _to_slot(&"trigger")
	await _event("ui_accept")
	await t.wait(0.2)
	await _pick(&"press")
	await _event("en")
	await t.wait(0.6)
	_check("back within the brim", not builder._panel.is_over(), "%.1f" % builder._panel.capacity_used)
	await t.shot("c13c_within")
	# --- Try it on the mat -------------------------------------------------------
	await _event("ten_toggle")
	await t.wait(1.0)
	_check("trying: the builder hidden, the draft held", builder.is_trying() and not builder.is_open() and nen.design != null
		and nen.design.moves.size() == 3 and not player.get_tree().paused, "trying %s" % builder.is_trying())
	_check("on the dojo mat", player.global_position.distance_to(HatsuBuilder.TRY_SPOT) < 0.6, str(player.global_position))
	await _shots("c14_try_on_mat")
	Input.action_press("hatsu")
	await t.wait(0.15)
	Input.action_release("hatsu")
	await t.wait(0.9)
	await t.shot("c15_try_used")
	await _press("hatsu_select_2")
	await t.wait(0.4)
	_check("2 casts the second move while trying", nen.hatsu.get(&"move_index") == 1, str(nen.hatsu.get(&"move_index")))
	await t.shot("c16_try_second_move")
	await _event("journal")
	await t.wait(1.0)
	_check("back at the scroll, the old design restored", builder.is_open() and not builder.is_trying() and nen.design == null
		and builder._step == HatsuBuilder.Step.MOVES and builder.draft().moves.size() == 3, "")
	_check("nothing of the draft saved", Progress.data.hatsu_design.is_empty() or not Progress.data.hatsu_design.has("moves"), str(Progress.data.hatsu_design))
	await t.shot("c17_back_from_try")
	# --- Limits and vows ---------------------------------------------------------
	await _to_slot(&"continue")
	await _event("ui_accept")
	await t.wait(0.5)
	_check("limits and vows", builder._step == HatsuBuilder.Step.BINDS, str(builder._step))
	var catalog := HatsuConditions.catalog()
	var vow_index := -1
	for i in catalog.size():
		if catalog[i].kind == HatsuConditions.Kind.VOW and builder._condition_clash(catalog[i].id, 1).is_empty():
			vow_index = i
			break
	while builder._bind_cursor < vow_index:
		await _tap("ui_down")
	await _event("ui_accept")
	await _tap("ui_right")
	await t.wait(0.4)
	_check("a vow sworn", builder.draft().condition_level(catalog[vow_index].id) == 1, str(builder.draft().conditions))
	await _shots("c18_vow")
	builder._bind_cursor = catalog.size()
	await _event("ui_accept")
	await t.wait(0.5)
	# --- Name ------------------------------------------------------------------
	_check("name step", builder._step == HatsuBuilder.Step.NAME, str(builder._step))
	await t.wait(0.2)
	await _key(KEY_A, 0, true)
	for i in 12:
		await _key(KEY_BACKSPACE)
	await _type("Lantern Fog")
	await t.wait(0.3)
	await _shots("c19_name")
	await _key(KEY_ENTER)
	await t.wait(0.6)
	await _shots("c20_seal_summary")
	_check("nothing keeps it from sealing", builder._problems().is_empty(), str(builder._problems()))
	await _event("ui_accept")
	Input.action_press("ui_accept")
	await t.wait(0.6)
	await t.shot("c21_seal_holding")
	await t.wait_until(func() -> bool: return builder._ceremony, 3.0)
	Input.action_release("ui_accept")
	var scroll := builder._scroll
	await t.wait_until(func() -> bool: return scroll._time >= scroll._brush_end() + 1.3, 8.0)
	await t.shot("c22_name_brushed")
	await t.wait_until(func() -> bool: return not builder.is_open(), 10.0)
	await t.wait(0.4)
	_check("sealed: three moves, the name, the vow", nen.design != null and nen.design.is_sealed() and nen.design.moves.size() == 3
		and nen.design.ability_name == "Lantern Fog" and not nen.design.conditions.is_empty(), str(nen.design.to_dict() if nen.design else {}))
	await t.shot("c23_journal_after")
	await _event("hatsu")
	await t.wait(1.0)
	_check("review", builder.is_open() and builder.mode == HatsuBuilder.Mode.REVIEW, "")
	await _shots("c24_review")
	await _event("ui_cancel")
	await t.wait(0.4)
	journal.close()
	await t.wait(0.5)
	_check("game unpaused", not player.get_tree().paused, "")
	nen.apply_design(null)


func _check(label: String, ok: bool, detail: String) -> void:
	t.log_line("%s %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[hatsu_builder_compose] check failed: " + label)


## A screenshot at the usual size and another at 1280×720.
func _shots(label: String) -> void:
	await t.shot(label)
	var window := player.get_window()
	window.size = SMALL
	await t.wait(0.5)
	await t.shot(label + "_720")
	window.size = _big
	await t.wait(0.4)


## Walks the cursor down the move's parts to the first row of `kind`.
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


## Walks the picker cursor to option `id` with the arrow keys and takes it.
func _pick(id: StringName) -> void:
	var options := builder._options()
	var target := -1
	for i in options.size():
		if options[i].id == id:
			target = i
	if target < 0:
		_check("option %s offered" % id, false, "")
		return
	var guard := 0
	while builder._pick != target and guard < 30:
		guard += 1
		var from: Rect2 = options[builder._pick].rect
		var to: Rect2 = options[target].rect
		var d := to.get_center() - from.get_center()
		if absf(d.y) > 4.0:
			await _tap("ui_down" if d.y > 0.0 else "ui_up")
		else:
			await _tap("ui_right" if d.x > 0.0 else "ui_left")
		if builder._zone != HatsuBuilder.Zone.PICK:
			builder._zone = HatsuBuilder.Zone.PICK
	await t.wait(0.25)
	await _event("ui_accept")


## Clicks option `id` with the mouse.
func _click_option(id: StringName) -> void:
	for o: Dictionary in builder._options():
		if o.id == id:
			var at := _screen((o.rect as Rect2).get_center())
			_motion(at)
			await player.get_tree().process_frame
			await t.wait(0.2)
			_mouse_button(at, true)
			await player.get_tree().process_frame
			_mouse_button(at, false)
			await player.get_tree().process_frame
			return
	_check("option %s offered" % id, false, "")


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


func _press(action: String) -> void:
	Input.action_press(action)
	for i in 3:
		await player.get_tree().physics_frame
	Input.action_release(action)
	await player.get_tree().process_frame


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


func _key(code: Key, unicode := 0, ctrl := false) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.unicode = unicode
		key.pressed = pressed
		key.ctrl_pressed = ctrl
		key.meta_pressed = ctrl
		Input.parse_input_event(key)
		await player.get_tree().process_frame


func _type(text: String) -> void:
	for c in text:
		var code := OS.find_keycode_from_string(c.to_upper()) if c != " " else KEY_SPACE
		await _key(code, c.unicode_at(0))


func _motion(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)


func _mouse_button(at: Vector2, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = at
	click.global_position = at
	click.pressed = pressed
	Input.parse_input_event(click)


func _screen(sheet_point: Vector2) -> Vector2:
	return builder._desk.position + sheet_point * builder._desk.scale
