class_name CalligraphyReveal
extends Control
## The moment water divination names your type: a sheet of washi unrolls,
## the type's kanji (強化系 ...) is brushed onto it one character at a time
## in sumi ink, the English name settles in beneath it, then the sign the
## water showed, and a red seal is pressed in the corner. Then it all fades.
##
## The kanji are rendered once per reveal into a SubViewport (white on
## transparent) and brushed on by shaders/divination_ink.gdshader.

signal finished

const INK_SHADER := preload("res://shaders/divination_ink.gdshader")
const PAPER_SHADER := preload("res://shaders/divination_paper.gdshader")
const PAPER_SIZE := Vector2(820, 330)
const KANJI_RENDER_SIZE := 220
const KANJI_VIEWPORT := Vector2i(1000, 260)
## On-paper scale of the rendered kanji.
const KANJI_SCALE := 0.62
const INK := Color(0.07, 0.06, 0.07)
const SEAL_RED := Color(0.72, 0.1, 0.08)

@export_group("Timing (s)")
@export var unroll_time := 0.5
@export var brush_delay := 0.35
@export var seconds_per_character := 0.55
@export var hold_time := 2.4
@export var fade_time := 0.7

var _time := -1.0
var _chars := 3
var _paper: ColorRect
var _ink: TextureRect
var _viewport: SubViewport
var _kanji_label: Label
var _name_label: Label
var _sign_label: Label
var _seal: Control
var _ink_material: ShaderMaterial
var _paper_material: ShaderMaterial
var _kanji_font := SystemFont.new()
var _serif := SystemFont.new()
var _serif_italic := SystemFont.new()
var _name_font := FontVariation.new()
var _done_emitted := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = PAPER_SIZE
	pivot_offset = PAPER_SIZE * 0.5
	_kanji_font.font_names = PackedStringArray(["Hiragino Mincho ProN", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho"])
	_kanji_font.font_weight = 700
	_serif.font_names = PackedStringArray(["Baskerville", "Palatino", "Georgia", "Times New Roman"])
	_serif.multichannel_signed_distance_field = true
	_serif_italic.font_names = _serif.font_names
	_serif_italic.font_italic = true
	_serif_italic.multichannel_signed_distance_field = true
	_name_font.base_font = _serif
	_name_font.spacing_glyph = 9

	_viewport = SubViewport.new()
	_viewport.size = KANJI_VIEWPORT
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.disable_3d = true
	add_child(_viewport)
	_kanji_label = Label.new()
	_kanji_label.add_theme_font_override("font", _kanji_font)
	_kanji_label.add_theme_font_size_override("font_size", KANJI_RENDER_SIZE)
	_kanji_label.add_theme_color_override("font_color", Color.WHITE)
	_kanji_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kanji_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_kanji_label.size = Vector2(KANJI_VIEWPORT)
	_viewport.add_child(_kanji_label)

	_paper = ColorRect.new()
	_paper.size = PAPER_SIZE
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_material = ShaderMaterial.new()
	_paper_material.shader = PAPER_SHADER
	_paper_material.set_shader_parameter("size", PAPER_SIZE)
	_paper.material = _paper_material
	add_child(_paper)

	_ink = TextureRect.new()
	_ink.texture = _viewport.get_texture()
	_ink.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ink.stretch_mode = TextureRect.STRETCH_SCALE
	_ink.size = Vector2(KANJI_VIEWPORT) * KANJI_SCALE
	_ink.position = Vector2((PAPER_SIZE.x - _ink.size.x) * 0.5, 14)
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink_material = ShaderMaterial.new()
	_ink_material.shader = INK_SHADER
	_ink_material.set_shader_parameter("ink", INK)
	_ink.material = _ink_material
	add_child(_ink)

	_name_label = _make_label(_name_font, 34, INK, 196)
	_sign_label = _make_label(_serif_italic, 20, Color(0.27, 0.22, 0.18), 248)
	_seal = Control.new()
	_seal.size = Vector2(46, 46)
	_seal.pivot_offset = _seal.size * 0.5
	_seal.position = Vector2(PAPER_SIZE.x - 92, PAPER_SIZE.y - 86)
	_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal.draw.connect(_draw_seal)
	add_child(_seal)
	visible = false


## Brushes `nen_type`'s kanji and names it.
func play(nen_type: int) -> void:
	var kanji: String = NenType.KANJI[nen_type]
	_chars = kanji.length()
	_kanji_label.text = kanji
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	# Where the glyphs sit inside the viewport, for the per-character brushing.
	var width := _kanji_font.get_string_size(kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, KANJI_RENDER_SIZE).x
	var x0 := (KANJI_VIEWPORT.x - width) * 0.5 / KANJI_VIEWPORT.x
	_ink_material.set_shader_parameter("text_rect", Vector4(x0, 0.1, 1.0 - x0, 0.9))
	_ink_material.set_shader_parameter("chars", float(_chars))
	_name_label.text = NenType.USER_NAMES[nen_type].to_upper()
	_sign_label.text = "“%s”" % NenType.DIVINATION[nen_type]
	_time = 0.0
	_done_emitted = false
	visible = true
	CalligraphyAudio.attach(self)
	_apply()


func is_playing() -> bool:
	return _time >= 0.0


## Total seconds from play() to fully faded.
func duration() -> float:
	return _brush_end() + 1.0 + hold_time + fade_time


func _brush_end() -> float:
	return brush_delay + seconds_per_character * _chars


func _process(delta: float) -> void:
	if _time < 0.0:
		return
	_time += delta
	_apply()
	if _time >= duration():
		_time = -1.0
		visible = false
		if not _done_emitted:
			_done_emitted = true
			finished.emit()


func _apply() -> void:
	var t := _time
	var fade := 1.0 - _window(t, duration() - fade_time, duration())
	var open := _ease_out(_window(t, 0.0, unroll_time))
	_paper_material.set_shader_parameter("open", open)
	_paper_material.set_shader_parameter("fade", fade)
	var progress := (t - brush_delay) / seconds_per_character
	_ink_material.set_shader_parameter("progress", clampf(progress, 0.0, float(_chars)))
	_ink_material.set_shader_parameter("fade", fade)
	var brush_end := _brush_end()
	# The name settles in with its letter spacing drawing together.
	var name_in := _ease_out(_window(t, brush_end, brush_end + 0.7))
	_name_label.modulate.a = name_in * fade
	_name_font.spacing_glyph = int(lerpf(20.0, 9.0, name_in))
	_name_label.position.y = 196 + (1.0 - name_in) * 6.0
	var sign_in := _ease_out(_window(t, brush_end + 0.45, brush_end + 1.1))
	_sign_label.modulate.a = sign_in * fade
	# The seal is pressed: drops in large and lands with a little bounce.
	var seal_t := _window(t, brush_end + 0.8, brush_end + 1.05)
	_seal.visible = seal_t > 0.0
	_seal.scale = Vector2.ONE * lerpf(1.6, 1.0, _ease_out(seal_t)) * (1.0 + 0.06 * sin(clampf((t - brush_end - 1.05) * 18.0, 0.0, PI)))
	_seal.modulate.a = minf(seal_t * 3.0, 1.0) * fade
	# A slight drift of the whole sheet while it is shown.
	scale = Vector2.ONE * (0.97 + 0.03 * _ease_out(_window(t, 0.0, 0.6)))
	queue_redraw()


func _draw() -> void:
	if _time < 0.0:
		return
	# Soft shadow under the sheet.
	var fade := 1.0 - _window(_time, duration() - fade_time, duration())
	var open := _ease_out(_window(_time, 0.0, unroll_time))
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0, 0, 0, 0.0)
	shadow.shadow_color = Color(0, 0, 0, 0.35 * fade * open)
	shadow.shadow_size = 22
	shadow.shadow_offset = Vector2(0, 8)
	var w := PAPER_SIZE.x * open
	draw_style_box(shadow, Rect2(Vector2((PAPER_SIZE.x - w) * 0.5 + 10, 12), Vector2(maxf(w - 20, 0.0), PAPER_SIZE.y - 24)))


func _draw_seal() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = SEAL_RED
	box.set_corner_radius_all(5)
	_seal.draw_style_box(box, Rect2(Vector2.ZERO, _seal.size))
	_seal.draw_rect(Rect2(Vector2(3, 3), _seal.size - Vector2(6, 6)), Color(0.98, 0.9, 0.85, 0.85), false, 1.5)
	_seal.draw_string(_kanji_font, Vector2(0, 35), "念", HORIZONTAL_ALIGNMENT_CENTER, _seal.size.x, 30, Color(0.99, 0.93, 0.88))


func _make_label(font: Font, font_size: int, color: Color, y: float) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(PAPER_SIZE.x, 40)
	label.position = Vector2(0, y)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.modulate.a = 0.0
	add_child(label)
	return label


static func _window(t: float, from: float, to: float) -> float:
	return clampf((t - from) / maxf(to - from, 0.0001), 0.0, 1.0)


static func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)
