class_name StrikeSequencer
extends RefCounted
## Decides which strike plays and when: strings lights (jab, cross, lead hook)
## inside a short combo window, turns a heavy press into a power straight from
## neutral or an uppercut finisher at the end of a string, buffers a press made
## during a strike (the last press wins), and throws Ko instead when the fist
## is charged. Pure logic, unit-tested in tests/test_combat.gd.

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
var hook := StrikeMove.hook()
var heavy := StrikeMove.heavy_straight()
var uppercut := StrikeMove.uppercut()

var current: StrikeMove = null
## Seconds into the current strike.
var time := 0.0
## Strikes thrown in the current string.
var combo := 0
var _last: StrikeMove = null
var _buffer := 0.0
var _buffer_heavy := false
var _since_end := INF


## Registers an attack press (`heavy_` for the heavy button).
func press(heavy_ := false) -> void:
	_buffer = BUFFER_TIME
	_buffer_heavy = heavy_


## True while a press is waiting for the current strike to reach its chain point.
func has_buffered() -> bool:
	return _buffer > 0.0


## The move object for a StrikeMove.Kind (multiplayer puppets, replays); null if unknown.
func move_of_kind(kind: int) -> StrikeMove:
	match kind:
		StrikeMove.Kind.JAB: return jab
		StrikeMove.Kind.CROSS: return cross
		StrikeMove.Kind.KO: return ko
		StrikeMove.Kind.HOOK: return hook
		StrikeMove.Kind.HEAVY: return heavy
		StrikeMove.Kind.UPPERCUT: return uppercut
	return null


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
	_buffer_heavy = false


func _start(ko_charge: float) -> StrikeMove:
	var chaining := current != null or _since_end <= COMBO_WINDOW
	var next: StrikeMove
	if ko_charge >= KO_MIN_CHARGE:
		next = ko
		combo = 0
	elif _buffer_heavy:
		# A heavy ends a string of lights as an uppercut; from neutral (or
		# after another heavy) it is the planted power straight.
		next = uppercut if chaining and _last != null and not _last.heavy else heavy
		combo = combo + 1 if chaining else 0
	elif chaining and _last == jab:
		next = cross
		combo += 1
	elif chaining and _last == cross:
		next = hook
		combo += 1
	else:
		next = jab
		combo = combo + 1 if chaining else 0
	_buffer_heavy = false
	_last = next
	current = next
	time = 0.0
	return next
