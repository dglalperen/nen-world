class_name HatsuRangePanel
extends CanvasLayer
## The Hatsu range's panel (F3 in free training): a compact washi sheet in
## the builder's sumi ink (HatsuInk) at the left of the paused game. Every
## preset grouped by type in six blocks, a random design for each type, the
## player's own ability, then the range's switches and actions:
##
##   Type          follows the design (and is revealed) / keep my type
##   Mastery       yours / novice 0% … mastered 100% (range only)
##   Endless aura  the reserve refills so a test isn't cut short
##   Go to the range · Call Tsumugi · Reset stats · Leave the range
##
## Keys: arrows / WASD / d-pad move (left / right adjust the mastery),
## Enter / A apply or press, [ / ] (pad LB / RB) step designs, Backspace
## resets the numbers, F3 / Esc / B close. The mouse hovers and clicks.
## Applying keeps the sheet open, so designs can be compared one after
## another; it fades in and out. Scales like the HUD (Settings.hud_scale),
## shrunk to fit the window.
##
## Beside it, a second sheet reads the design under the cursor (or the one
## worn) as a guide (HatsuGuide, drawn by HatsuGuidePage): how to play it,
## each move's input and trigger, what it needs, what it does, its strength
## and cost, its weaknesses and every rule on it. Moving through the list
## turns its page; the mouse wheel over it, PgUp / PgDn / Home / End and a
## pad's right stick read on. A random design is read once it is worn (it
## is rolled when worn).

const BASE := Vector2(620, 456)
const MARGIN := 24.0
const GRID_TOP := 66.0
const COL_GAP := 8.0
const BLOCK_HEAD := 21.0
const ROW_H := 19.0
const BLOCK_GAP := 9.0
const MINE_Y := 316.0
const OPTIONS_Y := 348.0
const ACTIONS_Y := 386.0
const FOOT_Y := 440.0
## The guide sheet: its width, the gap to the list, its text window inset.
const GUIDE_W := 430.0
const GUIDE_GAP := 12.0
const GUIDE_TOP := 50.0
const GUIDE_FOOT := 30.0
const GUIDE_PAD := 20.0
## Pixels a second the right stick reads at full tilt, and one page key.
const STICK_SPEED := 900.0
const PAGE_STEP := 300.0

var owner_range: HatsuRange
var ink := HatsuInk.new()

var _sheet: Control
var _open := false
var _alpha := 0.0
var _time := 0.0
var _resume_capture := false
## [{kind: StringName, rect: Rect2, index: int}]
var _items: Array[Dictionary] = []
var _cursor := 0
var _flash := 0.0
var _last_view := Vector2.ZERO
var _last_scale := -1.0
var _guide_sheet: Control
var _guide := HatsuGuidePage.new()
## What the guide page reads now: {"key", "guide", "note", "label"}.
var _subject := {}


func _ready() -> void:
	layer = 62
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sheet = Control.new()
	_sheet.name = "RangeSheet"
	_sheet.size = BASE
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.draw.connect(_draw_sheet)
	_sheet.gui_input.connect(_on_sheet_input)
	add_child(_sheet)
	_guide_sheet = Control.new()
	_guide_sheet.name = "GuideSheet"
	_guide_sheet.size = Vector2(GUIDE_W, BASE.y)
	_guide_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_guide_sheet.draw.connect(_draw_guide)
	_guide_sheet.gui_input.connect(_on_guide_input)
	add_child(_guide_sheet)
	_guide.use_fonts(ink)
	visible = false


func is_open() -> bool:
	return _open


func open() -> void:
	if _open or owner_range == null:
		return
	_open = true
	owner_range.refresh_entries()
	_layout()
	_cursor = _default_cursor()
	_resume_capture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	visible = true
	_last_scale = -1.0
	UiSounds.open()


func close() -> void:
	if not _open:
		return
	_open = false
	if not _menu_open():
		get_tree().paused = false
	if _resume_capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	UiSounds.close()


func toggle() -> void:
	if _open:
		close()
	else:
		open()


func _menu_open() -> bool:
	var menu := get_node_or_null(^"/root/SettingsMenu")
	return menu != null and menu.has_method("is_open") and menu.is_open()


## Far from the range the first thing offered is to go there; near it, the
## design in hand (or the first one).
func _default_cursor() -> int:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var far := player == null or player.global_position.distance_to(HatsuRangeGrounds.STAND) > 8.0
	for i in _items.size():
		if far and _items[i].kind == &"go":
			return i
		if not far and _items[i].kind == &"entry" and int(_items[i].index) == owner_range.entry_index:
			return i
	for i in _items.size():
		if _items[i].kind == &"entry":
			return i
	return 0


# --- Layout ------------------------------------------------------------------------------

## Builds the item rects (sheet units) from the range's list.
func _layout() -> void:
	_items.clear()
	var list := owner_range.entries
	var groups := HatsuRangeCatalog.by_type(list)
	var col_w := (BASE.x - 28.0 - COL_GAP * 2.0) / 3.0
	var tallest := 0
	for t: int in NenType.LIST_ORDER:
		tallest = maxi(tallest, (groups.get(t, []) as Array).size())
	var block_h := BLOCK_HEAD + tallest * ROW_H
	for b in NenType.LIST_ORDER.size():
		var t: int = NenType.LIST_ORDER[b]
		var x := 14.0 + (b % 3) * (col_w + COL_GAP)
		var y := GRID_TOP + (b / 3) * (block_h + BLOCK_GAP) + BLOCK_HEAD
		for index: int in groups.get(t, []):
			_items.append({"kind": &"entry", "rect": Rect2(x, y, col_w, ROW_H), "index": index, "type": t})
			y += ROW_H
	for index: int in groups.get(-1, []):
		_items.append({"kind": &"entry", "rect": Rect2(14, MINE_Y, BASE.x - 28.0, 22), "index": index, "type": -1})
	var ox := 14.0
	for spec: Array in [[&"type", 196.0], [&"mastery", 222.0], [&"endless", 160.0]]:
		_items.append({"kind": spec[0], "rect": Rect2(ox, OPTIONS_Y, spec[1], 28), "index": -1})
		ox += float(spec[1]) + 7.0
	var bx := 14.0
	var bw := (BASE.x - 28.0 - 3 * 8.0) / 4.0
	for kind: StringName in [&"go", &"partner", &"reset", &"leave"]:
		_items.append({"kind": kind, "rect": Rect2(bx, ACTIONS_Y, bw, 32), "index": -1})
		bx += bw + 8.0


# --- Input -----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouse:
		return # The sheet's own gui_input.
	if not event.is_pressed():
		if event is InputEventKey or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	var handled := true
	if event.is_action_pressed(&"hatsu_range", false) or event.is_action_pressed(&"ui_cancel", false):
		close()
	elif event.is_action_pressed(&"hatsu_range_prev", false) or _joy(event, JOY_BUTTON_LEFT_SHOULDER):
		_step(-1)
	elif event.is_action_pressed(&"hatsu_range_next", false) or _joy(event, JOY_BUTTON_RIGHT_SHOULDER):
		_step(1)
	elif event.is_action_pressed(&"hatsu_range_reset", false):
		owner_range.reset_stats()
		UiSounds.press()
	elif _page_key(event):
		pass
	elif event.is_action_pressed(&"ui_accept", true) and not event.is_echo():
		_activate(_cursor)
	elif _pressed(event, [&"ui_up", &"move_forward"]):
		_nav(Vector2.UP)
	elif _pressed(event, [&"ui_down", &"move_back"]):
		_nav(Vector2.DOWN)
	elif _pressed(event, [&"ui_left", &"move_left"]):
		if _current_kind() == &"mastery":
			_adjust(-1)
		else:
			_nav(Vector2.LEFT)
	elif _pressed(event, [&"ui_right", &"move_right"]):
		if _current_kind() == &"mastery":
			_adjust(1)
		else:
			_nav(Vector2.RIGHT)
	elif event is InputEventKey or event is InputEventJoypadButton:
		handled = true # Nothing else reaches the game while the sheet is up.
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


## PgUp / PgDn / Home / End read the guide page on (true if it was one).
func _page_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return false
	var view := _guide_view_h()
	match key.keycode:
		KEY_PAGEDOWN: _guide.scroll_by(PAGE_STEP, view)
		KEY_PAGEUP: _guide.scroll_by(-PAGE_STEP, view)
		KEY_END: _guide.scroll_by(1e9, view)
		KEY_HOME: _guide.to_top()
		_: return false
	return true


func _on_guide_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if not _open or click == null or not click.pressed:
		return
	if click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_guide.scroll_by(HatsuGuidePage.WHEEL_STEP * maxf(click.factor, 1.0), _guide_view_h())
		_guide_sheet.accept_event()
	elif click.button_index == MOUSE_BUTTON_WHEEL_UP:
		_guide.scroll_by(-HatsuGuidePage.WHEEL_STEP * maxf(click.factor, 1.0), _guide_view_h())
		_guide_sheet.accept_event()


func _pressed(event: InputEvent, actions: Array) -> bool:
	for a: StringName in actions:
		if InputMap.has_action(a) and event.is_action_pressed(a, true):
			return true
	return false


func _joy(event: InputEvent, button: JoyButton) -> bool:
	var b := event as InputEventJoypadButton
	return b != null and b.pressed and b.button_index == button


func _on_sheet_input(event: InputEvent) -> void:
	if not _open:
		return
	var motion := event as InputEventMouseMotion
	if motion:
		var hit := _item_at(motion.position)
		if hit >= 0 and hit != _cursor:
			_cursor = hit
			UiSounds.hover()
		return
	var click := event as InputEventMouseButton
	if click and click.pressed:
		var hit := _item_at(click.position)
		if hit < 0:
			return
		_sheet.accept_event()
		_cursor = hit
		if click.button_index == MOUSE_BUTTON_LEFT:
			if _items[hit].kind == &"mastery":
				var r: Rect2 = _items[hit].rect
				_adjust(1 if click.position.x > r.get_center().x else -1)
			else:
				_activate(hit)
		elif click.button_index == MOUSE_BUTTON_WHEEL_UP and _items[hit].kind == &"mastery":
			_adjust(1)
		elif click.button_index == MOUSE_BUTTON_WHEEL_DOWN and _items[hit].kind == &"mastery":
			_adjust(-1)


func _item_at(point: Vector2) -> int:
	for i in _items.size():
		if (_items[i].rect as Rect2).has_point(point):
			return i
	return -1


func _current_kind() -> StringName:
	return _items[_cursor].kind if _cursor >= 0 and _cursor < _items.size() else &""


## Moves the cursor to the nearest item that way (spatial, so the grid, the
## switches and the buttons all read naturally with arrows or a d-pad).
func _nav(direction: Vector2) -> void:
	if _items.is_empty():
		return
	var from: Vector2 = (_items[_cursor].rect as Rect2).get_center()
	var best := -1
	var best_score := INF
	for i in _items.size():
		if i == _cursor:
			continue
		var d: Vector2 = (_items[i].rect as Rect2).get_center() - from
		var along := d.dot(direction)
		if along <= 2.0:
			continue
		var across := absf(d.dot(Vector2(direction.y, -direction.x)))
		var score := along + across * 2.5
		if score < best_score:
			best_score = score
			best = i
	if best >= 0:
		_cursor = best
		UiSounds.hover()


func _adjust(direction: int) -> void:
	var before := owner_range.mastery_stop
	owner_range.set_mastery_stop(before + direction)
	if owner_range.mastery_stop != before:
		UiSounds.tick(float(owner_range.mastery_stop) / float(HatsuRangeCatalog.MASTERY_STOPS.size() - 1))


func _step(direction: int) -> void:
	owner_range.step(direction)
	_after_apply()


func _activate(i: int) -> void:
	if i < 0 or i >= _items.size():
		return
	var item: Dictionary = _items[i]
	match item.kind:
		&"entry":
			owner_range.apply_entry(int(item.index))
			_after_apply()
			return
		&"type":
			owner_range.set_keep_type(not owner_range.keep_type)
			UiSounds.toggle(owner_range.keep_type)
		&"mastery":
			_adjust(1 if owner_range.mastery_stop < HatsuRangeCatalog.MASTERY_STOPS.size() - 1 else -99)
		&"endless":
			owner_range.set_endless(not owner_range.endless)
			UiSounds.toggle(owner_range.endless)
		&"go":
			UiSounds.press()
			close()
			owner_range.go_to_range()
		&"partner":
			UiSounds.press()
			close()
			owner_range.call_partner()
		&"reset":
			UiSounds.press()
			owner_range.reset_stats()
		&"leave":
			UiSounds.back()
			close()
			owner_range.end()


## After a design went on: the list may have grown (My Hatsu), the cursor
## follows the design in hand, and the sheet flashes the stamp.
func _after_apply() -> void:
	_layout()
	_flash = 1.0
	for i in _items.size():
		if _items[i].kind == &"entry" and int(_items[i].index) == owner_range.entry_index:
			_cursor = i
	_cursor = clampi(_cursor, 0, maxi(_items.size() - 1, 0))


# --- Frame ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_alpha = move_toward(_alpha, 1.0 if _open else 0.0, delta / UiStyle.FADE_TIME)
	_flash = maxf(0.0, _flash - delta * 2.0)
	if not _open and _alpha <= 0.0:
		visible = false
		return
	var view := _sheet.get_viewport_rect().size
	if view != _last_view or not is_equal_approx(Settings.hud_scale, _last_scale):
		_last_view = view
		_last_scale = Settings.hud_scale
		var s := minf(Settings.hud_scale, minf((view.x - 2.0 * MARGIN - GUIDE_GAP) / (BASE.x + GUIDE_W), (view.y - 2.0 * MARGIN) / BASE.y))
		_sheet.scale = Vector2.ONE * maxf(s, 0.5)
		_guide_sheet.scale = _sheet.scale
	var slide := (1.0 - UiStyle.smooth(_alpha)) * 14.0
	_sheet.position = Vector2(MARGIN - slide, (view.y - BASE.y * _sheet.scale.y) * 0.5)
	_sheet.modulate.a = UiStyle.smooth(_alpha)
	_sheet.queue_redraw()
	_guide_sheet.position = _sheet.position + Vector2((BASE.x + GUIDE_GAP) * _sheet.scale.x + slide * 0.5, 0.0)
	_guide_sheet.modulate.a = UiStyle.smooth(_alpha)
	if _open:
		_refresh_subject()
		var stick := _right_stick()
		if absf(stick) > 0.2:
			_guide.scroll_by(stick * STICK_SPEED * delta, _guide_view_h())
	_guide.step(delta, _guide_view_h())
	_guide_sheet.queue_redraw()


# --- Drawing ---------------------------------------------------------------------------

func _draw_sheet() -> void:
	var c := _sheet
	var r := owner_range
	if r == null:
		return
	var box := StyleBoxFlat.new()
	box.bg_color = Color(HatsuInk.PAPER, 0.97)
	box.set_corner_radius_all(6)
	box.border_color = Color(HatsuInk.INK, 0.35)
	box.set_border_width_all(1)
	box.shadow_color = Color(0, 0, 0, 0.38)
	box.shadow_size = 12
	box.shadow_offset = Vector2(0, 5)
	c.draw_style_box(box, Rect2(Vector2.ZERO, BASE))
	_draw_head(c, r)
	_draw_grid(c, r)
	_draw_options(c, r)
	_draw_actions(c, r)
	_draw_foot(c)


func _draw_head(c: Control, r: HatsuRange) -> void:
	ink.stamp(c, Vector2(14, 14), 34.0, "射", 0.95 * (1.0 - 0.4 * _flash) + 0.05)
	ink.spaced(c, ink.bold, "HATSU RANGE", Vector2(58, 26), 12, 3.0, HatsuInk.RUST)
	var nen_type := _user_type()
	var title := r.design.ability_name if r.active and r.design else "Pick a design to try"
	var size := 21
	while size > 14 and ink.width(ink.brush, title, size) > 300:
		size -= 1
	c.draw_string(ink.brush, Vector2(58, 50), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size,
		HatsuInk.INK if r.design else HatsuInk.INK_FAINT)
	if r.active and r.design:
		var chip := HatsuTint.of_design(r.design)
		var at := Vector2(58 + ink.width(ink.brush, title, size) + 14, 43)
		c.draw_circle(at, 7.0, chip)
		c.draw_arc(at, 7.5, 0, TAU, 24, Color(HatsuInk.INK, 0.5), 1.0, true)
	# The user's type now, and the note of the moment.
	var type_line := "You: %s%s" % [NenType.USER_NAMES.get(nen_type, "?"), "  (kept)" if r.keep_type else ""]
	c.draw_string(ink.italic, Vector2(BASE.x - 236, 26), type_line, HORIZONTAL_ALIGNMENT_RIGHT, 222, 13, HatsuInk.INK_SOFT)
	if r.note_left > 0.0 and not r.note.is_empty():
		var a := clampf(r.note_left / 0.6, 0.0, 1.0)
		c.draw_string(ink.italic, Vector2(BASE.x - 300, 48), UiStyle.fit(ink.italic, r.note, 13, 286), HORIZONTAL_ALIGNMENT_RIGHT, 286, 13,
			Color(HatsuInk.RUST, a))
	ink.brush_rule(c, Vector2(14, 58), BASE.x - 28, 0.35)


func _draw_grid(c: Control, r: HatsuRange) -> void:
	var col_w := (BASE.x - 28.0 - COL_GAP * 2.0) / 3.0
	var groups := HatsuRangeCatalog.by_type(r.entries)
	var tallest := 0
	for t: int in NenType.LIST_ORDER:
		tallest = maxi(tallest, (groups.get(t, []) as Array).size())
	var block_h := BLOCK_HEAD + tallest * ROW_H
	for b in NenType.LIST_ORDER.size():
		var t: int = NenType.LIST_ORDER[b]
		var x := 14.0 + (b % 3) * (col_w + COL_GAP)
		var y := GRID_TOP + (b / 3) * (block_h + BLOCK_GAP)
		c.draw_circle(Vector2(x + 5, y + 10), 3.5, HatsuTint.type_color(t))
		c.draw_string(ink.kanji, Vector2(x + 14, y + 15), String(NenType.KANJI[t]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HatsuInk.INK_SOFT)
		ink.spaced(c, ink.bold, String(NenType.CATEGORY_NAMES[t]).to_upper(), Vector2(x + 66, y + 15), 10, 1.2, HatsuInk.INK_FAINT)
	var mine := _mine_present(r)
	for i in _items.size():
		var item: Dictionary = _items[i]
		if item.kind != &"entry":
			continue
		var e: Dictionary = r.entries[int(item.index)]
		var rect: Rect2 = item.rect
		var current := r.active and int(item.index) == r.entry_index
		var focus := i == _cursor
		if current:
			ink.wash(c, rect, HatsuInk.INK, 0.13 + 0.1 * _flash, int(item.index) * 7 + 3)
		elif focus:
			ink.wash(c, rect, HatsuInk.INK, 0.06, int(item.index) * 7 + 5)
		if focus:
			c.draw_line(rect.position + Vector2(4, rect.size.y - 2), rect.position + Vector2(rect.size.x - 4, rect.size.y - 2),
				Color(HatsuInk.SEAL_RED, 0.75), 1.5, true)
		if current:
			c.draw_circle(rect.position + Vector2(7, rect.size.y * 0.5), 3.0, HatsuInk.SEAL_RED)
		var kind := int(e.kind)
		var label := String(e.name)
		var font: Font = ink.italic if kind == HatsuRangeCatalog.Kind.RANDOM else (ink.bold if current else ink.serif)
		if kind == HatsuRangeCatalog.Kind.MINE:
			var own := owner_range._saved_design if r.active else (_nen().design if _nen() else null)
			label = "My Hatsu  ·  %s" % (own.ability_name if own else "")
		var colour := HatsuInk.INK if current or focus else HatsuInk.INK_SOFT
		var right := ""
		if kind == HatsuRangeCatalog.Kind.PRESET and r.keep_type:
			var preset := HatsuPresets.design(e.id)
			right = "%d%%" % roundi(HatsuRangeCatalog.fit(preset, _own_type()) * 100.0)
		var text_w := rect.size.x - 20.0 - (34.0 if not right.is_empty() else 0.0)
		c.draw_string(font, Vector2(rect.position.x + 15, rect.position.y + 14), UiStyle.fit(font, label, 13, text_w),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, colour)
		if not right.is_empty():
			c.draw_string(ink.italic, Vector2(rect.end.x - 38, rect.position.y + 14), right, HORIZONTAL_ALIGNMENT_RIGHT, 34, 11,
				HatsuInk.INK_FAINT)
	if not mine:
		c.draw_string(ink.italic, Vector2(29, MINE_Y + 15), "My Hatsu: none sealed yet (the journal's Hatsu page)",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HatsuInk.INK_FAINT)
	ink.brush_rule(c, Vector2(14, OPTIONS_Y - 8), BASE.x - 28, 0.25)


func _draw_options(c: Control, r: HatsuRange) -> void:
	for i in _items.size():
		var item: Dictionary = _items[i]
		var rect: Rect2 = item.rect
		var focus := i == _cursor
		match item.kind:
			&"type":
				_switch(c, rect, focus, "Type", "keep mine" if r.keep_type else "follows design", r.keep_type)
			&"endless":
				_switch(c, rect, focus, "Endless aura", "on" if r.endless else "off", r.endless)
			&"mastery":
				if focus:
					ink.wash(c, rect, HatsuInk.INK, 0.07, 41)
				c.draw_string(ink.bold, Vector2(rect.position.x + 8, rect.position.y + 18), "Mastery", HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
					HatsuInk.INK)
				var stops := HatsuRangeCatalog.MASTERY_STOPS.size()
				var track := Rect2(rect.position.x + 72, rect.position.y + 6, rect.size.x - 80, 16)
				for s in stops:
					var p := Vector2(track.position.x + track.size.x * float(s) / float(stops - 1), track.position.y + 4)
					var on := s == r.mastery_stop
					c.draw_circle(p, 4.5 if on else 2.5, HatsuInk.SEAL_RED if on else Color(HatsuInk.INK, 0.35))
				c.draw_line(Vector2(track.position.x, track.position.y + 4), Vector2(track.end.x, track.position.y + 4),
					Color(HatsuInk.INK, 0.2), 1.0, true)
				c.draw_string(ink.italic, Vector2(track.position.x, rect.position.y + 26), HatsuRangeCatalog.mastery_word(r.mastery_stop),
					HORIZONTAL_ALIGNMENT_CENTER, track.size.x, 11, HatsuInk.INK_SOFT)
				if focus:
					c.draw_line(rect.position + Vector2(4, rect.size.y), rect.position + Vector2(rect.size.x - 4, rect.size.y),
						Color(HatsuInk.SEAL_RED, 0.75), 1.5, true)


func _switch(c: Control, rect: Rect2, focus: bool, title: String, value: String, on: bool) -> void:
	if focus:
		ink.wash(c, rect, HatsuInk.INK, 0.07, int(rect.position.x))
		c.draw_line(rect.position + Vector2(4, rect.size.y), rect.position + Vector2(rect.size.x - 4, rect.size.y),
			Color(HatsuInk.SEAL_RED, 0.75), 1.5, true)
	c.draw_string(ink.bold, Vector2(rect.position.x + 8, rect.position.y + 18), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, HatsuInk.INK)
	var w := ink.width(ink.bold, title, 13)
	c.draw_string(ink.italic, Vector2(rect.position.x + 16 + w, rect.position.y + 18), value, HORIZONTAL_ALIGNMENT_LEFT,
		rect.size.x - w - 24, 13, HatsuInk.SEAL_RED if on else HatsuInk.INK_SOFT)


func _draw_actions(c: Control, r: HatsuRange) -> void:
	var labels := {&"go": "Go to the range", &"partner": "Call Tsumugi", &"reset": "Reset stats", &"leave": "Leave the range"}
	for i in _items.size():
		var item: Dictionary = _items[i]
		if not labels.has(item.kind):
			continue
		var rect: Rect2 = item.rect
		var focus := i == _cursor
		var dim: bool = (item.kind == &"leave" or item.kind == &"reset") and not r.active
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color(HatsuInk.INK, 0.86 if focus else 0.07)
		plate.set_corner_radius_all(4)
		plate.border_color = Color(HatsuInk.INK, 0.5 if not dim else 0.2)
		plate.set_border_width_all(1)
		c.draw_style_box(plate, rect)
		var colour := HatsuInk.PAPER if focus else (HatsuInk.INK_FAINT if dim else HatsuInk.INK)
		c.draw_string(ink.bold, Vector2(rect.position.x, rect.position.y + 21), labels[item.kind], HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x, 13, colour)


func _draw_foot(c: Control) -> void:
	var pad := Settings.active_device == Settings.Device.CONTROLLER
	var parts: Array[String] = []
	if pad:
		parts.append("%s apply" % _glyph(JOY_BUTTON_A, "A"))
		parts.append("LB / RB step")
		parts.append("%s close" % _glyph(JOY_BUTTON_B, "B"))
	else:
		parts.append("Enter apply")
		parts.append("%s / %s step" % [Settings.hint(&"hatsu_range_prev", "["), Settings.hint(&"hatsu_range_next", "]")])
		parts.append("%s reset" % Settings.hint(&"hatsu_range_reset", "Backspace"))
		parts.append("%s / Esc close" % Settings.hint(&"hatsu_range", "F3"))
	parts.append("the range keeps nothing")
	c.draw_string(ink.italic, Vector2(14, FOOT_Y), "  ·  ".join(parts), HORIZONTAL_ALIGNMENT_CENTER, BASE.x - 28, 12,
		HatsuInk.INK_SOFT)


# --- The guide page ------------------------------------------------------------------------

func _guide_rect() -> Rect2:
	return Rect2(GUIDE_PAD, GUIDE_TOP, GUIDE_W - 2.0 * GUIDE_PAD - 6.0, BASE.y - GUIDE_TOP - GUIDE_FOOT)


func _guide_view_h() -> float:
	return _guide_rect().size.y


## The first pad's right stick, up and down (positive: read on).
func _right_stick() -> float:
	var pads := Input.get_connected_joypads()
	return Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y) if not pads.is_empty() else 0.0


## What the guide reads: the design under the cursor, else the one worn.
## Rebuilt only when that (or the type, mastery or device it is read for)
## changes; the page keeps its place for the same design.
func _refresh_subject() -> void:
	var r := owner_range
	if r == null:
		return
	var source: Variant = null
	var nen_type := _user_type()
	var label := ""
	var note := ""
	var key := ""
	var item: Dictionary = _items[_cursor] if _cursor >= 0 and _cursor < _items.size() else {}
	if item.get("kind", &"") == &"entry" and int(item.index) < r.entries.size():
		var e: Dictionary = r.entries[int(item.index)]
		var worn := r.active and int(item.index) == r.entry_index and r.design != null
		match int(e.kind):
			HatsuRangeCatalog.Kind.PRESET:
				source = r.design if worn else HatsuPresets.entry(e.id)
				nen_type = _user_type() if worn else (_own_type() if r.keep_type else int(e.type))
			HatsuRangeCatalog.Kind.MINE:
				source = r.design if worn else (r._saved_design if r.active else (_nen().design if _nen() else null))
				nen_type = _user_type() if worn else _own_type()
			HatsuRangeCatalog.Kind.RANDOM:
				if worn:
					source = r.design
				else:
					var how := _glyph(JOY_BUTTON_A, "A") if Settings.active_device == Settings.Device.CONTROLLER else "Enter or a click"
					note = "A random %s design is rolled when you wear it. Wear it (%s) to read how it plays." % [
						NenType.CATEGORY_NAMES.get(int(e.type), ""), how]
		key = "e%d|%s" % [int(item.index), "w" if worn else ""]
		label = "worn now" if worn else "under the cursor"
	elif r.active and r.design:
		source = r.design
		key = "worn"
		label = "worn now"
	else:
		note = "Point at a design to read how it plays: what each move needs, how to cast it, and the rules on it."
	var mastery := HatsuRangeCatalog.mastery_at(r.mastery_stop)
	var options := {"device": int(Settings.active_device)}
	if mastery >= 0.0:
		options["mastery"] = mastery
	elif _nen():
		options["progress"] = _nen().progress
	key += "|%d|%d|%d|%d" % [nen_type, r.mastery_stop, int(Settings.active_device), source.get_instance_id() if source is Object else 0]
	if key == String(_subject.get("key", "")):
		return
	var guide := HatsuGuide.build(source, nen_type, options) if source != null else {}
	if not guide.is_empty():
		_guide.layout(guide, _guide_rect().size.x)
	_subject = {"key": key, "guide": guide, "note": note,
		"label": "%s  ·  as %s" % [label, NenType.USER_NAMES.get(nen_type, "?")] if not label.is_empty() else ""}


func _draw_guide() -> void:
	var c := _guide_sheet
	var box := StyleBoxFlat.new()
	box.bg_color = Color(HatsuInk.PAPER, 0.97)
	box.set_corner_radius_all(6)
	box.border_color = Color(HatsuInk.INK, 0.35)
	box.set_border_width_all(1)
	box.shadow_color = Color(0, 0, 0, 0.38)
	box.shadow_size = 12
	box.shadow_offset = Vector2(0, 5)
	c.draw_style_box(box, Rect2(Vector2.ZERO, Vector2(GUIDE_W, BASE.y)))
	ink.stamp(c, Vector2(14, 12), 28.0, "読", 0.9)
	ink.spaced(c, ink.bold, "HOW IT PLAYS", Vector2(50, 24), 11, 2.5, HatsuInk.RUST)
	var label := String(_subject.get("label", ""))
	if not label.is_empty():
		c.draw_string(ink.italic, Vector2(50, 40), UiStyle.fit(ink.italic, label, 12, GUIDE_W - 70), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			HatsuInk.INK_SOFT)
	var rect := _guide_rect()
	if (_subject.get("guide", {}) as Dictionary).is_empty():
		var y := rect.position.y + 30.0
		for line in ink.wrap_lines(ink.italic, String(_subject.get("note", "")), rect.size.x, 14):
			c.draw_string(ink.italic, Vector2(rect.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.INK_SOFT)
			y += 20.0
	else:
		_guide.draw(c, rect)
	var pad := Settings.active_device == Settings.Device.CONTROLLER
	var foot := ("right stick  read on" if pad else "wheel  ·  PgUp / PgDn  read on") if _guide.scrolls(rect.size.y) else ""
	if not foot.is_empty():
		c.draw_string(ink.italic, Vector2(GUIDE_PAD, BASE.y - 12), foot, HORIZONTAL_ALIGNMENT_CENTER, GUIDE_W - 2.0 * GUIDE_PAD, 12,
			HatsuInk.INK_SOFT)


## The guide sheet's current text (tests).
func guide_text() -> String:
	var guide: Dictionary = _subject.get("guide", {})
	return HatsuGuide.to_text(guide) if not guide.is_empty() else String(_subject.get("note", ""))


func _glyph(button: JoyButton, fallback: String) -> String:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	var label: String = Settings.short_label(event) if Settings.has_method(&"short_label") else ""
	return label if not label.is_empty() else fallback


func _nen() -> NenController:
	var player := get_tree().get_first_node_in_group(&"player")
	var nen: Variant = player.get(&"nen") if player else null
	return nen as NenController if nen is NenController else null


func _user_type() -> int:
	var nen := _nen()
	return nen.nen_type if nen else 0


## The player's own type (what it was before the range changed it).
func _own_type() -> int:
	return owner_range._saved_type if owner_range.active else _user_type()


func _mine_present(r: HatsuRange) -> bool:
	for e: Dictionary in r.entries:
		if int(e.kind) == HatsuRangeCatalog.Kind.MINE:
			return true
	return false
