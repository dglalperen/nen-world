extends Label
## The control hints at the top of the screen, built from the live bindings
## (Settings) for the device in use, so a rebound key or a picked-up
## controller shows straight away.
##
## Compact by default: one short row of key caps for what matters right now,
## most specific first:
## - hanging from a ledge: climb / drop;
## - an object in hand: throw, Shu, set it down;
## - a new player who hasn't moved, looked, jumped and sprinted yet: the basics;
## - something to fight within reach (a dummy, Tsumugi): strike, kick, heavy,
##   grab, guard, step, lock on, Ko, Ken, Gyo, Ryu;
## - otherwise the Nen this user has learned (Ren, Zetsu, Ten, Gyo, En, Hatsu),
##   and in free training the Hatsu range ({hatsu_range}); while a range
##   session is on, its own keys (step designs, reset the numbers) lead.
## The mouse-capture hint leads while the mouse is free. The row ends with the
## key that opens the full list ({hints_toggle}); the full list groups every
## control, learned ones only in an apprenticeship. On a pad, which has no
## spare button for it, the row ends with the pause menu instead (its
## Controls page draws the whole layout). The row cross-fades when the
## context changes instead of jumping.
##
## Keys come from Settings.hint, which also names shared inputs (sprint =
## the step key held, pad Zetsu = interact held) and combinations (Ken =
## guard + Ren, grab = strike + kick), so nothing here hard-codes a key.
##
## The node stays a Label (the scene's), but draws itself; its text is empty.

const T := NenProgress.Technique
const SIZE := 14
const KEY_SIZE := 13
const GAP := 18.0
const ROW_HEIGHT := 30.0
## Things in reach of a strike or a sparring bout count as "a fight nearby".
const FIGHT_RANGE := 4.5

var _nen: NenController
var _player: Player
## What the compact row shows: [[key, label], ...]; and what it is fading to.
var _items: Array = []
var _next: Array = []
var _pending := false
var _alpha := 0.0
var _expanded := 0.0
var _check := 0.0
## The basics, learned by doing (once per session).
var _did := {"move": 0.0, "look": 0.0, "jump": false, "sprint": false}
var _full: Array = []
var _dirty := true


func _ready() -> void:
	text = ""
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Settings.bindings_changed.connect(_mark_dirty)
	Settings.device_changed.connect(_mark_dirty)
	Settings.changed.connect(_mark_dirty)
	_connect_nen.call_deferred()


func _mark_dirty() -> void:
	_dirty = true


## In an apprenticeship only what has been learned is listed.
func _connect_nen() -> void:
	_player = get_tree().get_first_node_in_group("player") as Player
	_nen = _player.nen if _player else null
	if _nen == null:
		return
	_nen.progress_changed.connect(func(_p: NenProgress) -> void: _dirty = true)
	_nen.awakened.connect(func(_path: int) -> void: _dirty = true)
	_nen.progress.technique_unlocked.connect(func(_t: int) -> void: _dirty = true)
	_nen.progress_changed.connect(func(p: NenProgress) -> void:
		p.technique_unlocked.connect(func(_t: int) -> void: _dirty = true))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"hints_toggle") and not event.is_echo():
		Settings.toggle_hints()
		get_viewport().set_input_as_handled()


func _knows(technique: int) -> bool:
	return _nen == null or _nen.knows(technique)


func _process(delta: float) -> void:
	_track_basics(delta)
	_check -= delta
	if _check <= 0.0 or _dirty:
		_check = 0.25
		if _dirty:
			_full = _full_list()
			_dirty = false
		var wanted := _compact_items()
		_pending = wanted != _items
		if _pending:
			_next = wanted
	# Cross-fade: out, swap, in.
	if _pending:
		_alpha = move_toward(_alpha, 0.0, delta / 0.15)
		if _alpha <= 0.0:
			_items = _next
			_pending = false
	else:
		_alpha = move_toward(_alpha, 1.0, delta / UiStyle.FADE_TIME)
	_expanded = move_toward(_expanded, 1.0 if Settings.hints_expanded else 0.0, delta / UiStyle.FADE_TIME)
	queue_redraw()


func _track_basics(delta: float) -> void:
	if _player == null:
		return
	if _player.planar_velocity.length() > 1.0:
		_did.move += delta
	if Input.is_action_pressed(&"jump"):
		_did.jump = true
	if Input.is_action_pressed(&"sprint") and _player.planar_velocity.length() > 1.0:
		_did.sprint = true
	if absf(Input.get_last_mouse_velocity().x) > 50.0 or Input.get_vector("look_left", "look_right", "look_up", "look_down").length() > 0.3:
		_did.look += delta


func _new_player() -> bool:
	return _did.move < 3.0 or _did.look < 1.0 or not _did.jump or not _did.sprint


# --- What to show ---------------------------------------------------------------

func _pad() -> bool:
	return Settings.active_device == Settings.Device.CONTROLLER


func _compact_items() -> Array:
	var s := Settings
	var items: Array = []
	if not _pad() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		items.append(["Click", "capture the mouse"])
	if _player and _player.ledge.state == LedgeClimber.State.HANGING:
		items.append([s.hint(&"move_forward") + "/" + s.hint(&"jump"), "climb"])
		items.append([s.hint(&"move_back"), "drop"])
		return _with_toggle(items)
	var hands: HeldObjectHands = _player.combat.hands if _player and _player.combat else null
	if hands and hands.holding:
		items.append([s.hint(&"throw"), "throw"])
		if _knows(T.SHU):
			items.append([s.hint(&"shu"), "Shu"])
		items.append([s.hint(&"attack"), "swing"])
		items.append([s.hint(&"interact"), "set down"])
		return _with_toggle(items)
	if _new_player():
		items.append([s.move_hint(), "move"])
		items.append(["Right Stick" if _pad() else "Mouse", "look"])
		items.append([s.hint(&"jump"), "jump"])
		items.append(["hold " + s.hint(&"sprint"), "sprint"])
		return _with_toggle(items)
	if _fight_nearby():
		items.append([s.hint(&"attack"), "strike"])
		items.append([s.hint(&"kick"), "kick"])
		items.append([s.hint(&"heavy_attack"), "heavy"])
		items.append([s.hint(&"grab"), "grab"])
		items.append([_guard_hint(), "guard / parry"])
		items.append(["tap " + s.hint(&"dodge"), "step"])
		items.append([s.hint(&"lock_on"), "lock on"])
		if _knows(T.KO):
			items.append(["hold " + s.hint(&"ko"), "Ko"])
		if _knows(T.KEN):
			items.append([s.hint(&"ken"), "Ken"])
		if _knows(T.GYO):
			items.append([s.hint(&"gyo"), "Gyo"])
		if _knows(T.RYU):
			items.append([_guard_hint() + " + " + ("D-pad ↑↓" if _pad() else "Wheel"), "Ryu split"])
		return _with_toggle(items)
	if _knows(T.REN):
		items.append(["hold " + s.hint(&"ren"), "Ren"])
	if _knows(T.ZETSU):
		items.append([s.hint(&"zetsu"), "Zetsu"])
	if _knows(T.TEN):
		items.append([s.hint(&"ten_toggle"), "Ten"])
	if _knows(T.GYO):
		items.append([s.hint(&"gyo"), "Gyo"])
	if _knows(T.EN):
		items.append(["hold " + s.hint(&"en"), "En"])
	if _knows(T.HATSU):
		var moves := _hatsu_moves()
		if moves > 1:
			items.append([_cast_hint(moves), "Hatsu moves"])
		items.append([s.hint(&"hatsu"), "Hatsu (last move)" if moves > 1 else "Hatsu"])
		if _nen and _nen.progress.sandbox:
			if _range_on():
				items.push_front([s.hint(&"hatsu_range_reset"), "reset numbers"])
				items.push_front([s.hint(&"hatsu_range_prev") + " " + s.hint(&"hatsu_range_next"), "next design"])
			items.append([s.hint(&"hatsu_range"), "Hatsu range"])
	if _on_island():
		items.append([s.hint(&"island_case"), "slip case (tap: pocket)"])
	if items.is_empty() or (_nen and not _nen.progress.sandbox and not _nen.progress.awakened):
		items.append([s.hint(&"journal"), "journal"])
	return _with_toggle(items)


## On Fudajima the slip case key matters; elsewhere it does nothing.
func _on_island() -> bool:
	var island := get_node_or_null(^"/root/Island")
	return island != null and bool(island.get(&"active"))


## Moves of the selected composed Hatsu (0 for a classic technique).
func _hatsu_moves() -> int:
	if _nen == null or _nen.hatsu == null or not is_instance_valid(_nen.hatsu) or not _nen.hatsu.has_method(&"cast_press"):
		return 0
	return int(_nen.hatsu.call(&"move_count"))


## The direct-cast inputs as one hint: "1–3" on keys, "D-pad ←+X/Y/B" on a pad.
func _cast_hint(moves: int) -> String:
	var n := clampi(moves, 1, 3)
	var s := Settings
	if _pad() and moves > 1:
		var faces: Array[String] = []
		for i in n:
			faces.append(s.hint(NenController.PAD_CAST_ACTIONS[i]))
		return "%s+%s" % [s.hint(&"hatsu"), "/".join(faces)]
	return s.hint(&"hatsu_select_1") if n == 1 else "%s–%s" % [s.hint(&"hatsu_select_1"), s.hint(&"hatsu_select_%d" % n)]


## True while a Hatsu range session is on (HatsuRange, free training).
func _range_on() -> bool:
	var hatsu_range := get_tree().root.get_node_or_null(^"HatsuRange")
	return hatsu_range != null and bool(hatsu_range.get(&"active"))


func _with_toggle(items: Array) -> Array:
	var toggle := Settings.hint_for(&"hints_toggle", Settings.active_device)
	if toggle.is_empty():
		items.append([Settings.hint(&"menu"), "controls"])
	else:
		items.append([toggle, "all controls" if not Settings.hints_expanded else "fewer"])
	return items


func _fight_nearby() -> bool:
	if _player == null:
		return false
	if _player.combat and (_player.combat.guarding or _player.combat.seq.current != null):
		return true
	var at := _player.global_position
	for node in get_tree().get_nodes_in_group(&"strike_target"):
		var target := node as Node3D
		if target and target != _player and target.global_position.distance_to(at) < FIGHT_RANGE:
			return true
	return false


## The full reference: [[group, [[key, label], ...]], ...].
func _full_list() -> Array:
	var s := Settings
	var pad := _pad()
	var sandbox := _nen == null or _nen.progress.sandbox
	var groups: Array = []
	var move: Array = [
		[s.move_hint(), "move"], ["Right Stick" if pad else "Mouse", "look"], ["hold " + s.hint(&"sprint"), "sprint"],
		[s.hint(&"jump"), "jump (hold = higher)"], [s.hint(&"move_forward") + "/" + s.hint(&"jump"), "climb a grabbed ledge"],
	]
	if not pad:
		move.insert(3, [s.hint(&"walk"), "walk"])
		move.append(["Wheel", "zoom"])
	groups.append(["MOVE", move])
	var fight: Array = [[s.hint(&"attack"), "strike"], [s.hint(&"heavy_attack"), "heavy strike"],
		[s.hint(&"kick"), "kick (chain after strikes: roundhouse)"], [_guard_hint() + "+" + s.hint(&"kick"), "axe kick"],
		[s.hint(&"grab"), "grab and throw"], [_guard_hint(), "guard (raise just before a blow: parry)"],
		["tap " + s.hint(&"dodge"), "aura step (no direction: back; in the air: dash)"],
		["tap " + s.hint(&"dodge") + " then " + s.hint(&"attack"), "dash-in strike"],
		[s.hint(&"jump") + " then " + s.hint(&"kick"), "stomp"], [s.hint(&"lock_on"), "lock on"]]
	if _knows(T.SHU):
		fight.append([s.hint(&"throw"), "throw a held object"])
	groups.append(["FIGHT", fight])
	var nen: Array = []
	if _knows(T.REN): nen.append(["hold " + s.hint(&"ren"), "Ren"])
	if _knows(T.ZETSU): nen.append([s.hint(&"zetsu"), "Zetsu"])
	if _knows(T.TEN): nen.append([s.hint(&"ten_toggle"), "release Ten"])
	if _knows(T.GYO): nen.append([s.hint(&"gyo"), "Gyo"])
	if _knows(T.EN): nen.append(["hold " + s.hint(&"en"), "En"])
	if _knows(T.RYU): nen.append([_guard_hint() + " + " + ("D-pad ↑↓" if pad else "wheel"), "Ryu split (offence / defence)"])
	if _knows(T.KO): nen.append(["hold " + s.hint(&"ko"), "Ko (then strike, kick or heavy)"])
	if _knows(T.KEN): nen.append([s.hint(&"ken"), "Ken"])
	if _knows(T.IN): nen.append([s.hint(&"in"), "In"])
	if _knows(T.SHU): nen.append([s.hint(&"shu"), "Shu"])
	if not nen.is_empty():
		groups.append(["NEN", nen])
	var hatsu: Array = []
	var moves := _hatsu_moves()
	if _knows(T.HATSU):
		if moves > 0:
			hatsu.append([_cast_hint(moves), "cast a move directly (tap, or hold to charge / aim)"])
			hatsu.append([s.hint(&"hatsu"), "the last move used"])
			if moves > 1:
				hatsu.append([_guard_hint() + "+" + s.hint(&"hatsu"), "next move (no cast)"])
			hatsu.append([_guard_hint() + "+" + _cast_hint(moves), "feint a move (only its tell)"])
		else:
			hatsu.append([s.hint(&"hatsu"), "use Hatsu"])
	if sandbox:
		if not pad and moves == 0:
			hatsu.append(["%s–%s" % [s.hint(&"hatsu_select_1"), s.hint(&"hatsu_select_6")], "try other types"])
		elif not pad:
			hatsu.append(["%s–%s" % [s.hint(&"hatsu_select_4"), s.hint(&"hatsu_select_6")], "try other types"])
		hatsu.append([s.hint(&"nen_type_cycle"), "change type (debug)"])
		hatsu.append([s.hint(&"hatsu_range"), "Hatsu range: every preset on targets, live numbers"])
		hatsu.append([s.hint(&"hatsu_range_prev") + " " + s.hint(&"hatsu_range_next"), "range: previous / next design"])
		hatsu.append(["hold " + s.hint(&"ren"), "at the glass of water: learn your type"])
	if not hatsu.is_empty():
		groups.append(["HATSU", hatsu])
	var system: Array = [[s.hint(&"interact"), "talk / interact / pick up"], [s.hint(&"menu"), "menu (all controls)"]]
	if not sandbox:
		system.append([s.hint(&"journal"), "journal"])
	if _on_island():
		system.append([s.hint(&"island_case"), "slip case: tap pockets the oldest loose slip, hold opens"])
	var toggle := s.hint_for(&"hints_toggle", s.active_device)
	if not toggle.is_empty():
		system.append([toggle, "fewer hints"])
	groups.append(["SYSTEM", system])
	return groups


## Guard, with both inputs if the player gave it a second one.
func _guard_hint() -> String:
	var events := Settings.events_for(&"guard", Settings.active_device)
	if events.size() < 2:
		return Settings.hint(&"guard")
	return "%s/%s" % [Settings.short_label(events[0]), Settings.short_label(events[1])]


# --- Drawing --------------------------------------------------------------------

func _draw() -> void:
	var font := get_theme_default_font()
	var width := get_viewport_rect().size.x - position.x * 2.0
	var compact := 1.0 - _expanded
	# On Fudajima the register strip sits top centre: the compact row wraps
	# before it instead of running underneath.
	var island_hud := get_tree().get_first_node_in_group(&"island_hud") if compact > 0.01 else null
	if island_hud and island_hud.has_method(&"strip_rect"):
		var strip: Rect2 = island_hud.call(&"strip_rect")
		if strip.size.x > 0.0:
			width = minf(width, strip.position.x - global_position.x - 12.0)
	if compact > 0.01:
		_draw_row(font, Vector2(0, SIZE + 4.0), _items, _alpha * UiStyle.smooth(compact), width, true)
	if _expanded > 0.01:
		_draw_full(font, UiStyle.smooth(_expanded), width)


## One row of [key] label pairs; wraps if it must. Returns the height used.
func _draw_row(font: Font, at: Vector2, items: Array, a: float, width: float, plate := false) -> float:
	if a <= 0.01 or items.is_empty():
		return 0.0
	var x := at.x
	var y := at.y
	# A soft plate behind the row so it reads over bright sky.
	var row_w := _row_width(font, items)
	if plate and row_w <= width:
		var backing := UiStyle.panel(Color(0.03, 0.04, 0.06, 0.38 * a), 8, Color(0, 0, 0, 0))
		draw_style_box(backing, Rect2(at.x - 8.0, at.y - SIZE - 6.0, row_w + 16.0 - GAP, ROW_HEIGHT))
	for i in items.size():
		var item: Array = items[i]
		var last := i == items.size() - 1
		var key_w := UiStyle.key_cap_width(font, item[0], KEY_SIZE)
		var label_w := font.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
		if x > at.x and x + key_w + 6.0 + label_w > at.x + width:
			x = at.x
			y += ROW_HEIGHT
		var tone := a * (0.8 if last else 1.0)
		x += UiStyle.draw_key_cap(self, font, Vector2(x, y), item[0], KEY_SIZE, tone) + 6.0
		draw_string_outline(font, Vector2(x, y), item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 4, Color(0, 0, 0, 0.45 * tone))
		draw_string(font, Vector2(x, y), item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE,
			Color(UiStyle.COLOR_DIM if last else UiStyle.COLOR_TEXT, tone))
		x += label_w + GAP
	return y - at.y + ROW_HEIGHT


## Every group on its own line, on a soft panel.
func _draw_full(font: Font, a: float, width: float) -> void:
	var label_w := 70.0
	# Measure first for the panel behind.
	var panel_w := minf(width, 1100.0)
	var rows := 0.0
	for group: Array in _full:
		rows += _measure_rows(font, group[1], panel_w - label_w - 18.0)
	var panel := UiStyle.panel(Color(UiStyle.COLOR_PANEL, UiStyle.COLOR_PANEL.a * a), UiStyle.RADIUS,
		Color(UiStyle.COLOR_BORDER, UiStyle.COLOR_BORDER.a * a))
	draw_style_box(panel, Rect2(-10, -4, panel_w + 20.0, rows * ROW_HEIGHT + 14.0))
	var y := SIZE + 6.0
	for group: Array in _full:
		draw_string(font, Vector2(4, y), group[0], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL,
			Color(UiStyle.COLOR_DIM, a))
		y += _draw_row(font, Vector2(label_w, y), group[1], a, panel_w - label_w - 18.0)


func _row_width(font: Font, items: Array) -> float:
	var x := 0.0
	for item: Array in items:
		x += UiStyle.key_cap_width(font, item[0], KEY_SIZE) + 6.0 + font.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x + GAP
	return x


func _measure_rows(font: Font, items: Array, width: float) -> float:
	var x := 0.0
	var rows := 1.0
	for item: Array in items:
		var w := UiStyle.key_cap_width(font, item[0], KEY_SIZE) + 6.0 + font.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
		if x > 0.0 and x + w > width:
			x = 0.0
			rows += 1.0
		x += w + GAP
	return rows
