class_name NenEffectCaption
extends Label3D
## The word over a body when an ability takes hold of it ("BOUND · DRAINED",
## "+18", "SEALED"): pops in, holds, rises a little and fades, in the aura's
## white touched by the ability's property. A newer caption on the same body
## pushes the older one up, so a flurry reads as a column.

const LIFETIME := 1.5
const FADE_FROM := 0.9

static var _live: Array[NenEffectCaption] = []

var _age := 0.0
var _base := 1.0
var _tint := Color.WHITE
var _lift := 0.0
var _bump := 0.0
var _see := 1.0


## `big` for the main word of a moment (a swap, a seal), small for refreshes.
static func spawn(near: Node, point: Vector3, words: String, tint: Color, big := false) -> NenEffectCaption:
	var root := NenFx.scene_root(near)
	if root == null or words.is_empty() or NenFx.see < NenFx.SEE_MIN:
		return null # Hidden by In: nothing to read.
	var c := NenEffectCaption.new()
	c.text = words
	c._see = NenFx.see
	c._tint = Color(lerpf(1.0, tint.r, 0.6), lerpf(1.0, tint.g, 0.6), lerpf(1.0, tint.b, 0.6))
	c._base = 1.15 if big else 0.9
	root.add_child(c)
	c.global_position = point
	for other in _live:
		if is_instance_valid(other) and other.global_position.distance_to(point) < 0.6:
			other._bump += 0.17
	_live.append(c)
	return c


func _ready() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	fixed_size = false
	pixel_size = 0.0021
	font_size = 56
	outline_size = 14
	outline_modulate = Color(0.0, 0.0, 0.0, 0.62)
	render_priority = 11
	outline_render_priority = 10
	double_sided = true
	modulate = Color(_tint.r * 1.25, _tint.g * 1.25, _tint.b * 1.25, 0.0)
	scale = Vector3.ONE * _base * 0.6


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		_live.erase(self)
		queue_free()
		return
	# Pop: overshoot then settle, rise slowly, fade at the end.
	var pop := minf(_age / 0.12, 1.0)
	var settle := 1.0 + 0.18 * sin(minf(_age / 0.3, 1.0) * PI) * (1.0 - minf(_age / 0.3, 1.0))
	scale = Vector3.ONE * _base * lerpf(0.6, 1.0, pop) * settle
	var step := 0.22 * delta * (1.0 - _age / LIFETIME) + minf(_bump, 3.0 * delta)
	_bump -= minf(_bump, 3.0 * delta)
	global_position += Vector3.UP * step
	var a := pop * (1.0 - smoothstep(FADE_FROM, LIFETIME, _age)) * _see
	modulate.a = a
	outline_modulate.a = 0.62 * a


func _exit_tree() -> void:
	_live.erase(self)
