class_name HatsuBar
extends Control
## The composed Hatsu in a fight, at a glance: moves 1-3 as slots, each with
## the input that casts it (keyboard 1 / 2 / 3; on a pad the hatsu button
## held + strike / kick / step), its name, what its last use cost, and its
## state (ready, gathering with a fill, waiting in the buffer, armed, a fuse,
## out in the world, cooling down). The last used move (the one the hatsu
## input uses) is lit; a slot flashes when its input goes down.
##
## Above the slots, what the fundamentals are doing to the Hatsu right now:
## "隠 hidden" while In cloaks casts (and what it costs), the Ryu lean
## ("攻 +12%" offence effects, "守 +12%" shields and holds), and En's warning
## when it feels another user's trap ("罠 2 · 3.1 m").
##
## TypeHud makes one and sits it above itself (same panel row and scale, so
## the root's content_scale_factor keeps it sharp on Retina). It shows only
## while a composed Hatsu with moves is selected and Hatsu is learned, and
## fades in and out (UiStyle.FADE_TIME). Drawn by hand with UiStyle.

const SLOT_W := 108.0
const SLOT_H := 50.0
const GAP := 8.0
const STRIP_H := 18.0
const PANEL_SIZE := Vector2(SLOT_W * 3.0 + GAP * 2.0, SLOT_H + STRIP_H + 4.0)
## How long a pressed slot flashes (s).
const FLASH := 0.35

var _nen: NenController
var _shown := 0.0
var _flash: Array[float] = [0.0, 0.0, 0.0]
var _time := 0.0
var _bound: HatsuTechnique
var _trap_ping := 0.0
## Frames drawn with slots in them (tests: the drawing ran without error).
var drawn := 0


func _ready() -> void:
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Follows `nen` (TypeHud hands it over; tests too).
func bind(nen: NenController) -> void:
	if _nen == nen:
		return
	_nen = nen
	if not nen.en_traps_changed.is_connected(_on_traps):
		nen.en_traps_changed.connect(_on_traps)


## The input that casts move `index` on `device` (Settings.Device), short:
## "1" on keys; "D-pad ←+X" on a pad (the hatsu button held, then the
## strike / kick / step button), following the player's bindings.
static func cast_hint(index: int, device: int) -> String:
	var settings := _settings()
	if settings == null:
		return str(index + 1)
	if device == settings.Device.CONTROLLER:
		var mod: String = settings.hint_for(&"hatsu", device)
		var face: String = settings.hint_for(NenController.PAD_CAST_ACTIONS[index], device) \
			if index < NenController.PAD_CAST_ACTIONS.size() else ""
		if not mod.is_empty() and not face.is_empty():
			return "%s+%s" % [mod, face]
	var key: String = settings.hint_for(StringName("hatsu_select_%d" % (index + 1)), settings.Device.KEYBOARD_MOUSE)
	return key if not key.is_empty() else str(index + 1)


static func _settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Settings") if tree else null


func _composed() -> HatsuTechnique:
	if _nen == null or _nen.hatsu == null or not is_instance_valid(_nen.hatsu):
		return null
	return _nen.hatsu if _nen.hatsu.has_method(&"cast_press") else null


func _process(delta: float) -> void:
	_time += delta
	var technique := _composed()
	if technique != _bound:
		if _bound and is_instance_valid(_bound) and _bound.is_connected(&"cast_pressed", _on_pressed):
			_bound.disconnect(&"cast_pressed", _on_pressed)
			if _bound.is_connected(&"tell_started", _on_tell):
				_bound.disconnect(&"tell_started", _on_tell)
		_bound = technique
		if technique:
			technique.connect(&"cast_pressed", _on_pressed)
			if technique.has_signal(&"tell_started"):
				technique.connect(&"tell_started", _on_tell)
	var want := technique != null and int(technique.call(&"move_count")) > 0 \
		and _nen.knows(NenProgress.Technique.HATSU)
	_shown = move_toward(_shown, 1.0 if want else 0.0, delta / UiStyle.FADE_TIME)
	for i in _flash.size():
		_flash[i] = maxf(0.0, _flash[i] - delta / FLASH)
	_trap_ping = maxf(0.0, _trap_ping - delta * 1.5)
	if _shown > 0.0 or visible:
		visible = _shown > 0.0
		queue_redraw()


func _on_pressed(index: int) -> void:
	if index >= 0 and index < _flash.size():
		_flash[index] = 1.0


## A feint (guard + a cast input) flashes its slot softer than a cast, so
## the player sees it went out without mistaking it for the move.
func _on_tell(index: int, _seconds: float, feint: bool) -> void:
	if feint and index >= 0 and index < _flash.size():
		_flash[index] = maxf(_flash[index], 0.6)


func _on_traps(count: int) -> void:
	if count > 0:
		_trap_ping = 1.0


## A pressed slot's flash (0..1), for tests.
func flash_of(index: int) -> float:
	return _flash[index] if index >= 0 and index < _flash.size() else 0.0


# --- Drawing --------------------------------------------------------------------

func _draw() -> void:
	var technique := _composed()
	if technique == null or _shown <= 0.0:
		return
	var a := UiStyle.smooth(_shown)
	var font := get_theme_default_font()
	_draw_strip(technique, font, a)
	var count := mini(int(technique.call(&"move_count")), 3)
	var settings := _settings()
	var device: int = settings.active_device if settings else 0
	for i in count:
		_draw_slot(technique, i, Rect2(i * (SLOT_W + GAP), STRIP_H + 4.0, SLOT_W, SLOT_H), font, device, a)
	drawn += 1


## The line above the slots: In, the Ryu lean, En's traps.
func _draw_strip(technique: HatsuTechnique, font: Font, a: float) -> void:
	var x := 2.0
	var y := STRIP_H - 4.0
	var kanji := UiStyle.kanji_font()
	if technique.concealment > 0.05:
		var cost := HatsuParts.in_cast_cost(float(technique.call(&"fundamentals")["in"])) * technique.concealment
		x = _tag(kanji, font, x, y, "隠", "hidden  +%.0f AP a cast" % cost, UiStyle.COLOR_AURA, a)
	var lean: float = technique.call(&"ryu_lean")
	if absf(lean) >= 0.01:
		var offence := lean > 0.0
		x = _tag(kanji, font, x, y, "攻" if offence else "守",
			"%+d%% %s" % [roundi(absf(lean) * 100.0), "strikes" if offence else "shields, holds"],
			UiStyle.COLOR_WARN.lerp(UiStyle.COLOR_TEXT, 0.4) if offence else UiStyle.COLOR_GOOD, a)
	if _nen and not _nen.en_traps.is_empty():
		var near := INF
		var from := (_nen.get_parent() as Node3D).global_position if _nen.get_parent() is Node3D else Vector3.ZERO
		for p in _nen.en_traps:
			near = minf(near, from.distance_to(p))
		var pulse := 0.75 + 0.25 * sin(_time * 8.0) + 0.4 * _trap_ping
		_tag(kanji, font, x, y, "罠", "%d  ·  %.1f m" % [_nen.en_traps.size(), near], UiStyle.COLOR_WARN, a * clampf(pulse, 0.0, 1.0))


func _tag(kanji: Font, font: Font, x: float, y: float, glyph: String, text: String, color: Color, a: float) -> float:
	draw_string(kanji, Vector2(x, y), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(color, a))
	x += kanji.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 4.0
	draw_string(font, Vector2(x, y - 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(color, 0.85 * a))
	return x + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL).x + 14.0


func _draw_slot(technique: HatsuTechnique, i: int, rect: Rect2, font: Font, device: int, a: float) -> void:
	var move: Dictionary = (technique.call(&"moves") as Array)[i]
	var selected := int(technique.get(&"move_index")) == i
	var flash := _flash[i] * _flash[i]
	var state := _state(technique, i)
	var busy: bool = state.busy
	var border := Color(UiStyle.COLOR_AURA, (0.4 if selected else 0.14) + 0.55 * flash)
	var plate := UiStyle.panel(Color(UiStyle.COLOR_PANEL, UiStyle.COLOR_PANEL.a * a), 8, Color(border, border.a * a))
	if flash > 0.01:
		plate.bg_color = plate.bg_color.lerp(Color(UiStyle.COLOR_AURA, 0.35 * a), flash * 0.5)
	draw_style_box(plate, rect)
	# Fill: a charge's gather, or a cooldown running out.
	var fill: float = state.fill
	if fill > 0.0:
		var bar := Rect2(rect.position + Vector2(6, rect.size.y - 6), Vector2((rect.size.x - 12) * clampf(fill, 0.0, 1.0), 2))
		draw_rect(bar, Color(UiStyle.COLOR_AURA, 0.8 * a))
	# The input that casts it.
	var hint := cast_hint(i, device)
	var cap_x := rect.position.x + 6.0
	var cap_y := rect.position.y + 17.0
	var parts := hint.split("+")
	for k in parts.size():
		var label: String = parts[k].replace("D-pad ", "")
		cap_x += UiStyle.draw_key_cap(self, font, Vector2(cap_x, cap_y), label, UiStyle.SIZE_LABEL, a, flash > 0.2 or selected) + 3.0
	# Its name, and the mastery pips beside it.
	var name_x := cap_x + 2.0
	var name_w := rect.end.x - name_x - 6.0
	draw_string(font, Vector2(name_x, cap_y), UiStyle.fit(font, HatsuParts.move_name(move), UiStyle.SIZE_SMALL, name_w),
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_TEXT.lerp(Color.WHITE, flash), a))
	var reached := HatsuParts.mastery_milestone(float(technique.call(&"mastery_of", i)))
	for k in 4:
		var p := Vector2(rect.end.x - 8.0 - k * 5.0, rect.position.y + rect.size.y - 13.0)
		draw_circle(p, 1.6, Color(UiStyle.COLOR_AURA, (0.85 if 3 - k <= reached else 0.18) * a), true, -1.0, true)
	# State and cost.
	var text: String = state.text
	var color: Color = state.color
	if not busy:
		var costs: Array = technique.get(&"last_cost")
		var cost: float = costs[i] if i < costs.size() else -1.0
		if cost >= 0.0:
			text = "%s  ·  %.0f AP" % [text, cost]
	draw_string(font, Vector2(rect.position.x + 7.0, rect.position.y + 36.0), UiStyle.fit(font, text, UiStyle.SIZE_LABEL, rect.size.x - 34.0),
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(color, a))


## {text, color, fill 0..1, busy} for move `i`.
func _state(technique: HatsuTechnique, i: int) -> Dictionary:
	var out := {"text": "Ready", "color": UiStyle.COLOR_DIM, "fill": 0.0, "busy": false}
	var missing: String = technique.call(&"missing_reason", i)
	if not missing.is_empty():
		out.text = "Can't form"
		out.color = UiStyle.COLOR_WARN
		return out
	if int(technique.call(&"charging_move")) == i:
		var c: float = technique.get(&"charge")
		out.text = "Gathered" if c >= 1.0 else "Gathering"
		out.fill = c
		out.color = UiStyle.COLOR_AURA
		out.busy = true
		return out
	if int(technique.call(&"buffered_move")) == i:
		out.text = "Waiting…"
		out.color = UiStyle.COLOR_AURA
		out.busy = true
		return out
	if technique.call(&"is_armed", i):
		out.text = "Armed"
		out.color = UiStyle.COLOR_GOOD
		out.busy = true
		return out
	var fuse: float = technique.call(&"fuse_left", i)
	if fuse >= 0.0:
		out.text = "Fuse %.1f s" % fuse
		out.color = UiStyle.COLOR_GOOD
		out.busy = true
		return out
	var carrier: HatsuCarrier = technique.call(&"carrier_of_move", i)
	if carrier:
		var wait := carrier.ready_in()
		if carrier.is_active():
			out.text = "Out"
			out.color = UiStyle.COLOR_AURA
			out.busy = true
		elif wait > 0.0:
			out.text = "%.1f s" % wait
			out.fill = 1.0 - clampf(wait / 1.0, 0.0, 1.0)
			out.busy = true
	return out
