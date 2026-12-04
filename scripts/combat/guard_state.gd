class_name GuardState
extends RefCounted
## A raised guard as a skill rather than a held button, shared by every
## fighter (the player, sparring partners, wanderers, Oboro). Pure logic,
## unit-tested in tests/test_guard_state.gd.
##
## - Parry: a guard raised just as a blow arrives (within PARRY_WINDOW of
##   raising it) turns the blow aside for free and opens the striker up.
##   Raising it again straight after a window gives no new window
##   (PARRY_REARM), so mashing guard doesn't parry everything.
## - Wear: every blocked blow wears the guard by the move's `guard_wear`,
##   less when Ryu holds the forearms dense (a Nen guard is aura, not bone).
##   Holding a guard recovers slowly; lowering it recovers quickly.
## - Break: a guard worn to nothing breaks; the fighter can't guard for
##   BROKEN_TIME and the blow lands as a hit.
##
## The owner calls set_guarding() every frame with its guard input, step()
## to recover, and resolve() when a blow meets it. `now` is any monotonic
## clock in seconds (game time, so slow motion slows the windows too).

enum Outcome { HIT, BLOCK, PARRY, BREAK }

## Seconds after raising the guard in which a blow is parried.
const PARRY_WINDOW := 0.14
## A new parry window only once this long after the last one opened.
const PARRY_REARM := 0.6
## Seconds a broken guard can't be raised.
const BROKEN_TIME := 1.1
## Meter recovered per second: guard lowered, guard held.
const REGEN_LOWERED := 0.35
const REGEN_HELD := 0.08
## Wear is divided by the guard's aura density, clamped to this range: a bare
## guard (Zetsu) wears twice as fast as Ten, a strong Ryu guard far slower.
const DENSITY_RANGE := Vector2(0.5, 4.0)

## 0..1: how much more the guard can take.
var meter := 1.0
var guarding := false
var raised_at := -INF
var broken_until := -INF
var _window_opened := -INF


## Feeds the guard input. Raising opens a parry window (if re-armed).
func set_guarding(on: bool, now: float) -> void:
	if on and is_broken(now):
		on = false
	if on and not guarding:
		if now - _window_opened >= PARRY_REARM:
			raised_at = now
			_window_opened = now
		else:
			raised_at = -INF
	guarding = on


func step(delta: float, now: float) -> void:
	if is_broken(now):
		return
	meter = minf(1.0, meter + delta * (REGEN_HELD if guarding else REGEN_LOWERED))


func is_broken(now: float) -> bool:
	return now < broken_until


## True while a blow arriving now would be parried.
func in_parry_window(now: float) -> bool:
	return guarding and now - raised_at <= PARRY_WINDOW


## A blow with `wear` (StrikeMove.guard_wear) meets this guard. Returns an
## Outcome. `guard_density` is the forearms' aura density (1 = Ten).
## `unblockable` blows (grabs) ignore the guard entirely.
func resolve(wear: float, now: float, guard_density := 1.0, unblockable := false) -> int:
	if unblockable or not guarding or is_broken(now):
		return Outcome.HIT
	if in_parry_window(now):
		return Outcome.PARRY
	meter -= wear / clampf(guard_density, DENSITY_RANGE.x, DENSITY_RANGE.y)
	if meter <= 0.0:
		meter = 0.0
		broken_until = now + BROKEN_TIME
		guarding = false
		return Outcome.BREAK
	return Outcome.BLOCK


## Back to a fresh guard (respawn, bout start).
func reset() -> void:
	meter = 1.0
	guarding = false
	raised_at = -INF
	broken_until = -INF
	_window_opened = -INF
