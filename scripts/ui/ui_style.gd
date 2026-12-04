class_name UiStyle
extends RefCounted
## The one visual language for every screen: HUD panels, hints, dialogue,
## gauges, menus and toasts. Quiet ink-and-aura: near-black glass panels,
## white aura accents, a dim secondary tone, red only for seals and warnings.
##
## Sizes are in HUD pixels before the HUD scale (Settings.hud_scale, shrunk
## to fit narrow screens); MIN_SIZE is the smallest text anywhere, chosen so
## it still reads at 1280×720 with the HUD shrunk to fit.
##
## Motion: things fade (FADE_TIME) and ease; nothing pops.

const COLOR_PANEL := Color(0.05, 0.06, 0.09, 0.74)
const COLOR_PANEL_SOLID := Color(0.05, 0.06, 0.09, 0.92)
const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_FAINT := Color(0.62, 0.66, 0.74, 0.55)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const COLOR_TRACK := Color(1, 1, 1, 0.08)
const COLOR_WARN := Color(1.0, 0.55, 0.42)
const COLOR_GOOD := Color(0.78, 0.95, 0.86)
const COLOR_SEAL := Color(0.86, 0.25, 0.2)
const COLOR_BORDER := Color(0.86, 0.93, 1.0, 0.14)
const COLOR_FOCUS := Color(0.86, 0.93, 1.0, 0.95)

## Type scale (HUD px). Labels/captions in capitals use SIZE_LABEL.
const MIN_SIZE := 11
const SIZE_LABEL := 11
const SIZE_SMALL := 12
const SIZE_BODY := 14
const SIZE_VALUE := 15
const SIZE_TITLE := 19

const RADIUS := 10
const FADE_TIME := 0.25

const KANJI_FONTS := ["Hiragino Mincho ProN", "Hiragino Sans", "Yu Mincho", "Noto Serif CJK JP",
	"Noto Sans CJK JP", "MS Mincho"]

static var _kanji_font: SystemFont


## The shared CJK font (the default UI font has no kanji).
static func kanji_font() -> SystemFont:
	if _kanji_font == null:
		_kanji_font = SystemFont.new()
		_kanji_font.font_names = PackedStringArray(KANJI_FONTS)
		_kanji_font.multichannel_signed_distance_field = true
	return _kanji_font


## The glass panel every HUD block sits on.
static func panel(color := COLOR_PANEL, radius := RADIUS, border := COLOR_BORDER) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(1)
	return box


## Width of a key cap drawn by draw_key_cap.
static func key_cap_width(font: Font, label: String, size: int) -> float:
	return maxf(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + size * 0.9, size * 1.7)


## A key cap: the input's name on a small rounded plate, baseline at `at.y`,
## left edge at `at.x`. Returns its width.
static func draw_key_cap(item: CanvasItem, font: Font, at: Vector2, label: String, size: int, alpha := 1.0,
		lit := false) -> float:
	var w := key_cap_width(font, label, size)
	var h := size * 1.55
	var rect := Rect2(at.x, at.y - size * 1.12, w, h)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(COLOR_AURA, (0.30 if lit else 0.13) * alpha)
	plate.set_corner_radius_all(int(size * 0.35))
	plate.border_color = Color(COLOR_AURA, (0.75 if lit else 0.32) * alpha)
	plate.set_border_width_all(1)
	plate.border_width_bottom = 2
	item.draw_style_box(plate, rect)
	item.draw_string(font, Vector2(at.x, at.y), label, HORIZONTAL_ALIGNMENT_CENTER, w, size,
		Color(Color.WHITE, alpha))
	return w


## `text` shortened with an ellipsis to fit `width` at `size`.
static func fit(font: Font, text: String, size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
		return text
	var cut := text
	while cut.length() > 1 and font.get_string_size(cut + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		cut = cut.substr(0, cut.length() - 1)
	return cut.strip_edges() + "…"


## Splits `text` into at most `max_lines` lines of `width` at `size`
## (breaking at spaces, and at " · " separators first). The last line is cut
## with an ellipsis if there is more.
static func wrap(font: Font, text: String, size: int, width: float, max_lines := 2) -> PackedStringArray:
	var lines := PackedStringArray()
	var words := text.replace("  ·  ", " · ").split(" ", false)
	var line := ""
	var i := 0
	while i < words.size():
		var word: String = words[i]
		var trial := word if line.is_empty() else line + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width or line.is_empty():
			line = trial
			i += 1
			continue
		# A line never starts with the separator.
		lines.append(line.trim_suffix(" ·"))
		line = ""
		if word == "·":
			i += 1
		if lines.size() == max_lines - 1:
			var rest := " ".join(words.slice(i))
			lines.append(fit(font, rest, size, width))
			return lines
	if not line.is_empty():
		lines.append(fit(font, line, size, width))
	return lines


## Smoothstep ease for 0..1 fades.
static func smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## Lays the HUD panels out left to right in their scene order, GAP apart,
## each at its own drawn width, and sizes the row to fit (Settings scales the
## row from its width). Safe to call more than once.
static func arrange_panels(row: Control, gap := 12.0) -> void:
	if row == null or not is_instance_valid(row):
		return
	var x := 0.0
	for child in row.get_children():
		var panel := child as Control
		if panel == null or panel.custom_minimum_size.x <= 0.0:
			continue
		panel.position.x = x
		x += panel.custom_minimum_size.x + gap
	if x > 0.0:
		row.size.x = x - gap
