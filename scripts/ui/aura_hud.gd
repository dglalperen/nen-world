class_name AuraHud
extends Control
## Aura readout, drawn by hand: the current principle with its kanji, the
## reserve bar with a trailing "recent loss" segment, and a segmented output
## meter with a marker at Ten. Everything eases toward its value so changes
## read as motion rather than jumps.
##
## Progression: an unawakened body (DORMANT) shows only a sleeping kanji and
## faded bars: the aura is there but can't be felt. The key hints list only
## what has been learned, and trying Ten, Zetsu or Ren before learning it
## flashes a short "not learned" line.

const KANJI := {
	AuraState.Mode.LEAK: "漏",
	AuraState.Mode.TEN: "纏",
	AuraState.Mode.ZETSU: "絶",
	AuraState.Mode.REN: "練",
	AuraState.Mode.DORMANT: "眠",
}
const T := NenProgress.Technique
const COLOR_SEAL := Color(0.86, 0.25, 0.2)
const SEGMENTS := 20
const PANEL_SIZE := Vector2(430, 150)

const COLOR_PANEL := Color(0.05, 0.06, 0.09, 0.72)
const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const COLOR_LOSS := Color(1.0, 0.55, 0.35)
const COLOR_EXHAUSTED := Color(1.0, 0.42, 0.38)
const COLOR_TRACK := Color(1, 1, 1, 0.08)

var _nen: NenController
var _reserve := 1.0
var _trail := 1.0
var _trail_hold := 0.0
var _output := 0.0
var _mode_flash := 0.0
var _last_mode := AuraState.Mode.TEN
var _time := 0.0
var _kanji_font := SystemFont.new()
var _refused := 0.0
var _refused_name := ""
## 0..1 eased: how dormant the readout looks.
var _dormant := 0.0
var _hints := ""
var _hint_timer := 0.0


func _ready() -> void:
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The default UI font has no CJK glyphs; use the OS's Japanese font.
	# Distance-field rendering keeps glyphs sharp when the panels are scaled up.
	_kanji_font.multichannel_signed_distance_field = true
	_kanji_font.font_names = PackedStringArray(["Hiragino Mincho ProN", "Hiragino Sans", "Yu Mincho",
		"Noto Serif CJK JP", "Noto Sans CJK JP", "MS Mincho"])


func _process(delta: float) -> void:
	if _nen == null:
		var player := get_tree().get_first_node_in_group("player") as Player
		if player == null:
			return
		_nen = player.nen
		_nen.technique_refused.connect(_on_refused)
		_dormant = 1.0 if _nen.aura.mode == AuraState.Mode.DORMANT else 0.0
	var aura := _nen.aura
	_refused = maxf(0.0, _refused - delta * 1.1)
	_dormant = lerpf(_dormant, 1.0 if aura.mode == AuraState.Mode.DORMANT else 0.0, 1.0 - exp(-3.0 * delta))
	_hint_timer -= delta
	if _hint_timer <= 0.0:
		_hint_timer = 0.5
		_hints = _hint_line()
	_time += delta
	_reserve = lerpf(_reserve, aura.reserve_ratio, 1.0 - exp(-12.0 * delta))
	# The loss trail waits a moment, then catches up: you see what you just spent.
	if aura.reserve_ratio < _trail - 0.001:
		_trail_hold -= delta
		if _trail_hold <= 0.0:
			_trail = lerpf(_trail, aura.reserve_ratio, 1.0 - exp(-2.5 * delta))
	else:
		_trail = aura.reserve_ratio
		_trail_hold = 0.5
	_output = lerpf(_output, aura.intensity / aura.stats.ren_ceiling, 1.0 - exp(-10.0 * delta))
	if aura.mode != _last_mode:
		_last_mode = aura.mode
		_mode_flash = 1.0
	_mode_flash = maxf(0.0, _mode_flash - delta * 2.5)
	queue_redraw()


func _draw() -> void:
	if _nen == null:
		return
	var aura := _nen.aura
	var font := get_theme_default_font()
	var panel := StyleBoxFlat.new()
	panel.bg_color = COLOR_PANEL
	panel.set_corner_radius_all(10)
	panel.border_color = Color(COLOR_AURA, 0.12 + 0.5 * _mode_flash)
	panel.set_border_width_all(1)
	draw_style_box(panel, Rect2(Vector2.ZERO, PANEL_SIZE))

	# Principle: kanji + name + status.
	var accent := COLOR_EXHAUSTED if aura.is_exhausted else COLOR_AURA
	var kanji_color := accent.lerp(Color.WHITE, _mode_flash)
	if _dormant > 0.001:
		kanji_color = Color(kanji_color, lerpf(1.0, 0.45 + 0.1 * sin(_time * 1.3), _dormant))
	draw_string(_kanji_font, Vector2(16, 62), KANJI[aura.mode], HORIZONTAL_ALIGNMENT_LEFT, -1, 46, kanji_color)
	draw_string(font, Vector2(78, 36), AuraState.MODE_NAMES[aura.mode].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, COLOR_TEXT)
	var status_color := accent if aura.is_exhausted else COLOR_DIM
	if _refused > 0.0:
		status_color = COLOR_DIM.lerp(COLOR_SEAL, minf(_refused * 1.5, 1.0))
	draw_string(font, Vector2(78 + sin(_refused * 30.0) * 2.0 * _refused, 58), _status_line(aura), HORIZONTAL_ALIGNMENT_LEFT, 330, 13, status_color)

	# Reserve.
	var bar := Rect2(18, 82, PANEL_SIZE.x - 36, 10)
	_draw_bar_track(bar)
	if _trail > _reserve:
		_draw_bar_fill(bar, _reserve, _trail, COLOR_LOSS)
	# Dormant: the aura is there, but it can't be felt yet.
	_draw_bar_fill(bar, 0.0, _reserve, Color(accent, 1.0 - 0.8 * _dormant) if _dormant > 0.001 else accent)
	var reserve_text := "%d / %d AP" % [roundi(aura.reserve), roundi(aura.stats.reserve_max)]
	draw_string(font, Vector2(18, 78), "AURA", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_DIM)
	draw_string(font, Vector2(bar.position.x, 78), reserve_text, HORIZONTAL_ALIGNMENT_RIGHT, bar.size.x, 11, COLOR_DIM)

	# Output meter.
	var meter_y := 116.0
	draw_string(font, Vector2(18, meter_y - 4), "OUTPUT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_DIM)
	var flow := "%+.1f AP/s" % aura.net_flow
	draw_string(font, Vector2(18, meter_y - 4), flow, HORIZONTAL_ALIGNMENT_RIGHT, PANEL_SIZE.x - 36, 11,
		COLOR_LOSS if aura.net_flow < -0.05 else COLOR_DIM)
	var gap := 3.0
	var seg_w := (PANEL_SIZE.x - 36 - gap * (SEGMENTS - 1)) / SEGMENTS
	var lit := _output * SEGMENTS
	var pulse := 0.5 + 0.5 * sin(_time * 14.0)
	for i in SEGMENTS:
		var rect := Rect2(18 + i * (seg_w + gap), meter_y, seg_w, 12)
		var fill := clampf(lit - i, 0.0, 1.0)
		draw_rect(rect, COLOR_TRACK)
		if fill > 0.0:
			var hot := float(i) / SEGMENTS > 1.0 / aura.stats.ren_ceiling
			var color := COLOR_AURA
			if hot:
				color = COLOR_AURA.lerp(Color.WHITE, 0.4 + 0.4 * pulse)
			draw_rect(Rect2(rect.position, Vector2(rect.size.x * fill, rect.size.y)), Color(color, 0.35 + 0.65 * fill))
	# Ten marker.
	var ten_x := 18 + (PANEL_SIZE.x - 36) / aura.stats.ren_ceiling
	draw_line(Vector2(ten_x, meter_y - 3), Vector2(ten_x, meter_y + 15), Color(COLOR_TEXT, 0.6), 1.0)

	draw_string(font, Vector2(18, PANEL_SIZE.y - 8), _hints, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(COLOR_DIM, 0.7))


func _on_refused(technique: int) -> void:
	if technique in [T.TEN, T.ZETSU, T.REN]:
		_refused = 1.0
		_refused_name = "%s %s" % [NenProgress.TECHNIQUE_KANJI[technique], NenProgress.TECHNIQUE_NAMES[technique]]


## Key hints for what this user has learned.
func _hint_line() -> String:
	var parts: Array[String] = []
	if _nen.knows(T.REN): parts.append("%s hold Ren" % Settings.hint(&"ren"))
	if _nen.knows(T.ZETSU): parts.append("%s Zetsu" % Settings.hint(&"zetsu"))
	if _nen.knows(T.TEN): parts.append("%s release Ten" % Settings.hint(&"ten_toggle"))
	if _nen.knows(T.GYO): parts.append("%s Gyo" % Settings.hint(&"gyo"))
	if _nen.knows(T.EN): parts.append("hold %s En" % Settings.hint(&"en"))
	if _nen.knows(T.KO): parts.append("hold %s Ko" % Settings.hint(&"ko"))
	if parts.is_empty():
		var journal := Settings.hint(&"journal", "Tab")
		return "%s journal" % journal if _nen.progress.awakened else "No Nen yet  ·  %s journal" % journal
	return "  ·  ".join(parts)


func _status_line(aura: AuraState) -> String:
	if _refused > 0.0:
		return "%s — not learned yet" % _refused_name
	if aura.is_exhausted:
		return "Exhausted — nodes forced shut  %.1fs" % aura.exhaustion_left
	if _nen.ken_active:
		return "Ken · held steady · %d s left" % ceili(aura.ken_left) + (" · In" if _nen.in_active else "")
	if _nen.in_active and aura.mode == AuraState.Mode.TEN:
		return "Aura held, hidden with In · %d%%" % roundi(_nen.in_strength * 100.0)
	match aura.mode:
		AuraState.Mode.TEN: return "Aura held around the body"
		AuraState.Mode.ZETSU: return "Nodes closed · hidden · recovering fast"
		AuraState.Mode.REN: return "Pushing aura out · %d%% power" % roundi(aura.ren_power * 100.0)
		AuraState.Mode.LEAK:
			if not _nen.knows(T.TEN):
				return "Nodes open, aura pouring out · find Ten"
			return "Nodes open, aura drifting away"
		AuraState.Mode.DORMANT: return "Nodes closed · the aura seeps away, unfelt"
	return ""


func _draw_bar_track(rect: Rect2) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = COLOR_TRACK
	track.set_corner_radius_all(int(rect.size.y / 2))
	draw_style_box(track, rect)


func _draw_bar_fill(rect: Rect2, from: float, to: float, color: Color) -> void:
	if to - from <= 0.001:
		return
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(int(rect.size.y / 2))
	draw_style_box(fill, Rect2(rect.position.x + rect.size.x * from, rect.position.y, rect.size.x * (to - from), rect.size.y))
