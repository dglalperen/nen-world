class_name StoryDialogueBox
extends Control
## The mentor's text box: a dark, softly bordered panel low on the screen with
## a portrait kanji in a brush circle, the speaker's name and a typewriter
## line. Interact (or a click) finishes the line, then advances it. Choices
## appear as buttons under the line: up/down or 1-4 to pick, interact to
## confirm, or click.
##
## Tokens in a line become key caps for the live bindings: {ren}, {interact},
## {gyo}, {zetsu}, {move}, {sprint}, {jump}, ... (any action name).

signal advanced(skipped: bool, after: float)
signal chosen(index: int)

const COLOR_PANEL := Color(0.05, 0.06, 0.09, 0.9)
const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const BOX_SIZE := Vector2(980, 176)
const CHARS_PER_SECOND := 48.0
const KANJI_FONTS := ["Hiragino Mincho ProN", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho", "Hiragino Sans"]

## Seconds the box takes to fade in or out.
@export var fade_time := 0.22

var showing := false
## Counts lines shown, so a caller can tell whether its line is still up.
var line_serial := 0
var typing := false
## Choices on screen (empty = none).
var choices: Array = []
var selected := 0
## Testing: lines advance on their own this long after they finish typing
## (negative = wait for the player). Choices pick `auto_choice` then.
var auto_advance := -1.0
var auto_choice := 0
## Testing: multiplies the typewriter's speed.
var type_speed := 1.0

var _panel: PanelContainer
var _portrait: Control
var _portrait_kanji := ""
var _name: Label
var _text: RichTextLabel
var _hint: Label
var _choice_box: VBoxContainer
var _choice_buttons: Array[Button] = []
var _visible_chars := 0.0
var _total_chars := 0
var _done_time := 0.0
var _fade := 0.0
var _time := 0.0
var _tick := 0
var _mouse_before := Input.MOUSE_MODE_VISIBLE
var _kanji_font := SystemFont.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_kanji_font.font_names = PackedStringArray(KANJI_FONTS)
	_kanji_font.multichannel_signed_distance_field = true
	_build()
	modulate.a = 0.0
	visible = false


# --- API ----------------------------------------------------------------------

## Shows a line. `kanji` is drawn in the portrait circle (empty = no portrait).
func show_line(speaker: String, kanji: String, text: String) -> void:
	line_serial += 1
	_name.text = speaker.to_upper()
	_portrait_kanji = kanji
	_portrait.visible = not kanji.is_empty()
	_text.text = expand_tokens(text)
	_total_chars = _text.get_total_character_count()
	_visible_chars = 0.0
	_text.visible_characters = 0
	typing = true
	_done_time = 0.0
	_clear_choices()
	_text.custom_minimum_size.y = 78
	showing = true
	visible = true
	_hint.text = ""


## Shows buttons under the current line and waits for `chosen`.
func show_choices(options: Array) -> void:
	_clear_choices()
	choices = options
	selected = 0
	for i in options.size():
		var button := Button.new()
		button.text = "%d   %s" % [i + 1, options[i]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 34)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_choose.bind(i))
		button.mouse_entered.connect(func() -> void: selected = i; _refresh_choices())
		_choice_box.add_child(button)
		_choice_buttons.append(button)
	_refresh_choices()
	_text.custom_minimum_size.y = 0
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func hide_box() -> void:
	showing = false
	typing = false
	_clear_choices()


func is_waiting() -> bool:
	return showing and not typing and choices.is_empty()


## Replaces {action} tokens with key caps for the live bindings.
static func expand_tokens(text: String) -> String:
	var out := ""
	var i := 0
	while i < text.length():
		var open := text.find("{", i)
		if open < 0:
			out += text.substr(i)
			break
		var close := text.find("}", open)
		if close < 0:
			out += text.substr(i)
			break
		out += text.substr(i, open - i)
		out += key_cap(text.substr(open + 1, close - open - 1))
		i = close + 1
	return out


static func key_cap(action: String) -> String:
	var label := action
	if action == "move":
		label = Settings.move_hint()
	elif InputMap.has_action(action):
		label = Settings.hint(StringName(action))
	# A plate like UiStyle.draw_key_cap's (no synthetic bold: it smears small glyphs).
	return "[bgcolor=#dceaff30][color=#ffffff] %s [/color][/bgcolor]" % label


# --- Frame --------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_fade = move_toward(_fade, 1.0 if showing else 0.0, delta / fade_time)
	var eased := _fade * _fade * (3.0 - 2.0 * _fade)
	modulate.a = eased
	# Fit the panel to its content (choices come and go) and keep it on screen.
	var fit := _panel.get_combined_minimum_size()
	if absf(_panel.size.y - fit.y) > 0.5:
		_panel.size = Vector2(BOX_SIZE.x, fit.y)
	_panel.position.y = _panel_rest_y() + (1.0 - eased) * 14.0
	if _fade <= 0.0 and not showing:
		visible = false
		return
	if typing:
		_type(delta)
	elif showing:
		_done_time += delta
		if choices.is_empty():
			# Breathes gently once the line is done: this is how to go on.
			var blink := 0.6 + 0.4 * sin(_time * 4.0)
			_hint.text = "%s  continue  ▸" % Settings.hint(&"interact")
			_hint.modulate.a = blink
			if auto_advance >= 0.0 and _done_time >= auto_advance:
				_advance(false)
		else:
			var pad := Settings.active_device == Settings.Device.CONTROLLER
			_hint.text = "%s choose  ·  %s confirm" % ["Left Stick" if pad else "%s/%s or 1–%d" % [
				Settings.hint(&"move_forward"), Settings.hint(&"move_back"), choices.size()], Settings.hint(&"interact")]
			_hint.modulate.a = 0.9
			if auto_advance >= 0.0 and _done_time >= auto_advance + 0.3:
				_choose(clampi(auto_choice, 0, choices.size() - 1))
	_portrait.queue_redraw()


func _type(delta: float) -> void:
	var before := int(_visible_chars)
	var rate := CHARS_PER_SECOND * type_speed
	# A beat after sentence ends and dashes, a breath after commas.
	if before > 0 and before <= _total_chars:
		var c := _text.get_parsed_text().substr(before - 1, 1)
		if c in [".", "!", "?", "—", "…"]:
			rate *= 0.12
		elif c in [",", ";", ":"]:
			rate *= 0.3
	_visible_chars += delta * rate
	var now := int(_visible_chars)
	if now != before:
		_text.visible_characters = now
		_tick += now - before
		if _tick >= 3:
			_tick = 0
			StorySounds.play(&"type", -16.0)
	if now >= _total_chars:
		_finish_typing()


func _finish_typing() -> void:
	typing = false
	_text.visible_characters = -1
	_done_time = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not showing:
		return
	if not choices.is_empty():
		if event.is_action_pressed("move_forward") or event.is_action_pressed("ui_up"):
			selected = (selected - 1 + choices.size()) % choices.size()
			_refresh_choices()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("move_back") or event.is_action_pressed("ui_down"):
			selected = (selected + 1) % choices.size()
			_refresh_choices()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
			_choose(selected)
			get_viewport().set_input_as_handled()
		else:
			for i in mini(choices.size(), 6):
				if event.is_action_pressed("hatsu_select_%d" % (i + 1)):
					_choose(i)
					get_viewport().set_input_as_handled()
		return
	var pressed := event.is_action_pressed("interact") and not event.is_echo()
	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pressed = true
	if not pressed:
		return
	if typing:
		_finish_typing()
		advanced_skip_pending = true
	else:
		_advance(advanced_skip_pending)
	get_viewport().set_input_as_handled()


## True once the current line was cut short by a press (reported on advance).
var advanced_skip_pending := false


func _advance(skipped: bool) -> void:
	var after := _done_time
	advanced_skip_pending = false
	StorySounds.play(&"advance", -14.0)
	advanced.emit(skipped, after)


func _choose(index: int) -> void:
	if choices.is_empty():
		return
	StorySounds.play(&"choose", -10.0)
	_clear_choices()
	Input.mouse_mode = _mouse_before
	chosen.emit(index)


func _clear_choices() -> void:
	for button in _choice_buttons:
		button.queue_free()
	_choice_buttons.clear()
	choices = []


func _refresh_choices() -> void:
	for i in _choice_buttons.size():
		var on := i == selected
		_choice_buttons[i].add_theme_color_override("font_color", COLOR_TEXT if on else COLOR_DIM)
		_choice_buttons[i].add_theme_stylebox_override("normal", _box(Color(COLOR_AURA, 0.16 if on else 0.03), 8,
			Color(COLOR_AURA, 0.5 if on else 0.0)))


## Distance from the bottom of the screen to the top of the box.
func panel_top_offset() -> float:
	return get_viewport_rect().size.y - _panel_rest_y()


# --- Construction ---------------------------------------------------------------

func _panel_rest_y() -> float:
	return get_viewport_rect().size.y - maxf(_panel.size.y, BOX_SIZE.y) - 36.0


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _box(COLOR_PANEL, 14, Color(COLOR_AURA, 0.16), Vector2(22, 16)))
	_panel.custom_minimum_size = BOX_SIZE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_panel.resized.connect(_place)
	get_viewport().size_changed.connect(_place)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	_panel.add_child(row)

	_portrait = Control.new()
	_portrait.custom_minimum_size = Vector2(118, 118)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait.draw.connect(_draw_portrait)
	row.add_child(_portrait)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	row.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	_name = Label.new()
	_name.add_theme_font_size_override("font_size", 14)
	_name.add_theme_color_override("font_color", COLOR_AURA)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_name)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 13)
	_hint.add_theme_color_override("font_color", COLOR_DIM)
	header.add_child(_hint)

	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.custom_minimum_size = Vector2(0, 78)
	_text.add_theme_font_size_override("normal_font_size", 21)
	_text.add_theme_font_size_override("bold_font_size", 18)
	_text.add_theme_color_override("default_color", COLOR_TEXT)
	_text.add_theme_constant_override("line_separation", 6)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_text)

	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 4)
	column.add_child(_choice_box)
	var theme_ := Theme.new()
	theme_.set_stylebox("normal", "Button", _box(Color(1, 1, 1, 0.03), 8))
	theme_.set_stylebox("hover", "Button", _box(Color(COLOR_AURA, 0.16), 8, Color(COLOR_AURA, 0.5)))
	theme_.set_stylebox("pressed", "Button", _box(Color(COLOR_AURA, 0.24), 8, Color(COLOR_AURA, 0.6)))
	theme_.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme_.set_color("font_color", "Button", COLOR_TEXT)
	theme_.set_color("font_hover_color", "Button", Color.WHITE)
	theme_.set_font_size("font_size", "Button", 17)
	_choice_box.theme = theme_
	_place()


func _place() -> void:
	var view := get_viewport_rect().size
	_panel.size = Vector2(BOX_SIZE.x, 0)
	_panel.position = Vector2((view.x - _panel.size.x) * 0.5, _panel_rest_y())


func _draw_portrait() -> void:
	var c := _portrait.size * 0.5
	var r := minf(c.x, c.y) - 4.0
	# A broken brush ring, slowly breathing.
	var breathe := 0.5 + 0.5 * sin(_time * 1.3)
	_portrait.draw_circle(c, r, Color(0.09, 0.1, 0.15, 0.9))
	var segments := 48
	var points := PackedVector2Array()
	for i in segments + 1:
		var a := deg_to_rad(110.0) + TAU * 0.9 * i / segments
		points.append(c + Vector2(cos(a), sin(a)) * (r + 0.8 * sin(i * 0.7)))
	var widths := 3.0 + breathe * 0.6
	_portrait.draw_polyline(points, Color(COLOR_AURA, 0.55), widths, true)
	if not _portrait_kanji.is_empty():
		var size := 58
		var text_size := _kanji_font.get_string_size(_portrait_kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		var at := c + Vector2(-text_size.x * 0.5, size * 0.36)
		_portrait.draw_string(_kanji_font, at + Vector2(0, 2), _portrait_kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.5))
		_portrait.draw_string(_kanji_font, at, _portrait_kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size, COLOR_AURA)


static func _box(color: Color, radius: int, border := Color(0, 0, 0, 0), padding := Vector2(12, 6)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(1)
	return box
