class_name NetHud
extends CanvasLayer
## Multiplayer overlay: short toasts (joins, leaves, connection trouble) at
## the top of the screen, and while in a session a small list of who is in
## the valley, top right, with each one's ping. Created by Net on first use.

const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const TOAST_TIME := 4.0
const MAX_TOASTS := 4

var _toasts: VBoxContainer
var _list_panel: PanelContainer
var _list: VBoxContainer
var _title: Label
var _refresh := 0.0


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
	_list_panel.visible = false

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


func _rebuild() -> void:
	_list_panel.visible = Net.online
	if not Net.online:
		return
	_title.text = ("HOSTING" if Net.is_host else "IN THE VALLEY") + "  ·  %d/%d  ·  %s" % [Net.roster.size(),
		Net.MAX_PLAYERS, "sparring on" if Net.pvp else "sparring off"]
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
		var ping := Net.ping_ms(id)
		var info := "host" if id == 1 else ""
		if not me and ping >= 0 and (Net.is_host or id == 1):
			info = ("%s  %d ms" % [info, ping]).strip_edges()
		row.add_child(_label(info, 12, COLOR_DIM))
		_list.add_child(row)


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
