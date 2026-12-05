class_name StrikeSequencer
extends RefCounted
## Decides which strike plays and when: strings lights (jab, cross, lead hook)
## inside a short combo window, turns a heavy press into a power straight from
## neutral or an uppercut finisher at the end of a string, buffers a press made
## during a strike (the last press wins), and throws Ko instead when the fist
## is charged. Pure logic, unit-tested in tests/test_combat.gd and
## tests/test_moveset.gd.
##
## Kicks have their own press: a low kick from neutral (a roundhouse when
## stepping forward into it), a roundhouse when chained after a light (jab,
## cross, kick: the classic punch-punch-kick), an axe kick after a roundhouse
## or on a heavy kick press. Strike and kick together grab. Context changes the
## move: in the air a strike is the air strike and a kick or heavy the stomp;
## during or just after an aura step any strike is the dash-in strike.
##
## A move that misses everything gets extra recovery (`mark_whiff`), stretched
## over its own recovery so the pose slows instead of freezing (`pose_time`).
##
## Cancel rules (the readable, fighting-game kind):
## - Every press is buffered for BUFFER_TIME (a press slightly early still
##   comes out; one far too early is dropped, so mashing isn't rewarded).
## - Hit-confirm: once the current move has touched something (`mark_landed`,
##   a hit or a block), a buffered press that goes *up* the chain cuts in from
##   the end of the move's active frames: light -> light, kick or heavy;
##   kick -> kick (roundhouse into axe) or heavy. Heavies don't chain (an
##   uppercut that landed can be jump-cancelled instead, PlayerCombat). A
##   whiff, or a press down the chain, waits for CHAIN_AT of the recovery.
## - Ko goes into whatever releases it: a strike press with Ko gathered is
##   the Ko straight; a kick, heavy or air move keeps its own move and
##   PlayerCombat sends the Ko into that limb (StrikeMove.region).
## - Momentum: at a sprint a strike is the dash-in strike (it carries the
##   run's speed) and a kick is the flying kick (the air strike, thrown off
##   a hop; `flying` is set and the pose reads it).

## What a press asks for.
enum Press { NONE, STRIKE, HEAVY, KICK, HEAVY_KICK, GRAB }

## A press is remembered this long while the current strike can't be chained yet.
const BUFFER_TIME := 0.15
## After a strike ends, a press within this window continues the string.
const COMBO_WINDOW := 0.45
## Fraction of the recovery after which a buffered press cuts into the next strike.
const CHAIN_AT := 0.3
## Ko charge (0..1) needed for a press to throw the Ko strike.
const KO_MIN_CHARGE := 0.15
## Strike and kick pressed this close together (s) are one grab press; a light
## the first press already started is turned into the grab within this time.
const GRAB_CHORD := 0.1

var jab := StrikeMove.jab()
var cross := StrikeMove.cross()
var ko := StrikeMove.ko()
var hook := StrikeMove.hook()
var heavy := StrikeMove.heavy_straight()
var uppercut := StrikeMove.uppercut()
var low_kick := StrikeMove.low_kick()
var roundhouse := StrikeMove.roundhouse()
var axe_kick := StrikeMove.axe_kick()
var dash_strike := StrikeMove.dash_strike()
var air_strike := StrikeMove.air_strike()
var air_stomp := StrikeMove.air_stomp()
var grab := StrikeMove.grab()
var throw_move := StrikeMove.throw_move()

var current: StrikeMove = null
## Seconds into the current strike.
var time := 0.0
## Strikes thrown in the current string.
var combo := 0
## Extra recovery (s) the current move earned by missing (see mark_whiff).
var whiff_extra := 0.0
## The current move touched something (a hit or a block): hit-confirm chains.
var landed := false
## The current move is a sprint's flying kick (the air strike off a hop).
var flying := false
var _last: StrikeMove = null
var _buffer := 0.0
var _buffer_press := Press.NONE
var _since_end := INF


## Registers an attack press (`heavy_` for the heavy button).
func press(heavy_ := false) -> void:
	_set_buffer(Press.HEAVY if heavy_ else Press.STRIKE)


## Registers a kick press (`heavy_`: guard + kick, the axe kick).
func press_kick(heavy_ := false) -> void:
	_set_buffer(Press.HEAVY_KICK if heavy_ else Press.KICK)


## Strike and kick together: a grab. A light the first half of the chord
## already started (still in its windup) turns into the grab.
func press_grab() -> void:
	if current and (current == jab or current == low_kick or current == roundhouse or current == cross) \
			and time <= GRAB_CHORD:
		current = null
		time = 0.0
		whiff_extra = 0.0
		_last = null
	_set_buffer(Press.GRAB)


func _set_buffer(p: Press) -> void:
	_buffer = BUFFER_TIME
	# A grab chord isn't undone by the second half of it arriving late.
	if _buffer_press == Press.GRAB and p != Press.GRAB and _buffer > 0.0 and current == null:
		return
	_buffer_press = p


## True while a press is waiting for the current strike to reach its chain point.
func has_buffered() -> bool:
	return _buffer > 0.0


## The press waiting in the buffer (Press.NONE when none).
var buffered: Press:
	get: return _buffer_press if _buffer > 0.0 else Press.NONE


## Every move this sequencer can throw.
func all_moves() -> Array[StrikeMove]:
	return [jab, cross, ko, hook, heavy, uppercut, low_kick, roundhouse, axe_kick, dash_strike,
		air_strike, air_stomp, grab, throw_move]


## The move object for a StrikeMove.Kind (multiplayer puppets, replays); null if unknown.
func move_of_kind(kind: int) -> StrikeMove:
	for m in all_moves():
		if m.kind == kind:
			return m
	return null


## Total length of the current move, whiff recovery included.
var length: float:
	get: return current.duration + whiff_extra if current else 0.0


## Advances time. Returns the strike that started this step, or null.
## `air`: airborne; `dash`: in or just out of an aura step; `forward`: the
## stick pushes toward the target (a kick from neutral steps into a roundhouse);
## `sprint`: running flat out on the ground (the momentum strikes).
func step(delta: float, ko_charge: float, air := false, dash := false, forward := false, sprint := false) -> StrikeMove:
	if current:
		time += delta
		if time >= length:
			current = null
			whiff_extra = 0.0
			landed = false
			flying = false
			_since_end = 0.0
	else:
		_since_end += delta
	_buffer = maxf(0.0, _buffer - delta)
	if _buffer > 0.0 and can_start():
		_buffer = 0.0
		return _start(ko_charge, air, dash, forward, sprint)
	return null


func can_start() -> bool:
	if current == null:
		return true
	if landed and _buffer > 0.0 and time >= current.active_end and chains_up(current, _buffer_press):
		return true # Hit-confirm: up the chain, straight out of the contact.
	return time >= current.recover_start + (current.recover + whiff_extra) * CHAIN_AT


## The current move connected (hit or block): presses up the chain may cut in.
func mark_landed() -> void:
	landed = true


## Rank in the chain: 0 light punches, 1 kicks, 2 heavies; -1 for what
## doesn't chain at all (grabs, throws, air moves, the Ko straight).
static func chain_rank(move: StrikeMove) -> int:
	if move == null:
		return -1
	match move.kind:
		StrikeMove.Kind.JAB, StrikeMove.Kind.CROSS, StrikeMove.Kind.HOOK, StrikeMove.Kind.DASH:
			return 0
		StrikeMove.Kind.LOW_KICK, StrikeMove.Kind.ROUNDHOUSE:
			return 1
		StrikeMove.Kind.HEAVY, StrikeMove.Kind.UPPERCUT, StrikeMove.Kind.AXE_KICK:
			return 2
	return -1


## True if `press` from `move` goes up the chain (or across the lights), so
## it may cut in on a hit: light -> light / kick / heavy, kick -> kick / heavy.
static func chains_up(move: StrikeMove, press: Press) -> bool:
	var from := chain_rank(move)
	if from < 0 or from >= 2:
		return false
	var to := -1
	match press:
		Press.STRIKE: to = 0
		Press.KICK: to = 1
		Press.HEAVY, Press.HEAVY_KICK: to = 2
	return to >= from and to >= 0


## The current move missed: its recovery grows by `extra` seconds.
func mark_whiff(extra: float) -> void:
	if current and extra > whiff_extra:
		whiff_extra = extra


## True during a missed move's stretched recovery.
func in_whiff_recovery() -> bool:
	return current != null and whiff_extra > 0.0 and time > current.recover_start


## The time the pose should show: the recovery stretched over the whiff
## extra, so a missed kick is slow to come back rather than frozen.
func pose_time() -> float:
	if current == null or whiff_extra <= 0.0 or time <= current.recover_start:
		return time
	var into := (time - current.recover_start) / (current.recover + whiff_extra)
	return current.recover_start + clampf(into, 0.0, 1.0) * current.recover


## Starts `move` at once, ending whatever runs (a grab turning into its throw).
func force(move: StrikeMove) -> void:
	current = move
	time = 0.0
	whiff_extra = 0.0
	landed = false
	flying = false
	_last = move
	_buffer = 0.0
	_buffer_press = Press.NONE


func cancel() -> void:
	if current:
		current = null
		_since_end = 0.0
	whiff_extra = 0.0
	landed = false
	flying = false
	_buffer = 0.0
	_buffer_press = Press.NONE


## A move picked from the press and the context (see the header).
func _start(ko_charge: float, air: bool, dash: bool, forward: bool, sprint := false) -> StrikeMove:
	var chaining := current != null or _since_end <= COMBO_WINDOW
	var p := _buffer_press
	var last_light := _last != null and not _last.heavy and _last != grab and _last != throw_move
	var next: StrikeMove
	var fly := false
	if air:
		next = air_strike if p == Press.STRIKE or p == Press.GRAB else air_stomp
		combo = combo + 1 if chaining else 0
	elif ko_charge >= KO_MIN_CHARGE and p == Press.STRIKE:
		next = ko
		combo = 0
	elif dash and p != Press.GRAB:
		next = dash_strike
		combo = 0
	elif sprint and p == Press.STRIKE:
		next = dash_strike # The run carries into a lunging straight.
		combo = 0
	elif sprint and p == Press.KICK:
		next = air_strike # Off a hop: the flying kick.
		fly = true
		combo = 0
	elif p == Press.GRAB:
		next = grab
		combo = 0
	elif p == Press.HEAVY:
		# A heavy ends a string of lights as an uppercut; from neutral (or
		# after another heavy) it is the planted power straight.
		next = uppercut if chaining and last_light else heavy
		combo = combo + 1 if chaining else 0
	elif p == Press.HEAVY_KICK:
		next = axe_kick
		combo = combo + 1 if chaining else 0
	elif p == Press.KICK:
		if chaining and _last == roundhouse:
			next = axe_kick
		elif (chaining and last_light) or forward:
			next = roundhouse
		else:
			next = low_kick
		combo = combo + 1 if chaining else 0
	elif chaining and (_last == jab or _last == low_kick):
		next = cross
		combo += 1
	elif chaining and _last == cross:
		next = hook
		combo += 1
	else:
		next = jab
		combo = combo + 1 if chaining else 0
	_buffer_press = Press.NONE
	_last = next
	current = next
	time = 0.0
	whiff_extra = 0.0
	landed = false
	flying = fly
	return next
