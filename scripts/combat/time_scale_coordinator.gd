class_name TimeScaleCoordinator
extends RefCounted
## One owner for Engine.time_scale. Several systems want to bend time at once
## (combat hit-stop freezes a frame, Foresight slows the world for seconds);
## if each wrote Engine.time_scale directly, whoever restored it last would
## cancel the other. Instead each asks for a factor under its own key and the
## engine runs at the slowest one asked for. Releasing a key only removes that
## request, so a hit-stop landing during Foresight ends back in Foresight.
##
## Never exactly 0: physics interpolation divides by the scaled step, and a
## zero scale once produced NaN transforms.

## The lowest factor anyone can ask for (a near-freeze, e.g. for screenshots).
const MIN_SCALE := 0.0001

static var _requests: Dictionary = {}


## Asks for time to run at `factor` (0..1) until `release(key)`. Asking again
## with the same key replaces the earlier factor.
static func request(key: StringName, factor: float) -> void:
	_requests[key] = clampf(factor, MIN_SCALE, 1.0)
	_apply()


## Withdraws the request made under `key` (no-op if there is none).
static func release(key: StringName) -> void:
	if _requests.erase(key):
		_apply()


## True while `key` has a request in.
static func has_request(key: StringName) -> bool:
	return _requests.has(key)


## The factor asked for under `key` (1 when there is no request).
static func requested(key: StringName) -> float:
	return _requests.get(key, 1.0)


## The time scale all current requests resolve to.
static func current() -> float:
	return resolve(_requests)


## Pure rule, unit-tested: the slowest request wins, 1 with none, never below
## MIN_SCALE.
static func resolve(requests: Dictionary) -> float:
	var factor := 1.0
	for key: StringName in requests:
		factor = minf(factor, float(requests[key]))
	return clampf(factor, MIN_SCALE, 1.0)


## Drops every request (scene change, tests).
static func clear() -> void:
	_requests.clear()
	_apply()


static func _apply() -> void:
	Engine.time_scale = current()
