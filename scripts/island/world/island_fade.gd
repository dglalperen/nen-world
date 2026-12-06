class_name IslandFade
extends CanvasLayer
## The crossing's fade: the screen goes to a soft black before the ferry
## changes scene, and the new scene opens out of it. Nothing pops: both ways
## ease over the crossing's time.

const OUT_TIME := 0.9
const IN_TIME := 1.4

var _rect: ColorRect
var _from := 0.0
var _to := 1.0
var _time := 0.0
var _length := OUT_TIME
var _done: Callable


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.color = Color(0.01, 0.012, 0.02, _from)
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)


## Fades to black under `parent`, then calls `done`.
static func fade_out(parent: Node, done: Callable) -> IslandFade:
	var f := IslandFade.new()
	f._from = 0.0
	f._to = 1.0
	f._length = OUT_TIME
	f._done = done
	parent.add_child(f)
	return f


## Opens the scene out of black.
static func fade_in(parent: Node) -> IslandFade:
	var f := IslandFade.new()
	f._from = 1.0
	f._to = 0.0
	f._length = IN_TIME
	parent.add_child(f)
	return f


func _process(delta: float) -> void:
	_time += delta
	var t := clampf(_time / _length, 0.0, 1.0)
	var e := t * t * (3.0 - 2.0 * t)
	_rect.color.a = lerpf(_from, _to, e)
	if t >= 1.0:
		set_process(false)
		if _done.is_valid():
			_done.call()
		elif _to <= 0.0:
			queue_free()
		else:
			# A fade to black whose follow-up is gone (its owner was freed)
			# must not leave the screen black: open back up instead.
			push_warning("IslandFade: the crossing's callback was freed; fading back in")
			_from = _rect.color.a
			_to = 0.0
			_time = 0.0
			_length = IN_TIME
			set_process(true)
