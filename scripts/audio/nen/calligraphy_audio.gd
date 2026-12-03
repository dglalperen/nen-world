class_name CalligraphyAudio
extends Node
## The calligraphy reveal's sounds, timed off the reveal's own clock: the
## washi unrolling, one brush stroke per character as the ink is laid down,
## and the seal pressed in when it lands.

var reveal: Control
var _last_time := -1.0
var _strokes_done := 0
var _unrolled := false
var _sealed := false


static func attach(reveal_: Control) -> CalligraphyAudio:
	var existing := reveal_.get_node_or_null(^"CalligraphyAudio") as CalligraphyAudio
	if existing:
		return existing
	var node := CalligraphyAudio.new()
	node.name = "CalligraphyAudio"
	node.reveal = reveal_
	reveal_.add_child(node)
	return node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	if reveal == null:
		return
	var t: float = reveal.get(&"_time")
	if t < 0.0:
		_last_time = t
		return
	# A new reveal started (the clock went back to the start).
	if _last_time < 0.0 or t < _last_time:
		_strokes_done = 0
		_unrolled = false
		_sealed = false
	_last_time = t
	var chars: int = reveal.get(&"_chars")
	var delay: float = reveal.get(&"brush_delay")
	var per_char: float = reveal.get(&"seconds_per_character")
	var brush_end := delay + per_char * chars
	if not _unrolled:
		_unrolled = true
		NenSfx.play(&"cal_unroll")
	# Each character's stroke starts as its brushing begins.
	while _strokes_done < chars and t >= delay + per_char * _strokes_done:
		NenSfx.play(&"cal_brush", null, randf_range(-1.5, 0.0), randf_range(0.94, 1.06) * 0.55 / maxf(per_char, 0.1))
		_strokes_done += 1
	# The seal drops in over brush_end + 0.8 .. 1.05 and lands at the end.
	if not _sealed and t >= brush_end + 1.0:
		_sealed = true
		NenSfx.play(&"cal_seal")
