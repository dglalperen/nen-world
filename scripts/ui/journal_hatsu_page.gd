class_name JournalHatsuPage
extends RefCounted
## The journal's Hatsu spread (発, round 3): the user's own ability, move by
## move, and how well each is known (NenProgress move mastery). Left page:
## the ability's name, its idea in plain words, and the rule of mastery.
## Right page: one entry per move: its name and what it does, a brushed bar
## of its mastery with the milestones ticked on it, its grade, the next
## milestone and what it brings (HatsuParts.milestone_line), and the
## refinement already earned. Drawn onto the Journal's page canvas with its
## fonts and helpers, like WandererJournalPage.

const ENTRY_H := 168.0
## The guide spread (読): the text windows' top, and how far a key scrolls.
const GUIDE_TOP := 132.0
const GUIDE_BOTTOM := 50.0
const GUIDE_STEP := 90.0


## True when there is a composed Hatsu to show (the spread is skipped otherwise).
static func available(nen: NenController) -> bool:
	return nen != null and nen.design != null and nen.design.is_composed() and not nen.design.moves.is_empty()


static func draw(j: Journal, nen: NenController) -> void:
	var page: Control = j._page
	var design := nen.design
	var progress := nen.progress
	var x := 56.0
	page.draw_string(j._brush_font, Vector2(x - 4, 92), "発", HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Journal.INK)
	page.draw_string(j._serif, Vector2(x + 72, 64), "Y O U R   H A T S U", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Journal.INK_SOFT)
	var title := design.ability_name
	var size := 30
	while size > 16 and j._brush_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > Journal.PAGE_W - 200:
		size -= 1
	page.draw_string(j._brush_font, Vector2(x + 72, 98), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Journal.INK)
	j._brush_rule(Vector2(x, 112), Journal.PAGE_W - 110, 0.5)
	var y := 150.0
	page.draw_string(j._serif_italic, Vector2(x, y), "%s  ·  %d move%s  ·  %d of %d capacity" % [
		NenType.CATEGORY_NAMES.get(design.category, ""), design.moves.size(), "" if design.moves.size() == 1 else "s",
		roundi(design.capacity_used(nen.nen_type)), roundi(HatsuDesign.CAPACITY)],
		HORIZONTAL_ALIGNMENT_LEFT, Journal.PAGE_W - 110, 14, Journal.RUST)
	y += 30.0
	for move in design.moves:
		y = _draw_wrapped_count(j, "%s — %s" % [HatsuParts.move_name(move), HatsuParts.describe(move)], Vector2(x, y),
			Journal.PAGE_W - 120, 13, Journal.INK_SOFT) + 10.0
	y += 14.0
	j._brush_rule(Vector2(x, y), 120.0, 0.35)
	y += 26.0
	var rule := "A move is learnt by using it where it matters: on someone, under pressure, near the end of your aura. " \
		+ "Thrown at empty air it teaches nothing. Known well it forms faster, costs less, holds longer and lands truer; " \
		+ "at skilled and mastered it reaches past what was written."
	y = _draw_wrapped_count(j, rule, Vector2(x, y), Journal.PAGE_W - 120, 13, Journal.INK_FAINT)
	if progress.sandbox:
		y += 14.0
		_draw_wrapped_count(j, "Free training: every move starts at adept and can be learnt further; none of it is kept for the story.",
			Vector2(x, y), Journal.PAGE_W - 120, 13, Journal.RUST)
	# Right page: the moves.
	var x0 := Journal.PAGE_W + 50.0
	page.draw_string(j._serif, Vector2(x0, 64), "M A S T E R Y", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Journal.INK_SOFT)
	j._brush_rule(Vector2(x0, 112), Journal.PAGE_W - 100, 0.5)
	var ey := 136.0
	for i in design.moves.size():
		_draw_move(j, progress, design.moves[i], i, Vector2(x0, ey), Journal.PAGE_W - 100.0)
		ey += ENTRY_H


static func _draw_move(j: Journal, progress: NenProgress, move: Dictionary, index: int, at: Vector2, width: float) -> void:
	var page: Control = j._page
	var m := progress.move_mastery(move)
	var grade := HatsuParts.mastery_grade(m)
	j._stamp(at + Vector2(0, 2), 40.0, ["一", "二", "三"][mini(index, 2)], 0.95)
	var text_x := at.x + 56.0
	var text_w := width - 56.0
	page.draw_string(j._serif_bold, Vector2(text_x, at.y + 18), HatsuParts.move_name(move).to_upper(), HORIZONTAL_ALIGNMENT_LEFT,
		text_w - 120, 16, Journal.INK)
	page.draw_string(j._serif_italic, Vector2(text_x, at.y + 18), grade, HORIZONTAL_ALIGNMENT_RIGHT, text_w, 14, Journal.RUST)
	page.draw_string(j._serif_italic, Vector2(text_x, at.y + 38), "%s · %s" % [
		HatsuParts.part_name(HatsuParts.KIND_CARRIER, HatsuParts.carrier_of(move)), HatsuParts.effects_title(move)],
		HORIZONTAL_ALIGNMENT_LEFT, text_w, 12, Journal.INK_SOFT)
	# The bar, with the milestones ticked along it.
	var bar := Rect2(text_x, at.y + 48, text_w, 10)
	j._ink_bar(bar, m * Journal._ease(j._ink_in), Journal.INK, 0.95, index * 5 + 23)
	for k in HatsuParts.MASTERY_MILESTONES.size():
		var u: float = HatsuParts.MASTERY_MILESTONES[k]
		var tx := bar.position.x + bar.size.x * u
		var reached := m >= u
		page.draw_line(Vector2(tx, bar.position.y - 3), Vector2(tx, bar.end.y + 3), Color(Journal.SEAL_RED if reached else Journal.INK_FAINT,
			0.85 if reached else 0.6), 1.4, true)
	page.draw_string(j._serif, Vector2(text_x, at.y + 76), "%d" % floori(m * 100.0 + 0.0001), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Journal.INK)
	var to := HatsuParts.next_milestone(m)
	var line := ""
	if to >= 0.0:
		var next := HatsuParts.MASTERY_MILESTONES.find(to)
		line = "next: %s at %d — %s" % [HatsuParts.MASTERY_GRADES[next], roundi(to * 100.0), HatsuParts.milestone_line(move, next)]
	else:
		line = "mastered: nothing left to learn but its use"
	page.draw_string(j._serif_italic, Vector2(text_x + 34, at.y + 76), line, HORIZONTAL_ALIGNMENT_LEFT, text_w - 34, 12, Journal.INK_SOFT)
	# What knowing it has changed so far.
	var gains: Array[String] = []
	var cost := HatsuParts.mastery_factor(m, &"cost")
	var hold := HatsuParts.mastery_factor(m, &"duration")
	var bite := HatsuParts.mastery_factor(m, &"potency")
	gains.append("%+d%% strength" % roundi((bite - 1.0) * 100.0))
	gains.append("%+d%% aura" % roundi((cost - 1.0) * 100.0))
	gains.append("%+d%% hold" % roundi((hold - 1.0) * 100.0))
	page.draw_string(j._serif, Vector2(text_x, at.y + 98), "   ".join(gains), HORIZONTAL_ALIGNMENT_LEFT, text_w, 12,
		Journal.INK if m >= HatsuParts.MASTERY_BASE else Journal.RUST)
	var milestone := HatsuParts.mastery_milestone(m)
	if milestone >= 2:
		page.draw_string(j._serif_italic, Vector2(text_x, at.y + 118), "refined: %s" % HatsuParts.milestone_line(move, milestone),
			HORIZONTAL_ALIGNMENT_LEFT, text_w, 12, Journal.SEAL_RED)
	j._brush_rule(Vector2(text_x, at.y + ENTRY_H - 22), text_w * 0.4, 0.2)


## Draws wrapped text and returns the y below it.
static func _draw_wrapped_count(j: Journal, text: String, at: Vector2, width: float, font_size: int, color: Color) -> float:
	var words := text.split(" ")
	var line := ""
	var y := at.y
	var lh := font_size + 5.0
	for word in words:
		var trial := word if line.is_empty() else line + " " + word
		if j._serif_italic.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width and not line.is_empty():
			j._page.draw_string(j._serif_italic, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
			y += lh
			line = word
		else:
			line = trial
	if not line.is_empty():
		j._page.draw_string(j._serif_italic, Vector2(at.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		y += lh
	return y


# --- The guide spread (読) --------------------------------------------------------------
# A second spread after the mastery one: the ability as a guide (HatsuGuide,
# drawn by HatsuGuidePage in the journal's own fonts). Left page: how to play
# it, its fit and memory, every rule and vow and the rules every Hatsu lives
# by. Right page: each move: its input, what it needs, what it does, its
# strength and cost, and where it is weak. Both pages read on together with
# ↑ ↓ (d-pad), PgUp / PgDn or the wheel. The pages live on the Journal
# (j._guide_pages) so their place survives a redraw; the guide is rebuilt
# only when the design, type or input device changes.

## The two guide pages for `j`, made on first use.
static func guide_pages(j: Journal) -> Array:
	if j._guide_pages.is_empty():
		var fonts := {"title": j._brush_font, "body": j._serif, "note": j._serif_italic, "bold": j._serif_bold, "kanji": j._kanji_font}
		for part: int in [HatsuGuidePage.Part.OVERVIEW, HatsuGuidePage.Part.MOVES]:
			var page := HatsuGuidePage.new()
			page.part = part
			page.show_title = false
			page.use_font_set(fonts)
			j._guide_pages.append(page)
	return j._guide_pages


static func guide_rects() -> Array[Rect2]:
	var h := Journal.BOOK_SIZE.y - GUIDE_TOP - GUIDE_BOTTOM
	return [Rect2(56.0, GUIDE_TOP, Journal.PAGE_W - 126.0, h), Rect2(Journal.PAGE_W + 50.0, GUIDE_TOP, Journal.PAGE_W - 116.0, h)]


## Both pages read on by `pixels` (each stops at its own end).
static func scroll_guide(j: Journal, pixels: float) -> void:
	var rects := guide_rects()
	var pages := guide_pages(j)
	for i in pages.size():
		(pages[i] as HatsuGuidePage).scroll_by(pixels, rects[i].size.y)


static func step_guide(j: Journal, delta: float) -> void:
	var rects := guide_rects()
	var pages := guide_pages(j)
	for i in pages.size():
		(pages[i] as HatsuGuidePage).step(delta, rects[i].size.y)


## Lays the guide out for `nen`'s design when it (or the type or device) changed.
static func refresh_guide(j: Journal, nen: NenController) -> void:
	var settings := j.get_node_or_null(^"/root/Settings")
	var device := int(settings.get(&"active_device")) if settings else 0
	var key := "%d|%d|%d|%s" % [nen.design.get_instance_id(), nen.nen_type, device, nen.design.to_dict().hash()]
	if key == j._guide_key:
		return
	j._guide_key = key
	var guide := HatsuGuide.build(nen.design, nen.nen_type, {"progress": nen.progress, "device": device})
	var rects := guide_rects()
	var pages := guide_pages(j)
	for i in pages.size():
		(pages[i] as HatsuGuidePage).layout(guide, rects[i].size.x)


static func draw_guide(j: Journal, nen: NenController) -> void:
	refresh_guide(j, nen)
	var page: Control = j._page
	var x := 56.0
	page.draw_string(j._brush_font, Vector2(x - 4, 92), "読", HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Journal.INK)
	page.draw_string(j._serif, Vector2(x + 72, 64), "H O W   I T   P L A Y S", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Journal.INK_SOFT)
	var title := nen.design.ability_name
	var size := 30
	while size > 16 and j._brush_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > Journal.PAGE_W - 200:
		size -= 1
	page.draw_string(j._brush_font, Vector2(x + 72, 98), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Journal.INK)
	j._brush_rule(Vector2(x, 112), Journal.PAGE_W - 110, 0.5)
	var x0 := Journal.PAGE_W + 50.0
	page.draw_string(j._serif, Vector2(x0, 64), "T H E   M O V E S", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Journal.INK_SOFT)
	page.draw_string(j._serif_italic, Vector2(x0, 88), "each move's input, needs, effects and weak points", HORIZONTAL_ALIGNMENT_LEFT,
		Journal.PAGE_W - 100, 13, Journal.RUST)
	j._brush_rule(Vector2(x0, 112), Journal.PAGE_W - 100, 0.5)
	var rects := guide_rects()
	var pages := guide_pages(j)
	var ink := Journal._ease(j._ink_in)
	for i in pages.size():
		(pages[i] as HatsuGuidePage).draw(page, rects[i], ink)


## True if either page has more to read (the footer offers ↑ ↓ then).
static func guide_scrolls(j: Journal) -> bool:
	var rects := guide_rects()
	var pages := guide_pages(j)
	for i in pages.size():
		if (pages[i] as HatsuGuidePage).scrolls(rects[i].size.y):
			return true
	return false
