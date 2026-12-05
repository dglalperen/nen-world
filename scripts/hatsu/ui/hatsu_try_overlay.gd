class_name HatsuTryOverlay
extends CanvasLayer
## Trying a draft Hatsu on the dojo mat (free training): a slip of washi
## pinned to the top of the screen while the unsealed design is held for a
## moment. It names the draft, shows its moves with the one selected inked
## in (and any lying armed), the keys to cast its moves (direct cast), the
## key back to the scroll, and an ensō that closes as the time runs out.
## The builder (HatsuBuilder) shows it, hears `return_requested` and puts
## everything back.
##
## Scales like the HUD (Settings.hud_scale, shrunk to fit the window).

signal return_requested

const BASE := Vector2(580, 118)
## Below the control hints along the top edge.
const TOP := 56.0

var ink := HatsuInk.new()
var design_name := ""
var time_total := 90.0
var time_left := 90.0
var technique: HatsuTechnique

var _panel: Control
var _time := 0.0
var _fired_flash := 0.0
var _back_rect := Rect2()
var _last_view := Vector2.ZERO
var _last_scale := -1.0


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = Control.new()
	_panel.name = "TryPanel"
	_panel.size = BASE
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.draw.connect(_draw_panel)
	_panel.gui_input.connect(_on_panel_input)
	add_child(_panel)
	visible = false


func is_showing() -> bool:
	return visible


func start(name_text: String, with_technique: HatsuTechnique, seconds: float) -> void:
	design_name = name_text
	technique = with_technique
	time_total = seconds
	time_left = seconds
	_time = 0.0
	visible = true
	_last_scale = -1.0
	if technique and technique.has_signal(&"move_fired") and not technique.is_connected(&"move_fired", _on_fired):
		technique.connect(&"move_fired", _on_fired)


func stop() -> void:
	if technique and is_instance_valid(technique) and technique.is_connected(&"move_fired", _on_fired):
		technique.disconnect(&"move_fired", _on_fired)
	technique = null
	visible = false


func _on_fired(_index: int) -> void:
	_fired_flash = 1.0


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_fired_flash = maxf(0.0, _fired_flash - delta * 2.5)
	if not get_tree().paused:
		time_left = maxf(0.0, time_left - delta)
		if time_left <= 0.0:
			return_requested.emit()
	var view := _panel.get_viewport_rect().size
	if view != _last_view or not is_equal_approx(Settings.hud_scale, _last_scale):
		_last_view = view
		_last_scale = Settings.hud_scale
		_panel.position = Vector2(24, TOP)
		Settings._scale_hud(_panel)
	_panel.position = Vector2((view.x - BASE.x * _panel.scale.x) * 0.5, TOP)
	_panel.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or get_tree().paused:
		return
	if event.is_action_pressed("journal") and not event.is_echo():
		get_viewport().set_input_as_handled()
		UiSounds.press()
		return_requested.emit()


func _on_panel_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and _back_rect.has_point(click.position):
		_panel.accept_event()
		UiSounds.press()
		return_requested.emit()


func _moves() -> Array:
	if technique and is_instance_valid(technique) and technique.has_method(&"moves"):
		return technique.call(&"moves")
	return []


func _draw_panel() -> void:
	var c := _panel
	var rect := Rect2(Vector2.ZERO, BASE)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(HatsuInk.PAPER, 0.96)
	box.set_corner_radius_all(6)
	box.border_color = Color(HatsuInk.INK, 0.35)
	box.set_border_width_all(1)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 10
	box.shadow_offset = Vector2(0, 4)
	c.draw_style_box(box, rect)
	# The seal and the draft's name.
	ink.stamp(c, Vector2(14, 14), 34.0, "試", 0.95)
	ink.spaced(c, ink.bold, "TRYING", Vector2(58, 27), 12, 3.0, HatsuInk.RUST)
	var name_size := 22
	while name_size > 14 and ink.width(ink.brush, design_name, name_size) > 250:
		name_size -= 1
	c.draw_string(ink.brush, Vector2(58, 50), design_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, HatsuInk.INK)
	c.draw_string(ink.italic, Vector2(320, 27), "a draft: not sealed", HORIZONTAL_ALIGNMENT_LEFT, 170, 13, HatsuInk.INK_FAINT)
	# The moves.
	var moves := _moves()
	var selected: int = int(technique.get(&"move_index")) if technique and is_instance_valid(technique) else 0
	var x := 14.0
	var y := 64.0
	var w := (BASE.x - 108.0) / maxf(1.0, moves.size())
	for i in moves.size():
		var r := Rect2(x + i * w, y, w - 6, 26)
		var current := i == selected
		if current:
			ink.wash(c, r, HatsuInk.INK, 0.12 + 0.12 * _fired_flash, i * 5 + 3)
		var key := "%d" % (i + 1)
		if moves.size() > 1:
			c.draw_string(ink.bold, Vector2(r.position.x + 6, r.position.y + 19), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
				HatsuInk.SEAL_RED if current else HatsuInk.INK_FAINT)
		var label := HatsuParts.move_name(moves[i])
		var armed := technique != null and is_instance_valid(technique) and technique.has_method(&"is_armed") \
			and bool(technique.call(&"is_armed", i))
		if armed:
			label += "  ·  armed"
		c.draw_string(ink.bold if current else ink.serif, Vector2(r.position.x + 22, r.position.y + 19), label, HORIZONTAL_ALIGNMENT_LEFT,
			r.size.x - 26, 15, HatsuInk.INK if current else HatsuInk.INK_SOFT)
	# The keys.
	# The direct-cast scheme (as control_hints.gd reads it): keys 1/2/3 cast a
	# move at once (tap to use, hold to charge or aim), the Hatsu key uses the
	# last one; on a pad, hold the Hatsu button with a face button to cast
	# moves 1/2/3, tap it for the last, guard + Hatsu steps to the next move.
	var pad := Settings.active_device == Settings.Device.CONTROLLER
	var n := clampi(moves.size(), 1, 3)
	var parts: Array[String] = []
	if pad:
		if moves.size() > 1:
			var faces: Array[String] = []
			for i in n:
				faces.append(Settings.hint(NenController.PAD_CAST_ACTIONS[i]))
			parts.append("Hold %s+%s  cast" % [Settings.hint(&"hatsu"), "/".join(faces)])
			parts.append("Tap %s  last" % Settings.hint(&"hatsu"))
			parts.append("%s+%s  next" % [Settings.hint(&"guard"), Settings.hint(&"hatsu")])
		else:
			parts.append("%s  use it" % Settings.hint(&"hatsu"))
	else:
		var keys := Settings.hint(&"hatsu_select_1", "1") if n == 1 \
			else "%s–%s" % [Settings.hint(&"hatsu_select_1", "1"), Settings.hint(&"hatsu_select_%d" % n, str(n))]
		parts.append("%s  cast (hold: charge/aim)" % keys)
		if moves.size() > 1:
			parts.append("%s  last move" % Settings.hint(&"hatsu", "V"))
	c.draw_string(ink.italic, Vector2(16, 110), "  ·  ".join(parts), HORIZONTAL_ALIGNMENT_LEFT, BASE.x - 200, 14, HatsuInk.INK_SOFT)
	# Back to the scroll, and the time left as a closing ensō.
	_back_rect = Rect2(BASE.x - 186, 92, 176, 24)
	c.draw_string(ink.bold, Vector2(_back_rect.position.x, 110), "%s  back to the scroll" % Settings.hint(&"journal", "Tab"),
		HORIZONTAL_ALIGNMENT_RIGHT, _back_rect.size.x, 14, HatsuInk.SEAL_RED)
	var centre := Vector2(BASE.x - 44, 40)
	var k := time_left / maxf(time_total, 0.01)
	c.draw_arc(centre, 24, 0, TAU, 40, Color(HatsuInk.INK, 0.12), 2.0, true)
	ink.enso(c, centre, 24, k, Color(HatsuInk.INK, 0.85 if k > 0.2 else 0.85 + 0.15 * sin(_time * 8.0)), 4.0, 0.3)
	c.draw_string(ink.serif, Vector2(centre.x - 30, centre.y + 7), "%d" % ceili(time_left), HORIZONTAL_ALIGNMENT_CENTER, 60, 18,
		HatsuInk.VOW_RED if k <= 0.2 else HatsuInk.INK)
