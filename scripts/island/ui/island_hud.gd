class_name IslandHud
extends CanvasLayer
## CONTRACT (main agent; implemented by the slip-gameplay agent). Added by
## the island scene. The island's own HUD: loose-slip timers, register
## progress, slip toasts, the case panel (pockets, register, using a
## working), the win banner and the death card.
##
## - Strip (top centre): 札 and the register count with a tick per register
##   treasure (lit when pocketed); under it the loose slips, each with its
##   timer (white, then warning under 30 s, pulsing under 10 s), and the
##   one-key hint: tap the case key to pocket the slip closest to dissolving,
##   hold it for the case. The notice-board task in progress, if any.
## - Toasts (right): slips gained, lost (dissolved, spent, lifted, traded,
##   yielded), workings used on you, notices read. Slips of washi that slide
##   in and fade, like ProgressToast.
## - Working results: a red-thread marker toward a traced visitor for the
##   trace's duration (on screen over them, else an arrow at the edge), a
##   glance card listing their pockets, a census card; a white veil of smoke
##   washes over the screen on a ferry or recall (the session moves the body).
## - Win: the winner gets a modal banner (return to the valley or stay; the
##   island doesn't send anyone home); everyone else a banner that the
##   register is complete and the island closed.
## - Death: a card that the island will not take you back; the session
##   returns to the valley after its beat.
##
## Sizes are HUD px scaled by Settings.hud_scale (shrunk to fit) on a
## Retina-correct viewport (get_visible_rect). Plays with the rest: the case
## key does nothing while the game is paused by something else (settings,
## journal, a Hatsu panel), and the case panel eats every key while open so
## Esc closes it rather than opening the settings menu.

## Seconds the case key must be held to open the case (a tap pockets).
const HOLD := 0.35
const STRIP_W := 340.0
const TOAST_W := 290.0
const TOAST_H := 52.0
const TOAST_TIME := 3.6
const TOAST_MAX := 4
const CARD_TIME := 14.0
const SLIDE := 0.35
## Seconds within which an identical toast is dropped (one ambush once
## showed two "Ambush" toasts back to back).
const TOAST_DEDUPE := 1.0
## The notice line under the strip: gap above it, its plate's height.
const TASK_GAP := 8.0
const TASK_H := 24.0
## Room kept under the strip for a bout's health bars and a combat tip's
## plate (BoutHud and CombatTips stack there), so a card never touches them.
const UNDER_STRIP := 60.0 + 76.0

var session: Object
var panel: IslandCasePanel

var _canvas: Control
var _scale := 1.0
var _toasts: Array[Dictionary] = []
## Glance or census card: {kind, title, data, age}.
var _card: Dictionary = {}
## Trace: {target, name, where, until, left}.
var _trace: Dictionary = {}
## Win: {visitor, mine, age, modal}; death: {age}.
var _win: Dictionary = {}
var _death: Dictionary = {}
var _veil := 0.0
var _press_at := -1.0
var _press_used := false
var _clock := 0.0
var _strip_alpha := 0.0
var _resume_capture := false
var _win_paused := false


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"island_hud")
	_canvas = Control.new()
	_canvas.name = "IslandCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_canvas)
	add_child(_canvas)
	panel = IslandCasePanel.new()
	panel.name = "CasePanel"
	panel.session = session
	panel.used.connect(_on_panel_used)
	add_child(panel)
	var island := _island()
	if island:
		for pair: Array in [[&"slip_gained", _on_gained], [&"slip_lost", _on_lost], [&"working_used", _on_working],
				[&"visitor_died", _on_died], [&"island_won", _on_won]]:
			if island.has_signal(pair[0]) and not island.is_connected(pair[0], pair[1]):
				island.connect(pair[0], pair[1])


# --- Signals -----------------------------------------------------------------------------

func _on_gained(visitor: String, slip_id: StringName, source: StringName) -> void:
	if visitor != _local():
		return
	var title := "Slip taken"
	match source:
		&"lift": title = "Lifted into your case"
		&"trade", &"market": title = "Traded for"
		&"beast": title = "Won from a beast"
		&"task": title = "Given for your errand"
		&"trial": title = "The trial is passed"
	toast(slip_id, title, "loose · pocket it")


func _on_lost(visitor: String, slip_id: StringName, why: StringName) -> void:
	if visitor != _local():
		return
	var title := "Slip lost"
	match why:
		&"dissolved": title = "Dissolved"
		&"spent": return # The working's own result says what happened.
		&"lifted": title = "Lifted from your case"
		&"traded": title = "Traded away"
		&"yielded": title = "Lost as you yielded"
		&"died": return
	toast(slip_id, title, "", true)


func _on_working(user: String, slip_id: StringName, target: String, result: Dictionary) -> void:
	var me := _local()
	var by := str(result.get("by", user))
	var on := str(result.get("on", target))
	if user != me and target != me and by != me:
		return
	if not result.get("ok", true):
		return
	var e := SlipCatalog.entry(slip_id)
	var effect := StringName(str(e.get("effect", &"")))
	if by != me:
		# Someone else's working reached us.
		var what := str(e.get("name", "A working"))
		var line := "%s used it on you" % _visitor_name(by)
		if effect == &"lift" and result.has("taken"):
			line = "%s lifted a slip from you" % _visitor_name(by)
		toast(slip_id, what, line, true)
		return
	if result.get("mirrored", false) and user != me:
		toast(slip_id, "Turned back", "%s's working turned on them" % _visitor_name(user))
	elif result.get("mirrored", false):
		toast(slip_id, "Turned back on you", "%s's case answered" % _visitor_name(target), true)
		if on == me:
			return
	match effect:
		&"trace":
			show_trace(on, result)
		&"glance":
			_card = {"kind": &"glance", "title": "%s's case" % _visitor_name(on), "data": result, "age": 0.0}
		&"census":
			_card = {"kind": &"census", "title": "Island tally", "data": result, "age": 0.0}
		&"lift":
			if result.has("taken"):
				toast(StringName(str(result.taken)), "Lifted", "from %s" % _visitor_name(on))
			else:
				var why := {"latched": "their case is clasped shut", "grace": "they have only just arrived", "empty": "nothing in their pockets"}
				toast(slip_id, "The lift slid off", str(why.get(str(result.get("blocked", "")), "nothing taken")), true)
		&"latch":
			toast(slip_id, "Case clasped", "lifts against you fail for a while")
		&"mirror":
			toast(slip_id, "Turning Water", "the next working at you turns back")
		&"ferry", &"recall":
			_veil = 1.0
			NenSfx.play(&"surge_land", null, -10.0, 1.2)
			toast(slip_id, "Ferried" if effect == &"ferry" else "Home on the tide", _place_name(StringName(str(result.get("to", "pier")))))


func _on_panel_used(_slip_id: StringName, _target: String, _result: Dictionary) -> void:
	pass # Results arrive through Island.working_used like everyone else's.


func _on_died(visitor: String) -> void:
	if visitor != _local():
		return
	if panel.is_open():
		panel.close()
	_win = {} # Won, stayed, then fell: the win line no longer shows under the death card.
	_death = {"age": 0.0}
	NenSfx.play(&"slab_dissolve", null, -2.0, 0.6)


func _on_won(visitor: String) -> void:
	var mine := visitor == _local()
	_win = {"visitor": visitor, "mine": mine, "age": 0.0, "modal": mine}
	if mine:
		if panel.is_open():
			panel.close()
		_resume_capture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_win_paused = not _online() and not get_tree().paused
		if _win_paused:
			get_tree().paused = true
		NenSfx.play(&"cal_seal", null, 0.0, 0.8)


# --- Public ------------------------------------------------------------------------------

## A slip toast: `slip_id`'s face, a title, a detail; `warn` tints it.
func toast(slip_id: StringName, title: String, detail := "", warn := false) -> void:
	if _is_repeat(slip_id, title, detail):
		return
	if _toasts.size() >= TOAST_MAX:
		_toasts.pop_front()
	_toasts.append({"id": slip_id, "title": title, "detail": detail, "warn": warn, "age": 0.0, "born": _clock})


## A note without a slip (a notice read): kanji 告, title, the text.
func show_note(title: String, text: String) -> void:
	if _is_repeat(&"", title, text):
		return
	if _toasts.size() >= TOAST_MAX:
		_toasts.pop_front()
	_toasts.append({"id": &"", "title": title, "detail": text, "warn": false, "age": -1.2, "note": true, "born": _clock})


## True if the same toast (slip, title and detail) arrived under
## TOAST_DEDUPE s ago: a signal heard twice shows once.
func _is_repeat(slip_id: StringName, title: String, detail: String) -> bool:
	for t: Dictionary in _toasts:
		if t.id == slip_id and str(t.title) == title and str(t.detail) == detail \
				and _clock - float(t.get("born", -INF)) < TOAST_DEDUPE:
			return true
	return false


## Starts the trace marker toward `target` from a trace result.
func show_trace(target: String, result: Dictionary) -> void:
	var state: Variant = _state()
	var left := 90.0
	if state and result.has("until"):
		left = maxf(1.0, float(result.until) - float(state.clock))
	_trace = {"target": target, "name": _visitor_name(target), "where": result.get("where", Vector3.ZERO), "left": left}


func toasts() -> Array[Dictionary]:
	return _toasts


## The register strip's rect in viewport (logical) px, the notice line under
## it included; empty while it is hidden. The control hints and the combat
## tips keep clear of it (both sit at the top too, and the strip grows a row
## when slips are loose).
func strip_rect() -> Rect2:
	var c := _local_case()
	if c == null or _strip_alpha <= 0.0 or not is_instance_valid(_canvas):
		return Rect2()
	var task := not _active_task().is_empty()
	var h := 58.0 + (54.0 if not c.loose.is_empty() else 0.0) + (TASK_GAP + TASK_H if task else 0.0)
	var w := STRIP_W + (120.0 if task else 0.0)
	return Rect2(((_canvas.size.x - w) * 0.5) * _scale, 14.0 * _scale, w * _scale, h * _scale)


func card() -> Dictionary:
	return _card


# --- Input --------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not _win.is_empty() and _win.get("modal", false):
		_win_input(event)
		return
	if not event.is_action(&"island_case") or panel.is_open():
		return
	if event.is_action_pressed(&"island_case") and not event.is_echo():
		if get_tree().paused or not _death.is_empty() or _local_case() == null:
			return
		_press_at = _clock
		_press_used = false
		get_viewport().set_input_as_handled()
	elif event.is_action_released(&"island_case") and _press_at >= 0.0:
		if not _press_used:
			_tap()
		_press_at = -1.0
		get_viewport().set_input_as_handled()


## A tap: pocket the loose slip nearest to dissolving; with none loose,
## open the case.
func _tap() -> void:
	var c := _local_case()
	if c == null:
		return
	if c.loose.is_empty():
		panel.open()
		return
	var best := 0
	for i in c.loose.size():
		if float(c.loose[i].left) < float(c.loose[best].left):
			best = i
	var id: StringName = c.loose[best].id
	if _island().request_pocket(_local(), best):
		NenSfx.play(&"cal_seal", null, -8.0, 1.15)
		toast(id, "Pocketed", "sealed in your case")
	else:
		toast(id, "No free pocket", "open the case to make room", true)


func _win_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		if event is InputEventKey or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	if float(_win.age) < 1.0:
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"ui_accept") or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_A):
		_end_win_modal()
		var island := _island()
		if island and island.has_method(&"return_to_valley"):
			island.return_to_valley(IslandRules.Outcome.WON)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"menu") \
			or (event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_B):
		_end_win_modal()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


func _end_win_modal() -> void:
	_win.modal = false
	_win.age = maxf(float(_win.age), 1.0)
	if _win_paused:
		get_tree().paused = false
		_win_paused = false
	if _resume_capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# --- Frame -------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	var view := _canvas.get_viewport_rect().size
	_scale = maxf(0.5, minf(Settings.hud_scale, view.x / (STRIP_W + 2.0 * (TOAST_W + 40.0))))
	_canvas.scale = Vector2.ONE * _scale
	_canvas.size = view / _scale
	if _press_at >= 0.0 and not _press_used and _clock - _press_at >= HOLD and not get_tree().paused:
		_press_used = true
		panel.open()
	for i in range(_toasts.size() - 1, -1, -1):
		_toasts[i].age = float(_toasts[i].age) + delta
		var life := TOAST_TIME * (2.0 if _toasts[i].get("note", false) else 1.0)
		if float(_toasts[i].age) > life + SLIDE:
			_toasts.remove_at(i)
	if not _card.is_empty():
		_card.age = float(_card.age) + delta
		if float(_card.age) > CARD_TIME + SLIDE:
			_card = {}
	if not _trace.is_empty():
		_trace.left = float(_trace.left) - (0.0 if get_tree().paused else delta)
		if float(_trace.left) <= 0.0:
			_trace = {}
	if not _win.is_empty():
		_win.age = float(_win.age) + delta
		if not _win.get("modal", false) and float(_win.age) > 9.0:
			_win = {}
	if not _death.is_empty():
		_death.age = float(_death.age) + delta
	_veil = maxf(0.0, _veil - delta * 1.1)
	var c := _local_case()
	_strip_alpha = move_toward(_strip_alpha, 1.0 if c != null and _death.is_empty() else 0.0, delta / UiStyle.FADE_TIME)
	_canvas.queue_redraw()


# --- Drawing ------------------------------------------------------------------------------

func _draw_canvas() -> void:
	var size := _canvas.size
	if _veil > 0.0:
		_draw_veil(size)
	if _strip_alpha > 0.0:
		_draw_strip(size, UiStyle.smooth(_strip_alpha) * (1.0 - UiStyle.smooth(panel._alpha)))
	_draw_toasts(size)
	if not _trace.is_empty():
		_draw_trace(size)
	if not _card.is_empty():
		_draw_card(size)
	if not _win.is_empty():
		_draw_win(size)
	if not _death.is_empty():
		_draw_death(size)


func _draw_strip(size: Vector2, a: float) -> void:
	if a <= 0.0:
		return
	var c := _local_case()
	if c == null:
		return
	var font := SlipFace.serif()
	var ui := ThemeDB.fallback_font
	var reg := SlipCatalog.register()
	var held := c.held(true)
	var have := 0
	for id in reg:
		if held.has(id):
			have += 1
	var loose := c.loose.size()
	var h := 58.0 + (54.0 if loose > 0 else 0.0)
	var rect := Rect2((size.x - STRIP_W) * 0.5, 14.0, STRIP_W, h)
	_canvas.draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_PANEL, UiStyle.COLOR_PANEL.a * a), UiStyle.RADIUS, Color(UiStyle.COLOR_BORDER, UiStyle.COLOR_BORDER.a * a)), rect)
	_canvas.draw_string(UiStyle.kanji_font(), rect.position + Vector2(14, 34), "札", HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
		Color(SlipFace.SEAL_RED.lightened(0.25), a))
	var complete := have == reg.size() and reg.size() > 0
	_canvas.draw_string(font, rect.position + Vector2(46, 26), "Register", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_DIM, a))
	_canvas.draw_string(font, rect.position + Vector2(46, 26), "%d / %d" % [have, reg.size()], HORIZONTAL_ALIGNMENT_RIGHT, STRIP_W - 60,
		UiStyle.SIZE_VALUE, Color(UiStyle.COLOR_GOOD if complete else UiStyle.COLOR_TEXT, a))
	# One tick per register treasure, lit once pocketed.
	var tw := (STRIP_W - 60.0) / maxf(reg.size(), 1)
	for i in reg.size():
		var tr := Rect2(rect.position.x + 46 + i * tw, rect.position.y + 36, tw - 2.0, 5.0)
		_canvas.draw_rect(tr, Color(UiStyle.COLOR_GOOD if held.has(reg[i]) else UiStyle.COLOR_TRACK, a * (0.9 if held.has(reg[i]) else 1.0)))
	if loose > 0:
		var x := rect.position.x + 14.0
		var y := rect.position.y + 52.0
		for l: Dictionary in c.loose:
			var r := Rect2(x, y, 24, 34)
			SlipFace.draw(_canvas, r, SlipCatalog.entry(l.id), a, false, 0.4)
			SlipFace.draw_timer(_canvas, r, float(l.left), a)
			x += 32.0
		var key := Settings.hint(&"island_case")
		var hx := rect.end.x - 150.0
		hx += UiStyle.draw_key_cap(_canvas, ui, Vector2(hx, y + 15), key, UiStyle.SIZE_LABEL, a) + 6.0
		_canvas.draw_string(font, Vector2(hx, y + 15), "pocket", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_TEXT, a))
		_canvas.draw_string(font, Vector2(rect.end.x - 150.0, y + 33), "hold for the case", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL,
			Color(UiStyle.COLOR_DIM, a))
	var task := _active_task()
	if not task.is_empty():
		_draw_task_line(task, rect, font, a)


## The errand in progress, on its own small plate under the strip (bare
## dim text vanished against the sky), a gap clear of the strip's edge, with
## a thin bar of its progress along the plate's foot.
func _draw_task_line(task: Dictionary, strip: Rect2, font: Font, a: float) -> void:
	var size_ := UiStyle.SIZE_SMALL
	var room := STRIP_W + 120.0
	var p := clampf(float(task.progress), 0.0, 1.0)
	var line := UiStyle.fit(font, "Notice · %s · %d%%" % [task.text, roundi(p * 100.0)], size_, room - 28.0)
	var w := minf(room, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x + 28.0)
	var plate := Rect2(strip.get_center().x - w * 0.5, strip.end.y + TASK_GAP, w, TASK_H)
	_canvas.draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_PANEL, UiStyle.COLOR_PANEL.a * a), int(TASK_H * 0.5),
		Color(UiStyle.COLOR_BORDER, UiStyle.COLOR_BORDER.a * a)), plate)
	if p > 0.0:
		var bar := Rect2(plate.position.x + 12.0, plate.end.y - 4.0, (plate.size.x - 24.0) * p, 2.0)
		_canvas.draw_rect(bar, Color(UiStyle.COLOR_GOOD, 0.7 * a))
	_canvas.draw_string(font, Vector2(plate.position.x, plate.position.y + 16.0), line, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, size_,
		Color(UiStyle.COLOR_TEXT, 0.92 * a))


## The task the player accepted with the most progress (still offering).
func _active_task() -> Dictionary:
	var best := {}
	var me := _local()
	for node in get_tree().get_nodes_in_group(&"slip_source"):
		var s := node as SlipSource
		if s == null or s.source != &"task" or not s.available() or not s._accepted.has(me):
			continue
		var p := s.progress_of(me)
		if best.is_empty() or p > float(best.progress):
			best = {"text": s.goal_text(), "progress": p}
	return best


func _draw_toasts(size: Vector2) -> void:
	var font := SlipFace.serif()
	var y := 250.0
	var right := size.x - 24.0
	for t: Dictionary in _toasts:
		var age := float(t.age)
		if age < 0.0:
			continue
		var life := TOAST_TIME * (2.0 if t.get("note", false) else 1.0)
		var slide_in := 1.0 - pow(1.0 - clampf(age / SLIDE, 0.0, 1.0), 3.0)
		var slide_out := clampf((age - life) / SLIDE, 0.0, 1.0)
		var a := slide_in * (1.0 - slide_out)
		var note: bool = t.get("note", false)
		var h := TOAST_H + (22.0 if note else 0.0)
		var rect := Rect2(right - TOAST_W + (1.0 - slide_in) * 40.0 + slide_out * slide_out * 60.0, y, TOAST_W, h)
		var paper := StyleBoxFlat.new()
		paper.bg_color = Color(SlipFace.PAPER, 0.93 * a)
		paper.shadow_color = Color(0, 0, 0, 0.3 * a)
		paper.shadow_size = 8
		paper.shadow_offset = Vector2(0, 3)
		paper.set_corner_radius_all(2)
		_canvas.draw_style_box(paper, rect)
		var id: StringName = t.id
		var face := Rect2(rect.position + Vector2(10, 7), Vector2(27, 38))
		if id != &"":
			SlipFace.draw(_canvas, face, SlipCatalog.entry(id), a, false, 0.0)
		else:
			_canvas.draw_rect(Rect2(face.position + Vector2(-2, 2), Vector2(34, 34)), Color(SlipFace.SEAL_RED, 0.9 * a))
			_canvas.draw_string(UiStyle.kanji_font(), face.position + Vector2(-2, 28), "告", HORIZONTAL_ALIGNMENT_CENTER, 34, 22, Color(0.99, 0.94, 0.88, a))
		var ink := Color(0.45, 0.15, 0.1) if t.warn else SlipFace.INK
		var tx := rect.position.x + 50.0
		var name := str(SlipCatalog.entry(id).get("name", "")) if id != &"" else ""
		_canvas.draw_string(font, Vector2(tx, rect.position.y + 21), UiStyle.fit(font, str(t.title), 14, TOAST_W - 60), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(ink, a))
		var lines: PackedStringArray
		if note:
			lines = UiStyle.wrap(font, str(t.detail), 13, TOAST_W - 62, 3)
		else:
			var second := name if str(t.detail).is_empty() else ("%s · %s" % [name, t.detail] if not name.is_empty() else str(t.detail))
			lines = PackedStringArray([UiStyle.fit(font, second, 13, TOAST_W - 62)])
		for i in lines.size():
			_canvas.draw_string(font, Vector2(tx, rect.position.y + 39 + i * 17), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
				Color(SlipFace.INK, 0.72 * a))
		y += (h + 8.0) * minf(1.0, a * 1.5 + 0.2)


## The red-thread marker: over the traced visitor when on screen, else an
## arrow on the screen's edge pointing their way, with the distance.
func _draw_trace(size: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at := _trace_point()
	var a := clampf(float(_trace.left), 0.0, 1.0)
	var me := _my_body()
	var dist := me.global_position.distance_to(at) if me else 0.0
	var red := Color(0.86, 0.25, 0.2, a)
	var label := "%s · %.0f m" % [_trace.name, dist]
	var font := SlipFace.serif()
	if not camera.is_position_behind(at + Vector3.UP * 2.0):
		var p := camera.unproject_position(at + Vector3.UP * 2.0) / _scale
		if Rect2(Vector2.ZERO, size).grow(-20).has_point(p):
			var pulse := 1.0 + 0.15 * sin(_clock * 4.0)
			var d := PackedVector2Array([p + Vector2(0, -9) * pulse, p + Vector2(7, 0) * pulse, p + Vector2(0, 9) * pulse, p + Vector2(-7, 0) * pulse])
			_canvas.draw_colored_polygon(d, red)
			_canvas.draw_string(font, p + Vector2(-80, -16), label, HORIZONTAL_ALIGNMENT_CENTER, 160, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_TEXT, a))
			return
	# Off screen: an arrow at the edge.
	var centre := size * 0.5
	var local := camera.global_transform.affine_inverse() * at
	var dir := Vector2(local.x, -local.y)
	if local.z > 0.0:
		# Behind the camera: the arrow goes on the side to turn toward. The
		# old flip of the whole vector sent a target behind and below (a
		# rival walking the ground) to the top centre, on the register
		# strip, and mirrored left and right.
		dir = Vector2(1.0 if local.x >= 0.0 else -1.0, 0.0)
	dir = dir.normalized() if dir.length() > 0.001 else Vector2.UP
	var k := minf((centre.x - 44.0) / maxf(absf(dir.x), 0.001), (centre.y - 44.0) / maxf(absf(dir.y), 0.001))
	var edge := centre + dir * k
	var side := Vector2(-dir.y, dir.x)
	_canvas.draw_colored_polygon(PackedVector2Array([edge + dir * 14.0, edge - dir * 6.0 + side * 9.0, edge - dir * 6.0 - side * 9.0]), red)
	_canvas.draw_string(font, edge - dir * 30.0 + Vector2(-80, 5), label, HORIZONTAL_ALIGNMENT_CENTER, 160, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_TEXT, a))


func _trace_point() -> Vector3:
	var island := _island()
	var bodies: Dictionary = island.get(&"bodies") if island and island.get(&"bodies") is Dictionary else {}
	var b: Variant = bodies.get(str(_trace.target))
	if b is Node3D and is_instance_valid(b):
		return (b as Node3D).global_position
	var where: Variant = _trace.where
	if where is Vector3:
		return where
	return IslandLayout.place_point(StringName(str(where)))


## Where a card may sit (canvas px, top and bottom): under the strip with
## room for a bout's bars and a combat tip's plate between (they stack there
## and once touched the card's top), above the Nen panels along the bottom.
func card_room(size: Vector2) -> Vector2:
	var top := size.y * 0.18
	var strip := strip_rect()
	if strip.size.y > 0.0:
		top = maxf(top, strip.end.y / _scale + UNDER_STRIP)
	var bottom := size.y - 172.0 * Settings.hud_scale / _scale
	return Vector2(top, maxf(bottom, top + 120.0))


## The census rows that will be drawn, in register order.
func _census_ids(data: Dictionary) -> Array:
	var slips: Dictionary = data.get("slips", {})
	var ids: Array = [data.slip] if data.has("slip") else slips.keys()
	return ids.filter(func(id: Variant) -> bool: return slips.has(id))


## The card's rect: the census grows a second column when its rows would
## not fit one (24 rows ran off the old fixed card at 15), and rows tighten
## a little before that. Returns {rect, cols, row}.
func card_layout(size: Vector2) -> Dictionary:
	var room := card_room(size)
	var avail := room.y - room.x
	var head := 78.0
	var cols := 1
	var row := 17.0
	var h := 300.0
	if _card.get("kind") == &"census":
		# The fewest columns (up to 3) whose rows fit at 14 px or more; the
		# card used to cap its height at the room and silently drop the last
		# row of each column (Thornback Hare and Amber Bee went missing).
		var n := _census_ids(_card.data).size()
		var per := n
		for c in [1, 2, 3]:
			cols = c
			per = ceili(n / float(c))
			if head + per * 14.0 + 14.0 <= avail:
				break
		h = head + per * 14.0 + 14.0
		if h > avail:
			# Still too tall: give up the room kept for bout bars and a tip
			# plate (rarely both up while reading a census) before cutting rows.
			var strip := strip_rect()
			var hard_top := (strip.end.y / _scale + 8.0) if strip.size.y > 0.0 else size.y * 0.1
			room.x = minf(room.x, hard_top)
			avail = room.y - room.x
		row = clampf((avail - head - 14.0) / maxf(per, 1), 12.0, 17.0)
		h = head + per * row + 14.0
	else:
		var slips: Dictionary = _card.data.get("slips", {})
		h = 76.0 + maxf(1.0, ceilf(slips.size() / 8.0)) * 56.0
	h = minf(h, avail)
	var w: float = [330.0, 560.0, 790.0][cols - 1]
	var top := clampf(size.y * 0.5 - h * 0.5, room.x, maxf(room.x, room.y - h))
	return {"rect": Rect2(24.0, top, w, h), "cols": cols, "row": row}


func _draw_card(size: Vector2) -> void:
	var age := float(_card.age)
	var a := UiStyle.smooth(age / SLIDE) * (1.0 - UiStyle.smooth((age - CARD_TIME) / SLIDE))
	if a <= 0.0:
		return
	var font := SlipFace.serif()
	var data: Dictionary = _card.data
	var layout := card_layout(size)
	var rect: Rect2 = layout.rect
	rect.position.x -= (1.0 - a) * 20.0
	_canvas.draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_PANEL_SOLID, 0.92 * a), UiStyle.RADIUS, Color(UiStyle.COLOR_BORDER, 0.3 * a)), rect)
	var kanji := "覗" if _card.kind == &"glance" else "数"
	_canvas.draw_string(UiStyle.kanji_font(), rect.position + Vector2(14, 36), kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(SlipFace.SEAL_RED.lightened(0.25), a))
	_canvas.draw_string(font, rect.position + Vector2(48, 30), str(_card.title), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_VALUE, Color(UiStyle.COLOR_TEXT, a))
	var y := rect.position.y + 60.0
	if _card.kind == &"glance":
		_canvas.draw_string(font, Vector2(rect.position.x + 48, rect.position.y + 48), "%d pocketed · %d loose" % [int(data.get("pocketed", 0)), int(data.get("loose", 0))],
			HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_DIM, a))
		var slips: Dictionary = data.get("slips", {})
		var x := rect.position.x + 16.0
		var col := 0
		for id: StringName in slips:
			if y > rect.end.y - 46.0:
				break
			var r := Rect2(x + col * 38.0, y, 30, 42)
			SlipFace.draw(_canvas, r, SlipCatalog.entry(id), a, false, 0.3)
			if int(slips[id]) > 1:
				_canvas.draw_string(font, r.end + Vector2(-8, 12), "×%d" % int(slips[id]), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_TEXT, a))
			col += 1
			if col >= 8:
				col = 0
				y += 56.0
		if slips.is_empty():
			_canvas.draw_string(font, Vector2(rect.position.x + 16, y + 20), "Empty pockets.", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_BODY, Color(UiStyle.COLOR_DIM, a))
		return
	var slips: Dictionary = data.get("slips", {})
	var ids := _census_ids(data)
	var cols: int = layout.cols
	var row_h: float = layout.row
	var col_w := (rect.size.x - 32.0 - (cols - 1) * 24.0) / cols
	var per := ceili(ids.size() / float(cols))
	for c in cols:
		var cx := rect.position.x + 16.0 + c * (col_w + 24.0)
		_canvas.draw_string(font, Vector2(cx, y), "slip", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_FAINT, a))
		_canvas.draw_string(font, Vector2(cx, y), "made / copies · held", HORIZONTAL_ALIGNMENT_RIGHT, col_w, UiStyle.SIZE_LABEL, Color(UiStyle.COLOR_FAINT, a))
	if cols > 1:
		var sx := rect.position.x + 16.0 + col_w + 12.0
		_canvas.draw_line(Vector2(sx, y + 6.0), Vector2(sx, rect.end.y - 12.0), Color(UiStyle.COLOR_BORDER, UiStyle.COLOR_BORDER.a * a), 1.0)
	var top := y + 18.0
	for i in ids.size():
		var c := floori(float(i) / per)
		var r := i % per
		var ry := top + r * row_h
		if ry > rect.end.y - 8.0:
			continue
		var cx := rect.position.x + 16.0 + c * (col_w + 24.0)
		var id: StringName = ids[i]
		var row: Dictionary = slips[id]
		var nums := "%d / %d · %d" % [int(row.get("out", 0)), int(row.get("copies", 0)), int(row.get("holders", 0))]
		var nums_w := font.get_string_size(nums, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL).x
		_canvas.draw_string(font, Vector2(cx, ry), UiStyle.fit(font, str(SlipCatalog.entry(id).get("name", id)), UiStyle.SIZE_SMALL, col_w - nums_w - 10.0),
			HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_TEXT, a))
		_canvas.draw_string(font, Vector2(cx, ry), nums, HORIZONTAL_ALIGNMENT_RIGHT, col_w, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_DIM, a))


func _draw_win(size: Vector2) -> void:
	var age := float(_win.age)
	var modal: bool = _win.get("modal", false)
	var a := UiStyle.smooth(age / 0.8) * (1.0 if modal else 1.0 - UiStyle.smooth((age - 8.0) / 1.0))
	if a <= 0.0:
		return
	var font := SlipFace.serif()
	var ui := ThemeDB.fallback_font
	if modal:
		_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.04, 0.55 * a))
	var rect := Rect2(size.x * 0.5 - 280.0, size.y * 0.32, 560.0, 170.0 if modal else 110.0)
	_canvas.draw_style_box(UiStyle.panel(Color(UiStyle.COLOR_PANEL_SOLID, 0.94 * a), 14, Color(SlipFace.SEAL_RED, 0.45 * a)), rect)
	_canvas.draw_string(UiStyle.kanji_font(), Vector2(rect.position.x, rect.position.y + 64), "全札", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 44,
		Color(SlipFace.SEAL_RED.lightened(0.2), a))
	var line := "The register is whole. The island is yours." if _win.mine else "%s completed the register; the island is closed." % _visitor_name(str(_win.visitor))
	_canvas.draw_string(font, Vector2(rect.position.x, rect.position.y + 96), line, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, UiStyle.SIZE_TITLE, Color(UiStyle.COLOR_TEXT, a))
	if modal:
		var pad := Settings.active_device == Settings.Device.CONTROLLER
		var x := rect.position.x + rect.size.x * 0.5 - 170.0
		var y := rect.position.y + 140.0
		x += UiStyle.draw_key_cap(_canvas, ui, Vector2(x, y), "A" if pad else "Enter", UiStyle.SIZE_SMALL, a) + 8.0
		_canvas.draw_string(font, Vector2(x, y), "return to the valley", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_BODY, Color(UiStyle.COLOR_TEXT, a))
		x += 170.0
		x += UiStyle.draw_key_cap(_canvas, ui, Vector2(x, y), "B" if pad else "Esc", UiStyle.SIZE_SMALL, a) + 8.0
		_canvas.draw_string(font, Vector2(x, y), "stay a while", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_BODY, Color(UiStyle.COLOR_TEXT, a))


func _draw_death(size: Vector2) -> void:
	var age := float(_death.age)
	var dark := UiStyle.smooth(age / 1.2)
	_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.01, 0.02, 0.86 * dark))
	var font := SlipFace.serif()
	var a := UiStyle.smooth((age - 0.4) / 0.9)
	var c := size * 0.5
	_canvas.draw_string(UiStyle.kanji_font(), Vector2(0, c.y - 40), "拒", HORIZONTAL_ALIGNMENT_CENTER, size.x, 56, Color(SlipFace.SEAL_RED.lightened(0.15), a))
	_canvas.draw_string(font, Vector2(0, c.y + 20), "The island will not take you back.", HORIZONTAL_ALIGNMENT_CENTER, size.x, UiStyle.SIZE_TITLE + 4,
		Color(UiStyle.COLOR_TEXT, a))
	_canvas.draw_string(font, Vector2(0, c.y + 50), "Your case comes apart on the sea wind; the tide carries you to the valley shore.",
		HORIZONTAL_ALIGNMENT_CENTER, size.x, UiStyle.SIZE_BODY, Color(UiStyle.COLOR_DIM, a))


## A wash of white aura smoke over the screen (ferry, recall).
func _draw_veil(size: Vector2) -> void:
	var a := UiStyle.smooth(_veil) * (0.85 if SlipFx.detail() > GraphicsQuality.LOW else 0.6)
	_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(0.92, 0.95, 1.0, a * 0.7))
	if SlipFx.detail() == GraphicsQuality.LOW:
		return
	for i in 14:
		var t := _clock * 0.3 + i * 1.7
		var p := Vector2(fmod(i * 197.0 + sin(t) * 60.0, size.x), size.y * (1.0 - fmod(i * 0.13 + (1.0 - _veil) * 0.6, 1.0)))
		var r := 90.0 + 60.0 * sin(i * 2.1 + t)
		for k in 3:
			_canvas.draw_circle(p, r * (1.0 - k * 0.28), Color(1, 1, 1, 0.07 * a))


# --- Helpers ------------------------------------------------------------------------------

func _island() -> Object:
	if session:
		return session
	return get_node_or_null(^"/root/Island")


func _state() -> Variant:
	var island := _island()
	return island.get(&"state") if island else null


func _local() -> String:
	var island := _island()
	return str(island.get(&"local_id")) if island else "you"


func _local_case() -> SlipCase:
	var island := _island()
	if island == null or not bool(island.get(&"active")) or not island.has_method(&"local_case"):
		return null
	return island.local_case()


func _visitor_name(v: String) -> String:
	var state: Variant = _state()
	if state and state.visitors.has(v):
		return str(state.visitors[v].get("name", v))
	return v


func _place_name(id: StringName) -> String:
	var island := _island()
	var places: Dictionary = island.get(&"places") if island and island.get(&"places") is Dictionary else {}
	if places.has(id):
		return str(places[id].name)
	return str(IslandLayout.place(id).get("name", String(id).capitalize()))


func _my_body() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D


func _online() -> bool:
	var net := get_node_or_null(^"/root/Net")
	return net != null and bool(net.get(&"online"))
