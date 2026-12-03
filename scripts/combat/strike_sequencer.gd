class_name StrikeSequencer
extends RefCounted
## Decides which strike plays and when: alternates jab and cross inside a short
## combo window, buffers a press made during a strike, and throws Ko instead
## when the fist is charged. Pure logic, unit-tested in tests/test_combat.gd.

## A press is remembered this long while the current strike can't be chained yet.
const BUFFER_TIME := 0.3
## After a strike ends, a press within this window continues the string.
const COMBO_WINDOW := 0.45
## Fraction of the recovery after which a buffered press cuts into the next strike.
const CHAIN_AT := 0.3
## Ko charge (0..1) needed for a press to throw the Ko strike.
const KO_MIN_CHARGE := 0.15

var jab := StrikeMove.jab()
var cross := StrikeMove.cross()
var ko := StrikeMove.ko()

var current: StrikeMove = null
## Seconds into the current strike.
var time := 0.0
## Strikes thrown in the current string.
var combo := 0
var _last: StrikeMove = null
var _buffer := 0.0
var _since_end := INF


## Registers an attack press.
func press() -> void:
	_buffer = BUFFER_TIME


## Advances time. Returns the strike that started this step, or null.
func step(delta: float, ko_charge: float) -> StrikeMove:
	if current:
		time += delta
		if time >= current.duration:
			current = null
			_since_end = 0.0
	else:
		_since_end += delta
	_buffer = maxf(0.0, _buffer - delta)
	if _buffer > 0.0 and can_start():
		_buffer = 0.0
		return _start(ko_charge)
	return null


func can_start() -> bool:
	if current == null:
		return true
	return time >= current.recover_start + current.recover * CHAIN_AT


func cancel() -> void:
	if current:
		current = null
		_since_end = 0.0
	_buffer = 0.0


func _start(ko_charge: float) -> StrikeMove:
	var chaining := current != null or _since_end <= COMBO_WINDOW
	var next: StrikeMove
	if ko_charge >= KO_MIN_CHARGE:
		next = ko
		combo = 0
	elif chaining and _last == jab:
		next = cross
		combo += 1
	else:
		next = jab
		combo = combo + 1 if chaining else 0
	_last = next
	current = next
	time = 0.0
	return next
