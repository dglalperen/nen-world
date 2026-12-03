class_name DivinationOverlay
extends CanvasLayer
## Screen-space side of water divination, owned by DivinationStation:
## - the prompt floating above the glass when you can use it,
## - a soft vignette that closes in while the ceremony holds your attention,
## - captions (the Transmuter's taste),
## - the calligraphy reveal of the type (CalligraphyReveal).

const PROMPT_LIFT := 0.3
const COLOR_PANEL := Color(0.05, 0.06, 0.09, 0.72)
const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)

## 0..1, eased by the station: how visible the prompt is.
var prompt := 0.0
## World point the prompt hangs above.
var prompt_anchor := Vector3.ZERO
## 0..1: how far the ceremony vignette has closed in.
var vignette := 0.0
var reveal: CalligraphyReveal

var _canvas: Control
var _vignette_rect: TextureRect
var _caption_text := ""
var _caption_time := -1.0
var _caption_duration := 0.0
var _time := 0.0
var _serif_italic := SystemFont.new()


func _ready() -> void:
	layer = 6
	_serif_italic.font_names = PackedStringArray(["Baskerville", "Palatino", "Georgia", "Times New Roman"])
	_serif_italic.font_italic = true
	_serif_italic.multichannel_signed_distance_field = true

	_vignette_rect = TextureRect.new()
	_vignette_rect.texture = _vignette_texture()
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_rect.modulate.a = 0.0
	add_child(_vignette_rect)

	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_canvas)
	add_child(_canvas)

	reveal = CalligraphyReveal.new()
	add_child(reveal)


## Shows a line of text low on the screen for `seconds`.
func show_caption(text: String, seconds: float) -> void:
	_caption_text = text
	_caption_time = 0.0
	_caption_duration = seconds


func caption_visible() -> bool:
	return _caption_time >= 0.0


## Brushes the type's name on screen (see CalligraphyReveal).
func play_reveal(nen_type: int) -> void:
	var view := _canvas.get_viewport_rect().size
	reveal.position = Vector2((view.x - CalligraphyReveal.PAPER_SIZE.x) * 0.5, view.y * 0.07)
	reveal.play(nen_type)


func _process(delta: float) -> void:
	_time += delta
	_vignette_rect.modulate.a = vignette
	if _caption_time >= 0.0:
		_caption_time += delta
		if _caption_time > _caption_duration:
			_caption_time = -1.0
	_canvas.queue_redraw()


func _draw_canvas() -> void:
	_draw_prompt()
	_draw_caption()


func _draw_prompt() -> void:
	if prompt < 0.01:
		return
	var camera := _canvas.get_viewport().get_camera_3d()
	if camera == null:
		return
	var anchor := prompt_anchor + Vector3.UP * PROMPT_LIFT
	if camera.is_position_behind(anchor):
		return
	var at := camera.unproject_position(anchor)
	var font := _canvas.get_theme_default_font()
	var size := 19
	var before := "Hold "
	var after := "  —  Ren over the glass"
	var w_before := font.get_string_size(before, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var w_after := font.get_string_size(after, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var key_label := _ren_key()
	var key := Vector2(maxf(30.0, font.get_string_size(key_label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 14.0), 30)
	var width := w_before + key.x + w_after + 40.0
	var rise := (1.0 - prompt) * 10.0 + sin(_time * 2.0) * 2.0
	var rect := Rect2(at - Vector2(width * 0.5, 26.0 + rise), Vector2(width, 46))
	var a := prompt
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(COLOR_PANEL, COLOR_PANEL.a * a)
	panel.set_corner_radius_all(23)
	panel.border_color = Color(COLOR_AURA, (0.25 + 0.1 * sin(_time * 3.0)) * a)
	panel.set_border_width_all(1)
	_canvas.draw_style_box(panel, rect)
	var baseline := rect.position.y + 30.0
	var x := rect.position.x + 20.0
	_canvas.draw_string(font, Vector2(x, baseline), before, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(COLOR_TEXT, a))
	x += w_before
	var cap := StyleBoxFlat.new()
	cap.bg_color = Color(COLOR_AURA, 0.14 * a)
	cap.border_color = Color(COLOR_AURA, 0.8 * a)
	cap.set_border_width_all(1)
	cap.set_corner_radius_all(6)
	_canvas.draw_style_box(cap, Rect2(Vector2(x, rect.position.y + 8), key))
	_canvas.draw_string(font, Vector2(x, baseline), key_label, HORIZONTAL_ALIGNMENT_CENTER, key.x, size, Color(Color.WHITE, a))
	x += key.x
	_canvas.draw_string(font, Vector2(x, baseline), after, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(COLOR_DIM.lerp(COLOR_TEXT, 0.5), a))
	# A small tick pointing down at the glass.
	var tip := Vector2(at.x, rect.end.y + 8.0)
	_canvas.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-6, -8), tip + Vector2(6, -8)]), Color(COLOR_AURA, 0.35 * a))


func _draw_caption() -> void:
	if _caption_time < 0.0:
		return
	var t := _caption_time
	var a := clampf(t / 0.7, 0.0, 1.0) * clampf((_caption_duration - t) / 0.8, 0.0, 1.0)
	a = a * a * (3.0 - 2.0 * a)
	var view := _canvas.get_viewport_rect().size
	var size := 27
	var y := view.y * 0.7 - 6.0 * (1.0 - a)
	var width := _serif_italic.get_string_size(_caption_text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	# A soft dark band behind the words.
	var band := StyleBoxFlat.new()
	band.bg_color = Color(0, 0, 0, 0.0)
	band.shadow_color = Color(0, 0, 0, 0.45 * a)
	band.shadow_size = 40
	_canvas.draw_style_box(band, Rect2(Vector2((view.x - width) * 0.5 + 30, y - 20), Vector2(maxf(width - 60, 10), 8)))
	_canvas.draw_string_outline(_serif_italic, Vector2(0, y), _caption_text, HORIZONTAL_ALIGNMENT_CENTER, view.x, size, 6, Color(0, 0, 0, 0.35 * a))
	_canvas.draw_string(_serif_italic, Vector2(0, y), _caption_text, HORIZONTAL_ALIGNMENT_CENTER, view.x, size, Color(0.97, 0.95, 0.9, a))


## The key bound to Ren (follows rebinding in the settings menu).
func _ren_key() -> String:
	var settings := get_node_or_null(^"/root/Settings")
	if settings != null and settings.has_method("action_label"):
		var label: String = settings.action_label(&"ren")
		if label != "" and label != "—":
			return label
	return "R"


static func _vignette_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0))
	gradient.set_color(1, Color(0.01, 0.01, 0.02, 0.85))
	gradient.add_point(0.55, Color(0, 0, 0, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.05, 0.5)
	texture.width = 256
	texture.height = 256
	return texture
