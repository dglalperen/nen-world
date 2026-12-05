class_name HatsuRangeReadout
extends CanvasLayer
## The Hatsu range's live numbers: a small glass panel (UiStyle) at the right
## edge while a range session is on. Reads HatsuRange and its HatsuRangeStats
## every frame; draws nothing of its own logic.
##
##   head      the design's colour chip (HatsuTint.of_design), its name and
##             category, the type it is used as with its fit, the mastery
##             in use and whether the aura is endless
##   HOW TO CAST one line per move (HatsuGuide.cast_strip): its live input
##             and what to do ("1  tap: a loose object guards you (aim at a
##             crate, stave or stone)"), so the plan is still on screen
##             once the panel and its guide are closed
##   LAST CAST the move, its trigger, the AP it took (lump + gathering +
##             upkeep), the time to its first contact, hidden (In) or seen
##   CONTACT   who it reached, damage dealt, how far it was knocked (a
##             bolted dummy only rocks: "—"), each effect with its level and
##             how long it really held, a bar running while it still holds
##   SESSION   casts, hits, damage, AP, damage per AP, hidden / seen
##   recent    the last casts, one line each
##   keys      reset, step, the panel
##
## Fades in and out (UiStyle.FADE_TIME). Text at or above UiStyle.MIN_SIZE;
## scales like the HUD (Settings.hud_scale), shrunk to fit.

const WIDTH := 300.0
const PAD := 12.0
const RIGHT := 18.0
## Top of the panel as a share of the screen height (clear of the toasts).
const TOP_AT := 0.2
const RECENT := 4
const EFFECTS := 3

var owner_range: HatsuRange

var _panel: Control
var _alpha := 0.0
var _height := 300.0
var _font: Font
var _kanji: Font


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = Control.new()
	_panel.name = "RangeReadout"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.size = Vector2(WIDTH, _height)
	_panel.draw.connect(_draw_panel)
	add_child(_panel)
	_kanji = UiStyle.kanji_font()
	visible = false


func _process(delta: float) -> void:
	var want := owner_range != null and owner_range.active
	_alpha = move_toward(_alpha, 1.0 if want else 0.0, delta / UiStyle.FADE_TIME)
	visible = _alpha > 0.0
	if not visible:
		return
	var view := _panel.get_viewport_rect().size
	var s := minf(Settings.hud_scale, minf(view.x * 0.32 / WIDTH, view.y * 0.7 / maxf(_height, 1.0)))
	_panel.scale = Vector2.ONE * maxf(s, 0.5)
	_panel.size = Vector2(WIDTH, _height)
	_panel.position = Vector2(view.x - RIGHT - WIDTH * _panel.scale.x, view.y * TOP_AT)
	_panel.modulate.a = UiStyle.smooth(_alpha)
	_panel.queue_redraw()


func _line(text: String, y: float, size: int, colour: Color, x := PAD, width := WIDTH - 2.0 * PAD,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_panel.draw_string(_font, Vector2(x, y), UiStyle.fit(_font, text, size, width), align, width, size, colour)


func _label(text: String, y: float) -> void:
	_panel.draw_string(_font, Vector2(PAD, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, UiStyle.COLOR_DIM)


func _rule(y: float) -> void:
	_panel.draw_line(Vector2(PAD, y), Vector2(WIDTH - PAD, y), UiStyle.COLOR_BORDER, 1.0)


func _draw_panel() -> void:
	var r := owner_range
	if r == null:
		return
	_font = _panel.get_theme_default_font()
	var box := UiStyle.panel()
	_panel.draw_style_box(box, Rect2(Vector2.ZERO, Vector2(WIDTH, _height)))
	var now := r.now()
	var stats := r.stats
	var y := PAD + 14.0
	# --- Head
	var d := r.design
	if d:
		var chip := HatsuTint.of_design(d)
		_panel.draw_circle(Vector2(PAD + 6, y - 5), 6.0, chip)
		_panel.draw_arc(Vector2(PAD + 6, y - 5), 7.0, 0, TAU, 24, Color(1, 1, 1, 0.35), 1.0, true)
		_line(d.ability_name, y, UiStyle.SIZE_VALUE, UiStyle.COLOR_TEXT, PAD + 18, WIDTH - 2.0 * PAD - 110)
		_line(String(NenType.CATEGORY_NAMES.get(d.category, "")).to_upper(), y, UiStyle.SIZE_LABEL, UiStyle.COLOR_DIM,
			WIDTH - PAD - 104, 104, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_line("No design in hand: F3 to pick one", y, UiStyle.SIZE_BODY, UiStyle.COLOR_DIM)
	y += 18.0
	var nen_type := _user_type()
	var fit := HatsuRangeCatalog.fit(d, nen_type)
	var head := "as %s · fit %d%% · mastery %s%s" % [NenType.USER_NAMES.get(nen_type, "?"), roundi(fit * 100.0),
		HatsuRangeCatalog.mastery_word(r.mastery_stop), " · endless aura" if r.endless else ""]
	_line(head, y, UiStyle.SIZE_SMALL, UiStyle.COLOR_WARN if fit < 0.999 else UiStyle.COLOR_DIM)
	y += 10.0
	_rule(y)
	y += 16.0
	# --- How to cast
	if d and d.is_composed():
		_label("HOW TO CAST", y)
		y += 17.0
		y = _draw_strip(d, y)
		y += 2.0
		_rule(y)
		y += 16.0
	# --- Last cast
	_label("LAST CAST", y)
	y += 17.0
	if stats.casts.is_empty():
		_line("cast a move (1 / 2 / 3)", y, UiStyle.SIZE_SMALL, UiStyle.COLOR_FAINT)
		y += 16.0
	else:
		var c: Dictionary = stats.casts[stats.casts.size() - 1]
		_line("%s · %s" % [c.name, c.trigger], y, UiStyle.SIZE_BODY, UiStyle.COLOR_TEXT)
		y += 17.0
		var contact := "contact %.2f s" % float(c.contact_time) if float(c.contact_time) >= 0.0 else \
			("waiting…" if now - float(c.at) < 3.0 else "no contact")
		_line("%.1f AP · %s · " % [HatsuRangeStats.ap_of(c), contact], y, UiStyle.SIZE_SMALL, UiStyle.COLOR_TEXT)
		var head_w := _font.get_string_size("%.1f AP · %s · " % [HatsuRangeStats.ap_of(c), contact], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL).x
		if HatsuRangeStats.was_hidden(c):
			_panel.draw_string(_kanji, Vector2(PAD + head_w, y), "隠", HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_AURA)
			_line("hidden %d%%" % roundi(float(c.hidden) * 100.0), y, UiStyle.SIZE_SMALL, UiStyle.COLOR_AURA, PAD + head_w + 15, 120)
		else:
			_line("seen", y, UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM, PAD + head_w, 80)
		y += 14.0
	y += 6.0
	# --- Last contact
	_label("LAST CONTACT", y)
	y += 17.0
	var lc := stats.last_contact
	if lc.is_empty():
		_line("nothing reached yet", y, UiStyle.SIZE_SMALL, UiStyle.COLOR_FAINT)
		y += 16.0
	else:
		var knock := float(lc.knockback)
		var knock_text := "knocked %.1f m" % knock if knock >= 0.0 else ("—" if not bool(lc.on_self) else "")
		var parts: Array[String] = [String(lc.target), "%d dmg" % roundi(float(lc.damage))]
		if not knock_text.is_empty():
			parts.append(knock_text)
		_line(" · ".join(parts), y, UiStyle.SIZE_BODY, UiStyle.COLOR_TEXT)
		y += 17.0
		var shown := 0
		for e: Dictionary in lc.effects:
			if shown >= EFFECTS:
				break
			shown += 1
			var name := HatsuParts.part_name(HatsuParts.KIND_EFFECT, StringName(e.id))
			var level: String = HatsuParts.LEVEL_NAMES[clampi(int(e.level), 0, HatsuParts.LEVEL_NAMES.size() - 1)]
			if bool(e.lasting):
				var held := HatsuRangeStats.held(e, now)
				var running := float(e.end) < 0.0
				_line("%s  %s" % [name, level], y, UiStyle.SIZE_SMALL, UiStyle.COLOR_TEXT)
				_line("%.1f s%s" % [held, "" if running else " held"], y, UiStyle.SIZE_SMALL,
					UiStyle.COLOR_AURA if running else UiStyle.COLOR_DIM, WIDTH - PAD - 90, 90, HORIZONTAL_ALIGNMENT_RIGHT)
				var expected := maxf(float(e.expected), 0.1)
				var track := Rect2(PAD + 150, y - 6, 50, 3)
				_panel.draw_rect(track, UiStyle.COLOR_TRACK)
				_panel.draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(held / expected, 0.0, 1.0), track.size.y)),
					Color(UiStyle.COLOR_AURA, 0.85 if running else 0.4))
			else:
				_line("%s  %s" % [name, level], y, UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM)
			y += 15.0
		if (lc.effects as Array).size() > EFFECTS:
			_line("+%d more" % ((lc.effects as Array).size() - EFFECTS), y, UiStyle.SIZE_LABEL, UiStyle.COLOR_FAINT)
			y += 14.0
	y += 4.0
	_rule(y)
	y += 16.0
	# --- Session
	var t := stats.totals
	_label("SESSION", y)
	y += 17.0
	_line("%d casts · %d hits · %d dmg · %.0f AP" % [int(t.casts), int(t.hits), roundi(float(t.damage)), float(t.ap)], y,
		UiStyle.SIZE_SMALL, UiStyle.COLOR_TEXT)
	y += 16.0
	_line("%.2f dmg / AP · hidden %d · seen %d" % [stats.damage_per_ap(), int(t.hidden), int(t.seen)], y, UiStyle.SIZE_SMALL,
		UiStyle.COLOR_TEXT)
	y += 8.0
	# --- Recent casts
	if stats.casts.size() > 1:
		y += 10.0
		var from := maxi(0, stats.casts.size() - RECENT)
		for i in range(stats.casts.size() - 1, from - 1, -1):
			var c: Dictionary = stats.casts[i]
			var reach := "%.2f s" % float(c.contact_time) if float(c.contact_time) >= 0.0 else "—"
			_line(String(c.name), y, UiStyle.SIZE_LABEL, UiStyle.COLOR_DIM, PAD, 92)
			_line("%.0f AP  %s  %d dmg" % [HatsuRangeStats.ap_of(c), reach, roundi(float(c.damage))], y, UiStyle.SIZE_LABEL,
				UiStyle.COLOR_DIM, PAD + 94, 140)
			_line("hidden" if HatsuRangeStats.was_hidden(c) else "seen", y, UiStyle.SIZE_LABEL,
				UiStyle.COLOR_AURA if HatsuRangeStats.was_hidden(c) else UiStyle.COLOR_FAINT, WIDTH - PAD - 50, 50, HORIZONTAL_ALIGNMENT_RIGHT)
			y += 14.0
	# --- Note and keys
	if r.note_left > 0.0 and not r.note.is_empty():
		y += 6.0
		_line(r.note, y, UiStyle.SIZE_SMALL, Color(UiStyle.COLOR_WARN, clampf(r.note_left / 0.6, 0.0, 1.0)))
		y += 4.0
	y += 18.0
	var x := PAD
	var keys := [
		[Settings.hint(&"hatsu_range_reset", "Backspace"), "reset"],
		["%s %s" % [Settings.hint(&"hatsu_range_prev", "["), Settings.hint(&"hatsu_range_next", "]")], "design"],
		[Settings.hint(&"hatsu_range", "F3"), "range"],
	]
	for k: Array in keys:
		var w := UiStyle.draw_key_cap(_panel, _font, Vector2(x, y), k[0], UiStyle.SIZE_LABEL, 0.9)
		_panel.draw_string(_font, Vector2(x + w + 4, y), k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, UiStyle.COLOR_DIM)
		x += w + 10 + _font.get_string_size(k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL).x
	_height = y + PAD


## The worn design's cast strip: a key cap per move and what to do, wrapped
## to two lines. Returns the y below it.
func _draw_strip(d: HatsuDesign, y: float) -> float:
	for entry: Dictionary in HatsuGuide.cast_strip(d):
		var glyph := String(entry.glyph)
		var w := UiStyle.draw_key_cap(_panel, _font, Vector2(PAD, y), glyph, UiStyle.SIZE_LABEL, 0.9)
		var x := PAD + maxf(w, 22.0) + 6.0
		var lines := UiStyle.wrap(_font, String(entry.text), UiStyle.SIZE_SMALL, WIDTH - PAD - x, 2)
		for i in lines.size():
			_panel.draw_string(_font, Vector2(x, y), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL,
				UiStyle.COLOR_TEXT if i == 0 else UiStyle.COLOR_DIM)
			y += 15.0
		y += 4.0
	return y


func _user_type() -> int:
	var player := get_tree().get_first_node_in_group(&"player")
	var nen: Variant = player.get(&"nen") if player else null
	return (nen as NenController).nen_type if nen is NenController else 0
