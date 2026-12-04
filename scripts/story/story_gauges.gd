class_name StoryGauges
extends Control
## The lessons' instruments, drawn in the same quiet ink-and-aura style as
## the menus. One at a time, eased in and out:
## - BREATH: a guide circle swells and shrinks with the rhythm; a ring shows
##   how full your own breath (the held input) is, and the beads count breaths.
## - BALANCE: Ten. A bead (your aura's centre) drifts inside a ring; keep it
##   in the still zone. An arc around it fills with calm. In the forced
##   awakening a reserve arc drains on the outside with a heartbeat.
## - CLASH: Ren against the mentor: two pressures meet at a seam on a bar.
## - ROUNDS: pips for trial rounds, with a countdown arc. Optionally a depth
##   meter under them (a value against the line it has to pass, with a note
##   saying what that means right now), e.g. how deep In has settled.
## - PRACTICE: the same pips, hollow and marked "practice": nothing counts.

enum Mode { NONE, BREATH, BALANCE, CLASH, ROUNDS, PRACTICE }

const COLOR_TEXT := Color(0.94, 0.96, 1.0)
const COLOR_DIM := Color(0.62, 0.66, 0.74)
const COLOR_AURA := Color(0.86, 0.93, 1.0)
const COLOR_MENTOR := Color(0.62, 0.68, 1.0)
const COLOR_WARN := Color(1.0, 0.55, 0.42)

var mode := Mode.NONE
var caption := ""

# BREATH
var guide := 0.0
var breath := 0.0
var inhale := true
var breaths_done := 0
var breaths_total := 4
var session := 0
var sessions := 3
var quality := 0.0

# BALANCE
var dot := Vector2.ZERO
var still_zone := 0.32
var calm := 0.0
var reserve := 1.0
var show_reserve := false
var time_left := 0.0

# CLASH
var you := 0.0
var them := 0.0
var front := 0.0
var surge := false

# ROUNDS
var rounds_total := 3
var rounds_done := 0
var rounds_ok: Array[bool] = []
var countdown := 0.0
## Depth meter under the pips (ROUNDS / PRACTICE); < 0 hides it. 0..1.
var depth := -1.0
## Where the meter has to reach (a tick on the bar).
var depth_needed := 0.5
var depth_label := ""
## A short line under the meter (what it means right now).
var depth_note := ""
var _depth_shown := 0.0

var _shown := Mode.NONE
var _fade := 0.0
var _time := 0.0
var _beat := 0.0
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = get_theme_default_font()


func _process(delta: float) -> void:
	_time += delta
	if mode != _shown:
		_fade = move_toward(_fade, 0.0, delta * 5.0)
		if _fade <= 0.0:
			_shown = mode
	else:
		_fade = move_toward(_fade, 1.0 if mode != Mode.NONE else 0.0, delta * 3.0)
	if depth >= 0.0:
		_depth_shown = lerpf(_depth_shown, depth, 1.0 - exp(-12.0 * delta))
	if show_reserve and reserve < 0.5:
		_beat += delta * lerpf(1.2, 2.6, 1.0 - reserve * 2.0)
	queue_redraw()


func _draw() -> void:
	if _fade <= 0.001 or _shown == Mode.NONE:
		return
	var a := _fade * _fade * (3.0 - 2.0 * _fade)
	var view := get_viewport_rect().size
	# The body exercises sit beside the apprentice (framed in the middle).
	var centre := Vector2(view.x * 0.75, view.y * 0.5)
	match _shown:
		Mode.BREATH: _draw_breath(Vector2(view.x * 0.5, view.y * 0.3), a)
		Mode.BALANCE: _draw_balance(centre, a)
		Mode.CLASH: _draw_clash(Vector2(view.x * 0.5, view.y * 0.16), a)
		Mode.ROUNDS, Mode.PRACTICE: _draw_rounds(Vector2(view.x * 0.5, view.y * 0.14), a)
	if not caption.is_empty():
		var y := centre.y + 118.0
		var left := 0.0
		var width := view.x
		if _shown == Mode.BREATH:
			y = view.y * 0.3 + 118.0
			left = view.x * 0.5 - 300.0
			width = 600.0
		elif _shown == Mode.BALANCE:
			left = centre.x - 300.0
			width = 600.0
		elif _shown == Mode.CLASH:
			y = view.y * 0.16 + 56.0
		elif _shown == Mode.ROUNDS or _shown == Mode.PRACTICE:
			y = view.y * 0.14 + 46.0
		_text(Vector2(left, y), caption, 17, Color(COLOR_TEXT, 0.85 * a), width)
	if (_shown == Mode.ROUNDS or _shown == Mode.PRACTICE) and depth >= 0.0:
		_draw_depth(Vector2(view.x * 0.5, view.y * 0.14 + (82.0 if not caption.is_empty() else 50.0)), a)


func _draw_breath(c: Vector2, a: float) -> void:
	var r_max := 82.0
	var r_min := 30.0
	# Guide: a soft filled disc breathing.
	var g := r_min + (r_max - r_min) * guide
	draw_circle(c, r_max + 10.0, Color(0.03, 0.04, 0.06, 0.35 * a))
	draw_circle(c, g, Color(COLOR_AURA, 0.07 * a))
	_ring(c, g, 2.0, Color(COLOR_AURA, 0.55 * a))
	# Your breath: a brighter ring following the held input.
	var b := r_min + (r_max - r_min) * breath
	var match_color := COLOR_AURA.lerp(Color(1.0, 0.86, 0.6), 1.0 - quality)
	_ring(c, b, 4.0, Color(match_color, 0.9 * a))
	_ring(c, r_max + 10.0, 1.0, Color(COLOR_AURA, 0.12 * a))
	# Beads for the breaths of this session.
	for i in breaths_total:
		var angle := -PI * 0.5 + TAU * (i + 0.5) / breaths_total
		var p := c + Vector2(cos(angle), sin(angle)) * (r_max + 22.0)
		var filled := i < breaths_done
		draw_circle(p, 4.5, Color(COLOR_AURA, (0.9 if filled else 0.18) * a))
	_text(Vector2(c.x - 150.0, c.y - r_max - 40.0), "Session %d of %d" % [session + 1, sessions], 13, Color(COLOR_DIM, a), 300.0)
	_text(Vector2(c.x - 150.0, c.y + 8.0), "in" if inhale else "out", 18, Color(COLOR_TEXT, 0.7 * a), 300.0)


func _draw_balance(c: Vector2, a: float) -> void:
	var r := 74.0
	var shake := Vector2.ZERO
	if show_reserve and reserve < 0.35:
		shake = Vector2(sin(_time * 53.0), cos(_time * 47.0)) * (0.35 - reserve) * 6.0
	c += shake
	draw_circle(c, r + 18.0, Color(0.03, 0.04, 0.06, 0.4 * a))
	_ring(c, r, 1.5, Color(COLOR_AURA, 0.3 * a))
	# The still zone.
	var inside := dot.length() <= still_zone
	draw_circle(c, r * still_zone, Color(COLOR_AURA, (0.12 if inside else 0.05) * a))
	_ring(c, r * still_zone, 1.5, Color(COLOR_AURA, (0.7 if inside else 0.3) * a))
	# Calm arc.
	if calm > 0.001:
		draw_arc(c, r + 9.0, -PI * 0.5, -PI * 0.5 + TAU * calm, 72, Color(COLOR_AURA, 0.9 * a), 4.0, true)
	# Reserve arc (forced awakening): drains, reddens and beats when low.
	if show_reserve:
		var beat := pow(maxf(0.0, sin(_beat * TAU)), 8.0) if reserve < 0.5 else 0.0
		var color := COLOR_AURA.lerp(COLOR_WARN, clampf(1.0 - reserve * 1.6, 0.0, 1.0))
		draw_arc(c, r + 17.0, -PI * 0.5, -PI * 0.5 + TAU * reserve, 72, Color(color, (0.5 + 0.5 * beat) * a), 2.0 + 2.0 * beat, true)
		var seconds := "%d s" % ceili(time_left)
		_text(Vector2(c.x - 150.0, c.y - r - 38.0), seconds, 15, Color(color, 0.9 * a), 300.0)
	# The bead, with a short smoky tail.
	var p := c + dot.limit_length(1.15) * r
	draw_circle(p, 13.0, Color(COLOR_AURA, 0.12 * a))
	draw_circle(p, 7.0, Color(COLOR_AURA if inside else Color(1.0, 0.9, 0.8), 0.95 * a))


func _draw_clash(c: Vector2, a: float) -> void:
	var w := 520.0
	var h := 12.0
	var rect := Rect2(c - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	draw_rect(rect.grow(10), Color(0.03, 0.04, 0.06, 0.45 * a))
	# Seam: -1 = at your end (you're overwhelmed), +1 = at the mentor's.
	var seam_x := c.x + front * w * 0.5
	draw_rect(Rect2(rect.position, Vector2(seam_x - rect.position.x, h)), Color(COLOR_AURA, 0.75 * a))
	draw_rect(Rect2(Vector2(seam_x, rect.position.y), Vector2(rect.end.x - seam_x, h)), Color(COLOR_MENTOR, 0.55 * a))
	var flare := 0.6 + 0.4 * sin(_time * 30.0)
	draw_rect(Rect2(Vector2(seam_x - 2.0, rect.position.y - 8.0), Vector2(4.0, h + 16.0)), Color(1, 1, 1, flare * a))
	# Output columns at each end.
	_meter(Vector2(rect.position.x - 28.0, c.y), you, COLOR_AURA, a)
	_meter(Vector2(rect.end.x + 28.0, c.y), them, COLOR_MENTOR if not surge else Color(1.0, 0.8, 0.7), a)
	_text(Vector2(rect.position.x - 80.0, c.y - 40.0), "You", 13, Color(COLOR_DIM, a), 104.0)
	_text(Vector2(rect.end.x - 24.0, c.y - 40.0), "Mentor", 13, Color(COLOR_DIM, a), 104.0)
	# Your reserve, thin, under the bar.
	draw_rect(Rect2(Vector2(rect.position.x, rect.end.y + 12.0), Vector2(w * reserve, 3.0)), Color(COLOR_AURA, 0.5 * a))


func _meter(at: Vector2, value: float, color: Color, a: float) -> void:
	var h := 46.0
	draw_rect(Rect2(at - Vector2(5, h * 0.5), Vector2(10, h)), Color(1, 1, 1, 0.08 * a))
	draw_rect(Rect2(at + Vector2(-5, h * 0.5 - h * value), Vector2(10, h * value)), Color(color, 0.9 * a))


func _draw_rounds(c: Vector2, a: float) -> void:
	var spacing := 36.0
	var start := c.x - spacing * (rounds_total - 1) * 0.5
	var practice := _shown == Mode.PRACTICE
	if practice:
		_text(Vector2(c.x - 200.0, c.y - 24.0), "PRACTICE  ·  NOTHING COUNTS", 12, Color(COLOR_DIM, 0.9 * a), 400.0)
	for i in rounds_total:
		var p := Vector2(start + spacing * i, c.y)
		if i < rounds_ok.size():
			var color := Color(COLOR_AURA, 0.95 * a) if rounds_ok[i] else Color(COLOR_WARN, 0.8 * a)
			if practice:
				_ring(p, 8.0, 2.5, color)
			else:
				draw_circle(p, 8.0, color)
		else:
			_ring(p, 8.0, 1.5, Color(COLOR_AURA, 0.4 * a))
	if countdown > 0.0:
		var i := rounds_ok.size()
		if i < rounds_total:
			var p := Vector2(start + spacing * i, c.y)
			draw_arc(p, 14.0, -PI * 0.5, -PI * 0.5 + TAU * countdown, 32, Color(COLOR_AURA, 0.8 * a), 2.0, true)


## A horizontal meter: the value, a tick where it has to reach, a label on
## the left and a note under it.
func _draw_depth(c: Vector2, a: float) -> void:
	var w := 300.0
	var h := 8.0
	var rect := Rect2(c.x - w * 0.5, c.y, w, h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.04, 0.06, 0.5 * a)
	bg.set_corner_radius_all(10)
	draw_style_box(bg, rect.grow_individual(22, 30, 22, 36))
	draw_rect(rect, Color(1, 1, 1, 0.1 * a))
	var value := clampf(_depth_shown, 0.0, 1.0)
	var past := value >= depth_needed
	var fill := COLOR_AURA if past else COLOR_AURA.lerp(COLOR_WARN, 0.45)
	draw_rect(Rect2(rect.position, Vector2(w * value, h)), Color(fill, 0.9 * a))
	var tick_x := rect.position.x + w * clampf(depth_needed, 0.0, 1.0)
	draw_line(Vector2(tick_x, rect.position.y - 6.0), Vector2(tick_x, rect.end.y + 6.0), Color(1, 1, 1, 0.9 * a), 2.0)
	_text(Vector2(rect.position.x - 4.0, rect.position.y - 8.0), depth_label, 12, Color(COLOR_DIM, a), w * 0.6, HORIZONTAL_ALIGNMENT_LEFT)
	_text(Vector2(rect.position.x + w * 0.4 + 4.0, rect.position.y - 8.0), "%d%%" % roundi(value * 100.0), 12,
		Color(COLOR_TEXT if past else COLOR_DIM, a), w * 0.6, HORIZONTAL_ALIGNMENT_RIGHT)
	if not depth_note.is_empty():
		_text(Vector2(c.x - 260.0, rect.end.y + 20.0), depth_note, 14, Color(COLOR_TEXT if past else COLOR_WARN.lerp(COLOR_TEXT, 0.4), a), 520.0)


func _ring(c: Vector2, r: float, width: float, color: Color) -> void:
	draw_arc(c, r, 0.0, TAU, 96, color, width, true)


func _text(at: Vector2, text: String, size: int, color: Color, width: float,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	draw_string_outline(_font, at, text, align, width, size, 4, Color(0, 0, 0, 0.35 * color.a))
	draw_string(_font, at, text, align, width, size, color)
