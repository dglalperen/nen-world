class_name NetHud
extends CanvasLayer
## Multiplayer overlay: short toasts (joins, leaves, connection trouble) at
## the top of the screen; while in a session the player list, top right, with
## each one's ping to the host (and the host's link quality), and the chat,
## bottom left: Enter opens a line, Enter sends, Esc closes. While the line
## is open the game's keys are put aside (polled input would still walk the
## player) and given back when it closes. Created by Net on first use.

const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const TOAST_TIME := 4.0
const MAX_TOASTS := 4
const CHAT_LINES := 7
const CHAT_TIME := 12.0
const COLOR_GOOD := Color(0.62, 0.9, 0.66)
const COLOR_FAIR := Color(1.0, 0.86, 0.5)
const COLOR_BAD := Color(1.0, 0.55, 0.5)

var _toasts: VBoxContainer
var _list_panel: PanelContainer
var _list: VBoxContainer
var _title: Label
var _refresh := 0.0
var _hint: Label
var _chat_log: VBoxContainer
var _chat_input: LineEdit
## Keyboard events taken off the game's actions while typing: action -> events.
var _suspended := {}

var chatting: bool:
	get: return _chat_input != null and _chat_input.visible


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_toasts = VBoxContainer.new()
	_toasts.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toasts.offset_left = -260
	_toasts.offset_right = 260
	_toasts.offset_top = 72 # Below the control hints (one compact row).
	_toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	_toasts.add_theme_constant_override("separation", 6)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toasts)

	_list_panel = PanelContainer.new()
	_list_panel.add_theme_stylebox_override("panel", _box(Color(0.05, 0.06, 0.09, 0.62), 10, Color(COLOR_AURA, 0.12)))
	_list_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_list_panel.offset_left = -236
	_list_panel.offset_right = -18
	_list_panel.offset_top = 64 # Below the control hints (one compact row).
	_list_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_list_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_list_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	_list_panel.add_child(column)
	_title = _label("", 12, COLOR_DIM)
	column.add_child(_title)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	column.add_child(_list)
	_hint = _label("Enter chat  ·  J bow  ·  K wave", 11, Color(COLOR_DIM, 0.8))
	column.add_child(_hint)
	_list_panel.visible = false

	_chat_log = VBoxContainer.new()
	_chat_log.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_chat_log.offset_left = 22
	_chat_log.offset_right = 22 + 520
	# Above the HUD's bottom panels.
	_chat_log.offset_top = -440
	_chat_log.offset_bottom = -276
	_chat_log.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_chat_log.alignment = BoxContainer.ALIGNMENT_END
	_chat_log.add_theme_constant_override("separation", 2)
	_chat_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_chat_log)
	_chat_input = LineEdit.new()
	_chat_input.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_chat_input.offset_left = 22
	_chat_input.offset_right = 22 + 520
	_chat_input.offset_top = -268
	_chat_input.offset_bottom = -234
	_chat_input.max_length = Net.CHAT_LENGTH
	_chat_input.placeholder_text = "Say something  ·  /bow  /wave  ·  Enter sends, Esc closes"
	_chat_input.add_theme_stylebox_override("normal", _box(Color(0.05, 0.06, 0.09, 0.82), 8, Color(COLOR_AURA, 0.35)))
	_chat_input.add_theme_stylebox_override("focus", _box(Color(0.05, 0.06, 0.09, 0.82), 8, Color(COLOR_AURA, 0.55)))
	_chat_input.add_theme_color_override("font_color", COLOR_TEXT)
	_chat_input.add_theme_color_override("font_placeholder_color", Color(COLOR_DIM, 0.7))
	_chat_input.add_theme_font_size_override("font_size", 15)
	_chat_input.visible = false
	_chat_input.text_submitted.connect(_on_chat_submitted)
	_chat_input.gui_input.connect(_on_chat_gui_input)
	root.add_child(_chat_input)

	Net.chat_received.connect(_on_chat)
	Net.pings_changed.connect(_rebuild)

	Net.roster_changed.connect(_rebuild)
	Net.rules_changed.connect(_rebuild)
	Net.state_changed.connect(func(_s: int) -> void: _rebuild())
	_rebuild()


## Screen y of the roster's lower edge (0 while it's hidden), so other
## top-right notes (progress toasts) can sit under it.
func list_bottom() -> float:
	if _list_panel == null or not _list_panel.visible:
		return 0.0
	return _list_panel.get_global_rect().end.y


func toast(text: String) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0.05, 0.06, 0.09, 0.78), 8, Color(COLOR_AURA, 0.16)))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := _label(text, 15, COLOR_TEXT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	panel.set_meta("age", 0.0)
	_toasts.add_child(panel)
	while _toasts.get_child_count() > MAX_TOASTS:
		var oldest := _toasts.get_child(0)
		_toasts.remove_child(oldest)
		oldest.queue_free()


func _process(delta: float) -> void:
	for child in _toasts.get_children():
		var panel := child as Control
		var age: float = panel.get_meta("age") + delta
		panel.set_meta("age", age)
		panel.modulate.a = clampf(age / 0.2, 0.0, 1.0) * clampf((TOAST_TIME - age) / 0.6, 0.0, 1.0)
		if age >= TOAST_TIME:
			panel.queue_free()
	_refresh -= delta
	if _refresh <= 0.0 and _list_panel.visible:
		_refresh = 1.0
		_rebuild()
	for child in _chat_log.get_children():
		var line := child as Control
		var age: float = line.get_meta("age") + delta
		line.set_meta("age", age)
		line.modulate.a = 1.0 if chatting else clampf((CHAT_TIME - age) / 1.5, 0.0, 1.0)
	if chatting and not Net.online:
		close_chat()


# --- Chat -----------------------------------------------------------------------------------

## Opens the chat line (Enter, in a session).
func open_chat() -> void:
	if chatting:
		return
	_suspend_game_keys(true)
	_chat_input.text = ""
	_chat_input.visible = true
	_chat_input.grab_focus()


func close_chat() -> void:
	if not chatting:
		return
	_chat_input.release_focus()
	_chat_input.visible = false
	_suspend_game_keys(false)


func _on_chat_submitted(text: String) -> void:
	close_chat()
	Net.say(text)


func _on_chat_gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		close_chat()
		_chat_input.accept_event()


## Adds a line to the log: "Name: text".
func add_chat_line(who: String, text: String, me := false) -> void:
	var line := RichTextLabel.new()
	line.bbcode_enabled = false
	line.fit_content = true
	line.scroll_active = false
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(520, 0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_size_override("normal_font_size", 15)
	line.add_theme_color_override("default_color", COLOR_TEXT)
	line.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	line.add_theme_constant_override("shadow_offset_x", 1)
	line.add_theme_constant_override("shadow_offset_y", 1)
	line.push_color(COLOR_AURA if me else Color(1.0, 0.9, 0.7))
	line.add_text(who + ": ")
	line.pop()
	line.add_text(text)
	line.set_meta("age", 0.0)
	_chat_log.add_child(line)
	while _chat_log.get_child_count() > CHAT_LINES:
		var oldest := _chat_log.get_child(0)
		_chat_log.remove_child(oldest)
		oldest.queue_free()


func _on_chat(id: int, who: String, text: String) -> void:
	add_chat_line(who, text, id == Net.my_id())


## Takes the keyboard off the game's actions while typing (and gives it back).
func _suspend_game_keys(on: bool) -> void:
	if on:
		_suspended.clear()
		for action: StringName in InputMap.get_actions():
			if String(action).begins_with("ui_"):
				continue
			var keys: Array = []
			for event in InputMap.action_get_events(action):
				if event is InputEventKey:
					keys.append(event)
			if keys.is_empty():
				continue
			_suspended[action] = keys
			for event: InputEvent in keys:
				InputMap.action_erase_event(action, event)
			if Input.is_action_pressed(action):
				Input.action_release(action)
	else:
		for action: StringName in _suspended:
			if not InputMap.has_action(action):
				continue
			for event: InputEvent in _suspended[action]:
				if not InputMap.action_has_event(action, event):
					InputMap.action_add_event(action, event)
		_suspended.clear()


func _exit_tree() -> void:
	_suspend_game_keys(false)


func _rebuild() -> void:
	_list_panel.visible = Net.online
	if not Net.online:
		return
	_title.text = ("HOSTING" if Net.is_host else "IN THE VALLEY") + "  ·  %d/%d  ·  %s" % [Net.roster.size(),
		Net.max_players, "sparring on" if Net.pvp else "sparring off"]
	for child in _list.get_children():
		child.queue_free()
	var ids: Array = Net.roster.keys()
	ids.sort()
	for id: int in ids:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var me: bool = id == Net.my_id()
		var name_label := _label(("● " if me else "○ ") + str(Net.roster[id]) + ("  (you)" if me else ""), 14,
			COLOR_AURA if me else COLOR_TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		if id == 1:
			row.add_child(_label("host", 12, COLOR_DIM))
		var ping := Net.ping_ms(id)
		if id != 1:
			row.add_child(_label("%d ms" % ping if ping >= 0 else "… ms", 12, ping_color(ping)))
		_list.add_child(row)


static func ping_color(ping: int) -> Color:
	if ping < 0:
		return COLOR_DIM
	if ping < 90:
		return COLOR_GOOD
	return COLOR_FAIR if ping < 180 else COLOR_BAD


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _box(color: Color, radius: int, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(1)
	return box
