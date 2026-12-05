class_name ChallengePanel
extends CanvasLayer
## The challenge board's sheet (washi and sumi ink, HatsuInk, like the Hatsu
## range's): pick an opponent (ChallengeRoster), a level (Novice .. Master),
## the modifiers, and bow in. Beside the choice: who they are, what the level
## means, and your best results against them at every level
## (ChallengeRecords).
##
##   Their Hatsu   as you know them / unknown to you / known to you
##   Your aura     full / halved
##   Bow in · Close
##
## Keys: arrows / WASD / d-pad move (moving onto an opponent or a level picks
## it), Enter / A presses (an opponent moves on to the levels, a level to
## Bow in), Esc / B / interact close. The mouse hovers and clicks. The game
## pauses under it; it fades in and out and scales like the HUD.

signal start_requested(entry: Dictionary, level: int, knowledge: int, halved: bool)

const BASE := Vector2(700, 446)
const MARGIN := 24.0
const ROW_H := 31.0
const LIST_TOP := 84.0
const RIGHT_X := 330.0
const MODS_Y := 340.0
const ACTIONS_Y := 384.0

var ink := HatsuInk.new()
var records: ChallengeRecords
var roster: Array[Dictionary] = []
## The current choice (kept between openings).
var opponent := 0
var level := OpponentTier.Level.MASTER
var knowledge := ChallengeBout.Knowledge.AS_KNOWN
var halved := false
## A line under the title for a moment (why a bout couldn't start).
var note := ""

var _sheet: Control
var _open := false
var _alpha := 0.0
var _resume_capture := false
var _items: Array[Dictionary] = []
var _cursor := 0
var _last_view := Vector2.ZERO
var _last_scale := -1.0
var _note_left := 0.0


func _ready() -> void:
	layer = 62
	process_mode = Node.PROCESS_MODE_ALWAYS
	if records == null:
		records = ChallengeRecords.shared()
	_sheet = Control.new()
	_sheet.name = "ChallengeSheet"
	_sheet.size = BASE
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.draw.connect(_draw_sheet)
	_sheet.gui_input.connect(_on_sheet_input)
	add_child(_sheet)
	visible = false


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	roster = ChallengeRoster.entries()
	opponent = clampi(opponent, 0, roster.size() - 1)
	_layout()
	_cursor = _find(&"opp", opponent)
	_open = true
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
	get_tree().paused = false
	if _resume_capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	UiSounds.close()


func show_note(text: String) -> void:
	note = text
	_note_left = 3.0


func _layout() -> void:
	_items.clear()
	for i in roster.size():
		_items.append({"kind": &"opp", "index": i, "rect": Rect2(14, LIST_TOP + i * ROW_H, RIGHT_X - 30, ROW_H - 3)})
	var lw := (BASE.x - RIGHT_X - 14.0 - 3 * 6.0) / 4.0
	for l in 4:
		_items.append({"kind": &"level", "index": l, "rect": Rect2(RIGHT_X + l * (lw + 6.0), LIST_TOP, lw, 30)})
	_items.append({"kind": &"knowledge", "index": -1, "rect": Rect2(14, MODS_Y, 360, 30)})
	_items.append({"kind": &"aura", "index": -1, "rect": Rect2(382, MODS_Y, BASE.x - 396, 30)})
	_items.append({"kind": &"start", "index": -1, "rect": Rect2(14, ACTIONS_Y, BASE.x - 160, 34)})
	_items.append({"kind": &"close", "index": -1, "rect": Rect2(BASE.x - 138, ACTIONS_Y, 124, 34)})


func _find(kind: StringName, index := -1) -> int:
	for i in _items.size():
		if _items[i].kind == kind and (index < 0 or int(_items[i].index) == index):
			return i
	return 0


# --- Input -----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not _open or event is InputEventMouse:
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed():
		return
	if _pressed(event, [&"ui_cancel", &"interact"], false):
		UiSounds.back()
		close()
	elif _pressed(event, [&"ui_accept"], false):
		_activate(_cursor)
	elif _pressed(event, [&"ui_up", &"move_forward"]):
		_nav(Vector2.UP)
	elif _pressed(event, [&"ui_down", &"move_back"]):
		_nav(Vector2.DOWN)
	elif _pressed(event, [&"ui_left", &"move_left"]):
		_nav(Vector2.LEFT)
	elif _pressed(event, [&"ui_right", &"move_right"]):
		_nav(Vector2.RIGHT)


func _pressed(event: InputEvent, actions: Array, echo := true) -> bool:
	if not echo and event.is_echo():
		return false
	for a: StringName in actions:
		if InputMap.has_action(a) and event.is_action_pressed(a, echo):
			return true
	return false


func _on_sheet_input(event: InputEvent) -> void:
	if not _open:
		return
	var motion := event as InputEventMouseMotion
	if motion:
		var hit := _item_at(motion.position)
		if hit >= 0 and hit != _cursor:
			_set_cursor(hit)
		return
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		var hit := _item_at(click.position)
		if hit >= 0:
			_sheet.accept_event()
			_set_cursor(hit, false)
			_activate(hit, true)


func _item_at(point: Vector2) -> int:
	for i in _items.size():
		if (_items[i].rect as Rect2).has_point(point):
			return i
	return -1


## Moves the cursor; landing on an opponent or a level picks it.
func _set_cursor(i: int, sound := true) -> void:
	_cursor = i
	var item: Dictionary = _items[i]
	if item.kind == &"opp":
		opponent = int(item.index)
	elif item.kind == &"level":
		level = int(item.index) as OpponentTier.Level
	if sound:
		UiSounds.hover()


## The nearest item that way (spatial, so the list, the level row and the
## buttons all read naturally with arrows or a d-pad).
func _nav(direction: Vector2) -> void:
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
		var score := along + absf(d.dot(Vector2(direction.y, -direction.x))) * 2.5
		if score < best_score:
			best_score = score
			best = i
	if best >= 0:
		_set_cursor(best)


func _activate(i: int, by_mouse := false) -> void:
	var item: Dictionary = _items[i]
	match item.kind:
		&"opp":
			opponent = int(item.index)
			UiSounds.press()
			if not by_mouse:
				_cursor = _find(&"level", level)
		&"level":
			level = int(item.index) as OpponentTier.Level
			UiSounds.press()
			if not by_mouse:
				_cursor = _find(&"start")
		&"knowledge":
			knowledge = ((knowledge + 1) % ChallengeBout.KNOWLEDGE_NAMES.size()) as ChallengeBout.Knowledge
			UiSounds.toggle(knowledge != ChallengeBout.Knowledge.AS_KNOWN)
		&"aura":
			halved = not halved
			UiSounds.toggle(halved)
		&"start":
			UiSounds.press()
			close()
			start_requested.emit(roster[opponent], level, knowledge, halved)
		&"close":
			UiSounds.back()
			close()


# --- Frame -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	_alpha = move_toward(_alpha, 1.0 if _open else 0.0, delta / UiStyle.FADE_TIME)
	_note_left = maxf(0.0, _note_left - delta)
	if not _open and _alpha <= 0.0:
		visible = false
		return
	var view := _sheet.get_viewport_rect().size
	if view != _last_view or not is_equal_approx(Settings.hud_scale, _last_scale):
		_last_view = view
		_last_scale = Settings.hud_scale
		var s := minf(Settings.hud_scale, minf((view.x - 2.0 * MARGIN) / BASE.x, (view.y - 2.0 * MARGIN) / BASE.y))
		_sheet.scale = Vector2.ONE * maxf(s, 0.5)
	var rise := (1.0 - UiStyle.smooth(_alpha)) * 12.0
	_sheet.position = (view - BASE * _sheet.scale) * 0.5 + Vector2(0, rise)
	_sheet.modulate.a = UiStyle.smooth(_alpha)
	_sheet.queue_redraw()


# --- Drawing ---------------------------------------------------------------------------

func _draw_sheet() -> void:
	if roster.is_empty():
		return
	var c := _sheet
	var box := StyleBoxFlat.new()
	box.bg_color = Color(HatsuInk.PAPER, 0.97)
	box.set_corner_radius_all(6)
	box.border_color = Color(HatsuInk.INK, 0.35)
	box.set_border_width_all(1)
	box.shadow_color = Color(0, 0, 0, 0.38)
	box.shadow_size = 12
	box.shadow_offset = Vector2(0, 5)
	c.draw_style_box(box, Rect2(Vector2.ZERO, BASE))
	var pick: Dictionary = roster[opponent]
	ink.stamp(c, Vector2(14, 14), 36.0, "挑", 0.95)
	ink.spaced(c, ink.bold, "CHALLENGE BOARD", Vector2(60, 26), 12, 3.0, HatsuInk.RUST)
	c.draw_string(ink.brush, Vector2(60, 52), "%s  ·  %s" % [pick.name, OpponentTier.NAMES[level]], HORIZONTAL_ALIGNMENT_LEFT, -1, 21,
		HatsuInk.INK)
	if _note_left > 0.0 and not note.is_empty():
		c.draw_string(ink.italic, Vector2(BASE.x - 340, 26), UiStyle.fit(ink.italic, note, 13, 326), HORIZONTAL_ALIGNMENT_RIGHT, 326, 13,
			Color(HatsuInk.RUST, clampf(_note_left / 0.6, 0.0, 1.0)))
	else:
		c.draw_string(ink.italic, Vector2(BASE.x - 340, 26), "free training  ·  offline", HORIZONTAL_ALIGNMENT_RIGHT, 326, 12,
			HatsuInk.INK_FAINT)
	ink.brush_rule(c, Vector2(14, 64), BASE.x - 28, 0.35)
	ink.spaced(c, ink.bold, "OPPONENT", Vector2(16, LIST_TOP - 6), 10, 2.0, HatsuInk.INK_FAINT)
	ink.spaced(c, ink.bold, "LEVEL", Vector2(RIGHT_X + 2, LIST_TOP - 6), 10, 2.0, HatsuInk.INK_FAINT)
	for i in _items.size():
		var item: Dictionary = _items[i]
		var rect: Rect2 = item.rect
		var focus := i == _cursor
		match item.kind:
			&"opp":
				_draw_opponent(c, rect, int(item.index), focus)
			&"level":
				_draw_level(c, rect, int(item.index), focus)
			&"knowledge":
				_switch(c, rect, focus, "Their Hatsu", ChallengeBout.KNOWLEDGE_NAMES[knowledge], knowledge != ChallengeBout.Knowledge.AS_KNOWN)
			&"aura":
				_switch(c, rect, focus, "Your aura", "halved" if halved else "full", halved)
			&"start":
				_button(c, rect, focus, "Bow in  ·  %s at %s" % [pick.name, OpponentTier.NAMES[level]], true)
			&"close":
				_button(c, rect, focus, "Close", false)
	_draw_detail(c, pick)
	ink.brush_rule(c, Vector2(14, MODS_Y - 10), BASE.x - 28, 0.25)
	var keys := "arrows  move   ·   Enter  pick   ·   Esc / %s  close" % Settings.hint(&"interact")
	c.draw_string(ink.italic, Vector2(14, BASE.y - 12), keys, HORIZONTAL_ALIGNMENT_CENTER, BASE.x - 28, 12, HatsuInk.INK_FAINT)


func _draw_opponent(c: Control, rect: Rect2, index: int, focus: bool) -> void:
	var e: Dictionary = roster[index]
	var chosen := index == opponent
	if chosen:
		ink.wash(c, rect, HatsuInk.INK, 0.12, index * 7 + 3)
	elif focus:
		ink.wash(c, rect, HatsuInk.INK, 0.06, index * 7 + 5)
	if focus:
		c.draw_line(rect.position + Vector2(4, rect.size.y - 1), rect.position + Vector2(rect.size.x - 4, rect.size.y - 1),
			Color(HatsuInk.SEAL_RED, 0.75), 1.5, true)
	c.draw_string(ink.kanji, Vector2(rect.position.x + 6, rect.position.y + 21), String(e.kanji), HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
		HatsuInk.SEAL_RED if chosen else HatsuInk.INK_SOFT)
	c.draw_string(ink.bold if chosen else ink.serif, Vector2(rect.position.x + 32, rect.position.y + 20), String(e.name),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, HatsuInk.INK)
	# The highest level beaten, at the right.
	var best := -1
	for l in 4:
		if int(records.entry(String(e.id), l).get("wins", 0)) > 0:
			best = l
	var right: String = ("beaten at " + String(OpponentTier.NAMES[best])) if best >= 0 else ""
	if not right.is_empty():
		c.draw_string(ink.italic, Vector2(rect.end.x - 150, rect.position.y + 20), right, HORIZONTAL_ALIGNMENT_RIGHT, 144, 12,
			HatsuInk.RUST if best == OpponentTier.Level.MASTER else HatsuInk.INK_FAINT)


func _draw_level(c: Control, rect: Rect2, index: int, focus: bool) -> void:
	var chosen := index == level
	if chosen:
		ink.wash(c, rect, HatsuInk.INK, 0.14, 50 + index)
	elif focus:
		ink.wash(c, rect, HatsuInk.INK, 0.06, 60 + index)
	if focus:
		c.draw_line(rect.position + Vector2(4, rect.size.y - 1), rect.position + Vector2(rect.size.x - 4, rect.size.y - 1),
			Color(HatsuInk.SEAL_RED, 0.75), 1.5, true)
	var master := index == OpponentTier.Level.MASTER
	c.draw_string(ink.bold if chosen else ink.serif, Vector2(rect.position.x, rect.position.y + 20), OpponentTier.NAMES[index],
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15, HatsuInk.SEAL_RED if master and chosen else HatsuInk.INK)


## Under the level row: what the level means, who they are, and the record.
func _draw_detail(c: Control, pick: Dictionary) -> void:
	var x := RIGHT_X
	var w := BASE.x - RIGHT_X - 16.0
	var y := ink.wrapped(c, ink.italic, ChallengeRoster.LEVEL_WORDS[level], Vector2(x, LIST_TOP + 52), w, 13, HatsuInk.INK_SOFT, 3)
	y += 6.0
	y = ink.wrapped(c, ink.serif, String(pick.style), Vector2(x, y), w, 13, HatsuInk.INK, 2)
	y += 10.0
	ink.spaced(c, ink.bold, "YOUR RECORD", Vector2(x + 2, y), 10, 2.0, HatsuInk.INK_FAINT)
	y += 20.0
	for l in 4:
		var e := records.entry(String(pick.id), l)
		var colour := HatsuInk.INK if l == level else HatsuInk.INK_SOFT
		c.draw_string(ink.bold if l == level else ink.serif, Vector2(x, y), OpponentTier.NAMES[l], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, colour)
		c.draw_string(ink.serif, Vector2(x + 64, y), UiStyle.fit(ink.serif, ChallengeRecords.summary(e), 13, w - 64),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, colour)
		y += 18.0


func _switch(c: Control, rect: Rect2, focus: bool, title: String, value: String, on: bool) -> void:
	if focus:
		ink.wash(c, rect, HatsuInk.INK, 0.07, int(rect.position.x))
		c.draw_line(rect.position + Vector2(4, rect.size.y), rect.position + Vector2(rect.size.x - 4, rect.size.y),
			Color(HatsuInk.SEAL_RED, 0.75), 1.5, true)
	c.draw_string(ink.bold, Vector2(rect.position.x + 8, rect.position.y + 20), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, HatsuInk.INK)
	var tw := ink.width(ink.bold, title, 14)
	c.draw_string(ink.italic, Vector2(rect.position.x + 18 + tw, rect.position.y + 20), value, HORIZONTAL_ALIGNMENT_LEFT,
		rect.size.x - tw - 26, 14, HatsuInk.SEAL_RED if on else HatsuInk.INK_SOFT)


func _button(c: Control, rect: Rect2, focus: bool, label: String, primary: bool) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(HatsuInk.INK, (0.9 if focus else 0.75) if primary else (0.12 if focus else 0.05))
	b.set_corner_radius_all(4)
	b.border_color = Color(HatsuInk.INK, 0.4)
	b.set_border_width_all(1)
	c.draw_style_box(b, rect)
	var colour := HatsuInk.PAPER if primary else HatsuInk.INK
	c.draw_string(ink.bold, Vector2(rect.position.x, rect.position.y + 22), UiStyle.fit(ink.bold, label, 15, rect.size.x - 16),
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15, colour)
	if focus:
		c.draw_line(rect.position + Vector2(6, rect.size.y + 3), rect.position + Vector2(rect.size.x - 6, rect.size.y + 3),
			Color(HatsuInk.SEAL_RED, 0.8), 1.5, true)
