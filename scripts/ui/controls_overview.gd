class_name ControlsOverview
extends Control
## The whole control layout as one picture, on the pause menu's Layout page:
## the left half of a keyboard and a mouse, or a controller, with every
## combat and Nen action written on (or next to) the input that does it, and
## the combinations underneath (Ken, In, Shu, grab, axe kick, Ryu, Ko, and
## the pad's Hatsu chord: hatsu held + strike / kick / step casts moves 1-3).
##
## Everything is read from the live bindings (Settings), so a rebind shows
## here at once, and the controller's buttons use the chosen glyph family.
## It shows the device last used (Settings.active_device) and cross-fades
## when that changes. Drawn in code in UiStyle's colours and type sizes, in
## logical px (Retina scales it like the rest of the UI); sized for the
## menu's content area (DESIGN), centred if there is more room.

## The drawing's design size (logical px).
const DESIGN := Vector2(750, 470)
const KEY_U := 50.0
const KEY_H := 46.0
const KEY_GAP := 6.0

## Action -> the word written on its input.
const NAMES := {
	"attack": "Strike", "heavy_attack": "Heavy", "kick": "Kick", "grab": "Grab", "guard": "Guard",
	"dodge": "Step/Sprint", "jump": "Jump", "walk": "Walk", "sprint": "Sprint", "lock_on": "Lock on",
	"interact": "Interact", "ren": "Ren", "zetsu": "Zetsu", "ten_toggle": "Ten", "gyo": "Gyo", "en": "En",
	"ko": "Ko", "hatsu": "Hatsu", "ken": "Ken", "in": "In", "shu": "Shu", "throw": "Throw",
	"journal": "Journal", "island_case": "Case", "menu": "Menu", "hints_toggle": "Hints", "nen_type_cycle": "Type", "hatsu_range": "Range",
	"move_forward": "Move", "move_back": "Move", "move_left": "Move", "move_right": "Move",
	"look_up": "Look", "look_down": "Look", "look_left": "Look", "look_right": "Look",
	"ryu_bias_up": "Ryu", "ryu_bias_down": "Ryu",
	# 1-3 cast a composed Hatsu's moves directly (and try types 1-3 with a classic one).
	"hatsu_select_1": "Hatsu 1", "hatsu_select_2": "Hatsu 2", "hatsu_select_3": "Hatsu 3",
	"hatsu_select_4": "Type 4", "hatsu_select_5": "Type 5", "hatsu_select_6": "Type 6",
}
## Techniques that work while held: marked "hold" on their input.
const HELD := ["ren", "en", "ko"]
## Colour family per action (fight warm, Nen aura white, movement green).
const FIGHT := ["attack", "heavy_attack", "kick", "grab", "guard", "lock_on", "throw", "dodge"]
const NEN := ["ren", "zetsu", "ten_toggle", "gyo", "en", "ko", "hatsu", "ken", "in", "shu",
	"hatsu_select_1", "hatsu_select_2", "hatsu_select_3", "hatsu_select_4", "hatsu_select_5", "hatsu_select_6",
	"nen_type_cycle", "hatsu_range", "ryu_bias_up", "ryu_bias_down"]
const MOVE := ["move_forward", "move_back", "move_left", "move_right", "jump", "walk", "sprint"]
const COLOR_FIGHT := Color(1.0, 0.80, 0.64)
const COLOR_NEN := Color(0.68, 0.84, 1.0)
const COLOR_MOVE := Color(0.70, 0.92, 0.80)

## The keyboard's left half: rows of [physical key, width in units, label];
## a null key is a gap.
const KEY_ROWS := [
	[[KEY_ESCAPE, 1.0, "Esc"], [null, 0.6, ""], [KEY_F1, 1.0, "F1"], [KEY_F2, 1.0, "F2"], [KEY_F3, 1.0, "F3"]],
	[[null, 0.6, ""], [KEY_1, 1.0, "1"], [KEY_2, 1.0, "2"], [KEY_3, 1.0, "3"], [KEY_4, 1.0, "4"], [KEY_5, 1.0, "5"], [KEY_6, 1.0, "6"]],
	[[KEY_TAB, 1.5, "Tab"], [KEY_Q, 1.0, "Q"], [KEY_W, 1.0, "W"], [KEY_E, 1.0, "E"], [KEY_R, 1.0, "R"], [KEY_T, 1.0, "T"]],
	[[KEY_CAPSLOCK, 1.8, "Caps"], [KEY_A, 1.0, "A"], [KEY_S, 1.0, "S"], [KEY_D, 1.0, "D"], [KEY_F, 1.0, "F"], [KEY_G, 1.0, "G"]],
	[[KEY_SHIFT, 2.3, "Shift"], [KEY_Z, 1.0, "Z"], [KEY_X, 1.0, "X"], [KEY_C, 1.0, "C"], [KEY_V, 1.0, "V"], [KEY_B, 1.0, "B"]],
	[[KEY_CTRL, 1.4, "Ctrl"], [KEY_ALT, 1.3, "Alt"], [KEY_SPACE, 4.0, "Space"]],
]

## Which device is drawn, and the fade between the two.
var _shown := -1
var _alpha := 0.0
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = DESIGN
	Settings.bindings_changed.connect(queue_redraw)
	Settings.changed.connect(queue_redraw)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var want: int = Settings.active_device
	if _shown != want:
		_alpha = move_toward(_alpha, 0.0, delta / 0.12)
		if _alpha <= 0.0 or _shown < 0:
			_shown = want
	else:
		_alpha = move_toward(_alpha, 1.0, delta / UiStyle.FADE_TIME)
	queue_redraw()


## The device drawn now (tests and screenshots).
func shown_device() -> int:
	return _shown


func _draw() -> void:
	if _shown < 0:
		return
	_font = get_theme_default_font()
	var origin := ((size - DESIGN) * 0.5).floor()
	origin.x = maxf(origin.x, 0.0)
	origin.y = 0.0
	var a := UiStyle.smooth(_alpha)
	if _shown == Settings.Device.CONTROLLER:
		_draw_pad(origin, a)
	else:
		_draw_keyboard(origin, a)
		_draw_mouse(origin + Vector2(424, 0), a)
	_draw_combos(origin + Vector2(0, 352), a)


# --- Keyboard and mouse ---------------------------------------------------------

func _draw_keyboard(at: Vector2, a: float) -> void:
	_label(at + Vector2(0, 12), "KEYBOARD  ·  LEFT HAND", UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_DIM, a))
	_draw_legend(at + Vector2(196, 12), a)
	var y := at.y + 22.0
	for r in KEY_ROWS.size():
		var row: Array = KEY_ROWS[r]
		var h := 36.0 if r == 0 else KEY_H
		var x := at.x
		for cell: Array in row:
			var w: float = cell[1] * KEY_U + (cell[1] - 1.0) * KEY_GAP
			if cell[0] != null:
				_draw_key(Rect2(x, y, w, h), cell[0], cell[2], a)
			x += w + KEY_GAP
		y += h + KEY_GAP


## One key: its name small at the top left, what it does in the middle,
## tinted by the action's family; dim and empty if nothing is bound to it.
func _draw_key(rect: Rect2, key: int, cap_text: String, a: float) -> void:
	var actions := _actions_on(_key(key), Settings.Device.KEYBOARD_MOUSE)
	var tone := _tone(actions)
	var lit := not actions.is_empty()
	var box := UiStyle.panel(Color(tone, (0.16 if lit else 0.035) * a), 7, Color(tone, (0.42 if lit else 0.12) * a))
	box.border_width_bottom = 2
	draw_style_box(box, rect)
	_label(rect.position + Vector2(5, 12), _key_name(key, cap_text), UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_DIM, a * (0.9 if lit else 0.5)))
	if not lit:
		return
	if _held(actions):
		var tag := "hold"
		var tw := _font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL).x
		_label(rect.position + Vector2(rect.size.x - tw - 5, 12), tag, UiStyle.SIZE_LABEL, Color(tone, 0.75 * a))
	# One size smaller before cutting a word short ("Interact" on one key).
	var word := _names(actions)
	var word_size := UiStyle.SIZE_SMALL
	if _font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, word_size).x > rect.size.x - 6.0:
		word_size = UiStyle.MIN_SIZE
	word = UiStyle.fit(_font, word, word_size, rect.size.x - 4.0)
	var y := rect.position.y + rect.size.y - 8.0
	draw_string(_font, Vector2(rect.position.x, y), word, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, word_size,
		Color(UiStyle.COLOR_TEXT, a))


## Swatches for the colour families: fight, Nen, movement.
func _draw_legend(at: Vector2, a: float) -> void:
	var x := at.x
	for entry: Array in [[COLOR_FIGHT, "fight"], [COLOR_NEN, "Nen"], [COLOR_MOVE, "move"]]:
		var swatch := UiStyle.panel(Color(entry[0], 0.3 * a), 3, Color(entry[0], 0.7 * a))
		draw_style_box(swatch, Rect2(x, at.y - 9, 10, 10))
		_label(Vector2(x + 14, at.y), entry[1], UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_DIM, a))
		x += 24.0 + _font.get_string_size(entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL).x


## The layout-aware name for a letter key (AZERTY shows A on the Q key).
func _key_name(key: int, fallback: String) -> String:
	if fallback.length() != 1 or DisplayServer.get_name() == "headless":
		return fallback
	var logical := DisplayServer.keyboard_get_keycode_from_physical(key as Key)
	var text := OS.get_keycode_string(logical) if logical != KEY_NONE else ""
	return text if text.length() == 1 else fallback


## A mouse seen from above with its buttons, each labelled to the right.
func _draw_mouse(at: Vector2, a: float) -> void:
	_label(at + Vector2(0, 12), "MOUSE  ·  RIGHT HAND", UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_DIM, a))
	var body := Rect2(at.x + 6, at.y + 50, 92, 150)
	var shell := UiStyle.panel(Color(1, 1, 1, 0.05 * a), 44, Color(UiStyle.COLOR_AURA, 0.35 * a))
	draw_style_box(shell, body)
	var mid := body.position.x + body.size.x * 0.5
	var split_y := body.position.y + 62.0
	var line := Color(UiStyle.COLOR_AURA, 0.3 * a)
	draw_line(Vector2(body.position.x + 4, split_y), Vector2(body.end.x - 4, split_y), line, 1.0, true)
	draw_line(Vector2(mid, body.position.y + 2), Vector2(mid, split_y), line, 1.0, true)
	var wheel := Rect2(mid - 6, body.position.y + 18, 12, 26)
	draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_AURA, 0.25 * a), 6, Color(UiStyle.COLOR_AURA, 0.6 * a)), wheel)
	var side_front := Rect2(body.position.x - 5, body.position.y + 72, 7, 20)
	var side_back := Rect2(body.position.x - 5, body.position.y + 98, 7, 20)
	for side in [side_front, side_back]:
		draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_AURA, 0.22 * a), 3, Color(UiStyle.COLOR_AURA, 0.55 * a)), side)
	# [anchor, button, label]
	var items := [
		[Vector2(body.position.x + 22, body.position.y + 34), MOUSE_BUTTON_LEFT],
		[Vector2(body.end.x - 22, body.position.y + 34), MOUSE_BUTTON_RIGHT],
		[wheel.get_center() + Vector2(0, -6), MOUSE_BUTTON_MIDDLE],
		[wheel.get_center() + Vector2(0, 8), MOUSE_BUTTON_WHEEL_UP],
		[side_front.get_center(), MOUSE_BUTTON_XBUTTON2],
		[side_back.get_center(), MOUSE_BUTTON_XBUTTON1],
	]
	var x := at.x + 118.0
	var y := at.y + 52.0
	for item: Array in items:
		var event := InputEventMouseButton.new()
		event.button_index = item[1]
		var actions := _actions_on(event, Settings.Device.KEYBOARD_MOUSE)
		var text := _names(actions, " · ")
		if item[1] == MOUSE_BUTTON_WHEEL_UP:
			text = "Zoom (guard: Ryu)" if not actions.is_empty() else "Zoom"
		if text.is_empty():
			text = "—"
		elif _held(actions):
			text += " (hold)"
		var cap := Settings.short_label(event) if item[1] != MOUSE_BUTTON_WHEEL_UP else "Wheel"
		var row_y := y + 6.0
		var anchor: Vector2 = item[0]
		var tone := _tone(actions)
		draw_polyline(PackedVector2Array([anchor, Vector2(x - 26, anchor.y), Vector2(x - 8, row_y - 5)]),
			Color(tone, 0.35 * a), 1.0, true)
		draw_circle(anchor, 2.5, Color(tone, 0.8 * a))
		var w := UiStyle.draw_key_cap(self, _font, Vector2(x, row_y), cap, UiStyle.SIZE_SMALL, a)
		var room := at.x + 326.0 - (x + w + 6.0)
		_label(Vector2(x + w + 6.0, row_y), UiStyle.fit(_font, text, UiStyle.SIZE_BODY, room), UiStyle.SIZE_BODY,
			Color(UiStyle.COLOR_TEXT, a))
		y += 36.0
	_label(at + Vector2(118, 284), UiStyle.fit(_font, "Mouse 4 / 5 are optional extras.", UiStyle.SIZE_SMALL, 208.0),
		UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_DIM, a))


# --- Controller -------------------------------------------------------------------

func _draw_pad(at: Vector2, a: float) -> void:
	_label(at + Vector2(0, 12), "CONTROLLER", UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_DIM, a))
	var c := at + Vector2(375, 196)
	var fill := Color(1, 1, 1, 0.05 * a)
	var edge := Color(UiStyle.COLOR_AURA, 0.35 * a)
	# Grips, then the body over them.
	for side in [-1.0, 1.0]:
		draw_circle(c + Vector2(side * 104, 52), 50, Color(0.05, 0.06, 0.09, 0.9 * a))
		draw_circle(c + Vector2(side * 104, 52), 50, fill)
		draw_arc(c + Vector2(side * 104, 52), 50, 0, TAU, 48, edge, 1.0, true)
	var body := Rect2(c + Vector2(-150, -66), Vector2(300, 120))
	draw_style_box(UiStyle.panel(Color(0.05, 0.06, 0.09, 0.95 * a), 48, edge), body)
	draw_style_box(UiStyle.panel(fill, 48, Color(0, 0, 0, 0)), body)
	# Shoulders and triggers.
	var lt := Rect2(c + Vector2(-142, -112), Vector2(66, 20))
	var rt := Rect2(c + Vector2(76, -112), Vector2(66, 20))
	var lb := Rect2(c + Vector2(-150, -86), Vector2(92, 14))
	var rb := Rect2(c + Vector2(58, -86), Vector2(92, 14))
	for r in [lt, rt, lb, rb]:
		draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_AURA, 0.12 * a), 6, edge), r)
	# Sticks, d-pad, face buttons, View / Menu.
	var ls := c + Vector2(-92, -22)
	var rs := c + Vector2(52, 24)
	var dpad := c + Vector2(-52, 24)
	var face := c + Vector2(92, -22)
	for s in [ls, rs]:
		draw_circle(s, 19, Color(UiStyle.COLOR_AURA, 0.10 * a))
		draw_arc(s, 19, 0, TAU, 32, edge, 1.0, true)
		draw_circle(s, 9, Color(UiStyle.COLOR_AURA, 0.18 * a))
	var arm := 9.0
	draw_rect(Rect2(dpad - Vector2(arm * 0.5, arm * 1.6), Vector2(arm, arm * 3.2)), Color(UiStyle.COLOR_AURA, 0.2 * a))
	draw_rect(Rect2(dpad - Vector2(arm * 1.6, arm * 0.5), Vector2(arm * 3.2, arm)), Color(UiStyle.COLOR_AURA, 0.2 * a))
	var face_at := {JOY_BUTTON_Y: face + Vector2(0, -19), JOY_BUTTON_X: face + Vector2(-19, 0),
		JOY_BUTTON_B: face + Vector2(19, 0), JOY_BUTTON_A: face + Vector2(0, 19)}
	for button: int in face_at:
		draw_circle(face_at[button], 9, Color(UiStyle.COLOR_AURA, 0.16 * a))
		draw_arc(face_at[button], 9, 0, TAU, 24, edge, 1.0, true)
		var glyph := Settings.event_label(_button(button))
		var gw := _font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL).x
		if gw <= 14.0:
			_label(face_at[button] + Vector2(-gw * 0.5, 4), glyph, UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_TEXT, a))
	var view := c + Vector2(-24, -34)
	var menu := c + Vector2(24, -34)
	for p in [view, menu]:
		draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_AURA, 0.18 * a), 4, edge), Rect2(p - Vector2(8, 4), Vector2(16, 8)))

	# [anchor, input event, side (-1 left / 1 right), what it does if no binding]
	var items := [
		[lt.get_center(), _axis(JOY_AXIS_TRIGGER_LEFT), -1, ""],
		[lb.get_center(), _button(JOY_BUTTON_LEFT_SHOULDER), -1, ""],
		[ls, null, -1, "Move  ·  click: " + _pad_names(_button(JOY_BUTTON_LEFT_STICK))],
		[dpad + Vector2(0, -arm * 1.2), _button(JOY_BUTTON_DPAD_UP), -1, ""],
		[dpad + Vector2(-arm * 1.2, 0), _button(JOY_BUTTON_DPAD_LEFT), -1, ""],
		[dpad + Vector2(arm * 1.2, 0), _button(JOY_BUTTON_DPAD_RIGHT), -1, ""],
		[dpad + Vector2(0, arm * 1.2), _button(JOY_BUTTON_DPAD_DOWN), -1, ""],
		[view, _button(JOY_BUTTON_BACK), -1, ""],
		[rt.get_center(), _axis(JOY_AXIS_TRIGGER_RIGHT), 1, ""],
		[rb.get_center(), _button(JOY_BUTTON_RIGHT_SHOULDER), 1, ""],
		[menu, _button(JOY_BUTTON_START), 1, ""],
		[face_at[JOY_BUTTON_Y], _button(JOY_BUTTON_Y), 1, ""],
		[face_at[JOY_BUTTON_X], _button(JOY_BUTTON_X), 1, ""],
		[face_at[JOY_BUTTON_B], _button(JOY_BUTTON_B), 1, ""],
		[face_at[JOY_BUTTON_A], _button(JOY_BUTTON_A), 1, ""],
		[rs, null, 1, "Look  ·  click: " + _pad_names(_button(JOY_BUTTON_RIGHT_STICK))],
	]
	for side in [-1, 1]:
		var mine: Array = items.filter(func(i: Array) -> bool: return i[2] == side)
		var y := at.y + 34.0
		var step := 308.0 / mine.size()
		for item: Array in mine:
			var event: InputEvent = item[1]
			var cap := Settings.event_label(event) if event else ("L Stick" if side < 0 else "R Stick")
			var text: String = item[3] if event == null else _pad_names(event)
			var actions := _actions_on(event, Settings.Device.CONTROLLER) if event else []
			var tone := _tone(actions) if event else COLOR_MOVE
			var row_y := y + 14.0
			var anchor: Vector2 = item[0]
			var cap_w := UiStyle.key_cap_width(_font, cap, UiStyle.SIZE_SMALL)
			var text_room := 214.0 - cap_w - 6.0
			text = UiStyle.fit(_font, text, UiStyle.SIZE_BODY, text_room)
			var text_w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_BODY).x
			var x: float
			var end: Vector2
			if side < 0:
				x = at.x + 222.0 - cap_w - 6.0 - text_w
				end = Vector2(at.x + 228.0, row_y - 5)
			else:
				x = at.x + 528.0
				end = Vector2(x - 6.0, row_y - 5)
			draw_polyline(PackedVector2Array([anchor, Vector2(lerpf(anchor.x, end.x, 0.55), end.y), end]),
				Color(tone, 0.32 * a), 1.0, true)
			draw_circle(anchor, 2.5, Color(tone, 0.8 * a))
			if side < 0:
				_label(Vector2(x, row_y), text, UiStyle.SIZE_BODY, Color(UiStyle.COLOR_TEXT, a))
				UiStyle.draw_key_cap(self, _font, Vector2(x + text_w + 6.0, row_y), cap, UiStyle.SIZE_SMALL, a)
			else:
				var w := UiStyle.draw_key_cap(self, _font, Vector2(x, row_y), cap, UiStyle.SIZE_SMALL, a)
				_label(Vector2(x + w + 6.0, row_y), text, UiStyle.SIZE_BODY, Color(UiStyle.COLOR_TEXT, a))
			y += step


## What a pad input does, in words, with the shared ones spelled out (the
## step key's tap / hold, interact's held Zetsu).
func _pad_names(event: InputEvent) -> String:
	var actions := _actions_on(event, Settings.Device.CONTROLLER)
	var words := PackedStringArray()
	for action: String in actions:
		match action:
			"dodge":
				words.append("Step (tap) · Sprint (hold)")
			"interact":
				if Settings.events_for(&"zetsu", Settings.Device.CONTROLLER).is_empty():
					words.append("Interact · hold: Zetsu")
				else:
					words.append("Interact")
			"guard":
				words.append("Guard / parry")
			_:
				var word: String = NAMES.get(action, action.capitalize())
				if action in HELD:
					word += " (hold)"
				if not words.has(word):
					words.append(word)
	return " · ".join(words) if not words.is_empty() else "—"


# --- Combinations ---------------------------------------------------------------

## Two columns of the combinations and shared inputs, as key caps.
func _draw_combos(at: Vector2, a: float) -> void:
	var s := Settings
	var pad := _shown == Settings.Device.CONTROLLER
	var g := s.hint_for(&"guard", _shown)
	var step := s.hint_for(&"dodge", _shown)
	var hatsu := s.hint_for(&"hatsu", _shown)
	var casts := ("%s+%s/%s/%s" % [hatsu, s.hint_for(&"attack", _shown), s.hint_for(&"kick", _shown), step]) if pad \
		else "%s/%s/%s" % [s.hint_for(&"hatsu_select_1", _shown), s.hint_for(&"hatsu_select_2", _shown), s.hint_for(&"hatsu_select_3", _shown)]
	var items: Array = [
		["tap / hold " + step, "aura step / sprint"],
		[casts, "cast Hatsu moves 1 / 2 / 3 (+" + g + ": feint)"],
		["hold " + s.hint_for(&"ko", _shown), "Ko, then strike / kick / heavy"],
		[s.hint_for(&"grab", _shown), "grab and throw"],
		[g + "+" + s.hint_for(&"kick", _shown), "axe kick"],
		[g + "+" + ("D-pad ↑↓" if pad else "Wheel"), "Ryu split"],
		[s.hint_for(&"ken", _shown), "Ken"],
		[s.hint_for(&"in", _shown), "In"],
		[s.hint_for(&"shu", _shown), "Shu"],
		[g + "+" + s.hint_for(&"attack", _shown), "throw a held object"],
	]
	draw_line(Vector2(at.x, at.y - 8), Vector2(at.x + DESIGN.x, at.y - 8), Color(UiStyle.COLOR_AURA, 0.08 * a))
	_label(at + Vector2(0, 8), "COMBINATIONS  ·  HOLDS", UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_DIM, a))
	var col_w := DESIGN.x / 2.0
	for i in items.size():
		var item: Array = items[i]
		var col := i % 2
		var row := i / 2
		var p := at + Vector2(col * col_w, 34.0 + row * 23.0)
		var w := UiStyle.draw_key_cap(self, _font, p, item[0], UiStyle.SIZE_SMALL, a)
		_label(p + Vector2(w + 8.0, 0), UiStyle.fit(_font, item[1], UiStyle.SIZE_BODY, col_w - w - 18.0),
			UiStyle.SIZE_BODY, Color(UiStyle.COLOR_TEXT, a))


# --- Helpers ----------------------------------------------------------------------

## Rebindable actions that `event` triggers on `device`, in Settings' order.
func _actions_on(event: InputEvent, device: int) -> Array:
	var out: Array = []
	if event == null:
		return out
	var key := Settings.event_to_string(event)
	for action: StringName in Settings.bindable_actions():
		for bound: InputEvent in Settings.events_for(action, device):
			if Settings.event_to_string(bound) == key:
				out.append(String(action))
				break
	return out


## The words for some actions on one key ("Move" once for the four).
func _names(actions: Array, joiner := "/") -> String:
	var words := PackedStringArray()
	for action: String in actions:
		var word: String = NAMES.get(action, action.capitalize())
		if not words.has(word):
			words.append(word)
	return joiner.join(words)


func _held(actions: Array) -> bool:
	for action: String in actions:
		if action in HELD:
			return true
	return false


func _tone(actions: Array) -> Color:
	for action: String in actions:
		if action in FIGHT:
			return COLOR_FIGHT
		if action in NEN:
			return COLOR_NEN
		if action in MOVE:
			return COLOR_MOVE
	return UiStyle.COLOR_DIM


func _label(at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


static func _key(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	return event


static func _button(index: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index as JoyButton
	return event


static func _axis(axis: int) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis as JoyAxis
	event.axis_value = 1.0
	return event
