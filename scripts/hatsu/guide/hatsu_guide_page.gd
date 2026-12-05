class_name HatsuGuidePage
extends RefCounted
## Draws a HatsuGuide in sumi ink on washi, scrolled inside a window: the
## Hatsu range's guide pane and the journal's guide spread both use it, so
## the guide reads the same everywhere. Not a node: the owner gives it fonts
## (HatsuInk's or the journal's own), lays it out at a width, feeds it wheel
## / key / stick scrolling and calls draw() from its own draw callback.
##
## Layout is done once per guide and width (rows of wrapped lines, each with
## its font, size and colour); drawing only walks the rows inside the window,
## fading the ones at its top and bottom edge, so a long guide costs no more
## than a short one. Text never goes below UiStyle.MIN_SIZE.

## Which parts of the guide a page shows: everything, or the journal's left
## (overview, rules) and right (the moves) pages.
enum Part { ALL, OVERVIEW, MOVES }

const SIZE_TITLE := 22
const SIZE_HEAD := 11
const SIZE_MOVE := 15
const SIZE_BODY := 13
const SIZE_NOTE := 12
const LINE_GAP := 4.0
const BULLET_X := 14.0
## Pixels the edge fade runs over, and one wheel notch.
const EDGE_FADE := 14.0
const WHEEL_STEP := 48.0

var part := Part.ALL
## Whether the overview starts with the ability's name (off where the page
## has its own heading with the name, as in the journal).
var show_title := true
## [{kind, text, font, size, color, x, y, h, ...}] in page units from the top.
var rows: Array[Dictionary] = []

var _fonts := {}
var _width := 0.0
var _height := 0.0
var _scroll := 0.0
var _target := 0.0
var _key := ""


## Fonts from a HatsuInk (the range's sheet).
func use_fonts(ink: HatsuInk) -> void:
	_fonts = {"title": ink.brush, "body": ink.serif, "note": ink.italic, "bold": ink.bold, "kanji": ink.kanji}
	_key = ""


## Fonts by role: "title", "body", "note", "bold", "kanji" (the journal's).
func use_font_set(fonts: Dictionary) -> void:
	_fonts = fonts.duplicate()
	_key = ""


## Lays `guide` out at `width`. The same guide again keeps its scroll; a new
## one starts at the top.
func layout(guide: Dictionary, width: float) -> void:
	var key := "%s|%d|%d|%d|%s" % [HatsuGuide.to_text(guide).hash(), roundi(width), part, _fonts.size(), show_title]
	if key == _key:
		return
	var same_guide := _key.get_slice("|", 0) == key.get_slice("|", 0)
	_key = key
	_width = width
	rows.clear()
	_height = 0.0
	if _fonts.is_empty():
		return
	if part != Part.MOVES:
		_overview(guide)
	if part != Part.OVERVIEW:
		_moves(guide)
	if part != Part.MOVES:
		_rules(guide)
	if not same_guide:
		_scroll = 0.0
		_target = 0.0


func content_height() -> float:
	return _height


func target_scroll() -> float:
	return _target


func scroll() -> float:
	return _scroll


## Scrolls by `pixels` (positive: further down), within a window `view_h` tall.
func scroll_by(pixels: float, view_h: float) -> void:
	_target = clampf(_target + pixels, 0.0, maxf(0.0, _height - view_h))


func to_top() -> void:
	_target = 0.0


## Eases the shown scroll toward its target (call every frame).
func step(delta: float, view_h: float) -> void:
	_target = clampf(_target, 0.0, maxf(0.0, _height - view_h))
	_scroll = lerpf(_scroll, _target, 1.0 - exp(-14.0 * delta))
	if absf(_scroll - _target) < 0.5:
		_scroll = _target


## True if the guide is taller than a window `view_h` tall.
func scrolls(view_h: float) -> bool:
	return _height > view_h + 1.0


## Draws the rows that fall inside `rect` of `ci` at the current scroll, with
## a thin scroll mark at the right edge when there is more to read.
func draw(ci: CanvasItem, rect: Rect2, alpha := 1.0) -> void:
	for r in rows:
		var top := rect.position.y + float(r.y) - _scroll
		var bottom := top + float(r.h)
		if bottom < rect.position.y - 1.0 or top > rect.end.y + 1.0:
			continue
		var fade := clampf(minf((top + float(r.h) * 0.5 - rect.position.y) / EDGE_FADE + 0.5,
			(rect.end.y - top - float(r.h) * 0.5) / EDGE_FADE + 0.5), 0.0, 1.0)
		if top < rect.position.y - float(r.h) * 0.4 or bottom > rect.end.y + float(r.h) * 0.4:
			continue
		_draw_row(ci, r, Vector2(rect.position.x, top), fade * alpha)
	if scrolls(rect.size.y):
		var track := Rect2(rect.end.x + 6.0, rect.position.y, 2.0, rect.size.y)
		ci.draw_rect(track, Color(HatsuInk.INK, 0.08 * alpha))
		var share := rect.size.y / _height
		var at := (_scroll / maxf(_height - rect.size.y, 1.0)) * (1.0 - share)
		ci.draw_rect(Rect2(track.position + Vector2(0, track.size.y * at), Vector2(2.0, track.size.y * share)), Color(HatsuInk.SEAL_RED, 0.6 * alpha))


# --- Layout ----------------------------------------------------------------------------

func _overview(guide: Dictionary) -> void:
	var title := String(guide.get("name", ""))
	var size := SIZE_TITLE
	while size > 15 and _w("title", title, size) > _width:
		size -= 1
	if show_title:
		_add({"kind": "text", "text": title, "font": "title", "size": size, "color": HatsuInk.INK, "x": 0.0}, size + 8.0)
	if not String(guide.get("idea", "")).is_empty():
		_para(String(guide.idea), "note", SIZE_BODY, HatsuInk.INK_SOFT, 0.0)
	_gap(6.0)
	if not String(guide.get("play", "")).is_empty():
		_head("HOW TO PLAY IT")
		_para(String(guide.play), "body", SIZE_BODY, HatsuInk.INK, 0.0)
		_gap(4.0)
	for f: String in guide.get("facts", []):
		_para(f, "note", SIZE_NOTE, HatsuInk.RUST, 0.0)
	if not String(guide.get("combo", "")).is_empty():
		_gap(4.0)
		_para("Together: " + String(guide.combo), "body", SIZE_BODY, HatsuInk.INK, 0.0)
	_gap(8.0)


func _moves(guide: Dictionary) -> void:
	for move: Dictionary in guide.get("moves", []):
		_add({"kind": "move", "text": String(move.name), "kanji": String(move.kanji), "glyph": String(move.glyph),
			"font": "bold", "size": SIZE_MOVE, "color": HatsuInk.INK, "x": 0.0}, 30.0)
		_para(String(move.sentence), "note", SIZE_BODY, HatsuInk.INK_SOFT, 0.0)
		for section: Dictionary in move.sections:
			_gap(3.0)
			_add({"kind": "lead", "text": String(section.lead).to_upper(), "font": "bold", "size": SIZE_HEAD,
				"color": HatsuInk.RUST, "x": 0.0}, SIZE_HEAD + 7.0)
			for line: String in section.lines:
				_para(line, "body", SIZE_NOTE, HatsuInk.INK, BULLET_X, true)
		_gap(10.0)
		_add({"kind": "rule", "size": UiStyle.MIN_SIZE, "x": 0.0}, 10.0)


func _rules(guide: Dictionary) -> void:
	_head("RULES")
	var list: Array = guide.get("rules", [])
	for rule: Dictionary in list:
		_add({"kind": "text", "text": "%s  ·  %s" % [rule.name, String(rule.kind).to_lower()], "font": "bold", "size": SIZE_BODY,
			"color": HatsuInk.INK, "x": 0.0}, SIZE_BODY + LINE_GAP + 2.0)
		for line: String in rule.lines:
			_para(line, "body", SIZE_NOTE, HatsuInk.INK, BULLET_X, true)
		_gap(4.0)
	for line: String in guide.get("general", []):
		_para(line, "note", SIZE_NOTE, HatsuInk.INK_SOFT, BULLET_X, true)
	_gap(6.0)


func _head(text: String) -> void:
	_gap(4.0)
	_add({"kind": "head", "text": text, "font": "bold", "size": SIZE_HEAD, "color": HatsuInk.RUST, "x": 0.0}, SIZE_HEAD + 10.0)


func _gap(h: float) -> void:
	_height += h


func _add(row: Dictionary, h: float) -> void:
	row["y"] = _height
	row["h"] = h
	rows.append(row)
	_height += h


## A paragraph wrapped to the page, one row per line (`bullet`: a dot before
## the first line, the rest hang under the text).
func _para(text: String, font_role: String, size: int, color: Color, x: float, bullet := false) -> void:
	var lines := _wrap(text, font_role, size, _width - x)
	for i in lines.size():
		_add({"kind": "text", "text": lines[i], "font": font_role, "size": size, "color": color, "x": x,
			"bullet": bullet and i == 0}, size + LINE_GAP)


func _wrap(text: String, font_role: String, size: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.split(" ", false):
		var trial := word if line.is_empty() else line + " " + word
		if _w(font_role, trial, size) > width and not line.is_empty():
			out.append(line)
			line = word
		else:
			line = trial
	if not line.is_empty():
		out.append(line)
	return out


func _w(font_role: String, text: String, size: int) -> float:
	var font: Font = _fonts.get(font_role)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x if font else 0.0


# --- Drawing ---------------------------------------------------------------------------

func _draw_row(ci: CanvasItem, r: Dictionary, at: Vector2, alpha: float) -> void:
	var size := int(r.size)
	var x := at.x + float(r.x)
	var base := at.y + float(r.h) - LINE_GAP - 1.0
	match String(r.kind):
		"rule":
			ci.draw_line(Vector2(at.x, at.y + 4.0), Vector2(at.x + _width * 0.35, at.y + 4.0), Color(HatsuInk.INK, 0.18 * alpha), 1.0, true)
		"head":
			ci.draw_string(_fonts.bold, Vector2(x, base), " ".join(String(r.text).split("")), HORIZONTAL_ALIGNMENT_LEFT, -1, size,
				Color(r.color, alpha))
			ci.draw_line(Vector2(x, base + 4.0), Vector2(x + _width, base + 4.0), Color(HatsuInk.INK, 0.14 * alpha), 1.0, true)
		"lead":
			ci.draw_string(_fonts.bold, Vector2(x, base), String(r.text), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(r.color, alpha))
		"move":
			var box := Rect2(at.x, at.y + 3.0, 24.0, 24.0)
			var plate := StyleBoxFlat.new()
			plate.bg_color = Color(HatsuInk.SEAL_RED, 0.9 * alpha)
			plate.set_corner_radius_all(3)
			ci.draw_style_box(plate, box)
			ci.draw_string(_fonts.kanji, Vector2(box.position.x, box.end.y - 6.0), String(r.kanji), HORIZONTAL_ALIGNMENT_CENTER,
				box.size.x, 15, Color(HatsuInk.PAPER, alpha))
			var name := String(r.text).to_upper()
			var glyph := String(r.glyph)
			var glyph_w := _w("bold", glyph, SIZE_NOTE) + 12.0
			ci.draw_string(_fonts.bold, Vector2(at.x + 32.0, at.y + 21.0), UiStyle.fit(_fonts.bold, name, size, _width - 44.0 - glyph_w),
				HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(r.color, alpha))
			var cap := Rect2(at.x + _width - glyph_w, at.y + 6.0, glyph_w, 19.0)
			var key := StyleBoxFlat.new()
			key.bg_color = Color(HatsuInk.INK, 0.07 * alpha)
			key.border_color = Color(HatsuInk.INK, 0.45 * alpha)
			key.set_border_width_all(1)
			key.border_width_bottom = 2
			key.set_corner_radius_all(4)
			ci.draw_style_box(key, cap)
			ci.draw_string(_fonts.bold, Vector2(cap.position.x, cap.position.y + 14.0), glyph, HORIZONTAL_ALIGNMENT_CENTER, cap.size.x,
				SIZE_NOTE, Color(HatsuInk.INK, alpha))
		_:
			if bool(r.get("bullet", false)):
				ci.draw_circle(Vector2(at.x + float(r.x) - 8.0, base - size * 0.32), 1.6, Color(HatsuInk.SEAL_RED, 0.8 * alpha))
			var font: Font = _fonts.get(String(r.font), _fonts.body)
			ci.draw_string(font, Vector2(x, base), String(r.text), HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(r.color, alpha))
