class_name HatsuInk
extends RefCounted
## Fonts and the brush-and-ink drawing the Hatsu builder shares between its
## washi sheet, its dark capacity panel and the sealing scroll: the training
## journal's hand (brushed bars and rules, red seals), plus an ensō and an
## ink-wash highlight. Everything draws onto a CanvasItem given per call.

const INK := Color(0.07, 0.06, 0.07)
const INK_SOFT := Color(0.3, 0.26, 0.23)
const INK_FAINT := Color(0.52, 0.47, 0.42)
const SEAL_RED := Color(0.72, 0.13, 0.1)
## Vows and their penalties: a sterner, darker red than the seals.
const VOW_RED := Color(0.6, 0.07, 0.05)
const RUST := Color(0.5, 0.2, 0.12)
const PAPER := Color(0.94, 0.915, 0.85)
const AURA := Color(0.86, 0.93, 1.0)
const AURA_DIM := Color(0.62, 0.66, 0.74)
const KANJI_FONTS := ["Hiragino Mincho ProN", "Yu Mincho", "Noto Serif CJK JP", "MS Mincho"]
const SERIF_FONTS := ["Baskerville", "Palatino", "Georgia", "Times New Roman"]

var kanji := SystemFont.new()
var brush := SystemFont.new()
var serif := SystemFont.new()
var italic := SystemFont.new()
var bold := SystemFont.new()


func _init() -> void:
	kanji.font_names = PackedStringArray(KANJI_FONTS)
	brush.font_names = kanji.font_names
	brush.font_weight = 800
	serif.font_names = PackedStringArray(SERIF_FONTS)
	italic.font_names = serif.font_names
	italic.font_italic = true
	bold.font_names = serif.font_names
	bold.font_weight = 700
	for font: SystemFont in [kanji, brush, serif, italic, bold]:
		font.multichannel_signed_distance_field = true


func width(font: Font, text: String, font_size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Text wrapped to `max_width`, at most `max_lines` lines (the last one cut
## with an ellipsis if more remains). Returns the baseline after the last line.
func wrapped(ci: CanvasItem, font: Font, text: String, at: Vector2, max_width: float, font_size: int, color: Color,
		max_lines := 99, line_gap := 4.0) -> float:
	var lines := wrap_lines(font, text, max_width, font_size)
	var y := at.y
	for i in mini(lines.size(), max_lines):
		var line: String = lines[i]
		if i == max_lines - 1 and lines.size() > max_lines:
			line = line.trim_suffix(".").trim_suffix(",") + "…"
		ci.draw_string(font, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		y += font_size + line_gap
	return y


func wrap_lines(font: Font, text: String, max_width: float, font_size: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.split(" ", false):
		var attempt := word if line.is_empty() else line + " " + word
		if width(font, attempt, font_size) > max_width and not line.is_empty():
			out.append(line)
			line = word
		else:
			line = attempt
	if not line.is_empty():
		out.append(line)
	return out


## Letter-spaced text (titles: "H A T S U"), left-aligned at `at`.
func spaced(ci: CanvasItem, font: Font, text: String, at: Vector2, font_size: int, spacing: float, color: Color) -> float:
	var x := at.x
	for i in text.length():
		var c := text[i]
		ci.draw_string(font, Vector2(x, at.y), c, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		x += width(font, c, font_size) + spacing
	return x


## A brushed bar: a faint track, then a stroke filled to `value` with a heavy
## start, slight wobble and a dry, streaked tail (the journal's bar).
func ink_bar(ci: CanvasItem, rect: Rect2, value: float, color: Color, alpha: float, seed: int, track := true, dab := true) -> void:
	if track:
		ci.draw_rect(rect, Color(color, 0.07 * alpha))
		ci.draw_line(Vector2(rect.position.x, rect.end.y + 1), Vector2(rect.end.x, rect.end.y + 1), Color(color, 0.12 * alpha), 1.0)
	var length := rect.size.x * clampf(value, 0.0, 1.0)
	if length < 1.0:
		return
	var rows := maxi(3, int(rect.size.y / 1.6))
	for r in rows:
		var k := (r + 0.5) / rows
		var y := rect.position.y + rect.size.y * k
		var dry_at := length * (0.86 + 0.14 * absf(sin(seed * 1.7 + r * 2.3)))
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var steps := maxi(6, int(length / 8.0))
		for i in steps + 1:
			var px := rect.position.x + length * float(i) / steps
			var along := px - rect.position.x
			points.append(Vector2(px, y + sin(px * 0.07 + seed) * 0.6))
			var fade := 1.0 - smoothstep(dry_at - 14.0, length, along)
			var edge := 1.0 - absf(k - 0.5) * 0.9
			colors.append(Color(color, alpha * fade * (0.55 + 0.45 * edge)))
		ci.draw_polyline_colors(points, colors, rect.size.y / rows + 0.9, true)
	if dab:
		ci.draw_circle(Vector2(rect.position.x + 2.0, rect.get_center().y), rect.size.y * 0.55, Color(color, 0.8 * alpha), true, -1.0, true)


## A wide, pale wash of ink behind a row: the cursor on paper (no heavy
## dab where the brush lands: on a tall row it would be a blot).
func wash(ci: CanvasItem, rect: Rect2, color: Color, alpha: float, seed: int) -> void:
	ink_bar(ci, rect, 1.0, color, alpha, seed, false, rect.size.y <= 16.0)


## A long horizontal brush rule, thicker in the middle.
func brush_rule(ci: CanvasItem, from: Vector2, length: float, alpha: float, color := INK, thickness := 2.0) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 41:
		var k := i / 40.0
		points.append(from + Vector2(length * k, sin(k * 5.0) * 0.8))
		colors.append(Color(color, alpha * sin(k * PI) * (0.7 + 0.3 * sin(k * 23.0))))
	ci.draw_polyline_colors(points, colors, thickness, true)


## A square red seal with a kanji cut into it.
func stamp(ci: CanvasItem, at: Vector2, side: float, text: String, alpha: float, color := SEAL_RED) -> void:
	var rect := Rect2(at, Vector2.ONE * side)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(color, 0.88 * alpha)
	box.set_corner_radius_all(int(side * 0.1))
	ci.draw_style_box(box, rect)
	ci.draw_rect(rect.grow(-side * 0.08), Color(0.98, 0.9, 0.84, 0.7 * alpha), false, maxf(1.0, side * 0.03))
	ci.draw_string(kanji, Vector2(rect.position.x, rect.position.y + side * 0.77), text, HORIZONTAL_ALIGNMENT_CENTER,
		side, int(side * 0.66), Color(0.99, 0.94, 0.88, alpha))


## An ensō: one breath of the brush around `centre`, `progress` 0..1 of the
## way round (it never quite closes), thick where it lands, dry at the end.
func enso(ci: CanvasItem, centre: Vector2, radius: float, progress: float, color: Color, thickness: float, seed := 0.0) -> void:
	var sweep := TAU * 0.93 * clampf(progress, 0.0, 1.0)
	if sweep <= 0.01:
		return
	var start := deg_to_rad(118.0) + seed
	var steps := maxi(8, int(sweep * radius / 5.0))
	for layer in 3:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		var offset := (layer - 1) * thickness * 0.22
		for i in steps + 1:
			var k := float(i) / steps
			var a := start + sweep * k
			var r := radius + offset + sin(a * 3.0 + seed * 5.0) * radius * 0.015
			points.append(centre + Vector2(cos(a), sin(a)) * r)
			var dry := 1.0 - smoothstep(0.7, 1.0, k) * (0.6 + 0.4 * absf(sin(k * 40.0 + layer)))
			colors.append(Color(color, color.a * dry * (1.0 if layer == 1 else 0.55)))
		ci.draw_polyline_colors(points, colors, thickness * (0.7 if layer == 1 else 0.45), true)
	# The landing: a heavier dab where the brush touched down.
	ci.draw_circle(centre + Vector2(cos(start), sin(start)) * radius, thickness * 0.42, Color(color, color.a * 0.85), true, -1.0, true)


func dashed(ci: CanvasItem, a: Vector2, b: Vector2, color: Color, count := 6, thickness := 1.2) -> void:
	for i in count:
		var k0 := float(i) / count
		ci.draw_line(a.lerp(b, k0), a.lerp(b, k0 + 0.55 / count), color, thickness, true)


static func ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


static func window(t: float, from: float, to: float) -> float:
	return clampf((t - from) / maxf(to - from, 0.0001), 0.0, 1.0)
