class_name TypeHud
extends Control
## Nen type and Hatsu readout, drawn by hand to sit beside AuraHud and
## TechniqueHud (same panel row, same HUD scale).
##
## - Hexagon: the six categories in their canon places (Enhancement at the
##   top, then clockwise Transmutation, Conjuration, Specialization,
##   Manipulation, Emission), each with its kanji and the user's affinity.
##   The affinity shape is a soft white polygon; the own type is lit; a ring
##   marks the category whose technique V uses, and slides around the
##   hexagon when another is selected.
## - Before water divination the hexagon is dim and unlabelled ("?"): the
##   type is unknown. Hatsu still works, so the selected one is shown anyway.
## - Hatsu: the technique's name, its status line, its power (the affinity)
##   and a glow while it is active.
##
## Changes animate: the polygon morphs when the type changes, the highlight
## and ring travel, and a reveal flourish plays when `type_revealed` fires.
##
## Progression: until Hatsu is learned the Hatsu block reads as sealed, and
## pressing V flashes "not learned".
##
## Long Hatsu status (vows: "Sealed 3:12 · Chant 0.4 s · 2 of 3 uses left")
## wraps onto a second line rather than being cut; the keys live in the
## control hints at the top, not here.
##
## A composed Hatsu gets its moves as slots in a HatsuBar sat just above
## this panel (made here, so it shares the row's scale): the input of each,
## its state and cost, In, the Ryu lean and En's traps.

const PANEL_SIZE := Vector2(340, 150)
const HEX_CENTRE := Vector2(76, 72)
const HEX_RADIUS := 32.0
const DIVIDER_X := 156.0
const RIGHT_X := 168.0
const RIGHT_W := PANEL_SIZE.x - RIGHT_X - 14.0
const KANJI_SIZE := 11
const PERCENT_SIZE := 10

const COLOR_PANEL := Color(0.05, 0.06, 0.09, 0.72)
const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const COLOR_TRACK := Color(1, 1, 1, 0.08)

var _nen: NenController
var _time := 0.0
## Eased per category: affinity shown, own-type highlight.
var _affinity: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _own: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
## Selection ring position as a continuous index around the hexagon.
var _ring := 0.0
var _ring_ready := false
## 0 unknown .. 1 known, eased.
var _known := 0.0
## Flourishes (1 -> 0).
var _reveal := 0.0
var _type_flash := 0.0
var _select_flash := 0.0
var _active := 0.0
var _power := 0.0
var _last_type := -1
var _kanji_font := SystemFont.new()
var _refused := 0.0
const COLOR_SEAL := Color(0.86, 0.25, 0.2)
## The composed Hatsu's move slots, above this panel (see the header).
var hatsu_bar: HatsuBar
const BAR_GAP := 8.0


func _ready() -> void:
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.arrange_panels.call_deferred(get_parent())
	# Distance-field rendering keeps glyphs sharp when the panels are scaled up.
	_kanji_font.multichannel_signed_distance_field = true
	_kanji_font.font_names = PackedStringArray(["Hiragino Mincho ProN", "Hiragino Sans", "Yu Mincho",
		"Noto Serif CJK JP", "Noto Sans CJK JP", "MS Mincho"])


func _process(delta: float) -> void:
	if _nen == null:
		var player := get_tree().get_first_node_in_group("player") as Player
		if player == null or player.nen == null or player.nen.aura == null:
			return
		_nen = player.nen
		_nen.type_revealed.connect(_on_type_revealed)
		_nen.type_changed.connect(_on_type_changed)
		_nen.hatsu_changed.connect(_on_hatsu_changed)
		_nen.technique_refused.connect(func(technique: int) -> void:
			if technique == NenProgress.Technique.HATSU:
				_refused = 1.0)
		_last_type = _nen.nen_type
		_known = 1.0 if _nen.type_known else 0.0
		hatsu_bar = HatsuBar.new()
		hatsu_bar.name = "HatsuBar"
		add_child(hatsu_bar)
		hatsu_bar.position = Vector2(0.0, -HatsuBar.PANEL_SIZE.y - BAR_GAP)
		hatsu_bar.bind(_nen)
		_ring = float(_nen.hatsu_category)
		_ring_ready = true
	_time += delta
	_refused = maxf(0.0, _refused - delta * 1.1)
	var own_type := _nen.nen_type
	var ease := 1.0 - exp(-7.0 * delta)
	for i in NenType.COUNT:
		_affinity[i] = lerpf(_affinity[i], NenType.affinity(own_type, i), ease)
		_own[i] = lerpf(_own[i], 1.0 if i == own_type else 0.0, 1.0 - exp(-9.0 * delta))
	# The ring travels the short way round the hexagon.
	var target := float(_nen.hatsu_category)
	var diff := fposmod(target - _ring + 3.0, 6.0) - 3.0
	_ring = fposmod(_ring + diff * (1.0 - exp(-10.0 * delta)), 6.0)
	_known = lerpf(_known, 1.0 if _nen.type_known else 0.0, 1.0 - exp(-3.0 * delta))
	_reveal = maxf(0.0, _reveal - delta / 1.8)
	_type_flash = maxf(0.0, _type_flash - delta * 1.6)
	_select_flash = maxf(0.0, _select_flash - delta * 2.4)
	var technique := _nen.hatsu
	var has := technique != null and is_instance_valid(technique)
	var active := has and technique.is_active()
	_active = lerpf(_active, 1.0 if active else 0.0, 1.0 - exp(-(10.0 if active else 4.0) * delta))
	var power := technique.power() if has else NenType.affinity(own_type, _nen.hatsu_category)
	_power = lerpf(_power, power, ease)
	queue_redraw()


func _on_type_revealed(_nen_type: int) -> void:
	_reveal = 1.0
	_type_flash = 1.0


func _on_type_changed(nen_type: int) -> void:
	if nen_type != _last_type:
		_type_flash = 1.0
		_last_type = nen_type


func _on_hatsu_changed(_technique: HatsuTechnique) -> void:
	_select_flash = 1.0


## The key bound to `action` (follows rebinding in the settings menu).
# --- Drawing --------------------------------------------------------------------

func _draw() -> void:
	if _nen == null:
		return
	var panel := StyleBoxFlat.new()
	panel.bg_color = COLOR_PANEL
	panel.set_corner_radius_all(10)
	panel.border_color = Color(COLOR_AURA, 0.12 + 0.5 * maxf(_reveal, _type_flash * 0.6))
	panel.set_border_width_all(1)
	draw_style_box(panel, Rect2(Vector2.ZERO, PANEL_SIZE))
	draw_line(Vector2(DIVIDER_X, 14), Vector2(DIVIDER_X, PANEL_SIZE.y - 14), Color(COLOR_AURA, 0.08), 1.0)
	_draw_hexagon()
	_draw_type_block()
	_draw_hatsu_block()


func _vertex(i: float, radius: float) -> Vector2:
	var angle := i * TAU / 6.0
	return HEX_CENTRE + Vector2(sin(angle), -cos(angle)) * radius


func _draw_hexagon() -> void:
	var known := _known
	var dim := lerpf(0.35, 1.0, known)
	# Grid: rings at 40 / 60 / 80 / 100 %, spokes.
	for level: float in [0.4, 0.6, 0.8, 1.0]:
		var ring := PackedVector2Array()
		for i in 7:
			ring.append(_vertex(i, HEX_RADIUS * level))
		draw_polyline(ring, Color(COLOR_AURA, (0.05 if level < 1.0 else 0.14) * dim), 1.0, true)
	for i in 6:
		draw_line(HEX_CENTRE, _vertex(i, HEX_RADIUS), Color(COLOR_AURA, 0.05 * dim), 1.0, true)

	# Affinity shape: grows out of the centre on the reveal flourish.
	var grow := 1.0
	if _reveal > 0.0:
		grow = _ease_out_back(clampf((1.0 - _reveal) * 1.6, 0.0, 1.0))
	var shape := PackedVector2Array()
	for i in 6:
		shape.append(HEX_CENTRE + (_vertex(i, HEX_RADIUS * _affinity[i]) - HEX_CENTRE) * grow * known)
	if known > 0.02:
		var fill := 0.13 + 0.12 * _type_flash + 0.15 * _reveal
		draw_colored_polygon(shape, Color(COLOR_AURA, fill * known))
		var outline := shape.duplicate()
		outline.append(shape[0])
		draw_polyline(outline, Color(COLOR_AURA, (0.55 + 0.3 * _type_flash) * known), 1.3, true)
	if known < 0.98:
		draw_string(_kanji_font, HEX_CENTRE + Vector2(-20, 8), "?", HORIZONTAL_ALIGNMENT_CENTER, 40, 22,
			Color(COLOR_DIM, (0.35 + 0.1 * sin(_time * 2.0)) * (1.0 - known)))

	# Reveal flourish: a ring of light spreading from the own vertex.
	if _reveal > 0.0:
		var own_point := _vertex(_nen.nen_type, HEX_RADIUS)
		var k := 1.0 - _reveal
		draw_arc(own_point, 4.0 + k * 44.0, 0.0, TAU, 40, Color(Color.WHITE, 0.6 * _reveal * _reveal), 1.5, true)
		draw_arc(HEX_CENTRE, HEX_RADIUS * (0.3 + k), 0.0, TAU, 48, Color(COLOR_AURA, 0.25 * _reveal), 1.0, true)

	# Vertices and labels.
	var font := get_theme_default_font()
	for i in 6:
		var point := _vertex(i, HEX_RADIUS)
		var own: float = _own[i] * known
		var pulse := 0.5 + 0.5 * sin(_time * 3.0)
		if own > 0.01:
			draw_circle(point, 5.5 + 1.5 * pulse, Color(COLOR_AURA, 0.12 * own), true, -1.0, true)
		draw_circle(point, 1.7 + 1.5 * own, Color(COLOR_AURA.lerp(Color.WHITE, own), (0.35 + 0.65 * own) * dim), true, -1.0, true)
		_draw_label(i, point, own, known, font)

	# Selection ring, travelling between vertices along the hexagon's edge.
	if _ring_ready:
		var a := floori(_ring) % 6
		var b := (a + 1) % 6
		var ring_point := _vertex(a, HEX_RADIUS).lerp(_vertex(b, HEX_RADIUS), _ring - floorf(_ring))
		var active_pulse := _active * (0.5 + 0.5 * sin(_time * 9.0))
		var radius := 6.0 + 2.0 * _select_flash + 1.5 * active_pulse
		if _active > 0.02:
			draw_circle(ring_point, radius + 3.0, Color(COLOR_AURA, 0.14 * _active), true, -1.0, true)
		draw_arc(ring_point, radius, 0.0, TAU, 28, Color(Color.WHITE, 0.85), 1.4, true)
		if _select_flash > 0.0:
			draw_arc(ring_point, radius + 10.0 * (1.0 - _select_flash), 0.0, TAU, 28,
				Color(COLOR_AURA, 0.5 * _select_flash), 1.0, true)


## Kanji and affinity beside each vertex, placed outward from the centre.
func _draw_label(i: int, point: Vector2, own: float, known: float, font: Font) -> void:
	var kanji: String = NenType.KANJI[i]
	var percent := "%d%%" % roundi(NenType.affinity(_nen.nen_type, i) * 100.0) if known > 0.5 else "?"
	var flash := own * maxf(_type_flash, _reveal)
	var kanji_color := Color(COLOR_DIM, lerpf(0.35, 0.8, known)).lerp(Color.WHITE, own).lerp(Color.WHITE, flash)
	var percent_color := Color(COLOR_DIM, lerpf(0.3, 0.75, known)).lerp(COLOR_AURA, own)
	var width := 46.0
	var align := HORIZONTAL_ALIGNMENT_CENTER
	var kanji_at: Vector2
	var percent_at: Vector2
	match i:
		0: # Top: kanji over the percentage, both above the vertex.
			kanji_at = Vector2(point.x - width * 0.5, point.y - 14.0)
			percent_at = Vector2(point.x - width * 0.5, point.y - 5.0)
		3: # Bottom.
			kanji_at = Vector2(point.x - width * 0.5, point.y + 14.0)
			percent_at = Vector2(point.x - width * 0.5, point.y + 23.0)
		1, 2: # Right side.
			align = HORIZONTAL_ALIGNMENT_LEFT
			kanji_at = Vector2(point.x + 6.0, point.y + 3.0)
			percent_at = Vector2(point.x + 6.0, point.y + 12.0)
		_: # Left side.
			align = HORIZONTAL_ALIGNMENT_RIGHT
			kanji_at = Vector2(point.x - 6.0 - width, point.y + 3.0)
			percent_at = Vector2(point.x - 6.0 - width, point.y + 12.0)
	if own > 0.05:
		draw_string_outline(_kanji_font, kanji_at, kanji, align, width, KANJI_SIZE, 5, Color(COLOR_AURA, 0.25 * own))
	draw_string(_kanji_font, kanji_at, kanji, align, width, KANJI_SIZE, kanji_color)
	draw_string(font, percent_at, percent, align, width, PERCENT_SIZE, percent_color)


func _draw_type_block() -> void:
	var font := get_theme_default_font()
	draw_string(font, Vector2(RIGHT_X, 22), "NEN TYPE", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, COLOR_DIM)
	if _nen.type_known:
		var own := _nen.nen_type
		var flash := maxf(_type_flash, _reveal)
		var name: String = NenType.USER_NAMES[own].to_upper()
		var at := Vector2(RIGHT_X, 41)
		if flash > 0.01:
			draw_string_outline(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, Color(COLOR_AURA, 0.3 * flash))
		draw_string(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(COLOR_TEXT.lerp(Color.WHITE, flash), _known))
		draw_string(_kanji_font, Vector2(RIGHT_X, 58), NenType.KANJI[own], HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Color(COLOR_AURA.lerp(Color.WHITE, flash), 0.85 * _known))
		var kanji_w := _kanji_font.get_string_size(NenType.KANJI[own], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, Vector2(RIGHT_X + kanji_w + 6, 57), "own type", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, Color(COLOR_DIM, _known))
	else:
		draw_string(font, Vector2(RIGHT_X, 41), "Unknown", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(COLOR_DIM, 0.9))
		draw_string(font, Vector2(RIGHT_X, 57), "Find the glass of water", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL,
			Color(COLOR_AURA, 0.55 + 0.25 * sin(_time * 2.2)))
	draw_line(Vector2(RIGHT_X, 66), Vector2(PANEL_SIZE.x - 14, 66), Color(COLOR_AURA, 0.06), 1.0)


func _draw_hatsu_block() -> void:
	var font := get_theme_default_font()
	var category := _nen.hatsu_category
	var technique := _nen.hatsu
	var has := technique != null and is_instance_valid(technique)
	var learned := _nen.knows(NenProgress.Technique.HATSU)
	# Header with the power (the affinity for this category) on the right.
	var header: String = "HATSU · " + (NenType.CATEGORY_NAMES[category] as String).to_upper()
	draw_string(font, Vector2(RIGHT_X, 82), _fit(font, header, UiStyle.SIZE_LABEL, RIGHT_W), HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiStyle.SIZE_LABEL, COLOR_DIM.lerp(COLOR_AURA, _select_flash))

	var name := _fit(font, technique.display_name() if has and learned else "Sealed", 15, RIGHT_W)
	var slide := _select_flash * 6.0
	var name_color := (COLOR_TEXT if has else COLOR_DIM).lerp(Color.WHITE, _active)
	var at := Vector2(RIGHT_X + slide, 100)
	if _active > 0.02:
		draw_string_outline(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 7,
			Color(COLOR_AURA, 0.32 * _active * (0.75 + 0.25 * sin(_time * 8.0))))
	draw_string(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(name_color, 1.0 - _select_flash * 0.5))
	if not learned:
		var seal := Rect2(RIGHT_X + font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 8.0, 87.0, 15.0, 15.0)
		draw_rect(seal, Color(COLOR_SEAL.lerp(Color(1, 0.5, 0.4), _refused), 0.8))
		draw_string(_kanji_font, Vector2(seal.position.x, seal.position.y + 12.0), "封", HORIZONTAL_ALIGNMENT_CENTER, 15, 12,
			Color(1, 0.93, 0.88))

	# Power bar: thin, under the name, with the affinity beside it. Sealed,
	# the number means nothing yet, so the room goes to the status instead.
	if learned:
		_draw_power_bar(font)

	# Status: up to two lines, wrapped at its " · " parts before it is cut.
	var status_text: String = technique.status_text() if has else "No technique here yet"
	if not learned:
		status_text = "Not learned yet  ·  it comes after Ren"
	var status_color := COLOR_DIM.lerp(COLOR_AURA, _active)
	if _refused > 0.0:
		status_color = status_color.lerp(COLOR_SEAL, minf(_refused * 1.5, 1.0))
	var lines := UiStyle.wrap(font, status_text, UiStyle.SIZE_SMALL, RIGHT_W, 2)
	var top := 125.0 if learned else 120.0
	for i in lines.size():
		draw_string(font, Vector2(RIGHT_X + sin(_refused * 30.0) * 2.0 * _refused, top + i * 15), lines[i],
			HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, status_color)


func _draw_power_bar(font: Font) -> void:
	var bar := Rect2(RIGHT_X, 107, RIGHT_W - 38.0, 3)
	draw_string(font, Vector2(RIGHT_X, 112), "%d%%" % roundi(_power * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, RIGHT_W,
		UiStyle.SIZE_LABEL, COLOR_TEXT if _power > 0.0 else Color(COLOR_DIM, 0.6))
	var track := StyleBoxFlat.new()
	track.bg_color = COLOR_TRACK
	track.set_corner_radius_all(2)
	draw_style_box(track, bar)
	if _power > 0.005:
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(COLOR_AURA.lerp(Color.WHITE, _active), 0.5 + 0.5 * maxf(_active, 0.4))
		fill.set_corner_radius_all(2)
		draw_style_box(fill, Rect2(bar.position, Vector2(bar.size.x * _power, bar.size.y)))


## `text` shortened with an ellipsis to fit `width` at `font_size`.
static func _fit(font: Font, text: String, font_size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
		return text
	var cut := text
	while cut.length() > 1 and font.get_string_size(cut + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		cut = cut.substr(0, cut.length() - 1)
	return cut.strip_edges() + "…"


static func _ease_out_back(x: float) -> float:
	var c := 1.7
	return 1.0 + (c + 1.0) * pow(x - 1.0, 3.0) + c * pow(x - 1.0, 2.0)
