class_name NetPanel
extends VBoxContainer
## Host / join controls (name, port, address), the session's status and who
## is in it. Used by the start screen and the pause menu's Multiplayer page;
## styled by the surrounding theme, plus the text fields here.
##
## `about_to_connect` fires just before hosting or joining, so the start
## screen can drop into free training first.

signal about_to_connect

const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const COLOR_WARN := Color(1.0, 0.72, 0.5)

## Smaller layout for the start screen.
var compact := false
## The start screen starts free training before connecting: no gate there.
var ignore_gate := false

var _name: LineEdit
var _host_port: LineEdit
var _address: LineEdit
var _join_port: LineEdit
var _host_button: Button
var _join_button: Button
var _leave_button: Button
var _pvp: CheckBox
var _pvp_note: Label
var _status: Label
var _people: Label
var _gate: Label
var _inputs: Array[Control] = []


func _ready() -> void:
	add_theme_constant_override("separation", 8 if compact else 12)
	theme = _field_theme()
	_gate = _text("", 13, COLOR_WARN)
	_gate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_gate)

	_name = _field("Your name", Net.player_name, Net.NAME_LENGTH)
	_row("Name", _name)
	add_child(_text("Host a valley", 15, COLOR_AURA))
	_host_port = _field("Port", str(Net.last_port), 5)
	_host_button = _button("Host", _on_host)
	_row("Port", _host_port, _host_button, false)
	_pvp = CheckBox.new()
	_pvp.text = "Sparring between players"
	_pvp.button_pressed = Net.pvp
	_pvp.tooltip_text = "Blows and Hatsu reach other players. Each player's own aura and guard decide what lands; at zero health they yield, then stand."
	_pvp.toggled.connect(func(on: bool) -> void: Net.set_pvp(on))
	add_child(_pvp)
	_pvp_note = _text("", 12, COLOR_DIM)
	_pvp_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_pvp_note)
	add_child(_text("Join a friend", 15, COLOR_AURA))
	_address = _field("IP address", Net.last_ip, 64)
	_row("Address", _address)
	_join_port = _field("Port", str(Net.last_port), 5)
	_join_button = _button("Join", _on_join)
	_row("Port", _join_port, _join_button, false)
	_leave_button = _button("Leave session", func() -> void: Net.leave())
	add_child(_leave_button)
	_status = _text("", 13, COLOR_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_people = _text("", 14, Color(0.94, 0.96, 1.0))
	add_child(_people)
	Net.state_changed.connect(func(_s: int) -> void: refresh())
	Net.roster_changed.connect(refresh)
	Net.rules_changed.connect(refresh)
	Net.notice.connect(func(text: String) -> void: _status.text = text)
	refresh()


## Re-reads the session and whether multiplayer is allowed right now.
func refresh() -> void:
	var allowed := ignore_gate or Net.can_play()
	var busy := Net.state != Net.State.OFFLINE
	_gate.visible = not allowed
	if busy:
		# Show the session as it is (it may have been started elsewhere).
		_name.text = Net.player_name
		_host_port.text = str(Net.last_port)
		_join_port.text = str(Net.last_port)
		if not Net.is_host:
			_address.text = Net.last_ip
	elif _name.text.is_empty():
		_name.text = Net.player_name
	_gate.text = "Multiplayer is open in Free training. The apprenticeship is a single-player story."
	for control in _inputs:
		if control is LineEdit:
			(control as LineEdit).editable = allowed and not busy
	_host_button.disabled = not allowed or busy
	_join_button.disabled = not allowed or busy
	_leave_button.visible = busy
	_pvp.set_pressed_no_signal(Net.pvp)
	_pvp.disabled = not allowed or (busy and not Net.is_host)
	_pvp_note.text = ("Set by the host." if busy and not Net.is_host
		else "Blows and Hatsu reach other players; at zero health a player yields.")
	var lines := PackedStringArray()
	if Net.state == Net.State.HOSTING:
		var addresses := Net.local_addresses()
		lines.append("Hosting on port %d. Friends join with %s." % [Net.last_port,
			", ".join(addresses) if not addresses.is_empty() else "this computer's IP"])
		lines.append("Over the internet, forward UDP port %d on your router." % Net.last_port)
	elif Net.state == Net.State.CONNECTING:
		lines.append("Connecting…")
	if not lines.is_empty():
		_status.text = "\n".join(lines)
	var names := PackedStringArray()
	var ids: Array = Net.roster.keys()
	ids.sort()
	for id: int in ids:
		names.append(("● " if id == Net.my_id() else "○ ") + str(Net.roster[id]) + ("  (host)" if id == 1 else ""))
	_people.text = "\n".join(names)


func _on_host() -> void:
	about_to_connect.emit()
	Net.host(_port(_host_port), _name.text)


func _on_join() -> void:
	about_to_connect.emit()
	Net.join(_address.text, _port(_join_port), _name.text)


static func _port(field: LineEdit) -> int:
	var value := field.text.strip_edges()
	return clampi(int(value), 1024, 65535) if value.is_valid_int() else Net.DEFAULT_PORT


func _row(caption: String, field: Control, button: Button = null, expand := true) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := _text(caption, 14, COLOR_DIM)
	label.custom_minimum_size = Vector2(70 if compact else 90, 0)
	row.add_child(label)
	if expand:
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(field)
	else:
		field.custom_minimum_size.x = 110
		row.add_child(field)
		var filler := Control.new()
		filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(filler)
	if button:
		button.custom_minimum_size = Vector2(110, 0)
		row.add_child(button)
	add_child(row)


func _field(placeholder: String, value: String, max_length: int) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.text = value
	field.max_length = max_length
	field.custom_minimum_size = Vector2(0, 34)
	field.select_all_on_focus = true
	_inputs.append(field)
	return field


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 36)
	button.pressed.connect(action)
	return button


func _text(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


static func _field_theme() -> Theme:
	var theme := Theme.new()
	for state in ["normal", "focus", "read_only"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1, 1, 1, 0.05 if state != "read_only" else 0.02)
		box.set_corner_radius_all(6)
		box.content_margin_left = 10
		box.content_margin_right = 10
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		if state == "focus":
			box.bg_color = Color(0, 0, 0, 0)
			box.border_color = Color(COLOR_AURA, 0.6)
			box.set_border_width_all(1)
		theme.set_stylebox(state, "LineEdit", box)
	theme.set_color("font_color", "LineEdit", Color(0.94, 0.96, 1.0))
	theme.set_color("font_placeholder_color", "LineEdit", Color(COLOR_DIM, 0.6))
	theme.set_color("font_uneditable_color", "LineEdit", Color(COLOR_DIM, 0.7))
	theme.set_color("caret_color", "LineEdit", COLOR_AURA)
	theme.set_color("selection_color", "LineEdit", Color(COLOR_AURA, 0.25))
	return theme
