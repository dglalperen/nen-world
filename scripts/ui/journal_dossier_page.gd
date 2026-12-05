class_name JournalDossierPage
extends RefCounted
## The journal's Dossier spread (手の内, "what is in their hand"): everyone
## whose Hatsu you have met (HatsuKnowledge.Book: Tsumugi, Oboro, each
## wanderer by name, other players this session), and what you know of it.
##
## Left page: the list, most recently met first: a seal, the name, who they
## are, bouts fought and a brushed bar of how well their Hatsu is read.
## Right page: the one chosen (up / down): the ability's name (an ink blot
## until something of it is known) with its colour, then each move seen,
## its four facets (what it is, what it does, how it goes off, its rules)
## written in where known, half-written with "?" where glimpsed, and ink
## blots where not yet known. At the foot: what *they* know of *you*
## (their record of your Hatsu), because the war runs both ways.
## Drawn onto the Journal's page canvas with its fonts and helpers.

const PER_PAGE := 7
const KIND_NAMES := {&"partner": "Sparring partner", &"mentor": "Your teacher", &"wanderer": "Wanderer", &"peer": "Another player"}


static func subjects(book: HatsuKnowledge.Book = null) -> Array[HatsuKnowledge]:
	var b := book if book else HatsuKnowledge.Book.shared()
	return b.subjects_of(HatsuKnowledge.Book.YOU)


static func draw(j: Journal, selected: int) -> void:
	var page: Control = j._page
	var list := subjects()
	var x := 56.0
	page.draw_string(j._brush_font, Vector2(x - 4, 92), "手の内", HORIZONTAL_ALIGNMENT_LEFT, -1, 46, Journal.INK)
	page.draw_string(j._serif, Vector2(x + 170, 64), "D O S S I E R", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Journal.INK_SOFT)
	var bouts := 0
	for rec in list:
		bouts += rec.bouts
	var summary := "Nobody read yet. Watch what they do; look with Gyo while it is out." if list.is_empty() \
		else "%d read  ·  %d bout%s" % [list.size(), bouts, "" if bouts == 1 else "s"]
	page.draw_string(j._serif_italic, Vector2(x + 170, 88), summary, HORIZONTAL_ALIGNMENT_LEFT, Journal.PAGE_W - 250, 14, Journal.RUST)
	j._brush_rule(Vector2(x, 112), Journal.PAGE_W - 110, 0.5)
	if list.is_empty():
		j._draw_wrapped("A move you have seen can be answered; one you have never seen lands in full. Each bout, each hit taken and each breath of Gyo on a move fills a page here.",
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


static func _draw_row(j: Journal, rec: HatsuKnowledge, at: Vector2, chosen: bool) -> void:
	var page: Control = j._page
	var width := Journal.PAGE_W - 110.0
	if chosen:
		page.draw_rect(Rect2(at + Vector2(-10, -4), Vector2(width + 20, 68)), Color(Journal.INK, 0.06))
		page.draw_rect(Rect2(at + Vector2(-10, -4), Vector2(3, 68)), Color(Journal.SEAL_RED, 0.8))
	j._stamp(at + Vector2(0, 6), 46.0, rec.kanji if rec.kanji != "" else "?", 1.0 if chosen else 0.75)
	page.draw_string(j._serif_bold, at + Vector2(62, 22), rec.display_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, width - 200, 16, Journal.INK)
	var who := String(KIND_NAMES.get(rec.kind, ""))
	page.draw_string(j._serif_italic, at + Vector2(62, 42), who, HORIZONTAL_ALIGNMENT_LEFT, width - 230, 13, Journal.INK_SOFT)
	var bouts := "no bout yet" if rec.bouts == 0 else "%d bout%s" % [rec.bouts, "" if rec.bouts == 1 else "s"]
	page.draw_string(j._serif, at + Vector2(0, 24), bouts, HORIZONTAL_ALIGNMENT_RIGHT, width, 14, Journal.INK)
	var read := rec.overall()
	var bar := Rect2(at + Vector2(width - 150, 38), Vector2(150, 6))
	j._ink_bar(bar, read * Journal._ease(j._ink_in), Journal.INK, 0.85, rec.subject.hash() % 97)
	page.draw_string(j._serif_italic, at + Vector2(62, 60), "%d move%s seen  ·  read %d%%" % [rec.moves.size(), "" if rec.moves.size() == 1 else "s",
		roundi(read * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, width - 70, 12, Color(Journal.INK_FAINT, 0.95))


static func _draw_detail(j: Journal, rec: HatsuKnowledge, origin: Vector2) -> void:
	var page: Control = j._page
	var x := origin.x
	var width := Journal.PAGE_W - 100.0
	page.draw_string(j._brush_font, Vector2(x - 2, 92), rec.kanji if rec.kanji != "" else "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Journal.INK)
	page.draw_string(j._serif, Vector2(x + 72, 64), rec.display_name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, width - 80, 14, Journal.INK_SOFT)
	# The ability's name only once something of it is known; an ink blot before.
	var known := rec.known_any()
	if known and rec.ability != "":
		if rec.color.a > 0.0:
			page.draw_circle(Vector2(x + 80, 82), 6.0, Color(rec.color, 0.9), true, -1.0, true)
			page.draw_arc(Vector2(x + 80, 82), 6.5, 0.0, TAU, 20, Color(Journal.INK, 0.5), 1.0, true)
		page.draw_string(j._brush_font, Vector2(x + 94, 90), rec.ability, HORIZONTAL_ALIGNMENT_LEFT, width - 110, 20, Journal.INK)
	else:
		blot(j, Rect2(Vector2(x + 72, 72), Vector2(150, 22)), rec.subject.hash())
	j._brush_rule(Vector2(x, 112), width, 0.5)
	var y := 140.0
	var keys := rec.move_keys()
	if keys.is_empty():
		j._draw_wrapped("Nothing of their Hatsu yet. Bow in, watch the hands, and look with Gyo when something comes out.",
			Vector2(x, y + 10), width, 14, Journal.INK_FAINT)
	var shown := 0
	for key in keys:
		if shown >= 3 or y > 470.0:
			break
		y = _draw_move(j, rec, key, Vector2(x, y), width)
		shown += 1
	if keys.size() > shown:
		page.draw_string(j._serif_italic, Vector2(x, y + 4), "and %d more seen" % (keys.size() - shown), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Journal.INK_FAINT)
	_draw_their_read(j, rec, Vector2(x, 600.0), width)


## One move: its name, then its four facets as lines of ink or blots.
static func _draw_move(j: Journal, rec: HatsuKnowledge, key: String, at: Vector2, width: float) -> float:
	var page: Control = j._page
	var move := rec.move_of(key)
	var named := rec.facet(key, HatsuKnowledge.Facet.CARRIER) >= HatsuKnowledge.GLIMPSED or int(rec.moves[key].get("seen", 0)) > 0
	var title := String(rec.moves[key].get("name", "")) if named else ""
	if title != "":
		page.draw_string(j._serif_bold, at + Vector2(0, 16), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, width - 80, 14, Journal.INK)
	else:
		page.draw_string(j._serif_italic, at + Vector2(0, 16), "something unseen", HORIZONTAL_ALIGNMENT_LEFT, width - 80, 14, Journal.INK_SOFT)
	page.draw_string(j._serif_italic, at + Vector2(0, 16), "%d%%" % roundi(rec.read(key) * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, width, 12, Journal.RUST)
	var y := at.y + 24.0
	for f in 4:
		var label: String = HatsuKnowledge.FACET_LABELS[f]
		page.draw_string(j._serif_italic, Vector2(at.x + 10, y + 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Journal.INK_FAINT)
		var text := rec.facet_text(move, f)
		var tx := at.x + 130.0
		if text == "???":
			blot(j, Rect2(Vector2(tx, y + 1), Vector2(110.0 + 30.0 * absf(sin(float(key.hash() + f))), 15.0)), key.hash() + f * 31)
		else:
			var ink := Journal.INK if not text.ends_with("?") else Color(Journal.INK_SOFT, 0.75)
			page.draw_string(j._serif, Vector2(tx, y + 13), text, HORIZONTAL_ALIGNMENT_LEFT, width - 140, 13, ink)
		y += 19.0
	return y + 12.0


## What they know of you: their record of your Hatsu.
static func _draw_their_read(j: Journal, rec: HatsuKnowledge, at: Vector2, width: float) -> void:
	var page: Control = j._page
	if rec.kind == &"peer":
		return
	var book := HatsuKnowledge.Book.shared()
	var theirs := book.find(rec.subject, HatsuKnowledge.Book.YOU)
	j._brush_rule(Vector2(at.x, at.y - 26), width * 0.6, 0.25)
	page.draw_string(j._serif_bold, Vector2(at.x, at.y - 6), "WHAT THEY KNOW OF YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Journal.INK)
	var line := "Nothing yet: you have shown them nothing."
	if theirs and theirs.known_any():
		var best := ""
		var top := 0.0
		for key in theirs.move_keys():
			if theirs.read(key) > top:
				top = theirs.read(key)
				best = String(theirs.moves[key].get("name", ""))
		var well := 0
		for key in theirs.move_keys():
			if theirs.counter_open(key):
				well += 1
		line = "They have seen %d of your moves; %s best (%d%%)." % [theirs.moves.size(), best, roundi(top * 100.0)]
		if well > 0:
			line += " %d they can answer." % well
	page.draw_string(j._serif_italic, Vector2(at.x, at.y + 16), line, HORIZONTAL_ALIGNMENT_LEFT, width, 13, Journal.INK_SOFT)


## An ink blot over something not yet known: a smudge of sumi with "???" faint in it.
static func blot(j: Journal, rect: Rect2, seed: int) -> void:
	var page: Control = j._page
	var c := rect.get_center()
	var points := PackedVector2Array()
	var steps := 18
	for i in steps:
		var a := TAU * i / steps
		var wobble := 0.78 + 0.22 * sin(seed * 0.37 + i * 2.1) * cos(seed * 0.11 + i * 1.3)
		points.append(c + Vector2(cos(a) * rect.size.x * 0.5, sin(a) * rect.size.y * 0.5) * wobble)
	page.draw_colored_polygon(points, Color(Journal.INK, 0.72))
	for k in 3:
		var off := Vector2(sin(seed + k * 1.7) * rect.size.x * 0.42, cos(seed * 0.5 + k) * rect.size.y * 0.55)
		page.draw_circle(c + off, 1.5 + 1.8 * absf(sin(seed + k)), Color(Journal.INK, 0.6), true, -1.0, true)
	page.draw_string(j._serif, Vector2(rect.position.x, c.y + 4), "???", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 11, Color(0.95, 0.92, 0.85, 0.35))


static func _draw_hint(j: Journal) -> void:
	j._page.draw_string(j._serif_italic, Vector2(56, Journal.BOOK_SIZE.y - 18), "← →  turn   ·   ↑ ↓  choose",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(Journal.INK_FAINT, 0.9))
