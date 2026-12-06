class_name SlipFace
extends RefCounted
## How a slip looks in the HUD and the case: the same small washi fuda as in
## the world, drawn flat. Kanji brushed top to bottom in ink, a vermilion
## inner border, a soft glow behind it in its rarity's colour, a small red
## stamp for workings. An empty pocket is a faint outline; a register slip
## not yet held is the paper's sealed back (a red 封 on grey paper).

const PAPER := Color(0.94, 0.915, 0.855)
const PAPER_BACK := Color(0.42, 0.42, 0.44)
const INK := Color(0.08, 0.07, 0.08)
const SEAL_RED := Color(0.72, 0.13, 0.1)

static var _serif: SystemFont


## A serif for slip names and card text (matches the journal and toasts).
static func serif() -> SystemFont:
	if _serif == null:
		_serif = SystemFont.new()
		_serif.font_names = PackedStringArray(["Baskerville", "Palatino", "Georgia", "Times New Roman"])
		_serif.multichannel_signed_distance_field = true
	return _serif


## Draws the face of slip `e` (a SlipCatalog entry) in `rect`. `lit` adds
## the focus ring; `glow` 0..1 scales the rarity halo.
static func draw(item: CanvasItem, rect: Rect2, e: Dictionary, alpha := 1.0, lit := false, glow := 1.0) -> void:
	if alpha <= 0.0:
		return
	var rarity := int(e.get("rarity", 0))
	var halo := SlipFx.rarity_color(rarity)
	if glow > 0.0:
		var c := rect.get_center()
		var r := rect.size.length() * (0.55 + 0.08 * rarity)
		for i in 4:
			var k := float(i) / 4.0
			item.draw_circle(c, r * (1.0 - k * 0.5), Color(halo, 0.05 * alpha * glow * (0.6 + 0.3 * rarity)))
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(PAPER, 0.96 * alpha)
	paper.set_corner_radius_all(2)
	paper.shadow_color = Color(0, 0, 0, 0.35 * alpha)
	paper.shadow_size = 4
	paper.shadow_offset = Vector2(0, 2)
	item.draw_style_box(paper, rect)
	var inset := rect.grow(-maxf(2.0, rect.size.x * 0.08))
	item.draw_rect(inset, Color(SEAL_RED, 0.75 * alpha), false, maxf(1.0, rect.size.x * 0.025))
	var kanji := str(e.get("kanji", "札"))
	var font := UiStyle.kanji_font()
	var chars := kanji.length()
	var size := int(clampf(rect.size.x * (0.62 if chars == 1 else 0.5), 8.0, 96.0))
	var total_h := size * chars * 1.02
	var y := rect.position.y + (rect.size.y - total_h) * 0.45 + size * 0.86
	for i in chars:
		item.draw_string(font, Vector2(rect.position.x, y + i * size * 1.02), kanji[i], HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x, size, Color(INK, alpha))
	if int(e.get("kind", 0)) == SlipCatalog.Kind.WORKING:
		var stamp := Rect2(rect.end - Vector2(rect.size.x * 0.32, rect.size.x * 0.32) - Vector2(3, 3), Vector2.ONE * rect.size.x * 0.24)
		item.draw_rect(stamp, Color(SEAL_RED, 0.85 * alpha))
	if lit:
		var ring := StyleBoxFlat.new()
		ring.bg_color = Color(0, 0, 0, 0)
		ring.border_color = Color(UiStyle.COLOR_FOCUS, alpha)
		ring.set_border_width_all(2)
		ring.set_corner_radius_all(4)
		item.draw_style_box(ring, rect.grow(4))


## A register slip not held yet: the sealed grey back.
static func draw_back(item: CanvasItem, rect: Rect2, alpha := 1.0, lit := false) -> void:
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(PAPER_BACK, 0.55 * alpha)
	paper.set_corner_radius_all(2)
	paper.border_color = Color(1, 1, 1, 0.12 * alpha)
	paper.set_border_width_all(1)
	item.draw_style_box(paper, rect)
	var size := int(clampf(rect.size.x * 0.5, 8.0, 64.0))
	item.draw_string(UiStyle.kanji_font(), Vector2(rect.position.x, rect.get_center().y + size * 0.35), "封",
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, Color(SEAL_RED, 0.55 * alpha))
	if lit:
		item.draw_rect(rect.grow(4), Color(UiStyle.COLOR_FOCUS, alpha), false, 2.0)


## An empty pocket: a faint dashed outline.
static func draw_empty(item: CanvasItem, rect: Rect2, alpha := 1.0, lit := false) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.03 * alpha)
	box.border_color = Color(UiStyle.COLOR_AURA, (0.6 if lit else 0.12) * alpha)
	box.set_border_width_all(2 if lit else 1)
	box.set_corner_radius_all(3)
	item.draw_style_box(box, rect)


## A loose slip's remaining life as a thin bar under `rect`: white, then
## warning colour under 30 s, pulsing under 10 s.
static func draw_timer(item: CanvasItem, rect: Rect2, left: float, alpha := 1.0) -> void:
	var k := clampf(left / IslandRules.LOOSE_LIFE, 0.0, 1.0)
	var bar := Rect2(rect.position.x, rect.end.y + 4.0, rect.size.x, 3.0)
	item.draw_rect(bar, Color(UiStyle.COLOR_TRACK, alpha))
	var color := UiStyle.COLOR_AURA
	if left < 30.0:
		color = UiStyle.COLOR_WARN
	var a := alpha
	if left < 10.0:
		a *= 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.012)
	item.draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, bar.size.y)), Color(color, a))


## Rarity word, for detail panes.
static func rarity_name(e: Dictionary) -> String:
	return SlipFx.RARITY_NAMES[clampi(int(e.get("rarity", 0)), 0, 3)]
