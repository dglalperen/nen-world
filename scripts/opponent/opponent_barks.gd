class_name OpponentBarks
extends Node3D
## Short spoken lines over the sparring partner's head, in her voice (two
## winters ahead of you, teasing, kind underneath). Never chatter: a line
## needs a moment of its own (a catch, a counter, a hard hit), and she keeps
## quiet for a while after each, with a cap per bout.
##
## Separate from the lines: call(name, u) shows a move's name being spoken
## (her Spoken Name limitation), larger, drawn out as she says it. That is a
## telegraph, so it always shows.

## Seconds of quiet after any line, and before the same moment is voiced again.
const QUIET := 4.5
const SAME_AGAIN := 14.0
## Most lines in one bout (calls of a move's name don't count).
const PER_BOUT := 7
const HOLD := 2.2
const FADE := 0.35
const HEIGHT := 2.12

const LINES := {
	&"bow_in": ["Don't hold back.", "Eyes on my hands, not my face.", "Again? Good."],
	&"line_caught": ["Caught you.", "Sticky, isn't it?", "Come here."],
	&"line_guarded": ["Hm. Forearms. Smart.", "You took the gum on your guard."],
	&"line_dodged": ["Quick.", "Missed? Fine."],
	&"cocoon": ["Careful what you hit.", "I said its name. You weren't listening."],
	&"break_bind": ["Not today!", "That won't hold me."],
	&"compelled": ["Let... go...!", "Ugh, my legs!"],
	&"counter_ko": ["I can see that Ko from here.", "All in one fist again?"],
	&"counter_in": ["Hiding it? I'll look.", "In won't work twice."],
	&"counter_field": ["I'm not stepping in that.", "Keep your field."],
	&"counter_ranged": ["Same angle again?", "I've seen that one."],
	&"counter_guard": ["Guard up after you swing!", "There's the gap."],
	&"read_you": ["Saw that one coming.", "You did that last time too.", "I know that one now."],
	&"remember_you": ["I remember how you fight.", "I've been thinking about your last bout."],
	&"hit_hard": ["Ow. Good one.", "That one I felt."],
	&"yield": ["I yield. That was good.", "Enough, enough. You win."],
	&"won": ["Breathe. Then again.", "Rest a moment."],
	&"tier_up": ["Next time I won't go easy.", "I learned something too."],
	# The third Adept win in free training (PartnerProgress): she stops pacing herself.
	&"ask_real": ["Three times now. Next one, no training pace. A real bout.",
		"All right, I've been pacing myself. Next time I won't. Fight me properly."],
	# Bowing in to one of those real bouts.
	&"bow_in_real": ["No pacing. Here I come.", "This one counts. Ready?"],
}

## The lines it draws from (Tsumugi's LINES; a wanderer brings its own).
var lines: Dictionary = LINES
## Raised over something else shown at head height (the bow-in prompt), metres.
var lift := 0.0
## Optional screen-space voice (a Node3D with `text`, e.g. the island's
## IslandPrompt): when set, lines show there instead of the world label,
## which grows huge with the camera close and shrinks to a smudge far off.
## Duck-typed so the valley's barks don't depend on the island. Null keeps
## the Label3D (the valley's look).
var voice: Node3D
var _label: Label3D
var _call: Label3D
var _age := 99.0
var _call_age := 99.0
var _call_u := 0.0
var _quiet := 0.0
var _said := {}
var _count := 0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
## The last line shown (tests).
var last_line := ""
var last_key: StringName = &""


func _ready() -> void:
	_rng.randomize()
	_label = _make_label(30, 0.0021)
	_call = _make_label(40, 0.0026)
	# The 「」 round a called move name are CJK glyphs: the default font has none.
	var font := SystemFont.new()
	font.font_names = PackedStringArray(UiStyle.KANJI_FONTS)
	font.font_weight = 600
	_call.font = font
	_call.modulate = Color(1.0, 0.97, 0.88, 0.0)
	_call.outline_modulate = Color(0.05, 0.04, 0.03, 0.0)


func _make_label(size: int, pixel: float) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.font_size = size
	l.pixel_size = pixel
	l.outline_size = 12
	l.outline_modulate = Color(0.04, 0.04, 0.05, 0.0)
	l.modulate = Color(0.96, 0.95, 0.92, 0.0)
	l.position = Vector3(0, HEIGHT, 0)
	l.render_priority = 2
	l.visible = false
	add_child(l)
	return l


## A new bout: the count starts again.
func reset() -> void:
	_count = 0
	_said.clear()
	_quiet = 0.0


## True if a line for `key` would be voiced now.
func can_say(key: StringName, force := false) -> bool:
	if not lines.has(key):
		return false
	if force:
		return true
	if _quiet > 0.0 or _count >= PER_BOUT:
		return false
	return _clock - float(_said.get(key, -INF)) >= SAME_AGAIN


## Says a line for the moment `key` (unless it should keep quiet). Returns it ("" if not).
func say(key: StringName, force := false) -> String:
	if not can_say(key, force):
		return ""
	var options: Array = lines[key]
	var line: String = options[_rng.randi() % options.size()]
	_said[key] = _clock
	_quiet = QUIET
	_count += 1
	last_line = line
	last_key = key
	_age = 0.0
	if voice:
		voice.set(&"text", line)
		voice.visible = true
	elif _label:
		_label.text = line
		_label.visible = true
	return line


## Shows a move's name being spoken, `u` 0..1 through the chant (< 0 hides it).
func call_name(move_name: String, u: float) -> void:
	if _call == null:
		return
	if u < 0.0 or move_name.is_empty():
		if _call_age > 90.0:
			return
		_call_u = -1.0
		return
	if _call_u < 0.0 or _call.text.is_empty() or _call_age > 90.0:
		_call_age = 0.0
	_call_u = u
	# Drawn out letter by letter as it is said, then held whole.
	var n := ceili(move_name.length() * clampf(u * 1.25, 0.0, 1.0))
	_call.text = "「%s」" % move_name.substr(0, maxi(n, 1))
	_call.visible = true


func _process(delta: float) -> void:
	_clock += delta
	_quiet = maxf(0.0, _quiet - delta)
	_age += delta
	if voice and voice.visible and _age > HOLD:
		voice.visible = false # It fades itself out.
	if _label and _label.visible:
		var a := smoothstep(0.0, 0.15, _age) * (1.0 - smoothstep(HOLD, HOLD + FADE, _age))
		_label.modulate.a = a
		_label.outline_modulate.a = a * 0.85
		_label.position.y = HEIGHT + lift + 0.06 * smoothstep(0.0, 0.4, _age) + (0.2 if _call.visible else 0.0)
		if _age > HOLD + FADE:
			_label.visible = false
	if _call and _call.visible:
		if _call_u >= 0.0:
			_call_age = minf(_call_age + delta, 90.0)
			var a := smoothstep(0.0, 0.1, _call_age)
			_call.modulate.a = a
			_call.outline_modulate.a = a * 0.9
			_call.position.y = HEIGHT + lift - 0.1
		else:
			# Spoken: it lingers a beat, then goes.
			_call.modulate.a = move_toward(_call.modulate.a, 0.0, delta * 2.5)
			_call.outline_modulate.a = _call.modulate.a * 0.9
			if _call.modulate.a <= 0.0:
				_call.visible = false
				_call.text = ""
				_call_age = 99.0
