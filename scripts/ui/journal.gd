class_name Journal
extends CanvasLayer
## The training journal (`journal`: Tab / Back): an open book of washi and
## sumi ink over the paused, blurred game.
##
## - Left page: how the nodes opened, the three qualities (Quantity, Output,
##   Control) as brushed ink bars with what they mean in numbers right now,
##   fatigue (and how to rest), and the type hexagon once water divination
##   has shown it.
## - Right page: every technique with its kanji. Learned ones are inked, with
##   a proficiency stroke and a word for how far along they are; locked ones
##   are faint and sealed, with what they still need (and "ready to learn"
##   once nothing is missing).
## - Beside the Hatsu entry: the user's own ability (HatsuBuilder). The `hatsu`
##   input or a click opens it: to review a sealed one, or in free training
##   to design one. In story mode only Oboro's trial writes it.
##
## - Encountered (left / right arrows): the wanderers met in the valley,
##   what Gyo showed of them and how the bouts went (WandererJournalPage).
## - Dossier (after Encountered): every opponent whose Hatsu you have met
##   and what you know of it, unknown parts as ink blots, and what they
##   know of yours (JournalDossierPage, HatsuKnowledge).
##
## Pauses the game like the settings menu (PROCESS_MODE_ALWAYS, blurred
## backdrop). Created once under the root by the player's NenController.

const BACKDROP_SHADER := preload("res://shaders/menu_backdrop.gdshader")
const BOOK_SIZE := Vector2(1240, 720)
const PAGE_W := 620.0
const INK := Color(0.07, 0.06, 0.07)
const INK_SOFT := Color(0.3, 0.26, 0.23)
const INK_FAINT := Color(0.52, 0.47, 0.42)
const SEAL_RED := Color(0.72, 0.13, 0.1)
const RUST := Color(0.5, 0.2, 0.12)

const PAPER_SHADER := """
shader_type canvas_item;
uniform vec2 size = vec2(1240.0, 720.0);
uniform vec4 paper : source_color = vec4(0.945, 0.92, 0.855, 1.0);
uniform vec4 aged : source_color = vec4(0.8, 0.72, 0.58, 1.0);
uniform float fade = 1.0;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * size;
	float fibres = noise(vec2(p.x * 0.45, p.y * 0.035)) * 0.5 + noise(vec2(p.x * 0.035, p.y * 0.6)) * 0.5;
	float mottle = noise(p * 0.012) * 0.6 + noise(p * 0.05) * 0.4;
	vec3 col = paper.rgb * (0.95 + 0.07 * fibres) - 0.04 * mottle;
	// Aged toward the outer edges; the gutter falls into shadow.
	float to_edge = min(min(p.x, size.x - p.x), min(p.y, size.y - p.y));
	col = mix(col, aged.rgb, (1.0 - smoothstep(0.0, 70.0, to_edge)) * 0.45);
	float gutter = abs(p.x - size.x * 0.5);
	col *= 1.0 - 0.28 * exp(-gutter * 0.06) - 0.08 * exp(-gutter * 0.012);
	// A faint page curl highlight just off the gutter.
	col += vec3(0.03) * exp(-pow((gutter - 26.0) * 0.08, 2.0));
	// Deckled edge.
	float deckle = smoothstep(0.5, 3.5, to_edge - (noise(p * 0.15) - 0.5) * 5.0);
	COLOR = vec4(col, deckle * fade);
}
"""

var _open := false
var _fade := 0.0
## 0..1 after opening: ink bars draw in.
var _ink_in := 0.0
var _resume_capture := false
var _time := 0.0
var _backdrop: ColorRect
var _backdrop_material: ShaderMaterial
var _book: Control
var _paper: ColorRect
var _paper_material: ShaderMaterial
var _page: Control
var _kanji_font := SystemFont.new()
var _brush_font := SystemFont.new()
var _serif := SystemFont.new()
var _serif_italic := SystemFont.new()
var _serif_bold := SystemFont.new()
## The Encountered spread is showing, and who is chosen on it.
var _encounters := false
var _encounter_pick := 0
## The Hatsu spread is showing (round 3: JournalHatsuPage, move mastery).
## ← → turn training -> Hatsu (if there is a composed one) -> encountered.
var _hatsu_spread := false
## The Hatsu guide spread (読, JournalHatsuPage.draw_guide): after the Hatsu
## spread, how the ability plays; its two pages and what they were laid out for.
var _guide_spread := false
var _guide_pages: Array = []
var _guide_key := ""
## The Graduation spread is showing (round 4: GraduationJournalPage), once
## the capstone chapter has begun; it comes after Encountered.
var _graduation_spread := false
## The Dossier spread is showing, and who is chosen on it.
var _dossier_spread := false
var _dossier_pick := 0


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_kanji_font.font_names = PackedStringArray(["Hiragino Mincho ProN", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho"])
	_kanji_font.multichannel_signed_distance_field = true
	_brush_font.font_names = _kanji_font.font_names
	_brush_font.font_weight = 800
	_brush_font.multichannel_signed_distance_field = true
	_serif.font_names = PackedStringArray(["Baskerville", "Palatino", "Georgia", "Times New Roman"])
	_serif.multichannel_signed_distance_field = true
	_serif_italic.font_names = _serif.font_names
	_serif_italic.font_italic = true
	_serif_italic.multichannel_signed_distance_field = true
	_serif_bold.font_names = _serif.font_names
	_serif_bold.font_weight = 700
	_serif_bold.multichannel_signed_distance_field = true
	_build()
	_set_visible(false)


func _input(event: InputEvent) -> void:
	if event.is_echo() or _hatsu_builder_open():
		return
	if _open and event.is_action_pressed("hatsu"):
		_open_hatsu()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("journal"):
		if _open:
			close()
		elif not _menu_open():
			open()
		else:
			return
		get_viewport().set_input_as_handled()
	elif _open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("menu")):
		close()
		get_viewport().set_input_as_handled()
	elif _open and (event.is_action_pressed("ui_right") or event.is_action_pressed("ui_left")):
		_turn_spread(1 if event.is_action_pressed("ui_right") else -1)
		get_viewport().set_input_as_handled()
	elif _open and _encounters and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):
		_encounter_pick = maxi(0, _encounter_pick + (1 if event.is_action_pressed("ui_down") else -1))
		get_viewport().set_input_as_handled()
	elif _open and _guide_spread and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):
		JournalHatsuPage.scroll_guide(self, JournalHatsuPage.GUIDE_STEP * (1.0 if event.is_action_pressed("ui_down") else -1.0))
		get_viewport().set_input_as_handled()
	elif _open and _guide_spread and event is InputEventKey and event.is_pressed() \
			and (event as InputEventKey).keycode in [KEY_PAGEDOWN, KEY_PAGEUP]:
		JournalHatsuPage.scroll_guide(self, JournalHatsuPage.GUIDE_STEP * 3.0 * (1.0 if (event as InputEventKey).keycode == KEY_PAGEDOWN else -1.0))
		get_viewport().set_input_as_handled()
	elif _open and _dossier_spread and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):
		_dossier_pick = maxi(0, _dossier_pick + (1 if event.is_action_pressed("ui_down") else -1))
		get_viewport().set_input_as_handled()


## Turns to the Encountered spread (or back to the training journal).
func show_encounters(on: bool) -> void:
	_encounters = on
	_guide_spread = false
	_dossier_spread = false
	_graduation_spread = false
	_hatsu_spread = false
	_encounter_pick = 0
	_ink_in = 0.0


## Turns to the Hatsu spread (JournalHatsuPage), or back.
func show_hatsu(on: bool) -> void:
	_encounters = false
	_dossier_spread = false
	_graduation_spread = false
	_hatsu_spread = on and JournalHatsuPage.available(_nen())
	_guide_spread = false
	_ink_in = 0.0


## Turns to the Hatsu guide spread (読), or back.
func show_guide(on: bool) -> void:
	_encounters = false
	_dossier_spread = false
	_graduation_spread = false
	_hatsu_spread = false
	_guide_spread = on and JournalHatsuPage.available(_nen())
	_ink_in = 0.0


## Turns to the Graduation spread (GraduationJournalPage), or back.
func show_graduation(on: bool) -> void:
	_encounters = false
	_dossier_spread = false
	_hatsu_spread = false
	_graduation_spread = on and GraduationJournalPage.available(self)
	_guide_spread = false
	_ink_in = 0.0


## Turns to the Dossier spread (JournalDossierPage), or back.
func show_dossier(on: bool) -> void:
	_encounters = false
	_hatsu_spread = false
	_graduation_spread = false
	_dossier_spread = on
	_guide_spread = false
	_dossier_pick = 0
	_ink_in = 0.0


## ← →: training, Hatsu and its guide (when there is a composed one), encountered, dossier, round.
func _turn_spread(step: int) -> void:
	var spreads: Array[StringName] = [&"training"]
	if JournalHatsuPage.available(_nen()):
		spreads.append(&"hatsu")
		spreads.append(&"guide")
	spreads.append(&"encountered")
	spreads.append(&"dossier")
	if GraduationJournalPage.available(self):
		spreads.append(&"graduation")
	var now := &"encountered" if _encounters else (&"hatsu" if _hatsu_spread else &"training")
	if _dossier_spread:
		now = &"dossier"
	if _graduation_spread:
		now = &"graduation"
	if _guide_spread:
		now = &"guide"
	var next := spreads[posmod(spreads.find(now) + step, spreads.size())]
	if next == &"dossier":
		show_dossier(true)
	elif next == &"graduation":
		show_graduation(true)
	elif next == &"encountered":
		show_encounters(true)
	elif next == &"hatsu":
		show_hatsu(true)
	elif next == &"guide":
		show_guide(true)
	else:
		show_encounters(false)


func _process(delta: float) -> void:
	_time += delta
	_fade = move_toward(_fade, 1.0 if _open else 0.0, delta * 5.0)
	_ink_in = move_toward(_ink_in, 1.0 if _open else 0.0, delta * (1.4 if _open else 6.0))
	var eased := 1.0 - pow(1.0 - _fade, 3.0)
	_backdrop_material.set_shader_parameter("fade", eased)
	_book.modulate.a = eased
	var view := get_viewport().get_visible_rect().size
	var fit := minf(1.0, minf(view.x * 0.96 / BOOK_SIZE.x, view.y * 0.94 / BOOK_SIZE.y))
	_book.scale = Vector2.ONE * fit * lerpf(0.965, 1.0, eased)
	_book.position = (view - BOOK_SIZE * _book.scale) * 0.5 + Vector2(0, (1.0 - eased) * 18.0)
	if not _open and _fade <= 0.0 and visible:
		_set_visible(false)
	if visible:
		if _guide_spread:
			JournalHatsuPage.step_guide(self, delta)
		_page.queue_redraw()


func is_open() -> bool:
	return _open


func toggle() -> void:
	if _open:
		close()
	else:
		open()


func open() -> void:
	if _open or _nen() == null:
		return
	_open = true
	_ink_in = 0.0
	_resume_capture = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_set_visible(true)


func close() -> void:
	if not _open:
		return
	_open = false
	if not _menu_open():
		get_tree().paused = false
	if _resume_capture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _menu_open() -> bool:
	var menu := get_node_or_null(^"/root/SettingsMenu")
	return menu != null and menu.has_method("is_open") and menu.is_open()


func _nen() -> NenController:
	var player := get_tree().get_first_node_in_group("player") as Player
	return player.nen if player and player.nen and player.nen.progress else null


func _set_visible(on: bool) -> void:
	visible = on
	_backdrop.visible = on
	_book.visible = on


func _build() -> void:
	_backdrop_material = ShaderMaterial.new()
	_backdrop_material.shader = BACKDROP_SHADER
	_backdrop = ColorRect.new()
	_backdrop.material = _backdrop_material
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_input)
	add_child(_backdrop)

	_book = Control.new()
	_book.size = BOOK_SIZE
	_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_book)
	var shadow := Panel.new()
	var shadow_style := StyleBoxFlat.new()
	shadow_style.bg_color = Color(0, 0, 0, 0)
	shadow_style.shadow_color = Color(0, 0, 0, 0.5)
	shadow_style.shadow_size = 30
	shadow_style.shadow_offset = Vector2(0, 14)
	shadow.add_theme_stylebox_override("panel", shadow_style)
	shadow.size = BOOK_SIZE
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.add_child(shadow)
	_paper = ColorRect.new()
	_paper.size = BOOK_SIZE
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = PAPER_SHADER
	_paper_material.shader = shader
	_paper_material.set_shader_parameter("size", BOOK_SIZE)
	_paper.material = _paper_material
	_book.add_child(_paper)
	_page = Control.new()
	_page.size = BOOK_SIZE
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.draw.connect(_draw_pages)
	_book.add_child(_page)


# --- Drawing ---------------------------------------------------------------------

func _draw_pages() -> void:
	var nen := _nen()
	if nen == null:
		return
	var progress := nen.progress
	if _graduation_spread:
		GraduationJournalPage.draw(self)
		return
	if _dossier_spread:
		_dossier_pick = mini(_dossier_pick, maxi(0, JournalDossierPage.subjects().size() - 1))
		JournalDossierPage.draw(self, _dossier_pick)
		_page.draw_string(_serif_italic, Vector2(0, BOOK_SIZE.y - 18), "%s  close" % Settings.hint(&"journal", "Tab"),
			HORIZONTAL_ALIGNMENT_RIGHT, BOOK_SIZE.x - 36, 13, Color(INK_FAINT, 0.9))
		return
	if _encounters:
		_encounter_pick = mini(_encounter_pick, maxi(0, WandererLog.shared().entries.size() - 1))
		WandererJournalPage.draw(self, _encounter_pick)
		_page.draw_string(_serif_italic, Vector2(0, BOOK_SIZE.y - 18), "%s  close" % Settings.hint(&"journal", "Tab"),
			HORIZONTAL_ALIGNMENT_RIGHT, BOOK_SIZE.x - 36, 13, Color(INK_FAINT, 0.9))
		return
	if _guide_spread and JournalHatsuPage.available(nen):
		JournalHatsuPage.draw_guide(self, nen)
		var more := "↑ ↓  read on   ·   " if JournalHatsuPage.guide_scrolls(self) else ""
		_page.draw_string(_serif_italic, Vector2(0, BOOK_SIZE.y - 18), "%s← →  turn   ·   %s  close" % [more, Settings.hint(&"journal", "Tab")],
			HORIZONTAL_ALIGNMENT_RIGHT, BOOK_SIZE.x - 36, 13, Color(INK_FAINT, 0.9))
		return
	if _hatsu_spread and JournalHatsuPage.available(nen):
		JournalHatsuPage.draw(self, nen)
		_page.draw_string(_serif_italic, Vector2(0, BOOK_SIZE.y - 18), "← →  turn   ·   %s  close" % Settings.hint(&"journal", "Tab"),
			HORIZONTAL_ALIGNMENT_RIGHT, BOOK_SIZE.x - 36, 13, Color(INK_FAINT, 0.9))
		return
	_draw_left(nen, progress)
	_draw_right(nen, progress)
	var hint := ("← →  your Hatsu · encountered   ·   %s  close" if JournalHatsuPage.available(nen) else "← →  encountered   ·   %s  close") \
		% Settings.hint(&"journal", "Tab")
	_page.draw_string(_serif_italic, Vector2(0, BOOK_SIZE.y - 18), hint, HORIZONTAL_ALIGNMENT_RIGHT, BOOK_SIZE.x - 36, 13,
		Color(INK_FAINT, 0.9))


func _draw_left(nen: NenController, progress: NenProgress) -> void:
	var x := 56.0
	# Title: brushed kanji and the name, letter-spaced.
	_page.draw_string(_brush_font, Vector2(x - 4, 92), "修行録", HORIZONTAL_ALIGNMENT_LEFT, -1, 54, INK)
	_page.draw_string(_serif, Vector2(x + 196, 64), "T R A I N I N G   J O U R N A L", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK_SOFT)
	_page.draw_string(_serif_italic, Vector2(x + 196, 88), _path_line(progress), HORIZONTAL_ALIGNMENT_LEFT, PAGE_W - 280, 14, RUST)
	_brush_rule(Vector2(x, 112), PAGE_W - 110, 0.5)

	var y := 150.0
	for quality in 3:
		_draw_quality(nen, progress, quality, Vector2(x, y))
		y += 98.0
	_draw_fatigue(progress, Vector2(x, y + 4))
	_draw_type(nen, Vector2(x, 584))


func _path_line(progress: NenProgress) -> String:
	if progress.sandbox:
		return "Free training: every technique open, base stats."
	match progress.awakening:
		NenProgress.Awakening.SLOW: return "Awakened slowly, by meditation."
		NenProgress.Awakening.FORCED: return "Forced awake by a teacher's aura."
	return "The nodes are still closed."


func _draw_quality(nen: NenController, progress: NenProgress, quality: int, at: Vector2) -> void:
	var stats := nen.aura.stats
	_stamp(at + Vector2(0, 2), 44.0, NenProgress.QUALITY_KANJI[quality], 1.0)
	_page.draw_string(_serif_bold, at + Vector2(60, 20), (NenProgress.QUALITY_NAMES[quality] as String).to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)
	var level := progress.level(quality)
	var value_text := "free" if progress.sandbox else "%d" % floori(level * 100.0 + 0.0001)
	_page.draw_string(_serif, at + Vector2(60, 20), value_text, HORIZONTAL_ALIGNMENT_RIGHT, PAGE_W - 170, 17, INK)
	var bar := Rect2(at + Vector2(60, 30), Vector2(PAGE_W - 170, 14))
	var shown := (0.55 if progress.sandbox else level) * _ease(_ink_in)
	_ink_bar(bar, shown, INK, 1.0 if not progress.sandbox else 0.35, quality * 7)
	var line := ""
	match quality:
		NenProgress.Quality.QUANTITY:
			line = "Holds %d AP · makes %.1f AP/s · %.0f× in Zetsu" % [
				roundi(stats.reserve_max), stats.regen, stats.regen * stats.zetsu_regen_multiplier / maxf(stats.regen, 0.01)]
		NenProgress.Quality.OUTPUT:
			line = "Ren up to %.1f× Ten · builds in %.1f s · %.1f AP/s at full" % [
				stats.ren_ceiling, 1.0 / maxf(stats.ren_charge_rate, 0.01),
				stats.ten_upkeep + stats.ren_cost * pow(maxf(stats.ren_ceiling - 1.0, 0.0), 1.5)]
		NenProgress.Quality.CONTROL:
			line = "Shroud answers in %.1f s · Ryu moves %d%% in %.1f s · Ko in %.1f s" % [
				3.0 / maxf(stats.flare_rate, 0.01), roundi(stats.ryu_max_focus * 100.0), 3.0 / maxf(stats.ryu_flow_rate, 0.01),
				1.0 / maxf(stats.ko_charge_rate, 0.01)]
	_page.draw_string(_serif_italic, at + Vector2(60, 66), line, HORIZONTAL_ALIGNMENT_LEFT, PAGE_W - 170, 13, INK_SOFT)
	var how: String = ["Grows near empty, and recovering in Zetsu after exhaustion.",
		"Grows holding Ren at its ceiling.",
		"Grows from quick, accurate Ryu, a split well used, Gyo reading, En, Ko."][quality]
	_page.draw_string(_serif_italic, at + Vector2(60, 83), how, HORIZONTAL_ALIGNMENT_LEFT, PAGE_W - 170, 12, Color(INK_FAINT, 0.9))


func _draw_fatigue(progress: NenProgress, at: Vector2) -> void:
	_page.draw_string(_serif_bold, at + Vector2(0, 14), "FATIGUE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	var f := progress.fatigue
	var word := "fresh"
	if f > 0.75:
		word = "spent: rest, meditate in Zetsu"
	elif f > 0.4:
		word = "tiring: gains are falling off"
	elif f > 0.1:
		word = "warmed up"
	_page.draw_string(_serif_italic, at + Vector2(90, 14), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, RUST if f > 0.4 else INK_SOFT)
	var bar := Rect2(at + Vector2(0, 24), Vector2(PAGE_W - 110, 8))
	_ink_bar(bar, f * _ease(_ink_in), SEAL_RED.darkened(0.2), 0.85, 31)


## The six categories in their canon places, inked once divination showed them.
func _draw_type(nen: NenController, at: Vector2) -> void:
	_brush_rule(Vector2(at.x, at.y - 22), PAGE_W - 110, 0.3)
	var centre := at + Vector2(66, 56)
	var radius := 46.0
	var known := nen.type_known
	var ring := PackedVector2Array()
	for i in 7:
		ring.append(_hex(centre, i % 6, radius))
	if not known:
		for i in 6:
			_dashed(ring[i], ring[i + 1], Color(INK_FAINT, 0.6))
		_page.draw_string(_brush_font, centre + Vector2(-20, 13), "?", HORIZONTAL_ALIGNMENT_CENTER, 40, 34, Color(INK_FAINT, 0.7))
		_page.draw_string(_serif_bold, at + Vector2(150, 40), "TYPE UNKNOWN", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
		_page.draw_string(_serif_italic, at + Vector2(150, 62), "Divine it with a glass of water and a leaf.",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK_SOFT)
		return
	var own := nen.nen_type
	for level: float in [0.5, 1.0]:
		var grid := PackedVector2Array()
		for i in 7:
			grid.append(_hex(centre, i % 6, radius * level))
		_page.draw_polyline(grid, Color(INK, 0.25 if level < 1.0 else 0.6), 1.0, true)
	var shape := PackedVector2Array()
	for i in 6:
		# A floor keeps the hexagon a real polygon while it inks in (and for a
		# zero affinity): collapsed points can't be triangulated.
		shape.append(_hex(centre, i, maxf(radius * NenType.affinity(own, i) * _ease(_ink_in), 1.5)))
	if _ease(_ink_in) > 0.02:
		_page.draw_colored_polygon(shape, Color(INK, 0.16))
	var outline := shape.duplicate()
	outline.append(shape[0])
	_page.draw_polyline(outline, Color(INK, 0.85), 2.0, true)
	for i in 6:
		var label_at := _hex(centre, i, radius + 13.0)
		var is_own := i == own
		_page.draw_string(_kanji_font, label_at + Vector2(-12, 6), (NenType.KANJI[i] as String).left(1), HORIZONTAL_ALIGNMENT_CENTER,
			24, 15 if is_own else 12, SEAL_RED if is_own else INK_SOFT)
	_page.draw_string(_serif_bold, at + Vector2(150, 36), (NenType.USER_NAMES[own] as String).to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	_page.draw_string(_kanji_font, at + Vector2(150, 62), NenType.KANJI[own], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
	_page.draw_string(_serif_italic, at + Vector2(150, 86), "Nearer categories come easier; the far side, hardly at all.",
		HORIZONTAL_ALIGNMENT_LEFT, PAGE_W - 220, 12, INK_SOFT)


func _hex(centre: Vector2, i: int, radius: float) -> Vector2:
	var angle := i * TAU / 6.0
	return centre + Vector2(sin(angle), -cos(angle)) * radius


func _draw_right(nen: NenController, progress: NenProgress) -> void:
	var x0 := PAGE_W + 50.0
	_page.draw_string(_brush_font, Vector2(x0 - 2, 92), "技", HORIZONTAL_ALIGNMENT_LEFT, -1, 54, INK)
	_page.draw_string(_serif, Vector2(x0 + 72, 64), "T E C H N I Q U E S", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK_SOFT)
	var learned := 0
	for technique in NenProgress.TECHNIQUE_NAMES.size():
		if progress.is_unlocked(technique):
			learned += 1
	_page.draw_string(_serif_italic, Vector2(x0 + 72, 88), "%d of %d learned" % [learned, NenProgress.TECHNIQUE_NAMES.size()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, RUST)
	_brush_rule(Vector2(x0, 112), PAGE_W - 100, 0.5)
	var col_w := (PAGE_W - 100.0) * 0.5
	for technique in NenProgress.TECHNIQUE_NAMES.size():
		var column := technique % 2
		var row := technique / 2
		_draw_technique(progress, technique, Vector2(x0 + column * (col_w + 6.0), 130.0 + row * 94.0), col_w)
	# The free cell beside Hatsu: the user's own ability.
	var hatsu_row := NenProgress.Technique.HATSU / 2
	_draw_hatsu_entry(nen, progress, Vector2(x0 + (col_w + 6.0), 130.0 + hatsu_row * 94.0), col_w)


func _draw_technique(progress: NenProgress, technique: int, at: Vector2, width: float) -> void:
	var known := progress.is_unlocked(technique)
	var ready := not known and progress.can_learn(technique)
	var kanji: String = NenProgress.TECHNIQUE_KANJI[technique]
	var name: String = NenProgress.TECHNIQUE_NAMES[technique]
	var box := Rect2(at, Vector2(58, 58))
	if known:
		_page.draw_string(_brush_font, at + Vector2(0, 50), kanji, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 48, INK)
	else:
		# Faint, as if traced before being written; sealed with 封.
		_page.draw_string(_kanji_font, at + Vector2(0, 50), kanji, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 48,
			Color(INK_FAINT, 0.32 if not ready else 0.55))
		_stamp(at + Vector2(36, 32), 22.0, "封", 0.75 if not ready else 0.45)
	var text_x := at.x + 70.0
	var text_w := width - 74.0
	_page.draw_string(_serif_bold, Vector2(text_x, at.y + 18), name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
		INK if known else Color(INK_SOFT, 0.75))
	if known:
		var p := progress.skill(technique)
		_page.draw_string(_serif_italic, Vector2(text_x, at.y + 18), _grade(p), HORIZONTAL_ALIGNMENT_RIGHT, text_w, 13, RUST)
		_ink_bar(Rect2(text_x, at.y + 27, text_w, 7), p * _ease(_ink_in), INK, 0.9, technique * 3 + 11)
		_draw_wrapped(NenProgress.TECHNIQUE_LINES[technique], Vector2(text_x, at.y + 50), text_w, 12, INK_SOFT)
	elif ready:
		_page.draw_string(_serif_italic, Vector2(text_x, at.y + 38), "ready to learn: ask your teacher",
			HORIZONTAL_ALIGNMENT_LEFT, text_w, 13, SEAL_RED)
		_draw_wrapped(NenProgress.TECHNIQUE_LINES[technique], Vector2(text_x, at.y + 56), text_w, 12, Color(INK_FAINT, 0.9))
	else:
		# What it still needs: met prerequisites inked, missing ones faint.
		var needs: Array = NenProgress.PREREQUISITES[technique]
		var cx := text_x
		var label := "needs" if progress.awakened else "needs open nodes,"
		_page.draw_string(_serif_italic, Vector2(cx, at.y + 38), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(INK_FAINT, 0.95))
		cx += _serif_italic.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 6.0
		for required: int in needs:
			var met := progress.is_unlocked(required)
			var word: String = NenProgress.TECHNIQUE_NAMES[required]
			var color := INK if met else RUST
			_page.draw_string(_kanji_font, Vector2(cx, at.y + 39), NenProgress.TECHNIQUE_KANJI[required], HORIZONTAL_ALIGNMENT_LEFT,
				-1, 14, color)
			cx += 16.0
			_page.draw_string(_serif, Vector2(cx, at.y + 38), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)
			var w := _serif.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			if met:
				_page.draw_line(Vector2(cx - 17, at.y + 34), Vector2(cx + w + 1, at.y + 33), Color(INK, 0.55), 1.3, true)
			cx += w + 10.0
		if needs.is_empty():
			_page.draw_string(_serif, Vector2(cx, at.y + 38), "a teacher", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, RUST)


static func _grade(p: float) -> String:
	if p >= 0.95: return "mastered"
	if p >= 0.75: return "skilled"
	if p >= 0.5: return "adept"
	if p >= 0.25: return "steady"
	return "novice"


# --- Ink helpers -----------------------------------------------------------------

## A brushed bar: a faint track, then a stroke filled to `value` with a heavy
## start, slight wobble and a dry, streaked tail.
func _ink_bar(rect: Rect2, value: float, color: Color, alpha: float, seed: int) -> void:
	_page.draw_rect(rect, Color(color, 0.07 * alpha))
	_page.draw_line(Vector2(rect.position.x, rect.end.y + 1), Vector2(rect.end.x, rect.end.y + 1), Color(color, 0.12 * alpha), 1.0)
	var length := rect.size.x * clampf(value, 0.0, 1.0)
	if length < 1.0:
		return
	var rows := maxi(3, int(rect.size.y / 1.6))
	for r in rows:
		var k := (r + 0.5) / rows
		var y := rect.position.y + rect.size.y * k
		# Each bristle runs dry a little earlier or later.
		var dry_at := length * (0.86 + 0.14 * absf(sin(seed * 1.7 + r * 2.3)))
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var steps := maxi(6, int(length / 8.0))
		for i in steps + 1:
			var px := rect.position.x + length * float(i) / steps
			var along := px - rect.position.x
			var wobble := sin(px * 0.07 + seed) * 0.6
			points.append(Vector2(px, y + wobble))
			var fade := 1.0 - smoothstep(dry_at - 14.0, length, along)
			var edge := 1.0 - absf(k - 0.5) * 0.9
			colors.append(Color(color, alpha * fade * (0.55 + 0.45 * edge)))
		_page.draw_polyline_colors(points, colors, rect.size.y / rows + 0.9, true)
	# The brush's landing: a darker, rounder start.
	_page.draw_circle(Vector2(rect.position.x + 2.0, rect.get_center().y), rect.size.y * 0.55, Color(color, 0.8 * alpha), true, -1.0, true)


## A long horizontal brush rule, thicker in the middle.
func _brush_rule(from: Vector2, length: float, alpha: float) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 41:
		var k := i / 40.0
		points.append(from + Vector2(length * k, sin(k * 5.0) * 0.8))
		colors.append(Color(INK, alpha * sin(k * PI) * (0.7 + 0.3 * sin(k * 23.0))))
	_page.draw_polyline_colors(points, colors, 2.0, true)


func _stamp(at: Vector2, side: float, kanji: String, alpha: float) -> void:
	var rect := Rect2(at, Vector2.ONE * side)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(SEAL_RED, 0.88 * alpha)
	box.set_corner_radius_all(int(side * 0.1))
	_page.draw_style_box(box, rect)
	_page.draw_rect(rect.grow(-side * 0.08), Color(0.98, 0.9, 0.84, 0.7 * alpha), false, maxf(1.0, side * 0.03))
	_page.draw_string(_kanji_font, Vector2(rect.position.x, rect.position.y + side * 0.77), kanji, HORIZONTAL_ALIGNMENT_CENTER,
		side, int(side * 0.66), Color(0.99, 0.94, 0.88, alpha))


func _dashed(a: Vector2, b: Vector2, color: Color) -> void:
	var count := 6
	for i in count:
		var k0 := float(i) / count
		var k1 := k0 + 0.55 / count
		_page.draw_line(a.lerp(b, k0), a.lerp(b, k1), color, 1.2, true)


func _draw_wrapped(text: String, at: Vector2, width: float, font_size: int, color: Color) -> void:
	var words := text.split(" ")
	var line := ""
	var y := at.y
	var lines := 0
	for word in words:
		var attempt := word if line.is_empty() else line + " " + word
		if _serif_italic.get_string_size(attempt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width and not line.is_empty():
			_page.draw_string(_serif_italic, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
			y += font_size + 3
			line = word
			lines += 1
			if lines >= 2:
				return
		else:
			line = attempt
	if not line.is_empty():
		_page.draw_string(_serif_italic, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


static func _ease(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


# --- The user's own Hatsu (HatsuBuilder) --------------------------------------------

## Where the Hatsu entry sits on the page (clickable when it opens something).
var _hatsu_rect := Rect2()


func _draw_hatsu_entry(nen: NenController, progress: NenProgress, at: Vector2, width: float) -> void:
	var design := nen.design
	var can_open := design != null or progress.sandbox
	_hatsu_rect = Rect2(at - Vector2(4, 4), Vector2(width + 8, 86)) if can_open else Rect2()
	# A faint frame, like a slip of paper tucked into the book.
	_page.draw_rect(Rect2(at - Vector2(4, 4), Vector2(width + 8, 86)), Color(INK, 0.04))
	_page.draw_rect(Rect2(at - Vector2(4, 4), Vector2(width + 8, 86)), Color(INK, 0.18), false, 1.0)
	var text_x := at.x + 8.0
	if design:
		_stamp(at + Vector2(width - 40, 6), 30.0, "封", 0.9)
		var title := design.ability_name
		var size := 22
		while size > 13 and _brush_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width - 60:
			size -= 1
		_page.draw_string(_brush_font, Vector2(text_x, at.y + 28), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, INK)
		var form_name := HatsuForms.form_name(design.form) if HatsuForms.has_form(design.form) else ""
		if design.is_composed():
			# A composed Hatsu (HatsuBuilder): its moves by name.
			var names: Array[String] = []
			for move in design.moves:
				names.append(HatsuParts.move_name(move))
			form_name = " / ".join(names)
		_page.draw_string(_serif_italic, Vector2(text_x, at.y + 48), "%s · %s" % [NenType.CATEGORY_NAMES.get(design.category, ""), form_name],
			HORIZONTAL_ALIGNMENT_LEFT, width - 50, 12, INK_SOFT)
		_page.draw_string(_serif_italic, Vector2(text_x, at.y + 70), "%s  review it" % Settings.hint(&"hatsu", "V"),
			HORIZONTAL_ALIGNMENT_LEFT, width - 10, 12, RUST)
	else:
		_page.draw_string(_serif_bold, Vector2(text_x, at.y + 22), "YOUR OWN ABILITY", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK_SOFT)
		_page.draw_string(_serif_italic, Vector2(text_x, at.y + 44), "Unwritten.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK_FAINT)
		var line := "%s  design it" % Settings.hint(&"hatsu", "V") if progress.sandbox else "Oboro will help you write it."
		_page.draw_string(_serif_italic, Vector2(text_x, at.y + 66), line, HORIZONTAL_ALIGNMENT_LEFT, width - 10, 12,
			RUST if progress.sandbox else INK_FAINT)


func _open_hatsu() -> void:
	var nen := _nen()
	if nen == null or (nen.design == null and not nen.progress.sandbox):
		return
	HatsuBuilder.summon(get_tree()).open_from_journal()


func _hatsu_builder_open() -> bool:
	var builder := get_tree().root.get_node_or_null(^"HatsuBuilder") as HatsuBuilder
	# While a draft is tried on the mat the builder owns the journal key (back to the scroll).
	return builder != null and (builder.is_open() or builder.is_trying())


func _on_backdrop_input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if _open and _guide_spread and wheel and wheel.pressed \
			and wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		JournalHatsuPage.scroll_guide(self, HatsuGuidePage.WHEEL_STEP * maxf(wheel.factor, 1.0) \
			* (1.0 if wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0))
		return
	var click := event as InputEventMouseButton
	if not _open or click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if _hatsu_rect.has_area() and _hatsu_rect.has_point(_page.get_local_mouse_position()):
		UiSounds.press()
		_open_hatsu()
