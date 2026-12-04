class_name InVeil
extends RefCounted
## In: an advanced Zetsu for the aura alone. The nodes stay open and every
## technique keeps working, but what shows of it is thinned until eyes
## without Gyo see little or nothing. Pure logic, like AuraState.
##
## - Held (a toggle), In settles over stats.in_settle_time toward
##   stats.in_strength_max: a novice's hold is slow and leaves a thin shroud
##   showing, a master's is quick and near total.
## - Pushing aura out works against it: Ren (and Ken) cap how deep it can
##   settle; running loosens it a little; throwing a strike or taking a blow
##   flares the shroud for a moment (`disturb`).
## - `strength` 0..1 is how much is hidden from plain sight. Gyo sees through
##   it: `visibility(strength, gyo)` is how much an observer whose eyes hold
##   `gyo` (0..1) sees. A light Gyo glance is beaten by a deep In; a full Gyo
##   always sees a good part of it.

var stats: NenStats
var held := false
## 0..1 how deep the hold has settled (before the user's ceiling).
var settle := 0.0
## 0..1 a momentary flare through the veil (eases off on its own).
var flare := 0.0


func _init(stats_: NenStats = null) -> void:
	stats = stats_ if stats_ else NenStats.new()


## 0..1 how much is hidden from eyes without Gyo right now.
var strength: float:
	get: return clampf(settle * stats.in_strength_max * (1.0 - 0.7 * flare), 0.0, 1.0)


## Advances the hold. `available` false (nodes shut, leaking, exhausted)
## drops In. `push` 0..1 is how hard aura is pushed out (Ren power, or Ken),
## `moving` 0..1 how fast the body runs.
func step(delta: float, available: bool, push: float, moving: float) -> void:
	if not available:
		held = false
	var cap := clampf(1.0 - 0.7 * push - 0.2 * moving, 0.0, 1.0)
	if held:
		var rate := 1.0 / maxf(stats.in_settle_time, 0.05)
		if settle < cap:
			settle = minf(cap, settle + rate * delta)
		else:
			# Pushed past what it can hold: it gives quickly.
			settle = maxf(cap, settle - 3.0 * delta)
	else:
		settle = maxf(0.0, settle - 4.0 * delta)
	flare = maxf(0.0, flare - 1.6 * delta)


## A strike thrown or a blow taken: the shroud flares through for a moment.
func disturb(amount: float) -> void:
	flare = clampf(maxf(flare, amount), 0.0, 1.0)


## AP per second while In is held.
func drain_per_second() -> float:
	return stats.in_cost if held else 0.0


## How much of aura hidden at `strength` an observer sees whose eyes hold
## `gyo` (0..1, already scaled by their clarity): 1 = plainly, 0 = nothing.
static func visibility(strength: float, gyo: float) -> float:
	var naked := 1.0 - clampf(strength, 0.0, 1.0)
	var seen := clampf(gyo, 0.0, 1.0) * (1.0 - 0.4 * clampf(strength, 0.0, 1.0))
	return clampf(maxf(naked, seen), 0.0, 1.0)
