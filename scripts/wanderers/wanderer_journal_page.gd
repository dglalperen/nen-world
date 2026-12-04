class_name WandererJournalPage
extends RefCounted
## The journal's Encountered spread (邂逅): everyone met in the valley
## (WandererLog). Left page: the list, most recent first, each with a seal
## for what they are, their name and where from, tier and record against
## you, and their type once Gyo has read it. Right page: the one chosen (up /
## down): their story, what Gyo showed of their Hatsu, the ability's name if
## you saw it used, and the bouts. Drawn onto the Journal's page canvas
## with its fonts and helpers.

const PER_PAGE := 7


static func draw(j: Journal, selected: int) -> void:
	var page: Control = j._page
	var record := WandererLog.shared()
	var list := record.list()
	var x := 56.0
	page.draw_string(j._brush_font, Vector2(x - 4, 92), "邂逅", HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Journal.INK)
	page.draw_string(j._serif, Vector2(x + 140, 64), "E N C O U N T E R E D", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Journal.INK_SOFT)
	var wins := 0
	var losses := 0
	for e in list:
		wins += int(e.get("wins", 0))
		losses += int(e.get("losses", 0))
	var summary := "Nobody yet. Wanderers pass through the valley now and then." if list.is_empty() \
		else "%d met  ·  %d won  ·  %d lost" % [list.size(), wins, losses]
	page.draw_string(j._serif_italic, Vector2(x + 140, 88), summary, HORIZONTAL_ALIGNMENT_LEFT, Journal.PAGE_W - 220, 14, Journal.RUST)
	j._brush_rule(Vector2(x, 112), Journal.PAGE_W - 110, 0.5)
	if list.is_empty():
		j._draw_wrapped("Greet them when they come. Look at them with Gyo to read what they are; bow in if they'll have you.",
			Vector2(x, 160), Journal.PAGE_W - 120, 15, Journal.INK_SOFT)
		_draw_hint(j)
		return
	var sel := clampi(selected, 0, list.size() - 1)
	var first := clampi(sel - PER_PAGE + 1, 0, maxi(0, list.size() - PER_PAGE))
	var y := 140.0
	for i in range(first, mini(list.size(), first + PER_PAGE)):
		_draw_row(j, list[i], Vector2(x, y), i == sel)
		y += 74.0
	_draw_detail(j, list[sel], Vector2(Journal.PAGE_W + 50.0, 0.0))
	_draw_hint(j)


static func _draw_row(j: Journal, e: Dictionary, at: Vector2, chosen: bool) -> void:
	var page: Control = j._page
	var width := Journal.PAGE_W - 110.0
	if chosen:
		page.draw_rect(Rect2(at + Vector2(-10, -4), Vector2(width + 20, 68)), Color(Journal.INK, 0.06))
		page.draw_rect(Rect2(at + Vector2(-10, -4), Vector2(3, 68)), Color(Journal.SEAL_RED, 0.8))
	j._stamp(at + Vector2(0, 6), 46.0, String(e.get("kanji", "旅")), 1.0 if chosen else 0.75)
	page.draw_string(j._serif_bold, at + Vector2(62, 22), String(e.get("name", "?")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Journal.INK)
	var tier: String = OpponentTier.NAMES[clampi(int(e.get("level", 0)), 0, 2)]
	var who := "%s  ·  %s" % [String(e.get("archetype", "")), tier]
	page.draw_string(j._serif_italic, at + Vector2(62, 42), who, HORIZONTAL_ALIGNMENT_LEFT, width - 230, 13, Journal.INK_SOFT)
	var type := int(e.get("type", -1))
	var type_text := "%s  %s" % [NenType.KANJI[type], NenType.USER_NAMES[type]] if type >= 0 else "type unread"
	page.draw_string(j._kanji_font if type >= 0 else j._serif_italic, at + Vector2(62, 60), type_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
		Journal.INK if type >= 0 else Color(Journal.INK_FAINT, 0.95))
	var bouts := ""
	if not bool(e.get("fights", true)):
		bouts = "does not fight"
	elif int(e.get("wins", 0)) + int(e.get("losses", 0)) + int(e.get("draws", 0)) == 0:
		bouts = "no bout yet"
	else:
		bouts = "%d – %d" % [int(e.get("wins", 0)), int(e.get("losses", 0))]
	page.draw_string(j._serif, at + Vector2(0, 26), bouts, HORIZONTAL_ALIGNMENT_RIGHT, width, 15, Journal.INK)
	var last := String(e.get("last", ""))
	if last != "":
		page.draw_string(j._serif_italic, at + Vector2(0, 46), "last: " + last, HORIZONTAL_ALIGNMENT_RIGHT, width, 12, Journal.RUST)


static func _draw_detail(j: Journal, e: Dictionary, origin: Vector2) -> void:
	var page: Control = j._page
	var x := origin.x
	var width := Journal.PAGE_W - 100.0
	page.draw_string(j._brush_font, Vector2(x - 2, 92), String(e.get("kanji", "旅")), HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Journal.INK)
	page.draw_string(j._serif, Vector2(x + 72, 64), String(e.get("full_name", "")).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, width - 80, 14,
		Journal.INK_SOFT)
	var met := int(e.get("met", 0))
	page.draw_string(j._serif_italic, Vector2(x + 72, 88), "%s  ·  met %s" % [String(e.get("archetype", "")),
		"once" if met <= 1 else "%d times" % met], HORIZONTAL_ALIGNMENT_LEFT, width - 80, 14, Journal.RUST)
	j._brush_rule(Vector2(x, 112), width, 0.5)
	var y := 146.0
	page.draw_string(j._serif_bold, Vector2(x, y), "WHO", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Journal.INK)
	_wrapped(j, String(e.get("background", "")), Vector2(x, y + 22), width, 15, Journal.INK_SOFT, 4)
	y += 128.0
	j._brush_rule(Vector2(x, y - 22), width * 0.6, 0.25)
	page.draw_string(j._serif_bold, Vector2(x, y), "WHAT GYO SHOWED", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Journal.INK)
	var type := int(e.get("type", -1))
	if type < 0:
		_wrapped(j, "Nothing yet. Look at them with Gyo for a few breaths: the aura tells what it is.",
			Vector2(x, y + 22), width, 14, Journal.INK_FAINT, 2)
		y += 66.0
	else:
		page.draw_string(j._kanji_font, Vector2(x, y + 30), NenType.KANJI[type], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Journal.INK)
		page.draw_string(j._serif, Vector2(x + 110, y + 28), NenType.USER_NAMES[type], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Journal.INK)
		y += 50.0
		var hints: Array = e.get("hints", [])
		for h: String in hints:
			page.draw_string(j._serif, Vector2(x, y + 4), "—", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(Journal.INK, 0.6))
			_wrapped(j, h, Vector2(x + 22, y + 4), width - 22, 14, Journal.INK_SOFT, 2)
			y += 42.0
	var ability := String(e.get("ability", ""))
	if ability != "":
		page.draw_string(j._serif_italic, Vector2(x, y + 8), "Hatsu seen in a bout:  %s" % ability, HORIZONTAL_ALIGNMENT_LEFT, width, 14,
			Journal.RUST)
		y += 30.0
	y = maxf(y + 20.0, 470.0)
	j._brush_rule(Vector2(x, y - 22), width * 0.6, 0.25)
	page.draw_string(j._serif_bold, Vector2(x, y), "BOUTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Journal.INK)
	if not bool(e.get("fights", true)):
		_wrapped(j, "She does not fight. She watches, and sometimes says what she sees.", Vector2(x, y + 22), width, 14, Journal.INK_SOFT, 2)
		return
	var w := int(e.get("wins", 0))
	var l := int(e.get("losses", 0))
	var d := int(e.get("draws", 0))
	var line := "None yet: bow in when you meet again." if w + l + d == 0 \
		else "You won %d, lost %d%s." % [w, l, ", %d to time" % d if d > 0 else ""]
	page.draw_string(j._serif, Vector2(x, y + 26), line, HORIZONTAL_ALIGNMENT_LEFT, width, 15, Journal.INK)
	if w > 0:
		j._stamp(Vector2(x + width - 52, y - 8), 52.0, "勝", 0.9)


## Wrapped italic text, up to `max_lines`.
static func _wrapped(j: Journal, text: String, at: Vector2, width: float, size: int, color: Color, max_lines: int) -> void:
	var font: Font = j._serif_italic
	var line := ""
	var y := at.y
	var lines := 0
	for word in text.split(" "):
		var attempt := word if line.is_empty() else line + " " + word
		if font.get_string_size(attempt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and not line.is_empty():
			j._page.draw_string(font, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
			y += size + 4
			line = word
			lines += 1
			if lines >= max_lines:
				return
		else:
			line = attempt
	if not line.is_empty():
		j._page.draw_string(font, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func _draw_hint(j: Journal) -> void:
	j._page.draw_string(j._serif_italic, Vector2(56, Journal.BOOK_SIZE.y - 18), "← →  training journal   ·   ↑ ↓  choose",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Journal.INK_FAINT, 0.9))
