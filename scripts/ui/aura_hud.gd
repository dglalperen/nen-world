class_name AuraHud
extends Control
## Aura readout, drawn by hand: the current principle with its kanji, the
## reserve bar with a trailing "recent loss" segment, and a segmented output
## meter with a marker at Ten. Everything eases toward its value so changes
## read as motion rather than jumps.
##
## Progression: an unawakened body (DORMANT) shows only a sleeping kanji and
## faded bars: the aura is there but can't be felt. Trying Ten, Zetsu or Ren
## before learning it flashes a short "not learned" line. The keys live in
## the control hints at the top of the screen; while a story hides those, a
## short row of the learned Nen keys rides just above this panel instead.
##
## Ren reads as what it does: while it is held the status line is the live
## effect, computed from the densities (NenController.ren_effect): how much
## harder strikes land, how much tougher the body is, what it costs a
## second, and when it starts to tire. A Ren flare flashes the panel and
## shows "FLARE"; inside its cooldown the line says when the next one is ready.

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
const PANEL_SIZE := Vector2(380, 150)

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
## Learned Nen keys shown above the panel while the top hints are hidden.
var _keys: Array = []
var _keys_alpha := 0.0
var _keys_timer := 0.0
## 1 on a Ren flare, easing to 0 (panel flash and "FLARE" in the title).
var _flare := 0.0
var _ren_line := ""
var _ren_line_timer := 0.0


func _ready() -> void:
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiStyle.arrange_panels.call_deferred(get_parent())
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
		_nen.ren_flare.connect(func(_s: float, _n: int) -> void: _flare = 1.0)
		_dormant = 1.0 if _nen.aura.mode == AuraState.Mode.DORMANT else 0.0
	var aura := _nen.aura
	_refused = maxf(0.0, _refused - delta * 1.1)
	_dormant = lerpf(_dormant, 1.0 if aura.mode == AuraState.Mode.DORMANT else 0.0, 1.0 - exp(-3.0 * delta))
	_time += delta
	_keys_timer -= delta
	if _keys_timer <= 0.0:
		_keys_timer = 0.5
		_keys = _key_row()
	_keys_alpha = move_toward(_keys_alpha, 1.0 if not _keys.is_empty() else 0.0, delta / UiStyle.FADE_TIME)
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
	_flare = maxf(0.0, _flare - delta * 1.2)
	# The Ren readout changes every frame; refresh its text a few times a
	# second so it reads, not flickers.
	_ren_line_timer -= delta
	if _ren_line_timer <= 0.0:
		_ren_line_timer = 0.2
		_ren_line = ren_line(_nen.ren_effect())
	queue_redraw()


func _draw() -> void:
	if _nen == null:
		return
	var aura := _nen.aura
	var font := get_theme_default_font()
	var panel := StyleBoxFlat.new()
	panel.bg_color = COLOR_PANEL
	panel.set_corner_radius_all(10)
	panel.border_color = Color(COLOR_AURA, 0.12 + 0.5 * maxf(_mode_flash, _flare))
	panel.set_border_width_all(1)
	draw_style_box(panel, Rect2(Vector2.ZERO, PANEL_SIZE))

	# Principle: kanji + name + status.
	var accent := COLOR_EXHAUSTED if aura.is_exhausted else COLOR_AURA
	var kanji_color := accent.lerp(Color.WHITE, _mode_flash)
	if _dormant > 0.001:
		kanji_color = Color(kanji_color, lerpf(1.0, 0.45 + 0.1 * sin(_time * 1.3), _dormant))
	draw_string(_kanji_font, Vector2(16, 66), KANJI[aura.mode], HORIZONTAL_ALIGNMENT_LEFT, -1, 48, kanji_color)
	var title: String = AuraState.MODE_NAMES[aura.mode].to_upper()
	draw_string(font, Vector2(80, 38), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, COLOR_TEXT)
	if _flare > 0.01:
		var x := 80.0 + font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 10.0
		draw_string(font, Vector2(x, 38), "FLARE", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL,
			Color(Color.WHITE, minf(1.0, _flare * 1.5)))
	var status_color := accent if aura.is_exhausted else COLOR_DIM
	if _refused > 0.0:
		status_color = COLOR_DIM.lerp(COLOR_SEAL, minf(_refused * 1.5, 1.0))
	var line := _status_line(aura)
	var status_size := UiStyle.SIZE_BODY
	var room := PANEL_SIZE.x - 96.0
	if font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, status_size).x > room:
		status_size = maxi(UiStyle.SIZE_SMALL, UiStyle.MIN_SIZE) # The Ren readout: smaller rather than cut.
	if aura.mode == AuraState.Mode.REN and not _nen.ken_active and _refused <= 0.0:
		status_color = COLOR_TEXT # What Ren does, in plain sight.
	var status := UiStyle.fit(font, line, status_size, room)
	draw_string(font, Vector2(80 + sin(_refused * 30.0) * 2.0 * _refused, 60), status, HORIZONTAL_ALIGNMENT_LEFT, -1,
		status_size, status_color)

	# Reserve.
	var bar := Rect2(18, 94, PANEL_SIZE.x - 36, 10)
	_draw_bar_track(bar)
	if _trail > _reserve:
		_draw_bar_fill(bar, _reserve, _trail, COLOR_LOSS)
	# Dormant: the aura is there, but it can't be felt yet.
	_draw_bar_fill(bar, 0.0, _reserve, Color(accent, 1.0 - 0.8 * _dormant) if _dormant > 0.001 else accent)
	var reserve_text := "%d / %d AP" % [roundi(aura.reserve), roundi(aura.stats.reserve_max)]
	draw_string(font, Vector2(18, 89), "AURA", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, COLOR_DIM)
	draw_string(font, Vector2(bar.position.x, 89), reserve_text, HORIZONTAL_ALIGNMENT_RIGHT, bar.size.x, UiStyle.SIZE_SMALL, COLOR_TEXT)

	# Output meter.
	var meter_y := 128.0
	draw_string(font, Vector2(18, meter_y - 5), "OUTPUT", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, COLOR_DIM)
	var flow := "%+.1f AP/s" % aura.net_flow
	draw_string(font, Vector2(18, meter_y - 5), flow, HORIZONTAL_ALIGNMENT_RIGHT, PANEL_SIZE.x - 36, UiStyle.SIZE_SMALL,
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
	_draw_keys(font)


## While a story hides the control hints, the learned Nen keys (only those)
## so an apprentice is never left without them. Empty otherwise.
func _key_row() -> Array:
	var hints := get_tree().current_scene.get_node_or_null(^"HUD/Controls") as CanvasItem if get_tree().current_scene else null
	if hints == null or (hints.visible and Settings.show_control_hints) or not Settings.show_control_hints:
		return []
	if _nen.progress.sandbox:
		return []
	var row: Array = []
	for entry: Array in [[T.REN, &"ren", "Ren"], [T.ZETSU, &"zetsu", "Zetsu"], [T.TEN, &"ten_toggle", "Ten"],
			[T.GYO, &"gyo", "Gyo"], [T.EN, &"en", "En"], [T.KO, &"ko", "Ko"], [T.KEN, &"ken", "Ken"], [T.IN, &"in", "In"],
			[T.SHU, &"shu", "Shu"], [T.HATSU, &"hatsu", "Hatsu"]]:
		if _nen.knows(entry[0]):
			row.append([Settings.hint(entry[1]), entry[2]])
	if not row.is_empty():
		row.append([Settings.hint(&"journal"), "journal"])
	return row


func _draw_keys(font: Font) -> void:
	if _keys_alpha <= 0.01 or _keys.is_empty():
		return
	# Up to two rows over the panel, the first row nearest it.
	var cap := UiStyle.SIZE_LABEL
	var rows: Array = [[]]
	var x := 0.0
	for entry: Array in _keys:
		var w := UiStyle.key_cap_width(font, entry[0], cap) + 4.0 + font.get_string_size(entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, cap).x + 12.0
		if x + w > PANEL_SIZE.x and not rows.back().is_empty():
			if rows.size() == 2:
				break
			rows.append([])
			x = 0.0
		rows.back().append(entry)
		x += w
	for r in rows.size():
		x = 4.0
		var y := -9.0 - 21.0 * r
		for entry: Array in rows[r]:
			x += UiStyle.draw_key_cap(self, font, Vector2(x, y), entry[0], cap, 0.85 * _keys_alpha) + 4.0
			draw_string_outline(font, Vector2(x, y), entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, cap, 3, Color(0, 0, 0, 0.4 * _keys_alpha))
			draw_string(font, Vector2(x, y), entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, cap, Color(COLOR_TEXT, 0.85 * _keys_alpha))
			x += font.get_string_size(entry[1], HORIZONTAL_ALIGNMENT_LEFT, -1, cap).x + 12.0


func _on_refused(technique: int) -> void:
	if technique in [T.TEN, T.ZETSU, T.REN]:
		_refused = 1.0
		_refused_name = "%s %s" % [NenProgress.TECHNIQUE_KANJI[technique], NenProgress.TECHNIQUE_NAMES[technique]]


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
		AuraState.Mode.REN: return _ren_line if _ren_line != "" else "Pushing aura out · %d%% power" % roundi(aura.ren_power * 100.0)
		AuraState.Mode.LEAK:
			if not _nen.knows(T.TEN):
				return "Nodes open, aura pouring out · find Ten"
			return "Nodes open, aura drifting away"
		AuraState.Mode.DORMANT: return "Nodes closed · the aura seeps away, unfelt"
	return ""


## The live Ren readout (see the header), from NenController.ren_effect():
## "strikes ×1.7 · body ×1.6 · −5 AP/s", "· tiring" once it sags, the
## flare's cooldown while it rests. Empty when Ren isn't held.
static func ren_line(effect: Dictionary) -> String:
	if not effect.get("on", false):
		return ""
	var line := "strikes ×%.1f · body ×%.1f · −%d AP/s" % [float(effect.strikes), float(effect.body),
		maxi(roundi(float(effect.ap)), 0)]
	if float(effect.get("fatigue", 0.0)) > 0.3:
		line += " · tiring"
	elif float(effect.get("flare_in", 0.0)) > 0.0:
		line += " · flare %ds" % ceili(float(effect.flare_in))
	return line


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
