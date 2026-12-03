class_name InHiddenMessage
extends InHiddenPiece
## A message brushed onto a wall in aura and hidden with In. Without Gyo the
## wall is bare; with it a large 凝 inside a broken brush circle and a short
## line of text condense out of the air, smoking gently.
##
## The brushwork is laid out with ordinary 2D nodes in a SubViewport that
## renders once; shaders/in_message.gdshader turns that mask into aura.

const SHADER := preload("res://shaders/in_message.gdshader")
const MASK_SIZE := Vector2i(2048, 768)
const KANJI_FONTS := ["Hiragino Mincho ProN", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho", "Hiragino Sans"]

## World size of the writing (m).
@export var size := Vector2(8.6, 3.2)
@export var kanji := "凝"
@export var lines := PackedStringArray([
	"Aura that hides is not aura that is gone.",
	"Gather yours in the eyes, and look again.",
])

var _viewport: SubViewport


func _build() -> void:
	_viewport = SubViewport.new()
	_viewport.size = MASK_SIZE
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)
	_compose(_viewport)

	var material := _aura_material(SHADER)
	material.set_shader_parameter(&"mask", _viewport.get_texture())
	material.set_shader_parameter(&"aspect", size.x / size.y)
	var quad := QuadMesh.new()
	quad.size = size
	_aura_mesh(quad, material)


## Lays the brushwork out in mask pixels: kanji, circle stroke, two lines and
## a trailing underline stroke.
func _compose(root: Node) -> void:
	var kanji_font := SystemFont.new()
	kanji_font.font_names = PackedStringArray(KANJI_FONTS)
	kanji_font.font_weight = 600
	var text_font := SystemFont.new()
	text_font.font_names = PackedStringArray(KANJI_FONTS)

	var centre := Vector2(400, 384)
	# Broken brush circle, heavy where the brush lands and thinning to a flick.
	root.add_child(_brush_arc(centre, 330.0, deg_to_rad(118.0), deg_to_rad(118.0 + 318.0), 34.0))

	var glyph := Label.new()
	glyph.text = kanji
	glyph.add_theme_font_override(&"font", kanji_font)
	glyph.add_theme_font_size_override(&"font_size", 440)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph.position = centre - Vector2(320, 330)
	glyph.size = Vector2(640, 640)
	root.add_child(glyph)

	var y := 300.0
	for line in lines:
		var label := Label.new()
		label.text = line
		label.add_theme_font_override(&"font", text_font)
		label.add_theme_font_size_override(&"font_size", 62)
		label.position = Vector2(800, y)
		label.size = Vector2(1220, 90)
		root.add_child(label)
		y += 100.0
	root.add_child(_brush_stroke(Vector2(810, y + 22), Vector2(1700, y + 8), 14.0))


## A tapering arc, like a single brush pass: thick at the start, a flick at
## the end, with a slight wobble in radius.
func _brush_arc(centre: Vector2, radius: float, from: float, to: float, width: float) -> Line2D:
	var line := Line2D.new()
	var steps := 72
	for i in steps + 1:
		var k := float(i) / steps
		var angle := lerpf(from, to, k)
		var r := radius * (1.0 + 0.025 * sin(k * 9.0) + 0.04 * k)
		line.add_point(centre + Vector2(cos(angle), sin(angle)) * r)
	line.width = width
	line.width_curve = _taper_curve()
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.antialiased = true
	return line


func _brush_stroke(from: Vector2, to: Vector2, width: float) -> Line2D:
	var line := Line2D.new()
	for i in 17:
		var k := i / 16.0
		line.add_point(from.lerp(to, k) + Vector2(0, sin(k * PI) * -10.0))
	line.width = width
	line.width_curve = _taper_curve()
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.antialiased = true
	return line


func _taper_curve() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.55))
	curve.add_point(Vector2(0.08, 1.0))
	curve.add_point(Vector2(0.55, 0.75))
	curve.add_point(Vector2(1.0, 0.08))
	return curve
