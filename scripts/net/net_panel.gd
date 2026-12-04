class_name NetPanel
extends VBoxContainer
## Host / join controls, the games found on the LAN, the session's status
## and who is in it (with their ping; the host can remove a player). Used by
## the start screen and the pause menu's Multiplayer page; styled by the
## surrounding theme, plus the text fields here.
##
## While it is shown and there is no session it looks for games on the
## local network (NetDiscovery): each shows its host, players and cap, mode
## and version, with a Join button (off, with the reason, when it is full or
## runs another version). Joining by address stays below the list.
##
## `about_to_connect` fires just before hosting or joining, so the start
## screen can drop into free training first.

signal about_to_connect

const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const COLOR_WARN := Color(1.0, 0.72, 0.5)
const COLOR_TEXT := Color(0.94, 0.96, 1.0)

## Smaller layout for the start screen.
var compact := false
## The start screen starts free training before connecting: no gate there.
var ignore_gate := false

var _name: LineEdit
var _host_port: LineEdit
var _cap: OptionButton
var _address: LineEdit
var _join_port: LineEdit
var _host_button: Button
var _join_button: Button
var _leave_button: Button
var _pvp: CheckBox
var _pvp_note: Label
var _sim: CheckBox
var _status: Label
var _people: VBoxContainer
var _gate: Label
var _games: VBoxContainer
var _games_title: Label
var _host_box: Control
var _join_box: Control
var _inputs: Array[Control] = []
var _looking := false
var _refresh_clock := 0.0


func _ready() -> void:
	add_theme_constant_override("separation", 7 if compact else 11)
	theme = _field_theme()
	_gate = _text("", 13, COLOR_WARN)
	_gate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_gate)
	var story := _text("The apprenticeship (story) is single-player. Playing together is free training: everything unlocked, the same valley.", 12, COLOR_DIM)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(story)

	_name = _field("Your name", Net.player_name if Net.player_name != "" else Net.default_name(), Net.NAME_LENGTH)
	_row(self, "Name", _name)

	_join_box = VBoxContainer.new()
	(_join_box as VBoxContainer).add_theme_constant_override("separation", 7)
	add_child(_join_box)
	_games_title = _text("Games on your network", 15, COLOR_AURA)
	_join_box.add_child(_games_title)
	_games = VBoxContainer.new()
	_games.add_theme_constant_override("separation", 4)
	_join_box.add_child(_games)
	_join_box.add_child(_text("Or join by address", 13, COLOR_DIM))
	_address = _field("IP address", Net.last_ip, 64)
	_row(_join_box, "Address", _address)
	_join_port = _field("Port", str(Net.last_port), 5)
	_join_button = _button("Join", _on_join)
	_row(_join_box, "Port", _join_port, _join_button, false)

	_host_box = VBoxContainer.new()
	(_host_box as VBoxContainer).add_theme_constant_override("separation", 7)
	add_child(_host_box)
	_host_box.add_child(_text("Host a valley", 15, COLOR_AURA))
	_host_port = _field("Port", str(Net.last_port), 5)
	_host_button = _button("Host", _on_host)
	_row(_host_box, "Port", _host_port, _host_button, false)
	_cap = OptionButton.new()
	for n in range(Net.CAP_MIN, Net.CAP_MAX + 1):
		_cap.add_item("%d players" % n, n)
	_cap.select(Net.max_players - Net.CAP_MIN)
	_cap.item_selected.connect(func(i: int) -> void: Net.set_max_players(_cap.get_item_id(i)))
	_row(_host_box, "Up to", _cap, null, false)
	_pvp = CheckBox.new()
	_pvp.text = "Sparring between players"
	_pvp.button_pressed = Net.pvp
	_pvp.tooltip_text = "Blows and Hatsu reach other players. Each player's own aura and guard decide what lands; at zero health they yield, then stand."
	_pvp.toggled.connect(func(on: bool) -> void: Net.set_pvp(on))
	add_child(_pvp)
	_pvp_note = _text("", 12, COLOR_DIM)
	_pvp_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_pvp_note)

	_status = _text("", 13, COLOR_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_people = VBoxContainer.new()
	_people.add_theme_constant_override("separation", 3)
	add_child(_people)
	_leave_button = _button("Leave session", func() -> void: Net.leave())
	add_child(_leave_button)
	_sim = CheckBox.new()
	_sim.text = "Debug: simulate a bad network (+%d ms, %d %% loss)" % [Net.SIM_LATENCY_MS, roundi(Net.SIM_LOSS * 100.0)]
	_sim.tooltip_text = "Delays this machine's incoming traffic and drops some of it, to test how play holds up."
	_sim.add_theme_font_size_override("font_size", 12)
	_sim.button_pressed = Net.simulate
	_sim.toggled.connect(func(on: bool) -> void: Net.set_simulation(on))
	add_child(_sim)
	Net.state_changed.connect(func(_s: int) -> void: refresh())
	Net.roster_changed.connect(refresh)
	Net.rules_changed.connect(refresh)
	Net.pings_changed.connect(_fill_people)
	Net.notice.connect(func(text: String) -> void: _status.text = text)
	Net.discovery.games_changed.connect(_fill_games)
	refresh()
	_fill_games()


## Re-reads the session and whether multiplayer is allowed right now.
func refresh() -> void:
	var allowed := ignore_gate or Net.can_play()
	var busy := Net.state != Net.State.OFFLINE
	_gate.visible = not allowed
	_gate.text = "Multiplayer is open in Free training. The apprenticeship is a single-player story."
	if busy:
		# Show the session as it is (it may have been started elsewhere).
		_name.text = Net.player_name
		_host_port.text = str(Net.last_port)
		_join_port.text = str(Net.last_port)
		if not Net.is_host:
			_address.text = Net.last_ip
	elif _name.text.is_empty():
		_name.text = Net.player_name if Net.player_name != "" else Net.default_name()
	for control in _inputs:
		if control is LineEdit:
			(control as LineEdit).editable = allowed and not busy
	_host_button.disabled = not allowed or busy
	_join_button.disabled = not allowed or busy
	_cap.disabled = not allowed or (busy and not Net.is_host)
	_cap.select(Net.max_players - Net.CAP_MIN)
	_join_box.visible = not busy
	_host_box.visible = not busy or Net.is_host
	_leave_button.visible = busy
	_pvp.set_pressed_no_signal(Net.pvp)
	_pvp.disabled = not allowed or (busy and not Net.is_host)
	_pvp_note.text = ("Set by the host." if busy and not Net.is_host
		else "Blows and Hatsu reach other players; at zero health a player yields.")
	_sim.set_pressed_no_signal(Net.simulate)
	var lines := PackedStringArray()
	match Net.state:
		Net.State.HOSTING:
			var addresses := Net.local_addresses()
			lines.append("Hosting on port %d: friends on your network see it in their list, or join with %s." % [Net.last_port,
				", ".join(addresses) if not addresses.is_empty() else "this computer's IP"])
			lines.append("Over the internet, forward UDP port %d on your router." % Net.last_port)
			if not Net.discovery.answering:
				lines.append("(Another game on this computer already answers LAN searches: join this one by address.)")
		Net.State.CONNECTING:
			lines.append("Connecting to %s…" % Net._join_target)
		Net.State.RECONNECTING:
			lines.append("Connection lost: trying again for a few seconds…")
		Net.State.OFFLINE:
			if Net.last_error != "":
				lines.append(Net.last_error)
	_status.text = "\n".join(lines)
	_status.add_theme_color_override("font_color", COLOR_WARN if Net.state == Net.State.OFFLINE and Net.last_error != "" else COLOR_DIM)
	_fill_people()


func _process(delta: float) -> void:
	var want := is_visible_in_tree() and Net.state == Net.State.OFFLINE
	if want != _looking:
		_looking = want
		Net.discovery.look(want)
	_refresh_clock -= delta
	if _refresh_clock <= 0.0 and _looking:
		_refresh_clock = 1.0
		if Net.discovery.games.is_empty():
			_fill_games()


func _exit_tree() -> void:
	if _looking:
		Net.discovery.look(false)
		_looking = false


## The LAN list.
func _fill_games() -> void:
	if _games == null:
		return
	for child in _games.get_children():
		child.queue_free()
	var found := Net.discovery.list()
	if found.is_empty():
		var empty := _text("Looking for games on your network…" if _looking else "—", 13, COLOR_DIM)
		_games.add_child(empty)
		return
	for game: Dictionary in found:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 0)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(_text("%s's valley" % game.name, 15, COLOR_TEXT))
		var detail := "%d/%d players  ·  %s  ·  %s" % [game.players, game.max, game.mode,
			"sparring on" if game.pvp else "sparring off"]
		column.add_child(_text(detail, 12, COLOR_DIM))
		column.add_child(_text("%s:%d" % [game.address, game.port], 11, Color(COLOR_DIM, 0.7)))
		row.add_child(column)
		var reason := join_blocker(game)
		var button := _button("Join" if reason == "" else reason, _on_join_game.bind(game))
		button.disabled = reason != "" or Net.state != Net.State.OFFLINE or not (ignore_gate or Net.can_play())
		button.custom_minimum_size = Vector2(110, 0)
		if reason != "":
			button.tooltip_text = Net.version_message(int(game.protocol), Net.PROTOCOL) if reason == "Other version" else "The valley is full."
		row.add_child(button)
		_games.add_child(row)


## Why a listed game can't be joined ("" if it can).
static func join_blocker(game: Dictionary) -> String:
	if int(game.get("protocol", -1)) != Net.PROTOCOL:
		return "Other version"
	if int(game.get("players", 0)) >= int(game.get("max", 0)):
		return "Full"
	return ""


## Who is in the session, with pings; the host's Remove buttons.
func _fill_people() -> void:
	if _people == null:
		return
	for child in _people.get_children():
		child.queue_free()
	var ids: Array = Net.roster.keys()
	ids.sort()
	for id: int in ids:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var me: bool = id == Net.my_id()
		var label := _text(("● " if me else "○ ") + str(Net.roster[id]) + ("  (host)" if id == 1 else "") + ("  (you)" if me else ""),
			14, COLOR_AURA if me else COLOR_TEXT)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if id != 1:
			var ping := Net.ping_ms(id)
			row.add_child(_text("%d ms" % ping if ping >= 0 else "… ms", 12, NetHud.ping_color(ping)))
		if Net.is_host and id != 1:
			var kick := _button("Remove", func() -> void: Net.kick(id))
			kick.custom_minimum_size = Vector2(90, 28)
			kick.tooltip_text = "Removes %s from the valley for this session." % Net.roster[id]
			row.add_child(kick)
		_people.add_child(row)


func _on_host() -> void:
	about_to_connect.emit()
	Net.host(_port(_host_port), _name.text, _cap.get_selected_id())


func _on_join() -> void:
	about_to_connect.emit()
	Net.join(_address.text, _port(_join_port), _name.text)


func _on_join_game(game: Dictionary) -> void:
	_address.text = str(game.address)
	_join_port.text = str(game.port)
	about_to_connect.emit()
	Net.join(str(game.address), int(game.port), _name.text)


static func _port(field: LineEdit) -> int:
	var value := field.text.strip_edges()
	return clampi(int(value), 1024, 65535) if value.is_valid_int() else Net.DEFAULT_PORT


func _row(parent: Control, caption: String, field: Control, button: Button = null, expand := true) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := _text(caption, 14, COLOR_DIM)
	label.custom_minimum_size = Vector2(70 if compact else 90, 0)
	row.add_child(label)
	if expand:
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(field)
	else:
		field.custom_minimum_size.x = 110 if field is LineEdit else 150
		row.add_child(field)
		var filler := Control.new()
		filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(filler)
	if button:
		button.custom_minimum_size = Vector2(110, 0)
		row.add_child(button)
	parent.add_child(row)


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
