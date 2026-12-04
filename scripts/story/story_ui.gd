class_name StoryUI
extends CanvasLayer
## Screen side of the onboarding: the dialogue box, the lesson gauges, the
## objective line with a marker over its target, an inline control prompt,
## the "technique learned" banner, a title card, letterbox bars for set
## pieces, a fade to black and a white flash.

const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const KANJI_FONTS := ["Hiragino Mincho ProN", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho", "Hiragino Sans"]

var dialogue: StoryDialogueBox
var gauges: StoryGauges

## 0..1 targets, eased.
var fade_target := 0.0
var cinematic_target := 0.0
var fade := 0.0
var cinematic := 0.0
## How quickly `fade` moves (per second).
var fade_speed := 1.4

## Pixels at the bottom of the screen taken by the game HUD (prompts sit above).
var hud_clearance := 0.0
var objective := ""
## World point the objective marker hangs over (null = no marker).
var marker: Variant = null
var _objective_shown := ""
var _objective_alpha := 0.0

var _prompt_text := ""
var _prompt_alpha := 0.0
var _prompt_label: RichTextLabel

## Trials: a marker on the apprentice where a blow is about to land. A ring
## closes in on the spot as contact nears; the key that sends the aura
## there sits beside it. null hides it.
var strike_point: Variant = null
var strike_label := ""
var strike_key := ""
## 0 at the start of the tell .. 1 at contact.
var strike_progress := 0.0
## The aura is already there (the ring firms up).
var strike_covered := false
var _strike_alpha := 0.0
var _strike_shown_at := Vector2.ZERO
## A short flash after contact: +1 covered, -1 missed.
var _strike_result := 0.0

var _flash := 0.0
var _banner_time := -1.0
var _banner := {}
var _title_time := -1.0
var _title := {}

var _canvas: Control
var _vignette: TextureRect
var _vignette_amount := 0.0
var vignette_target := 0.0
var vignette_color := Color(0, 0, 0)
var _time := 0.0
var _kanji_font := SystemFont.new()
var _serif := SystemFont.new()


func _ready() -> void:
	layer = 7
	_kanji_font.font_names = PackedStringArray(KANJI_FONTS)
	_kanji_font.multichannel_signed_distance_field = true
	_serif.font_names = PackedStringArray(["Baskerville", "Palatino", "Georgia", "Times New Roman"])
	_serif.multichannel_signed_distance_field = true

	_vignette = TextureRect.new()
	_vignette.texture = DivinationOverlay._vignette_texture()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	add_child(_vignette)

	gauges = StoryGauges.new()
	gauges.name = "Gauges"
	add_child(gauges)

	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_canvas)
	add_child(_canvas)

	_prompt_label = RichTextLabel.new()
	_prompt_label.bbcode_enabled = true
	_prompt_label.fit_content = true
	_prompt_label.scroll_active = false
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_label.add_theme_font_size_override("normal_font_size", 18)
	_prompt_label.add_theme_font_size_override("bold_font_size", 16)
	_prompt_label.add_theme_color_override("default_color", COLOR_TEXT)
	_prompt_label.add_theme_constant_override("outline_size", 5)
	_prompt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.45))
	add_child(_prompt_label)

	dialogue = StoryDialogueBox.new()
	dialogue.name = "Dialogue"
	add_child(dialogue)


## A control prompt low on screen ("" hides it). Tokens like {ren} become keys.
func prompt(text: String) -> void:
	_prompt_text = text
	if not text.is_empty():
		_prompt_label.text = "[center]%s[/center]" % StoryDialogueBox.expand_tokens(text)


## Flashes the strike marker once the blow has landed.
func strike_landed(covered: bool) -> void:
	_strike_result = 1.0 if covered else -1.0


func flash(amount := 1.0) -> void:
	_flash = maxf(_flash, amount)


## The big "learned" card: kanji, name and a line.
func banner(kanji: String, title: String, line: String) -> void:
	_banner = {"kanji": kanji, "title": title, "line": line}
	_banner_time = 0.0
	StorySounds.play(&"bell", -6.0)


func title_card(title: String, subtitle: String) -> void:
	_title = {"title": title, "subtitle": subtitle}
	_title_time = 0.0


func banner_playing() -> bool:
	return _banner_time >= 0.0


func _process(delta: float) -> void:
	_time += delta
	fade = move_toward(fade, fade_target, delta * fade_speed)
	cinematic = lerpf(cinematic, cinematic_target, 1.0 - exp(-4.0 * delta))
	_flash = move_toward(_flash, 0.0, delta * 1.6)
	_strike_alpha = move_toward(_strike_alpha, 1.0 if strike_point != null else 0.0, delta / UiStyle.FADE_TIME)
	_strike_result = move_toward(_strike_result, 0.0, delta * 1.4)
	_vignette_amount = lerpf(_vignette_amount, vignette_target, 1.0 - exp(-3.0 * delta))
	_vignette.modulate = Color(vignette_color.lightened(0.0), _vignette_amount)
	if objective != _objective_shown:
		_objective_alpha = move_toward(_objective_alpha, 0.0, delta * 4.0)
		if _objective_alpha <= 0.0:
			_objective_shown = objective
	else:
		_objective_alpha = move_toward(_objective_alpha, 1.0 if not objective.is_empty() else 0.0, delta * 2.0)
	_prompt_alpha = move_toward(_prompt_alpha, 1.0 if not _prompt_text.is_empty() else 0.0, delta * 5.0)
	_prompt_label.modulate.a = _prompt_alpha * (1.0 - fade)
	var view := _canvas.get_viewport_rect().size
	_prompt_label.size = Vector2(view.x, 0)
	var above_dialogue := dialogue.showing or dialogue.modulate.a > 0.05
	var floor_y := maxf(92.0, hud_clearance + 34.0)
	if above_dialogue:
		floor_y = maxf(floor_y, dialogue.panel_top_offset() + 26.0)
	_prompt_label.position = Vector2(0, view.y - floor_y - cinematic * 40.0)
	if _banner_time >= 0.0:
		_banner_time += delta
		if _banner_time > 5.0:
			_banner_time = -1.0
	if _title_time >= 0.0:
		_title_time += delta
		if _title_time > 6.0:
			_title_time = -1.0
	_canvas.queue_redraw()


func _draw_canvas() -> void:
	var view := _canvas.get_viewport_rect().size
	_draw_marker(view)
	_draw_strike(view)
	_draw_objective(view)
	_draw_title(view)
	_draw_banner(view)
	# Letterbox bars.
	if cinematic > 0.002:
		var bar := view.y * 0.085 * cinematic
		_canvas.draw_rect(Rect2(0, 0, view.x, bar), Color(0, 0, 0, 0.92))
		_canvas.draw_rect(Rect2(0, view.y - bar, view.x, bar), Color(0, 0, 0, 0.92))
	if _flash > 0.001:
		_canvas.draw_rect(Rect2(Vector2.ZERO, view), Color(0.95, 0.97, 1.0, minf(_flash, 1.0)))
	if fade > 0.001:
		_canvas.draw_rect(Rect2(Vector2.ZERO, view), Color(0.0, 0.0, 0.01, fade))


func _draw_objective(view: Vector2) -> void:
	if _objective_alpha <= 0.01 or _objective_shown.is_empty():
		return
	var a := _objective_alpha * (1.0 - fade) * (1.0 - cinematic)
	var font := _canvas.get_theme_default_font()
	# Under the control hints' row when they are up.
	var at := Vector2(34, 46 + 34.0 * _hints_shown())
	_canvas.draw_rect(Rect2(at + Vector2(-12, -15), Vector2(2, 20)), Color(COLOR_AURA, 0.7 * a))
	_canvas.draw_string_outline(font, at, _objective_shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 4, Color(0, 0, 0, 0.35 * a))
	_canvas.draw_string(font, at, _objective_shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(COLOR_TEXT, 0.92 * a))


## 0..1 how much of the control hints' row is showing at the top-left.
func _hints_shown() -> float:
	var scene := get_tree().current_scene
	var hints := scene.get_node_or_null(^"HUD/Controls") as CanvasItem if scene else null
	var hud := scene.get_node_or_null(^"HUD") as CanvasLayer if scene else null
	if hints == null or not hints.visible or (hud and not hud.visible):
		return 0.0
	return hints.modulate.a


func _draw_marker(view: Vector2) -> void:
	if marker == null or _objective_alpha <= 0.01:
		return
	var camera := _canvas.get_viewport().get_camera_3d()
	if camera == null:
		return
	var point: Vector3 = marker
	var a := _objective_alpha * (1.0 - fade) * (1.0 - cinematic)
	var at: Vector2
	var behind := camera.is_position_behind(point)
	at = camera.unproject_position(point)
	var margin := 48.0
	var off_screen := behind or at.x < margin or at.x > view.x - margin or at.y < margin or at.y > view.y - margin
	if behind:
		at = view - at
	if off_screen:
		var c := view * 0.5
		var d := (at - c)
		if d.length() < 1.0:
			d = Vector2(0, 1)
		var scale := minf((view.x * 0.5 - margin) / maxf(absf(d.x), 0.001), (view.y * 0.5 - margin) / maxf(absf(d.y), 0.001))
		at = c + d * minf(scale, 1.0 if not behind else scale)
	var bob := sin(_time * 2.4) * 3.0
	var s := 7.0
	var p := at + Vector2(0, bob)
	var diamond := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s * 0.7, 0), p + Vector2(0, s), p + Vector2(-s * 0.7, 0)])
	_canvas.draw_colored_polygon(diamond, Color(COLOR_AURA, 0.85 * a))
	_canvas.draw_arc(p, s + 5.0 + 2.0 * sin(_time * 3.0), 0.0, TAU, 32, Color(COLOR_AURA, 0.3 * a), 1.0, true)
	if not off_screen:
		var distance := camera.global_position.distance_to(point)
		var font := _canvas.get_theme_default_font()
		_canvas.draw_string(font, p + Vector2(-40, 24), "%d m" % roundi(distance), HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color(COLOR_DIM, 0.8 * a))


func _draw_strike(_view: Vector2) -> void:
	if _strike_alpha <= 0.01 and absf(_strike_result) <= 0.01:
		return
	var camera := _canvas.get_viewport().get_camera_3d()
	if camera == null:
		return
	if strike_point != null:
		var point: Vector3 = strike_point
		if camera.is_position_behind(point):
			return
		_strike_shown_at = camera.unproject_position(point)
	var at := _strike_shown_at
	var a := maxf(_strike_alpha, absf(_strike_result)) * (1.0 - fade)
	var font := _canvas.get_theme_default_font()
	var p := clampf(strike_progress, 0.0, 1.0)
	# The closing ring: wide at the start of the tell, tight at contact.
	var r_end := 15.0
	var radius := lerpf(64.0, r_end, p * p * (3.0 - 2.0 * p))
	var tone := UiStyle.COLOR_AURA
	if _strike_result > 0.0:
		tone = UiStyle.COLOR_GOOD
	elif _strike_result < 0.0:
		tone = UiStyle.COLOR_WARN
	if strike_point != null:
		_canvas.draw_arc(at, r_end, 0.0, TAU, 40, Color(tone, (0.55 if strike_covered else 0.3) * a), 1.5, true)
		_canvas.draw_arc(at, radius, 0.0, TAU, 56, Color(tone, (0.5 + 0.4 * p) * a), 2.0 + 1.5 * p, true)
		if strike_covered:
			_canvas.draw_circle(at, r_end - 4.0, Color(tone, 0.35 * a), true, -1.0, true)
		# Label and key, to the side so the body stays visible.
		var x := at.x + 76.0
		var label_size := 18
		var key_size := 17
		var key_w := UiStyle.key_cap_width(font, strike_key, key_size) if not strike_key.is_empty() else 0.0
		var label_w := font.get_string_size(strike_label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
		var backing := UiStyle.panel(Color(0.03, 0.04, 0.06, 0.55 * a), 8, Color(tone, 0.25 * a))
		_canvas.draw_style_box(backing, Rect2(x - 8.0, at.y - 18.0, key_w + label_w + 26.0, 34.0))
		if not strike_key.is_empty():
			UiStyle.draw_key_cap(_canvas, font, Vector2(x, at.y + 6.0), strike_key, key_size, a, strike_covered)
		_canvas.draw_string(font, Vector2(x + key_w + 9.0, at.y + 6.0), strike_label, HORIZONTAL_ALIGNMENT_LEFT, -1,
			label_size, Color(UiStyle.COLOR_TEXT, a))
		_canvas.draw_line(at + Vector2(radius + 4.0, 0), Vector2(x - 8.0, at.y), Color(tone, 0.35 * a), 1.0, true)
	if absf(_strike_result) > 0.01:
		var k := 1.0 - absf(_strike_result)
		_canvas.draw_arc(at, r_end + 30.0 * k, 0.0, TAU, 48, Color(tone, absf(_strike_result) * 0.8 * (1.0 - fade)), 3.0, true)


func _draw_banner(view: Vector2) -> void:
	if _banner_time < 0.0:
		return
	var t := _banner_time
	var a := clampf(t / 0.6, 0.0, 1.0) * clampf((5.0 - t) / 1.0, 0.0, 1.0)
	a = a * a * (3.0 - 2.0 * a)
	var c := Vector2(view.x * 0.5, view.y * 0.3)
	# A soft dark wash behind, wide and short.
	var wash := StyleBoxFlat.new()
	wash.bg_color = Color(0.02, 0.03, 0.05, 0.0)
	wash.shadow_color = Color(0.02, 0.03, 0.05, 0.55 * a)
	wash.shadow_size = 90
	_canvas.draw_style_box(wash, Rect2(c - Vector2(160, 40), Vector2(320, 90)))
	var kanji: String = _banner.kanji
	var size := 96
	var rise := (1.0 - a) * 12.0
	var w := _kanji_font.get_string_size(kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var glow := 0.6 + 0.4 * sin(t * 2.0)
	_canvas.draw_string(_kanji_font, Vector2(c.x - w * 0.5, c.y + 20.0 + rise), kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size + 2, Color(COLOR_AURA, 0.18 * a * glow))
	_canvas.draw_string(_kanji_font, Vector2(c.x - w * 0.5, c.y + 20.0 + rise), kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(COLOR_AURA, a))
	var font := _canvas.get_theme_default_font()
	_canvas.draw_string(font, Vector2(0, c.y + 66.0 + rise), String(_banner.title).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, view.x, 16, Color(COLOR_TEXT, 0.9 * a))
	_canvas.draw_string(_serif, Vector2(0, c.y + 94.0 + rise), _banner.line, HORIZONTAL_ALIGNMENT_CENTER, view.x, 19, Color(COLOR_DIM.lerp(COLOR_TEXT, 0.4), a))


func _draw_title(view: Vector2) -> void:
	if _title_time < 0.0:
		return
	var t := _title_time
	var a := clampf((t - 0.6) / 1.2, 0.0, 1.0) * clampf((6.0 - t) / 1.4, 0.0, 1.0)
	a = a * a * (3.0 - 2.0 * a)
	var y := view.y * 0.42
	_canvas.draw_string_outline(_serif, Vector2(0, y), _title.title, HORIZONTAL_ALIGNMENT_CENTER, view.x, 44, 8, Color(0, 0, 0, 0.3 * a))
	_canvas.draw_string(_serif, Vector2(0, y), _title.title, HORIZONTAL_ALIGNMENT_CENTER, view.x, 44, Color(0.97, 0.96, 0.92, a))
	var font := _canvas.get_theme_default_font()
	_canvas.draw_string_outline(font, Vector2(0, y + 38.0), String(_title.subtitle).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, view.x, 14, 4, Color(0, 0, 0, 0.3 * a))
	_canvas.draw_string(font, Vector2(0, y + 38.0), String(_title.subtitle).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, view.x, 14, Color(COLOR_DIM.lerp(COLOR_TEXT, 0.5), a))
