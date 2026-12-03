class_name StoryAuraDigit
extends InHiddenPiece
## A number the mentor writes in the air with aura and hides with In: only
## Gyo shows it. Drawn like the wall message (a brush mask rendered once in a
## SubViewport, turned into smoking aura by in_message.gdshader), with a few
## wisps peeling off.

const SHADER := preload("res://shaders/in_message.gdshader")
const MASK_SIZE := Vector2i(512, 512)
const FONTS := ["Baskerville", "Palatino", "Georgia", "Times New Roman"]

@export var text := "7"
## World size of the writing (m).
@export var size := 0.75
## The mentor writes boldly for a beginner: a novice's faint Gyo (low
## clarity) still reads it, though it condenses only as Gyo comes up.
@export var boldness := 2.4


func set_gyo_reveal(t: float) -> void:
	super.set_gyo_reveal(clampf(t * boldness, 0.0, 1.0))


func _build() -> void:
	var viewport := SubViewport.new()
	viewport.size = MASK_SIZE
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(FONTS)
	font.font_weight = 500
	var label := Label.new()
	label.text = text
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", 400)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(MASK_SIZE)
	label.position = Vector2(0, 10)
	viewport.add_child(label)
	var material := _aura_material(SHADER)
	material.set_shader_parameter(&"mask", viewport.get_texture())
	material.set_shader_parameter(&"aspect", 1.0)
	material.set_shader_parameter(&"halo_radius", 0.012)
	material.set_shader_parameter(&"smoke_rise", 0.08)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	_aura_mesh(quad, material)
	_wisp_emitter(self, Vector3.ZERO, Vector3(size * 0.3, size * 0.35, 0.03), 18, 0.12)
