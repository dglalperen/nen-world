class_name GraduationJournalPage
extends RefCounted
## The journal's Graduation spread (卒業), once the capstone chapter has
## begun (GraduationRecord). Left page: the state of it (asked,
## the night by the stone, the bouts and how they went, the cord if won)
## and Oboro's last advice after a lost bout. Right page: the chapter's
## entries, newest first. Drawn onto the Journal's page canvas with its
## fonts and helpers.


## The chapter's record (from the Story node, else the save); null before it began.
static func record(j: Node) -> GraduationRecord:
	var r: GraduationRecord = null
	var scene := j.get_tree().current_scene if j.is_inside_tree() else null
	var d := scene.get_node_or_null(^"Story") as StoryDirector if scene else null
	if d:
		r = d.chapter
	if r == null:
		r = GraduationRecord.load_saved()
	if r.attempts == 0 and not r.night_seen and r.log.is_empty():
		return null
	return r


static func available(j: Node) -> bool:
	return record(j) != null


static func draw(j: Journal) -> void:
	var r := record(j)
	if r == null:
		return
	var page: Control = j._page
	var x := 56.0
	page.draw_string(j._brush_font, Vector2(x - 4, 92), "卒業", HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Journal.INK)
	page.draw_string(j._serif, Vector2(x + 140, 64), "G R A D U A T I O N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Journal.INK_SOFT)
	var state := "graduated" if r.graduated else ("%d bout%s with Oboro" % [r.attempts, "" if r.attempts == 1 else "s"] \
		if r.attempts > 0 else "the night by the stone")
	page.draw_string(j._serif_italic, Vector2(x + 140, 88), state, HORIZONTAL_ALIGNMENT_LEFT, Journal.PAGE_W - 220, 14, Journal.RUST)
	j._brush_rule(Vector2(x, 112), Journal.PAGE_W - 110, 0.5)
	var y := 150.0
	y = _fact(j, x, y, "月", "The stone by the pond", "Heard" if r.night_seen else "Not yet")
	y = _fact(j, x, y, "試", "Bouts with Oboro", "%d won  ·  %d lost" % [r.wins, r.losses] if r.attempts > 0 else "None yet")
	y = _fact(j, x, y, "紐", "Oboro's cord", "Tied round your left wrist" if r.graduated else "Not yours yet")
	y += 18.0
	if r.graduated:
		page.draw_string(j._serif_bold, Vector2(x, y), "THE VALLEY STAYS OPEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Journal.INK)
		_wrapped(j, "Nothing is left that Oboro means to teach. Train at the spots, bow in with Tsumugi or whoever walks through, ask Oboro for a bout for its own sake.",
			Vector2(x, y + 26), Journal.PAGE_W - 120, 15, Journal.INK_SOFT)
	elif not r.last_advice.is_empty():
		page.draw_string(j._serif_bold, Vector2(x, y), "OBORO'S ADVICE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Journal.INK)
		y += 26.0
		for line in r.last_advice:
			page.draw_string(j._serif, Vector2(x, y), "·", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Journal.RUST)
			y = _wrapped(j, line, Vector2(x + 16, y), Journal.PAGE_W - 136, 15, Journal.INK_SOFT) + 10.0
	else:
		_wrapped(j, "Tomorrow, before the sun goes down: the meadow where you met. Oboro will fight properly.",
			Vector2(x, y), Journal.PAGE_W - 120, 15, Journal.INK_SOFT)
	_draw_log(j, r, Journal.PAGE_W + 50.0)
	page.draw_string(j._serif_italic, Vector2(0, Journal.BOOK_SIZE.y - 18), "← →  turn   ·   %s  close" % Settings.hint(&"journal", "Tab"),
		HORIZONTAL_ALIGNMENT_RIGHT, Journal.BOOK_SIZE.x - 36, 13, Color(Journal.INK_FAINT, 0.9))


static func _fact(j: Journal, x: float, y: float, kanji: String, title: String, value: String) -> float:
	j._stamp(Vector2(x, y - 6), 40.0, kanji, 0.85)
	j._page.draw_string(j._serif_bold, Vector2(x + 56, y + 12), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Journal.INK)
	j._page.draw_string(j._serif_italic, Vector2(x + 56, y + 32), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Journal.INK_SOFT)
	return y + 62.0


static func _draw_log(j: Journal, r: GraduationRecord, x: float) -> void:
	var page: Control = j._page
	page.draw_string(j._serif, Vector2(x, 64), "F R O M   T H E   C H A P T E R", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Journal.INK_SOFT)
	j._brush_rule(Vector2(x, 112), Journal.PAGE_W - 110, 0.5)
	var y := 150.0
	var entries := r.log.duplicate()
	entries.reverse()
	for e: Dictionary in entries:
		if y > Journal.BOOK_SIZE.y - 90.0:
			break
		page.draw_string(j._kanji_font, Vector2(x, y + 4), String(e.get("kanji", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Journal.SEAL_RED)
		page.draw_string(j._serif_bold, Vector2(x + 44, y), String(e.get("title", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT,
			Journal.PAGE_W - 160, 13, Journal.INK)
		y = _wrapped(j, String(e.get("text", "")), Vector2(x + 44, y + 22), Journal.PAGE_W - 160, 14, Journal.INK_SOFT, 4) + 40.0


## Word-wrapped italic text; returns the baseline of the last line drawn.
static func _wrapped(j: Journal, text: String, at: Vector2, width: float, size: int, color: Color, max_lines := 6) -> float:
	var font: Font = j._serif_italic
	var line := ""
	var y := at.y
	var lines := 0
	for word in text.split(" "):
		var attempt := word if line.is_empty() else line + " " + word
		if font.get_string_size(attempt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and not line.is_empty():
			lines += 1
			if lines >= max_lines:
				j._page.draw_string(font, Vector2(at.x, y), line + " …", HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
				return y
			j._page.draw_string(font, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
			y += size + 4
			line = word
		else:
			line = attempt
	if not line.is_empty():
		j._page.draw_string(font, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return y
