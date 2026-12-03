class_name DummyAudio
extends Node
## The training dummy's body sounds, read from its spring simulation:
## - a hit (a jump in the body's angular speed) sets the steel coil ringing,
##   louder the harder it was jolted;
## - every turn of the wobble (the swing reversing) creaks the wood and
##   canvas, quieter as the swing dies down;
## - reaching the rubber bumper at full tilt thumps;
## - going down (its nodes slamming shut) slumps, and the tell before each
##   Ryu shift is a faint shiver of aura moving inside it.

## Angular speed jump (rad/s) that counts as a hit on the coil.
const HIT_JUMP := 0.5
## Tilt (rad) below which a turnaround is too small to creak.
const CREAK_MIN_TILT := 0.06
const CREAK_GAP := 0.14

var dummy: Node3D
var _prev_vel := Vector3.ZERO
var _prev_speed := 0.0
var _was_bumped := false
var _was_down := false
var _was_telling := false
var _creak_cooldown := 0.0
var _spring_cooldown := 0.0
var _peak_tilt := 0.0


static func attach(dummy_: Node3D) -> DummyAudio:
	var node := DummyAudio.new()
	node.name = "DummyAudio"
	node.dummy = dummy_
	dummy_.add_child(node)
	return node


func _physics_process(delta: float) -> void:
	if dummy == null:
		return
	var tilt: Vector3 = dummy.get(&"_tilt")
	var vel: Vector3 = dummy.get(&"_tilt_vel")
	var twist_vel: float = dummy.get(&"_twist_vel")
	var max_tilt: float = dummy.get(&"max_tilt")
	var speed := vel.length() + absf(twist_vel) * 0.15
	_creak_cooldown -= delta
	_spring_cooldown -= delta
	var amount := tilt.length()
	var rest: Vector3 = dummy.get(&"_rest_tilt")
	_peak_tilt = maxf(_peak_tilt, (tilt - rest).length())

	var jump := speed - _prev_speed
	if jump > HIT_JUMP and _spring_cooldown <= 0.0:
		var s := clampf(jump / 3.0, 0.0, 1.0)
		NenSfx.play(&"dummy_spring", _spring_point(), NenSfx.strength_db(s, 14.0), 1.08 - 0.16 * s)
		_spring_cooldown = 0.12
		_creak_cooldown = 0.06

	# The swing turning round: velocity reverses against the last frame's.
	if vel.dot(_prev_vel) < 0.0 and _creak_cooldown <= 0.0 and _peak_tilt > CREAK_MIN_TILT:
		var s := clampf(_peak_tilt / (max_tilt * 0.6), 0.0, 1.0)
		NenSfx.play(&"dummy_creak", _spring_point(), NenSfx.strength_db(s, 16.0), randf_range(0.9, 1.12))
		_creak_cooldown = CREAK_GAP
		_peak_tilt = 0.0

	var bumped := amount > max_tilt * 0.97
	if bumped and not _was_bumped:
		NenSfx.play(&"dummy_bump", dummy.global_position + Vector3.UP * 0.5)
	_was_bumped = bumped

	var down: bool = dummy.get(&"is_down")
	if down and not _was_down:
		NenSfx.play(&"dummy_down", dummy.global_position + Vector3.UP * 1.0)
	_was_down = down

	var telling: bool = float(dummy.get(&"_tell")) > 0.0
	if telling and not _was_telling:
		NenSfx.play(&"dummy_shift", dummy.global_position + Vector3.UP * 1.1)
	_was_telling = telling

	_prev_vel = vel
	_prev_speed = speed


func _spring_point() -> Vector3:
	return dummy.global_position + Vector3.UP * 0.3
