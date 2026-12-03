class_name ArchMaterials
## The compound's shared materials, built once and reused by every piece.
## PBR textures are CC0 from Poly Haven (assets/textures/architecture/<id>/).

const SURFACE := preload("res://shaders/architecture_surface.gdshader")
const TATAMI := preload("res://shaders/architecture_tatami.gdshader")
const ROOF := preload("res://shaders/architecture_roof.gdshader")
const ROPE := preload("res://shaders/architecture_rope.gdshader")
const RATTAN := preload("res://shaders/architecture_rattan.gdshader")
const BANNER := preload("res://shaders/architecture_banner.gdshader")
const TEX := "res://assets/textures/architecture/%s/%s_%s_%s.jpg"
const RES := {
	"japanese_stone_wall": "2k", "rock_surface": "2k", "wood_planks_grey": "2k",
	"white_rough_plaster": "2k", "tatami_mat": "2k", "hinoki_planks": "2k", "rough_wood": "2k",
	"brown_leather": "1k", "bicolour_gravel": "1k", "lichen_rock": "1k", "weathered_planks": "1k",
}
const KANJI_FONTS := ["Hiragino Mincho ProN", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho", "Hiragino Sans"]

static var _cache: Dictionary = {}
static var _font: SystemFont


static func get_material(name: String) -> Material:
	if not _cache.has(name):
		_cache[name] = _build(name)
	return _cache[name]


static func _textured(id: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE
	var res: String = RES[id]
	m.set_shader_parameter(&"albedo_tex", load(TEX % [id, id, "diff", res]))
	m.set_shader_parameter(&"normal_tex", load(TEX % [id, id, "nor_gl", res]))
	m.set_shader_parameter(&"arm_tex", load(TEX % [id, id, "arm", res]))
	for key: String in params:
		m.set_shader_parameter(StringName(key), params[key])
	return m


static func _build(name: String) -> Material:
	match name:
		# Granite: grey, faintly warm, rough-hewn. World-projected so stacked
		# blocks continue; moss and grime where they would gather.
		"granite":
			return _textured("rock_surface", {"tile_size": 1.6, "desaturate": 0.75, "tint": Color(0.74, 0.75, 0.76),
				"contrast": 1.1, "variation": 0.08, "macro": 0.1, "grime": 0.45, "moss": 0.4, "moss_up": 0.3,
				"edge_wear": 0.35, "edge_width": 0.025, "wear_color": Color(0.62, 0.62, 0.61)})
		"granite_paving":
			return _textured("rock_surface", {"tile_size": 1.6, "desaturate": 0.75, "tint": Color(0.72, 0.72, 0.72),
				"contrast": 1.05, "variation": 0.06, "macro": 0.1, "grime": 0.25, "moss": 0.35, "moss_up": 0.3,
				"paving": 0.95, "joint_width": 0.012})
		# Moving or tilted granite (the 400 kg block, the stone ball).
		"granite_object":
			return _textured("rock_surface", {"tile_size": 1.2, "desaturate": 0.7, "tint": Color(0.66, 0.66, 0.66),
				"contrast": 1.0, "world_mapping": false, "variation": 0.0, "grime": 0.0, "edge_wear": 0.45,
				"edge_width": 0.04, "wear_color": Color(0.6, 0.6, 0.59)})
		"drystone":
			return _textured("japanese_stone_wall", {"tile_size": 2.4, "desaturate": 0.35, "tint": Color(0.92, 0.9, 0.86),
				"variation": 0.05, "macro": 0.12, "grime": 0.5, "grime_height": 0.8, "moss": 0.35, "moss_up": 0.15})
		"rock_slab":
			return _textured("lichen_rock", {"tile_size": 2.2, "world_mapping": false, "desaturate": 0.25,
				"tint": Color(0.86, 0.84, 0.8), "variation": 0.0, "grime": 0.3, "moss": 0.35, "edge_wear": 0.5,
				"edge_width": 0.06})
		"plaster":
			# Earthen clay plaster: warm, so white aura still reads against it.
			return _textured("white_rough_plaster", {"tile_size": 2.6, "desaturate": 0.6,
				"tint": Color(0.84, 0.75, 0.62), "contrast": 0.9, "flatten": 0.7, "flatten_level": 0.62, "ao_strength": 0.4, "normal_depth": 0.6, "variation": 0.02, "macro": 0.06, "macro_scale": 0.25,
				"grime": 0.45, "grime_height": 0.9, "streaks": 0.22, "streak_top": 3.9, "streak_length": 2.4,
				"moss": 0.25, "moss_up": 0.0, "moss_height": 1.2})
		"plaster_white":
			return _textured("white_rough_plaster", {"tile_size": 2.2, "desaturate": 0.3,
				"tint": Color(0.92, 0.90, 0.85), "contrast": 0.9, "flatten": 0.7, "flatten_level": 0.66, "ao_strength": 0.4, "normal_depth": 0.6, "variation": 0.02, "grime": 0.3, "streaks": 0.18, "streak_top": 9.0})
		"timber_planks":
			return _textured("wood_planks_grey", {"mesh_uv": true, "tile_size": 1.0, "tint": Color(1.08, 1.04, 0.98),
				"variation": 0.06, "grime": 0.35, "moss": 0.25, "moss_up": 0.15, "edge_wear": 0.5,
				"wear_color": Color(0.62, 0.58, 0.52)})
		"timber":
			return _textured("rough_wood", {"mesh_uv": true, "tile_size": 1.1, "tint": Color(0.75, 0.68, 0.60),
				"variation": 0.08, "grime": 0.35, "moss": 0.15, "edge_wear": 0.45, "wear_color": Color(0.6, 0.56, 0.5)})
		"timber_dark":
			return _textured("rough_wood", {"mesh_uv": true, "tile_size": 0.9, "tint": Color(0.52, 0.42, 0.34),
				"variation": 0.06, "grime": 0.2, "edge_wear": 0.35, "wear_color": Color(0.5, 0.42, 0.34)})
		"timber_light":
			return _textured("hinoki_planks", {"mesh_uv": true, "tile_size": 1.9, "desaturate": 0.45,
				"tint": Color(0.86, 0.79, 0.70), "variation": 0.08, "grime": 0.25, "edge_wear": 0.4,
				"wear_color": Color(0.7, 0.62, 0.5)})
		"crate_planks":
			return _textured("weathered_planks", {"mesh_uv": true, "tile_size": 1.1, "tint": Color(1.25, 1.12, 0.98),
				"variation": 0.12, "grime": 0.0, "edge_wear": 0.0})
		"crate_frame":
			return _textured("rough_wood", {"mesh_uv": true, "tile_size": 0.8, "tint": Color(0.78, 0.68, 0.56),
				"variation": 0.1, "grime": 0.0, "edge_wear": 0.0})
		"leather":
			return _textured("brown_leather", {"tile_size": 0.55, "world_mapping": false, "tint": Color(0.95, 0.85, 0.75),
				"variation": 0.0, "grime": 0.0, "macro": 0.05})
		"gravel":
			return _textured("bicolour_gravel", {"tile_size": 1.1, "desaturate": 0.5, "tint": Color(0.95, 0.94, 0.92),
				"variation": 0.0, "grime": 0.0, "macro": 0.08, "rough_bias": 0.1})
		"tatami":
			var t := ShaderMaterial.new()
			t.shader = TATAMI
			for pair in [["tatami", "tatami_mat"], ["wood", "hinoki_planks"]]:
				var id: String = pair[1]
				var res: String = RES[id]
				t.set_shader_parameter(StringName(pair[0] + "_albedo"), load(TEX % [id, id, "diff", res]))
				t.set_shader_parameter(StringName(pair[0] + "_normal"), load(TEX % [id, id, "nor_gl", res]))
				t.set_shader_parameter(StringName(pair[0] + "_arm"), load(TEX % [id, id, "arm", res]))
			return t
		"roof_tiles":
			var r := ShaderMaterial.new()
			r.shader = ROOF
			return r
		"roof_tiles_plain":
			var rp := ShaderMaterial.new()
			rp.shader = ROOF
			rp.set_shader_parameter(&"courses", false)
			return rp
		"rope":
			var rope := ShaderMaterial.new()
			rope.shader = ROPE
			return rope
		"rope_dark":
			var rd := ShaderMaterial.new()
			rd.shader = ROPE
			rd.set_shader_parameter(&"fibre_color", Color(0.42, 0.33, 0.22))
			return rd
		"rattan":
			var rt := ShaderMaterial.new()
			rt.shader = RATTAN
			return rt
		"iron":
			var iron := StandardMaterial3D.new()
			iron.albedo_color = Color(0.13, 0.12, 0.11)
			iron.metallic = 0.7
			iron.roughness = 0.6
			return iron
		"paper_glow":
			var paper := StandardMaterial3D.new()
			paper.albedo_color = Color(0.95, 0.88, 0.72)
			paper.emission_enabled = true
			paper.emission = Color(1.0, 0.72, 0.38)
			paper.emission_energy_multiplier = 0.9
			paper.roughness = 0.9
			return paper
		"water":
			var water := StandardMaterial3D.new()
			water.albedo_color = Color(0.05, 0.08, 0.08)
			water.roughness = 0.04
			water.metallic_specular = 0.8
			return water
		"cloth_dark":
			var cloth := StandardMaterial3D.new()
			cloth.albedo_color = Color(0.13, 0.14, 0.2)
			cloth.roughness = 0.95
			return cloth
	push_error("ArchMaterials: unknown material " + name)
	return StandardMaterial3D.new()


## Font for carved and brushed characters.
static func kanji_font() -> SystemFont:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(KANJI_FONTS)
		_font.font_weight = 600
	return _font


## Characters carved into stone or wood: a shaded, dark Label3D lying a hair
## in front of the surface (no collision, no shadow).
static func carving(text: String, pixel_size: float, color := Color(0.12, 0.1, 0.09, 0.9), vertical := false) -> Label3D:
	var label := Label3D.new()
	if vertical:
		var chars := PackedStringArray()
		for i in text.length():
			chars.append(text[i])
		label.text = "\n".join(chars)
	else:
		label.text = text
	label.font = kanji_font()
	label.font_size = 96
	label.pixel_size = pixel_size
	label.modulate = color
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.line_spacing = -8.0
	return label
