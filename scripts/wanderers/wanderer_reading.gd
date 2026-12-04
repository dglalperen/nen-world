class_name WandererReading
extends CanvasLayer
## What Gyo reads off a wanderer, as a small ink card beside their head on
## screen: while reading, a thin bar filling; then their type (kanji and
## name), then a hint of a move or two. It fades with how much Gyo sees.

const INK := Color(0.93, 0.95, 1.0)
const DIM := Color(0.68, 0.73, 0.82)
const WIDTH := 330.0

var wanderer: Node3D
## 0..1 how strongly it shows (Gyo on them).
var alpha := 0.0
var progress := 0.0
var header := ""
var kanji := ""
var lines: Array[String] = []

var _canvas: Control
var _kanji_font := SystemFont.new()
var _serif := SystemFont.new()
var _italic := SystemFont.new()


func _ready() -> void:
	layer = 6
	_kanji_font.font_names = PackedStringArray(["Hiragino Mincho ProN", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho"])
	_serif.font_names = PackedStringArray(["Baskerville", "Palatino", "Georgia", "Times New Roman"])
	_italic.font_names = _serif.font_names
	_italic.font_italic = true
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_card)
	add_child(_canvas)


func _process(_delta: float) -> void:
	visible = alpha > 0.01
	if visible:
		_canvas.queue_redraw()


func _draw_card() -> void:
	if wanderer == null or not is_instance_valid(wanderer):
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var head := wanderer.global_position + Vector3.UP * 2.05
	if camera.is_position_behind(head):
		return
	var at := camera.unproject_position(head)
	var view := _canvas.get_viewport_rect().size
	var font := ThemeDB.fallback_font
	var height := 30.0 if header == "" else 50.0 + 34.0 * lines.size()
	var rect := Rect2(at + Vector2(28, -height * 0.5), Vector2(WIDTH, height))
	rect.position.x = clampf(rect.position.x, 8.0, view.x - WIDTH - 8.0)
	rect.position.y = clampf(rect.position.y, 8.0, view.y - height - 200.0)
	var a := alpha
	_canvas.draw_rect(rect, Color(0.03, 0.04, 0.07, 0.72 * a))
	_canvas.draw_rect(Rect2(rect.position, Vector2(2.0, rect.size.y)), Color(INK, 0.8 * a))
	_canvas.draw_line(at + Vector2(6, 0), Vector2(rect.position.x, rect.position.y + 16.0), Color(INK, 0.35 * a), 1.0, true)
	var x := rect.position.x + 14.0
	if header == "":
		_canvas.draw_string(font, Vector2(x, rect.position.y + 19.0), "GYO · READING", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(DIM, a))
		var bar := Rect2(x + 110.0, rect.position.y + 12.0, WIDTH - 140.0, 5.0)
		_canvas.draw_rect(bar, Color(INK, 0.15 * a))
		_canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(progress, 0.0, 1.0), bar.size.y)), Color(INK, 0.85 * a))
		return
	_canvas.draw_string(_kanji_font, Vector2(x, rect.position.y + 30.0), kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(INK, a))
	var kw := _kanji_font.get_string_size(kanji, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	_canvas.draw_string(_serif, Vector2(x + kw + 12.0, rect.position.y + 28.0), header, HORIZONTAL_ALIGNMENT_LEFT,
		WIDTH - kw - 40.0, 16, Color(INK, a))
	var y := rect.position.y + 52.0
	for line in lines:
		_canvas.draw_multiline_string(_italic, Vector2(x, y + 10.0), line, HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 26.0, 13, 2,
			Color(DIM.lerp(INK, 0.4), a))
		y += 34.0
