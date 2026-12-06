class_name IslandCasePanel
extends CanvasLayer
## The slip case (`island_case`, held; I / Share on a pad): a dark glass
## sheet over the paused game with two pages.
##
## - Pockets: the 32 pockets as a grid of slip faces, the loose slips under
##   them with their timers, and a detail pane for the slip under the cursor:
##   its kanji large, name, rarity, kind and the line written on it, with
##   what can be done: Enter / A pocket a loose slip or use a working,
##   X / Y take a slip back out (it turns loose again).
## - Register: every treasure of the register; held ones show their face and
##   line, missing ones the sealed back and, once learned (IslandGuide), the
##   line saying where they are found.
##
## Using a working opens a short chooser in the detail pane: a place for a
## ferry (only places walked), a visitor for a trace, the locked or nearest
## visitor in reach for a glance or a lift, a slip for a census, a confirm
## for workings used on oneself. The choice goes to Island.request_working;
## a refusal says why in the pane and nothing is spent.
##
## Keys: arrows / WASD / d-pad move, Q / E or LB / RB turn the page, Enter /
## A act, X / Y take out, Esc / B / the case key close. The mouse hovers and
## clicks (right click takes out). Pauses like the journal in single player
## (never online); scales like the HUD (Settings.hud_scale), shrunk to fit.

signal used(slip_id: StringName, target: String, result: Dictionary)

const BASE := Vector2(840, 520)
const MARGIN := 24.0
const CELL := Vector2(52, 70)
const GAP := 8.0
const COLS := 8
const GRID_AT := Vector2(26, 92)
const LOOSE_Y := 92.0 + 4.0 * 78.0 + 34.0
const PANE_X := 560.0
const REG_COLS := 5
const REG_CELL := Vector2(98, 92)

enum Page { POCKETS, REGISTER }

var page := Page.POCKETS
var session: Object

var _sheet: Control
var _open := false
var _alpha := 0.0
var _resume_capture := false
var _paused_it := false
var _cursor := 0
var _reg_cursor := 0
## Working chooser: [{label, target, ctx, enabled}] while choosing.
var _choices: Array[Dictionary] = []
var _choice := 0
var _choosing: StringName = &""
var _message := ""
var _message_t := 0.0
var _last_view := Vector2.ZERO
var _last_scale := -1.0
## Clickable rects (sheet space): [{kind, index, rect}].
var _hits: Array[Dictionary] = []


func _ready() -> void:
	layer = 64
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sheet = Control.new()
	_sheet.name = "CaseSheet"
	_sheet.size = BASE
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.draw.connect(_draw_sheet)
	_sheet.gui_input.connect(_on_sheet_input)
	add_child(_sheet)
	visible = false


func is_open() -> bool:
	return _open


func open(on_page := Page.POCKETS) -> void:
	if _open or _case() == null:
		return
	_open = true
	page = on_page
	_choices.clear()
	_choosing = &""
	_message = ""
	_cursor = _first_filled()
	_resume_capture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_paused_it = not _online() and not get_tree().paused
	if _paused_it:
		get_tree().paused = true
	visible = true
	_last_scale = -1.0
	UiSounds.open()


func close() -> void:
	if not _open:
		return
	_open = false
	if _paused_it and not _menu_open():
		get_tree().paused = false
	_paused_it = false
	if _resume_capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	UiSounds.close()


func toggle() -> void:
	if _open:
		close()
	else:
		open()


# --- Input ----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouse:
		return # The sheet's own gui_input.
	if not event.is_pressed():
		if event is InputEventKey or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	if event.is_echo() and not _pressed(event, [&"ui_up", &"ui_down", &"ui_left", &"ui_right"]):
		get_viewport().set_input_as_handled()
		return
	var handled := true
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"menu") or _joy(event, JOY_BUTTON_B):
		if not _choosing.is_empty():
			_end_choosing()
		else:
			close()
	elif event.is_action_pressed(&"island_case"):
		close()
	elif _key(event, KEY_Q) or _joy(event, JOY_BUTTON_LEFT_SHOULDER):
		_turn(-1)
	elif _key(event, KEY_E) or _joy(event, JOY_BUTTON_RIGHT_SHOULDER):
		_turn(1)
	elif _key(event, KEY_X) or _joy(event, JOY_BUTTON_Y):
		_take_out()
	elif event.is_action_pressed(&"ui_accept") or _joy(event, JOY_BUTTON_A):
		_activate()
	elif _pressed(event, [&"ui_up", &"move_forward"]):
		_nav(Vector2i.UP)
	elif _pressed(event, [&"ui_down", &"move_back"]):
		_nav(Vector2i.DOWN)
	elif _pressed(event, [&"ui_left", &"move_left"]):
		_nav(Vector2i.LEFT)
	elif _pressed(event, [&"ui_right", &"move_right"]):
		_nav(Vector2i.RIGHT)
	elif event is InputEventKey or event is InputEventJoypadButton:
		handled = true # Nothing reaches the game while the case is open.
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _on_sheet_input(event: InputEvent) -> void:
	if not _open:
		return
	var motion := event as InputEventMouseMotion
	if motion:
		var hit := _hit_at(motion.position)
		if not hit.is_empty():
			_hover(hit)
		return
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	var hit := _hit_at(click.position)
	if hit.is_empty():
		return
	_sheet.accept_event()
	_hover(hit)
	match StringName(hit.kind):
		&"tab":
			page = int(hit.index) as Page
			_end_choosing()
			UiSounds.press()
		&"choice":
			if click.button_index == MOUSE_BUTTON_LEFT:
				_confirm_choice()
		&"cell", &"reg":
			if click.button_index == MOUSE_BUTTON_RIGHT:
				_take_out()
			elif click.button_index == MOUSE_BUTTON_LEFT:
				_activate()
		&"close":
			close()


func _hover(hit: Dictionary) -> void:
	var before := [_cursor, _reg_cursor, _choice]
	match StringName(hit.kind):
		&"cell":
			if _choosing.is_empty():
				_cursor = int(hit.index)
		&"reg":
			_reg_cursor = int(hit.index)
		&"choice":
			_choice = int(hit.index)
	if before != [_cursor, _reg_cursor, _choice]:
		UiSounds.hover()


func _hit_at(point: Vector2) -> Dictionary:
	for h in _hits:
		if (h.rect as Rect2).has_point(point):
			return h
	return {}


func _turn(step: int) -> void:
	page = posmod(page + step, 2) as Page
	_end_choosing()
	UiSounds.press()


func _nav(dir: Vector2i) -> void:
	UiSounds.hover()
	if not _choosing.is_empty():
		_choice = clampi(_choice + dir.y, 0, maxi(_choices.size() - 1, 0))
		return
	if page == Page.REGISTER:
		var n := SlipCatalog.register().size()
		var c := _reg_cursor % REG_COLS + dir.x
		var r := _reg_cursor / REG_COLS + dir.y
		_reg_cursor = clampi(r * REG_COLS + clampi(c, 0, REG_COLS - 1), 0, maxi(n - 1, 0))
		return
	# Pockets 0..31 in an 8×4 grid, then the loose row 32.. under it.
	var rows := IslandRules.POCKETS / COLS
	if _cursor >= IslandRules.POCKETS:
		var li := _cursor - IslandRules.POCKETS
		if dir.y < 0:
			_cursor = (rows - 1) * COLS + mini(li, COLS - 1)
		else:
			_cursor = IslandRules.POCKETS + clampi(li + dir.x, 0, IslandRules.LOOSE_MAX - 1)
		return
	var col := _cursor % COLS + dir.x
	var row := _cursor / COLS + dir.y
	if row >= rows:
		_cursor = IslandRules.POCKETS + mini(_cursor % COLS, IslandRules.LOOSE_MAX - 1)
		return
	_cursor = clampi(row, 0, rows - 1) * COLS + clampi(col, 0, COLS - 1)


## Enter / A / click: pocket a loose slip, start using a working, or pick a
## choice.
func _activate() -> void:
	if not _choosing.is_empty():
		_confirm_choice()
		return
	if page == Page.REGISTER:
		return
	var island := _island()
	if _cursor >= IslandRules.POCKETS:
		var li := _cursor - IslandRules.POCKETS
		if li < _case().loose.size():
			if island.request_pocket(_local(), li):
				NenSfx.play(&"cal_seal", null, -8.0, 1.1)
				UiSounds.press()
			else:
				_say("Every pocket is full")
		return
	var id := _id_at(_cursor)
	if id == &"":
		return
	var e := SlipCatalog.entry(id)
	if int(e.get("kind", 0)) == SlipCatalog.Kind.WORKING:
		_begin_choosing(id)


## X / Y / right click: a pocketed slip comes back out (loose, timer fresh).
func _take_out() -> void:
	if page != Page.POCKETS or not _choosing.is_empty() or _cursor >= IslandRules.POCKETS:
		return
	if _id_at(_cursor) == &"":
		return
	if _island().request_unpocket(_local(), _cursor):
		UiSounds.press()
	else:
		_say("No room among the loose slips")


# --- Workings ----------------------------------------------------------------------------

func _begin_choosing(id: StringName) -> void:
	_choosing = id
	_choice = 0
	_choices = choices_for(id)
	UiSounds.press()


func _end_choosing() -> void:
	_choosing = &""
	_choices.clear()


## What a working can be aimed at, as chooser rows {label, target, ctx,
## enabled, note}. Public for tests.
func choices_for(id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var e := SlipCatalog.entry(id)
	var effect := StringName(str(e.get("effect", &"")))
	var island := _island()
	var state: Variant = island.get(&"state") if island else null
	var me := _local()
	match effect:
		&"ferry":
			var visited: Array = state.visitors[me].get("visited", []) if state and state.visitors.has(me) else []
			for place: StringName in visited:
				out.append({"label": _place_name(place), "target": "", "ctx": {"place": place}, "enabled": true})
			if out.is_empty():
				out.append({"label": "No place walked yet", "enabled": false})
		&"trace":
			for v: String in _visitors():
				out.append({"label": _visitor_name(v), "target": v, "ctx": {}, "enabled": true})
			if out.is_empty():
				out.append({"label": "No one else is on the island", "enabled": false})
		&"glance", &"lift":
			var reach := float((e.get("params", {}) as Dictionary).get("reach", 6.0))
			for pair: Array in _in_reach(reach):
				out.append({"label": "%s · %.0f m" % [_visitor_name(pair[0]), pair[1]], "target": pair[0], "ctx": {}, "enabled": true})
			if out.is_empty():
				out.append({"label": "No one within %.0f m" % reach, "enabled": false})
		&"census":
			out.append({"label": "Every treasure", "target": "", "ctx": {}, "enabled": true})
			for rid in SlipCatalog.register():
				out.append({"label": str(SlipCatalog.entry(rid).name), "target": "", "ctx": {"slip": rid}, "enabled": true})
		_:
			out.append({"label": "Use it on yourself", "target": "", "ctx": {}, "enabled": true})
	return out


func _confirm_choice() -> void:
	if _choices.is_empty():
		return
	var c: Dictionary = _choices[clampi(_choice, 0, _choices.size() - 1)]
	if not c.get("enabled", false):
		UiSounds.back()
		return
	var id := _choosing
	var result: Dictionary = _island().request_working(_local(), id, str(c.get("target", "")), c.get("ctx", {}))
	if not result.get("ok", false):
		_say(_why(str(result.get("why", "refused"))))
		UiSounds.back()
		return
	_end_choosing()
	used.emit(id, str(c.get("target", "")), result)
	NenSfx.play(&"cal_brush", null, -6.0, 1.0)
	close()


static func _why(why: String) -> String:
	match why:
		"out of reach": return "Out of reach: get closer"
		"no target": return "No one to use it on"
		"grace": return "They have only just arrived: the island protects them"
		"not visited": return "You have not walked there yet"
		"not held": return "That slip is no longer in your case"
	return why.capitalize()


func _say(text: String) -> void:
	_message = text
	_message_t = 3.0


# --- Data -------------------------------------------------------------------------------

func _island() -> Object:
	if session:
		return session
	return get_node_or_null(^"/root/Island")


func _local() -> String:
	var island := _island()
	return str(island.get(&"local_id")) if island else "you"


func _case() -> SlipCase:
	var island := _island()
	return island.local_case() if island and island.has_method(&"local_case") else null


func _id_at(index: int) -> StringName:
	var c := _case()
	if c == null:
		return &""
	if index < IslandRules.POCKETS:
		return c.pockets[index] if index < c.pockets.size() else &""
	var li := index - IslandRules.POCKETS
	return c.loose[li].id if li < c.loose.size() else &""


func _first_filled() -> int:
	var c := _case()
	if c and not c.loose.is_empty():
		return IslandRules.POCKETS
	if c:
		for i in c.pockets.size():
			if c.pockets[i] != &"":
				return i
	return 0


## Other visitors on the island (not the market's stall keeper).
func _visitors() -> Array[String]:
	var out: Array[String] = []
	var state: Variant = _island().get(&"state") if _island() else null
	if state == null:
		return out
	for v: String in state.visitors:
		if v == _local() or v == SlipSource.MARKET_VISITOR:
			continue
		if state.has_method(&"is_present") and not state.is_present(v):
			continue
		out.append(v)
	return out


## [[visitor, distance]] within `reach`, the locked-on one first, then nearest.
func _in_reach(reach: float) -> Array:
	var out: Array = []
	var island := _island()
	var bodies: Dictionary = island.get(&"bodies") if island and island.get(&"bodies") is Dictionary else {}
	var me := _my_body()
	if me == null:
		return out
	var locked := ""
	var combat: Variant = me.get(&"combat")
	if combat and combat.get(&"lock") and combat.lock.target:
		locked = IslandSkills.visitor_of(combat.lock.target)
	for v in _visitors():
		var b: Variant = bodies.get(v)
		if not (b is Node3D) or not is_instance_valid(b):
			continue
		var d := me.global_position.distance_to((b as Node3D).global_position)
		if d <= reach:
			out.append([v, d])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		if (a[0] == locked) != (b[0] == locked):
			return a[0] == locked
		return a[1] < b[1])
	return out


func _my_body() -> Node3D:
	var island := _island()
	var bodies: Dictionary = island.get(&"bodies") if island and island.get(&"bodies") is Dictionary else {}
	var b: Variant = bodies.get(_local())
	if b is Node3D and is_instance_valid(b):
		return b
	return get_tree().get_first_node_in_group(&"player") as Node3D


func _visitor_name(v: String) -> String:
	var state: Variant = _island().get(&"state") if _island() else null
	if state and state.visitors.has(v):
		return str(state.visitors[v].get("name", v))
	return v


func _place_name(id: StringName) -> String:
	var island := _island()
	var places: Dictionary = island.get(&"places") if island and island.get(&"places") is Dictionary else {}
	if places.has(id):
		return str(places[id].name)
	return str(IslandLayout.place(id).get("name", String(id).capitalize()))


func _online() -> bool:
	var net := get_node_or_null(^"/root/Net")
	return net != null and bool(net.get(&"online"))


func _menu_open() -> bool:
	var menu := get_node_or_null(^"/root/SettingsMenu")
	return menu != null and menu.has_method(&"is_open") and menu.is_open()


func _pressed(event: InputEvent, actions: Array) -> bool:
	for a: StringName in actions:
		if InputMap.has_action(a) and event.is_action_pressed(a, true):
			return true
	return false


func _joy(event: InputEvent, button: JoyButton) -> bool:
	var b := event as InputEventJoypadButton
	return b != null and b.pressed and b.button_index == button


func _key(event: InputEvent, key: Key) -> bool:
	var k := event as InputEventKey
	return k != null and k.pressed and not k.echo and k.physical_keycode == key


func _pad() -> bool:
	return Settings.active_device == Settings.Device.CONTROLLER


# --- Frame and drawing ----------------------------------------------------------------------

func _process(delta: float) -> void:
	_alpha = move_toward(_alpha, 1.0 if _open else 0.0, delta / UiStyle.FADE_TIME)
	_message_t = maxf(0.0, _message_t - delta)
	if not _open and _alpha <= 0.0:
		visible = false
		return
	var view := _sheet.get_viewport_rect().size
	if view != _last_view or not is_equal_approx(Settings.hud_scale, _last_scale):
		_last_view = view
		_last_scale = Settings.hud_scale
		var s := minf(Settings.hud_scale, minf((view.x - 2.0 * MARGIN) / BASE.x, (view.y - 2.0 * MARGIN) / BASE.y))
		_sheet.scale = Vector2.ONE * maxf(s, 0.4)
	var e := UiStyle.smooth(_alpha)
	_sheet.position = (view - BASE * _sheet.scale) * 0.5 + Vector2(0, (1.0 - e) * 16.0)
	_sheet.modulate.a = e
	_sheet.queue_redraw()


func _draw_sheet() -> void:
	_hits.clear()
	var ci := _sheet
	var font := SlipFace.serif()
	var ui := ThemeDB.fallback_font
	# A shade over the whole screen first: through the sheet's 0.92 glass the
	# HUD under it (toasts, the census card, the combat tips, the aura and
	# type panels) read as a jumble of half-text.
	var k := maxf(_sheet.scale.x, 0.01)
	ci.draw_rect(Rect2(-_sheet.position / k, _sheet.get_viewport_rect().size / k), Color(0.0, 0.0, 0.0, 0.45))
	ci.draw_style_box(UiStyle.panel(UiStyle.COLOR_PANEL_SOLID, 14), Rect2(Vector2.ZERO, BASE))
	# Header: 札, title, tabs, register count, close.
	ci.draw_string(UiStyle.kanji_font(), Vector2(24, 52), "札", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(SlipFace.SEAL_RED.lightened(0.2), 0.95))
	ci.draw_string(font, Vector2(70, 46), "Slip case", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_TITLE + 3, UiStyle.COLOR_TEXT)
	var tab_x := 220.0
	var names := ["Pockets", "Register"]
	var key_l := "LB" if _pad() else "Q"
	var key_r := "RB" if _pad() else "E"
	tab_x += UiStyle.draw_key_cap(ci, ui, Vector2(tab_x, 44), key_l, UiStyle.SIZE_LABEL, 0.8) + 10.0
	for i in 2:
		var w := font.get_string_size(names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_VALUE).x
		var r := Rect2(tab_x - 8, 22, w + 16, 32)
		var on := int(page) == i
		if on:
			ci.draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_AURA, 0.12), 8, Color(UiStyle.COLOR_AURA, 0.35)), r)
		ci.draw_string(font, Vector2(tab_x, 44), names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_VALUE,
			UiStyle.COLOR_TEXT if on else UiStyle.COLOR_DIM)
		_hits.append({"kind": "tab", "index": i, "rect": r})
		tab_x += w + 26.0
	UiStyle.draw_key_cap(ci, ui, Vector2(tab_x, 44), key_r, UiStyle.SIZE_LABEL, 0.8)
	var c := _case()
	if c:
		var prog := c.register_progress()
		var have := (prog.have as Array).size()
		var total := have + (prog.missing as Array).size()
		ci.draw_string(font, Vector2(BASE.x - 200, 44), "Register %d / %d" % [have, total], HORIZONTAL_ALIGNMENT_RIGHT, 150,
			UiStyle.SIZE_VALUE, UiStyle.COLOR_GOOD if have == total and total > 0 else UiStyle.COLOR_DIM)
	var close_r := Rect2(BASE.x - 40, 22, 22, 22)
	ci.draw_string(ui, Vector2(close_r.position.x + 4, close_r.position.y + 17), "×", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiStyle.COLOR_DIM)
	_hits.append({"kind": "close", "index": 0, "rect": close_r})
	ci.draw_line(Vector2(24, 70), Vector2(BASE.x - 24, 70), UiStyle.COLOR_BORDER, 1.0)
	if c == null:
		return
	if page == Page.POCKETS:
		_draw_pockets(c)
	else:
		_draw_register(c)
	if _message_t > 0.0:
		var a := minf(1.0, _message_t)
		ci.draw_string(font, Vector2(24, BASE.y - 18), _message, HORIZONTAL_ALIGNMENT_LEFT, PANE_X - 40,
			UiStyle.SIZE_BODY, Color(UiStyle.COLOR_WARN, a))


func _draw_pockets(c: SlipCase) -> void:
	var ci := _sheet
	var font := SlipFace.serif()
	for i in IslandRules.POCKETS:
		var r := Rect2(GRID_AT + Vector2((i % COLS) * (CELL.x + GAP), (i / COLS) * (CELL.y + GAP)), CELL)
		var id: StringName = c.pockets[i] if i < c.pockets.size() else &""
		var lit := _cursor == i and _choosing.is_empty()
		if id == &"":
			SlipFace.draw_empty(ci, r, 1.0, lit)
		else:
			SlipFace.draw(ci, r, SlipCatalog.entry(id), 1.0, lit or (_cursor == i and not _choosing.is_empty()), 0.6)
		_hits.append({"kind": "cell", "index": i, "rect": r})
	ci.draw_string(font, Vector2(GRID_AT.x, LOOSE_Y - 10), "Loose · they dissolve unless pocketed", HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM)
	for li in IslandRules.LOOSE_MAX:
		var r := Rect2(Vector2(GRID_AT.x + li * (CELL.x + GAP), LOOSE_Y), CELL)
		var index := IslandRules.POCKETS + li
		var lit := _cursor == index
		if li < c.loose.size():
			SlipFace.draw(ci, r, SlipCatalog.entry(c.loose[li].id), 1.0, lit, 0.8)
			SlipFace.draw_timer(ci, r, float(c.loose[li].left))
		else:
			SlipFace.draw_empty(ci, r, 0.5, lit)
		_hits.append({"kind": "cell", "index": index, "rect": r})
	_draw_pane(c)


## The right pane: the slip under the cursor, what can be done, or the chooser.
func _draw_pane(c: SlipCase) -> void:
	var ci := _sheet
	var font := SlipFace.serif()
	var x := PANE_X
	var w := BASE.x - PANE_X - 26.0
	ci.draw_style_box(UiStyle.panel(Color(1, 1, 1, 0.03), 10), Rect2(x - 12, 84, w + 24, BASE.y - 112))
	var id := _choosing if not _choosing.is_empty() else _id_at(_cursor)
	if id == &"":
		var hint := "An empty pocket." if _cursor < IslandRules.POCKETS else "No loose slip here."
		ci.draw_string(font, Vector2(x, 120), hint, HORIZONTAL_ALIGNMENT_LEFT, w, UiStyle.SIZE_BODY, UiStyle.COLOR_FAINT)
		return
	var e := SlipCatalog.entry(id)
	SlipFace.draw(ci, Rect2(x, 100, 70, 102), e, 1.0, false, 1.0)
	ci.draw_string(font, Vector2(x + 86, 122), UiStyle.fit(font, str(e.get("name", id)), UiStyle.SIZE_VALUE + 2, w - 86),
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_VALUE + 2, UiStyle.COLOR_TEXT)
	var kind_word := "working" if int(e.get("kind", 0)) == SlipCatalog.Kind.WORKING else ("register treasure" if e.get("register", false) else "treasure")
	ci.draw_string(font, Vector2(x + 86, 144), "%s · %s" % [SlipFace.rarity_name(e), kind_word], HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiStyle.SIZE_SMALL, Color(SlipFx.rarity_color(int(e.get("rarity", 0))), 0.9))
	var held := c.count(id)
	if held > 1:
		ci.draw_string(font, Vector2(x + 86, 164), "× %d held" % held, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM)
	var y := 230.0
	for line in UiStyle.wrap(font, str(e.get("text", "")), UiStyle.SIZE_BODY, w, 4):
		ci.draw_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_BODY, UiStyle.COLOR_TEXT)
		y += 20.0
	y += 14.0
	if not _choosing.is_empty():
		ci.draw_string(font, Vector2(x, y), "Use it on…", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM)
		y += 10.0
		# As many rows as fit above the Enter / Esc line (seven drawn under a
		# three-line text ran over it: the census list, 21 rows).
		var shown := clampi(int((BASE.y - 64.0 - y) / 30.0), 1, 7)
		var first := clampi(_choice - (shown - 2), 0, maxi(_choices.size() - shown, 0))
		for i in range(first, mini(_choices.size(), first + shown)):
			var row: Dictionary = _choices[i]
			var r := Rect2(x - 6, y, w + 12, 26)
			var on := i == _choice
			if on:
				ci.draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_AURA, 0.12), 6, Color(UiStyle.COLOR_AURA, 0.4)), r)
			var enabled: bool = row.get("enabled", false)
			ci.draw_string(font, Vector2(x + 4, y + 18), UiStyle.fit(font, str(row.label), UiStyle.SIZE_BODY, w - 8), HORIZONTAL_ALIGNMENT_LEFT, -1,
				UiStyle.SIZE_BODY, UiStyle.COLOR_TEXT if enabled else UiStyle.COLOR_FAINT)
			_hits.append({"kind": "choice", "index": i, "rect": r})
			y += 30.0
		_draw_actions(Vector2(x, BASE.y - 40), [["Enter" if not _pad() else "A", "use"], ["Esc" if not _pad() else "B", "back"]])
		return
	var actions: Array = []
	var accept := "Enter" if not _pad() else "A"
	var other := "X" if not _pad() else "Y"
	if _cursor >= IslandRules.POCKETS:
		actions.append([accept, "pocket"])
	else:
		if int(e.get("kind", 0)) == SlipCatalog.Kind.WORKING:
			actions.append([accept, "use"])
		actions.append([other, "take out"])
	if not str(e.get("found", "")).is_empty():
		ci.draw_string(font, Vector2(x, y), UiStyle.fit(font, "Found: " + str(e.found), UiStyle.SIZE_SMALL, w), HORIZONTAL_ALIGNMENT_LEFT, -1,
			UiStyle.SIZE_SMALL, UiStyle.COLOR_FAINT)
	_draw_actions(Vector2(x, BASE.y - 40), actions)


func _draw_actions(at: Vector2, actions: Array) -> void:
	var ui := ThemeDB.fallback_font
	var font := SlipFace.serif()
	var x := at.x
	for pair: Array in actions:
		x += UiStyle.draw_key_cap(_sheet, ui, Vector2(x, at.y), str(pair[0]), UiStyle.SIZE_LABEL, 0.9) + 6.0
		_sheet.draw_string(font, Vector2(x, at.y), str(pair[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM)
		x += font.get_string_size(str(pair[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL).x + 18.0


func _draw_register(c: SlipCase) -> void:
	var ci := _sheet
	var font := SlipFace.serif()
	var reg := SlipCatalog.register()
	var held := c.held(true)
	for i in reg.size():
		var id: StringName = reg[i]
		var e := SlipCatalog.entry(id)
		var cell := Rect2(Vector2(26 + (i % REG_COLS) * (REG_CELL.x + 6), 84 + (i / REG_COLS) * (REG_CELL.y + 6)), REG_CELL)
		var lit := i == _reg_cursor
		ci.draw_style_box(UiStyle.panel(Color(1, 1, 1, 0.06 if lit else 0.02), 8, Color(UiStyle.COLOR_AURA, 0.5 if lit else 0.08)), cell)
		var face := Rect2(cell.position + Vector2(8, 10), Vector2(40, 56))
		var have := held.has(id)
		if have:
			SlipFace.draw(ci, face, e, 1.0, false, 0.5)
		else:
			SlipFace.draw_back(ci, face, 0.9)
		ci.draw_string(font, Vector2(cell.position.x + 6, cell.end.y - 10), UiStyle.fit(font, str(e.get("name", id)), UiStyle.SIZE_LABEL, REG_CELL.x - 12),
			HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, UiStyle.COLOR_TEXT if have else UiStyle.COLOR_DIM)
		ci.draw_string(UiStyle.kanji_font(), Vector2(face.end.x + 6, face.position.y + 20), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1,
			UiStyle.SIZE_SMALL, UiStyle.COLOR_FAINT)
		_hits.append({"kind": "reg", "index": i, "rect": cell})
	# The register pane: the slip under the cursor.
	if reg.is_empty():
		return
	var id: StringName = reg[clampi(_reg_cursor, 0, reg.size() - 1)]
	var e := SlipCatalog.entry(id)
	var x := PANE_X
	var w := BASE.x - PANE_X - 26.0
	ci.draw_style_box(UiStyle.panel(Color(1, 1, 1, 0.03), 10), Rect2(x - 12, 84, w + 24, BASE.y - 112))
	var have := held.has(id)
	if have:
		SlipFace.draw(ci, Rect2(x, 100, 70, 102), e, 1.0, false, 1.0)
	else:
		SlipFace.draw_back(ci, Rect2(x, 100, 70, 102))
	ci.draw_string(font, Vector2(x + 86, 122), UiStyle.fit(font, str(e.get("name", id)), UiStyle.SIZE_VALUE + 2, w - 86),
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_VALUE + 2, UiStyle.COLOR_TEXT if have else UiStyle.COLOR_DIM)
	ci.draw_string(font, Vector2(x + 86, 144), "%s · %s" % [SlipFace.rarity_name(e), "in your pockets" if have else "missing"],
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_GOOD if have else UiStyle.COLOR_FAINT)
	var y := 230.0
	var body := str(e.get("text", "")) if have else ("Found: " + str(e.get("found", "")) if IslandGuide.is_seen(id) else "Not yet in your guide. Look with Gyo, feel with En, read the notice boards.")
	for line in UiStyle.wrap(font, body, UiStyle.SIZE_BODY, w, 5):
		ci.draw_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_BODY, UiStyle.COLOR_TEXT if have else UiStyle.COLOR_DIM)
		y += 20.0
