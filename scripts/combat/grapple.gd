class_name Grapple
extends RefCounted
## Being grabbed, from the defender's side: whether the hold takes, the short
## window to break out of it, and refusing the throw of a hold that was
## broken. Pure logic, unit-tested in tests/test_moveset.gd; PlayerCombat owns
## one for the player (sparring partners keep their own rules).
##
## The rule: a grab can't be blocked (a guard is the very thing it beats), but
## a fighter who is already acting, pressing guard or strike as the hands
## land, gets them off: grabs are for a passive, turtling body. A fighter
## caught still has BREAK_WINDOW to react (press guard or strike) before the
## lift; after that the throw lands.
##
## `now` is the owner's game clock (seconds), as for GuardState.

## Seconds after the hands land in which pressing guard or strike breaks free.
const BREAK_WINDOW := 0.25
## A throw from a grabber whose hold was broken this recently is refused.
const REFUSE_TIME := 1.0
## Longest a hold lasts on this side without its throw arriving.
const HOLD_TIME := 0.9

## Who holds this body (null = nobody) and since when.
var held_by: Object = null
var held_at := -INF
var _broken_by: Object = null
var _broken_at := -INF


## The hands land. `pressing`: guard or strike held at this moment. Returns
## true if the grab is broken at once.
func on_grabbed(by: Object, now: float, pressing: bool) -> bool:
	if pressing:
		_break(by, now)
		return true
	held_by = by
	held_at = now
	return false


## Called every frame with whether guard or strike was just pressed. Returns
## true on the frame the hold is broken.
func try_break(now: float, pressed: bool) -> bool:
	if not is_held(now):
		return false
	if pressed and now - held_at <= BREAK_WINDOW:
		_break(held_by, now)
		return true
	return false


## True while a hold is on (until its throw lands or it times out).
func is_held(now: float) -> bool:
	return held_by != null and now - held_at <= HOLD_TIME


## True if a throw from `by` must not land: its hold was broken just now.
func refuses_throw(by: Object, now: float) -> bool:
	return by != null and by == _broken_by and now - _broken_at <= REFUSE_TIME


## The throw landed (or anything else ended the hold).
func release() -> void:
	held_by = null
	held_at = -INF


func reset() -> void:
	release()
	_broken_by = null
	_broken_at = -INF


func _break(by: Object, now: float) -> void:
	_broken_by = by
	_broken_at = now
	held_by = null
	held_at = -INF
