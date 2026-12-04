class_name HatsuSealScroll
extends CalligraphyReveal
## Sealing a Hatsu: the type reveal's washi unrolls and the ability's own name
## is brushed onto it in sumi ink (CalligraphyReveal's paper and ink), its
## category and form settle in beneath, the red seal is pressed. Then the
## sheet rolls up from both edges toward the middle until it is one closed
## scroll, a red cord is wound round it, a 発 seal is stamped onto the cord,
## and `pulse` fires (the builder sends a ring of aura out across the screen).
## Then it fades.

signal pulse

const ROLL_TIME := 0.95
const CORD_TIME := 0.32
const STAMP_DELAY := 0.4
const STAMP_TIME := 0.22
const AFTER_PULSE := 1.5
## Seconds over which the whole name is brushed, however long it is.
const BRUSH_SECONDS := 2.4

var _clip: Control
var _holder: Control
var _brush_strokes := 0
var _played := {}
var _ink_font := SystemFont.new()


func _ready() -> void:
	hold_time = 1.5
	fade_time = 0.7
	super._ready()
	_ink_font.font_names = PackedStringArray(HatsuInk.KANJI_FONTS)
	# Everything written on the sheet goes behind a clip that narrows as the
	# sheet rolls up, so the ink is rolled away with the paper.
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.size = PAPER_SIZE
	add_child(_clip)
	_holder = Control.new()
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.size = PAPER_SIZE
	_clip.add_child(_holder)
	for node: Control in [_ink, _name_label, _sign_label, _seal]:
		node.reparent(_holder, false)


## Brushes `text` (the ability's name) with `title` and `line` beneath.
func play_name(text: String, title: String, line: String) -> void:
	var written := text.strip_edges()
	_chars = maxi(1, written.length())
	_kanji_label.text = written
	# Fit the name across the sheet: a long name is written smaller.
	var font_size := KANJI_RENDER_SIZE
	var w := _kanji_font.get_string_size(written, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var room := KANJI_VIEWPORT.x * 0.9
	if w > room:
		font_size = maxi(40, int(font_size * room / w))
		w = _kanji_font.get_string_size(written, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_kanji_label.add_theme_font_size_override("font_size", font_size)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var x0 := (KANJI_VIEWPORT.x - w) * 0.5 / KANJI_VIEWPORT.x
	var h := clampf(font_size * 1.1 / KANJI_VIEWPORT.y, 0.2, 0.8) * 0.5
	_ink_material.set_shader_parameter("text_rect", Vector4(x0, 0.5 - h, 1.0 - x0, 0.5 + h))
	_ink_material.set_shader_parameter("chars", float(_chars))
	seconds_per_character = clampf(BRUSH_SECONDS / _chars, 0.12, 0.55)
	_name_label.text = title.to_upper()
	_sign_label.text = line
	_brush_strokes = 0
	_played.clear()
	_time = 0.0
	_done_emitted = false
	visible = true
	_apply()


func roll_start() -> float:
	return _brush_end() + 1.05 + hold_time


func closed_at() -> float:
	return roll_start() + ROLL_TIME


func stamped_at() -> float:
	return closed_at() + STAMP_DELAY + STAMP_TIME


func duration() -> float:
	return stamped_at() + AFTER_PULSE + fade_time


func _process(delta: float) -> void:
	if _time < 0.0:
		return
	super._process(delta)
	if _time < 0.0:
		return
	_sounds()


func _sounds() -> void:
	var t := _time
	_once(&"unroll", t >= 0.0, func() -> void: NenSfx.play(&"cal_unroll"))
	# A stroke of the brush every third of a second while the name is written.
	var brush_len := _brush_end() - brush_delay
	var strokes := maxi(1, ceili(brush_len / 0.34))
	while _brush_strokes < strokes and t >= brush_delay + brush_len * _brush_strokes / strokes:
		NenSfx.play(&"cal_brush", null, randf_range(-1.5, 0.0), randf_range(0.94, 1.06))
		_brush_strokes += 1
	_once(&"seal", t >= _brush_end() + 1.0, func() -> void: NenSfx.play(&"cal_seal"))
	_once(&"roll", t >= roll_start(), func() -> void: NenSfx.play(&"cal_unroll", null, -2.0, 0.78))
	_once(&"cord", t >= closed_at() + 0.05, func() -> void: NenSfx.play(&"cal_brush", null, -4.0, 0.7))
	_once(&"stamp", t >= stamped_at(), func() -> void:
		NenSfx.play(&"cal_seal", null, 3.0, 0.85)
		StorySounds.play(&"bell", -7.0)
		NenSfx.play(&"ren_burst", null, -12.0, 1.15)
		pulse.emit())


func _once(key: StringName, ready_now: bool, action: Callable) -> void:
	if ready_now and not _played.has(key):
		_played[key] = true
		action.call()


func _apply() -> void:
	super._apply()
	var roll := _ease_in_out(_window(_time, roll_start(), closed_at()))
	var open := 1.0
	if _time < unroll_time:
		open = _ease_out(_window(_time, 0.0, unroll_time))
	open *= 1.0 - roll
	if roll > 0.0:
		_paper_material.set_shader_parameter("open", open)
	var x0 := PAPER_SIZE.x * (1.0 - open) * 0.5
	_clip.position = Vector2(x0, 0)
	_clip.size = Vector2(PAPER_SIZE.x * open, PAPER_SIZE.y)
	_holder.position = Vector2(-x0, 0)


func _draw() -> void:
	if _time < 0.0:
		return
	var t := _time
	var fade := 1.0 - _window(t, duration() - fade_time, duration())
	var roll := _ease_in_out(_window(t, roll_start(), closed_at()))
	var open := _ease_out(_window(t, 0.0, unroll_time)) * (1.0 - roll)
	var w := PAPER_SIZE.x * open
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0, 0, 0, 0.0)
	shadow.shadow_color = Color(0, 0, 0, 0.35 * fade)
	shadow.shadow_size = 22
	shadow.shadow_offset = Vector2(0, 8)
	draw_style_box(shadow, Rect2(Vector2((PAPER_SIZE.x - w) * 0.5 + 10, 12), Vector2(maxf(w - 20, 0.0), PAPER_SIZE.y - 24)))
	if roll <= 0.0:
		return
	# The two rolls, fattening as they take up the sheet, meeting in the middle.
	var thick := lerpf(10.0, 30.0, roll)
	var cx := PAPER_SIZE.x * 0.5
	var left := cx - w * 0.5
	var right := cx + w * 0.5
	if roll < 1.0:
		_draw_roll(left - thick * 0.5, thick, fade)
		_draw_roll(right + thick * 0.5, thick, fade)
	else:
		_draw_roll(cx, thick * 2.0, fade)
	# The cord: wound round the middle of the closed scroll.
	var cord := _ease_out(_window(t, closed_at() + 0.05, closed_at() + 0.05 + CORD_TIME))
	if cord > 0.0:
		var band_w := thick * 2.0 + 8.0
		var band := Rect2(cx - band_w * 0.5, PAPER_SIZE.y * 0.5 - 7.0 * cord, band_w, 14.0 * cord)
		draw_rect(band, Color(0.6, 0.1, 0.08, fade))
		draw_rect(Rect2(band.position + Vector2(0, band.size.y * 0.15), Vector2(band.size.x, 1.5)), Color(0.9, 0.4, 0.3, 0.6 * fade))
		# The knot's tails, hanging.
		for side: float in [-1.0, 1.0]:
			var from := Vector2(cx + side * band_w * 0.3, PAPER_SIZE.y * 0.5 + 6.0)
			draw_line(from, from + Vector2(side * 9.0, 34.0) * cord, Color(0.6, 0.1, 0.08, fade), 3.0, true)
	# The 発 seal, dropped onto the cord with a little bounce.
	var stamp_t := _window(t, closed_at() + STAMP_DELAY, stamped_at())
	if stamp_t > 0.0:
		var since := t - stamped_at()
		var bounce := 1.0 + 0.08 * sin(clampf(since * 16.0, 0.0, PI))
		var side := 56.0 * lerpf(1.7, 1.0, _ease_out(stamp_t)) * bounce
		var at := Vector2(cx, PAPER_SIZE.y * 0.5) - Vector2.ONE * side * 0.5
		var box := StyleBoxFlat.new()
		box.bg_color = Color(SEAL_RED, 0.95 * minf(stamp_t * 3.0, 1.0) * fade)
		box.set_corner_radius_all(6)
		draw_style_box(box, Rect2(at, Vector2.ONE * side))
		draw_rect(Rect2(at, Vector2.ONE * side).grow(-side * 0.08), Color(0.98, 0.9, 0.84, 0.75 * fade), false, 1.6)
		draw_string(_ink_font, at + Vector2(0, side * 0.76), "発", HORIZONTAL_ALIGNMENT_CENTER, side, int(side * 0.66),
			Color(0.99, 0.94, 0.88, fade))


## A rolled-up length of washi, seen from the side: a shaded cylinder with
## dark wooden knobs at both ends.
func _draw_roll(centre_x: float, thick: float, fade: float) -> void:
	var top := 10.0
	var bottom := PAPER_SIZE.y - 10.0
	var bands := 9
	for i in bands:
		var k := (i + 0.5) / bands
		# Lit from the upper left: bright on one side, falling into shadow.
		var light := 0.7 + 0.3 * sin(k * PI) - 0.18 * k
		var x := centre_x - thick * 0.5 + thick * float(i) / bands
		draw_rect(Rect2(x, top, thick / bands + 0.6, bottom - top), Color(0.94 * light, 0.915 * light, 0.85 * light, fade))
	# The edge of the paper spiral on the rolls' ends.
	draw_line(Vector2(centre_x - thick * 0.5, top), Vector2(centre_x + thick * 0.5, top), Color(0.55, 0.5, 0.42, fade), 1.4, true)
	draw_line(Vector2(centre_x - thick * 0.5, bottom), Vector2(centre_x + thick * 0.5, bottom), Color(0.55, 0.5, 0.42, fade), 1.4, true)
	for end_y: float in [top - 9.0, bottom + 1.0]:
		var knob := Rect2(centre_x - thick * 0.32, end_y, thick * 0.64, 8.0)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.2, 0.12, 0.08, fade)
		box.set_corner_radius_all(3)
		draw_style_box(box, knob)


static func _ease_in_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
