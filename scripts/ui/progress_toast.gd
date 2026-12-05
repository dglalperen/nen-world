class_name ProgressToast
extends Control
## Small, unobtrusive notes of growth in the top-right corner: a slip of
## washi slides in with the quality's kanji stamped in red, its name, a short
## ink bar that fills to the new level, and slides out again. A quality that
## grows again while its slip is up updates the same slip (no stacking spam);
## at most a few slips show at once. Also used for proficiency milestones
## and Hatsu move mastery (those pass `ticks`: the milestones, marked along
## the bar, red once reached). The stamp's kanji uses UiStyle's CJK font.

const SLIP_SIZE := Vector2(270, 50)
const GAP := 8.0
const MAX_SLIPS := 3
const SHOW_TIME := 2.8
const SLIDE_TIME := 0.35
const INK := Color(0.08, 0.07, 0.08)
const SEAL_RED := Color(0.72, 0.13, 0.1)
const PAPER := Color(0.94, 0.915, 0.855)

## Active slips: {key, kanji, title, detail, level, shown_level, age, flash, ticks}.
var _slips: Array[Dictionary] = []
var _kanji_font: Font = UiStyle.kanji_font()
var _serif := SystemFont.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_serif.font_names = PackedStringArray(["Baskerville", "Palatino", "Georgia", "Times New Roman"])
	_serif.multichannel_signed_distance_field = true


## Shows (or refreshes) the slip for `key`. `level` 0..1 fills its bar;
## `ticks` (0..1 each) are marks along it. A refresh takes the new words
## too, so the last caller for a key decides what the slip says.
func notify(key: String, kanji: String, title: String, detail: String, level: float, ticks: Array = []) -> void:
	for slip in _slips:
		if slip.key == key:
			slip.kanji = kanji
			slip.title = title
			slip.level = level
			slip.detail = detail
			if not ticks.is_empty():
				slip.ticks = ticks
			slip.age = minf(slip.age, SLIDE_TIME)
			slip.flash = 1.0
			return
	if _slips.size() >= MAX_SLIPS:
		_slips.pop_front()
	_slips.append({
		"key": key, "kanji": kanji, "title": title, "detail": detail,
		"level": level, "shown_level": maxf(level - 0.03, 0.0), "age": 0.0, "flash": 1.0, "ticks": ticks,
	})


## The slip for `key` (a copy; empty if none is up).
func find_slip(key: String) -> Dictionary:
	for s in _slips:
		if s.key == key:
			return s.duplicate()
	return {}


func active_count() -> int:
	return _slips.size()


func _process(delta: float) -> void:
	for i in range(_slips.size() - 1, -1, -1):
		var slip: Dictionary = _slips[i]
		slip.age += delta
		slip.flash = maxf(0.0, slip.flash - delta * 1.8)
		slip.shown_level = lerpf(slip.shown_level, slip.level, 1.0 - exp(-4.0 * delta))
		if slip.age > SHOW_TIME + SLIDE_TIME:
			_slips.remove_at(i)
	queue_redraw()


func _draw() -> void:
	var right := get_viewport_rect().size.x - 24.0
	var y := 64.0
	# Under the multiplayer roster when it's up (same corner).
	var net_hud := get_node_or_null(^"/root/Net/NetHud")
	if net_hud and net_hud.has_method(&"list_bottom"):
		y = maxf(y, float(net_hud.call(&"list_bottom")) + 10.0)
	for slip in _slips:
		var age: float = slip.age
		var slide_in := _ease_out(clampf(age / SLIDE_TIME, 0.0, 1.0))
		var slide_out := clampf((age - SHOW_TIME) / SLIDE_TIME, 0.0, 1.0)
		var alpha := slide_in * (1.0 - slide_out)
		var x := right - SLIP_SIZE.x + (1.0 - slide_in) * 40.0 + _ease_in(slide_out) * 60.0
		_draw_slip(Rect2(Vector2(x, y), SLIP_SIZE), slip, alpha)
		y += (SLIP_SIZE.y + GAP) * minf(1.0, alpha * 1.5 + 0.2)


func _draw_slip(rect: Rect2, slip: Dictionary, alpha: float) -> void:
	if alpha <= 0.0:
		return
	var flash: float = slip.flash
	# Paper slip with a soft shadow and a slightly torn left edge.
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(PAPER, 0.93 * alpha)
	shadow.shadow_color = Color(0, 0, 0, 0.3 * alpha)
	shadow.shadow_size = 8
	shadow.shadow_offset = Vector2(0, 3)
	shadow.set_corner_radius_all(2)
	draw_style_box(shadow, rect)
	var torn := PackedVector2Array()
	for i in 9:
		var k := float(i) / 8.0
		torn.append(Vector2(rect.position.x + sin(k * 17.0 + rect.position.y) * 1.6 - 1.0, rect.position.y + rect.size.y * k))
	torn.append(Vector2(rect.position.x - 4.0, rect.end.y))
	torn.append(Vector2(rect.position.x - 4.0, rect.position.y))
	draw_colored_polygon(torn, Color(PAPER, 0.93 * alpha))

	# Red stamp with the kanji.
	var stamp := Rect2(rect.position + Vector2(9, 8), Vector2(34, 34))
	var seal := StyleBoxFlat.new()
	seal.bg_color = Color(SEAL_RED.lerp(Color(0.9, 0.2, 0.12), flash), 0.9 * alpha)
	seal.set_corner_radius_all(3)
	draw_style_box(seal, stamp)
	draw_string(_kanji_font, Vector2(stamp.position.x, stamp.position.y + 26), slip.kanji, HORIZONTAL_ALIGNMENT_CENTER,
		stamp.size.x, 22, Color(0.99, 0.94, 0.88, alpha))

	var text_x := rect.position.x + 54.0
	draw_string(_serif, Vector2(text_x, rect.position.y + 21), slip.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(INK, alpha))
	draw_string(_serif, Vector2(text_x, rect.position.y + 21), slip.detail, HORIZONTAL_ALIGNMENT_RIGHT,
		rect.end.x - text_x - 12.0, 14, Color(0.45, 0.15, 0.1, alpha))
	# Ink bar: a thin brushed line filling to the level, a bright edge on growth.
	var bar := Rect2(text_x, rect.position.y + 32, rect.end.x - text_x - 14.0, 5)
	draw_rect(bar, Color(INK, 0.1 * alpha))
	var fill: float = clampf(slip.shown_level, 0.0, 1.0)
	if fill > 0.0:
		var filled := Rect2(bar.position, Vector2(bar.size.x * fill, bar.size.y))
		draw_rect(filled, Color(INK, 0.82 * alpha))
		# Ragged dry end of the stroke.
		for i in 4:
			var stripe := bar.position.y + 0.6 + i * 1.2
			var tail := 3.0 + 5.0 * absf(sin(i * 2.3 + fill * 9.0))
			draw_line(Vector2(filled.end.x, stripe), Vector2(filled.end.x + tail, stripe), Color(INK, 0.4 * alpha), 0.9)
		if flash > 0.0:
			draw_circle(Vector2(filled.end.x, bar.get_center().y), 4.0 + 6.0 * (1.0 - flash), Color(SEAL_RED, 0.5 * flash * alpha), false, 1.2, true)
	# Milestone ticks (a move's mastery): fine strokes across the bar, the
	# ones already reached stamped red, as the journal marks them.
	for u: float in slip.get("ticks", []):
		var tx := bar.position.x + bar.size.x * clampf(u, 0.0, 1.0)
		var reached := fill >= u - 0.002
		draw_line(Vector2(tx, bar.position.y - 2.0), Vector2(tx, bar.end.y + 2.0),
			Color(SEAL_RED if reached else INK, (0.85 if reached else 0.3) * alpha), 1.2, true)


static func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


static func _ease_in(x: float) -> float:
	return x * x
