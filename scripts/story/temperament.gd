class_name Temperament
extends RefCounted
## Watches how the apprentice plays the onboarding and leans their Nen type
## from it, the way canon reads type from personality:
##   rushing straight at things          Enhancer
##   detours, tricks, playing around     Transmuter
##   impatience, skipping, quick tempers Emitter
##   care, patience, meticulous work     Conjurer
##   order, logic, keeping to a rhythm   Manipulator
##   wildly unusual play                 Specialist (rare: it needs several
##                                       distinct odd behaviours, not one)
##
## Pure logic: the director feeds it events and per-frame samples; `result()`
## picks the type. Every lean is kept as a named "trait" so the log (and the
## mentor's lines) can say why.

const T := NenType.Type
## Distinct unusual behaviours needed before Specialist is even considered.
const SPECIALIST_MIN_ODDITIES := 3
## Specialist also needs its oddities to weigh this much of the leading type.
const SPECIALIST_SHARE := 0.6

## Type -> accumulated lean.
var score := {T.ENHANCER: 0.0, T.TRANSMUTER: 0.0, T.EMITTER: 0.0, T.CONJURER: 0.0, T.MANIPULATOR: 0.0, T.SPECIALIST: 0.0}
## Name -> amount, for the log.
var traits := {}
## Unusual behaviours seen (name -> true). Specialist needs several.
var oddities := {}

# Movement samples (seconds).
var sprint_time := 0.0
var walk_time := 0.0
var run_time := 0.0
var idle_time := 0.0
var jumps := 0
var ledge_grabs := 0
# Dialogue.
var skips := 0
var lines_read := 0
var lingered := 0.0
var spam_presses := 0


## Adds `amount` to `type`'s lean under a named trait.
func lean(type: int, amount: float, trait_name: String) -> void:
	score[type] = score.get(type, 0.0) + amount
	traits[trait_name] = traits.get(trait_name, 0.0) + amount


## Records an unusual behaviour. Each distinct oddity counts once, however
## long it goes on (callers may report it every frame): Specialist is about
## several different strange habits, not one long one.
func odd(name: String, amount := 1.0) -> void:
	if oddities.has(name):
		return
	oddities[name] = true
	lean(T.SPECIALIST, amount, "odd:" + name)


## Per-frame movement sample while the player is free to move.
func sample_movement(delta: float, speed: float, sprinting: bool, walking: bool) -> void:
	if speed < 0.3:
		idle_time += delta
	elif sprinting:
		sprint_time += delta
	elif walking:
		walk_time += delta
	else:
		run_time += delta


## A walk from A to B: `travelled` metres for a `direct` metre trip.
## Straight and fast leans Enhancer; long detours lean Transmuter.
func journey(travelled: float, direct: float, seconds: float) -> void:
	if direct < 1.0:
		return
	var ratio := travelled / direct
	if ratio < 1.25:
		lean(T.ENHANCER, 1.0, "straight path")
	elif ratio > 2.2:
		lean(T.TRANSMUTER, minf((ratio - 2.2) * 0.8 + 0.8, 2.0), "detour")
	var pace := direct / maxf(seconds, 0.1)
	if pace > 4.0:
		lean(T.ENHANCER, 0.6, "hurried")
	elif pace < 1.4:
		lean(T.CONJURER, 0.5, "unhurried")


## A line of dialogue was dismissed. `skipped` = while still typing;
## `after` = seconds it stayed fully shown before the press.
func dialogue(skipped: bool, after: float) -> void:
	lines_read += 1
	if skipped:
		skips += 1
		lean(T.EMITTER, 0.35, "skipped a line")
	elif after > 2.5:
		lingered += after
		lean(T.CONJURER, 0.18, "lingered on a line")


## Pressing to advance with nothing to advance, again and again.
func spam_press() -> void:
	spam_presses += 1
	if spam_presses % 4 == 0:
		lean(T.EMITTER, 0.4, "button mashing")


func jumped() -> void:
	jumps += 1
	if jumps % 6 == 0:
		lean(T.TRANSMUTER, 0.3, "bouncing around")
	if jumps == 30:
		odd("could not stop jumping")


func grabbed_ledge() -> void:
	ledge_grabs += 1
	if ledge_grabs == 2:
		lean(T.TRANSMUTER, 0.5, "climbing things")


## Breathing rhythm: 0..1 how well each breath matched, and how much the
## timing varied (0 = metronome).
func breathing(accuracy: float, spread: float) -> void:
	if accuracy > 0.75 and spread < 0.12:
		lean(T.MANIPULATOR, 1.4, "metronome breathing")
	elif accuracy > 0.6:
		lean(T.CONJURER, 1.0, "patient breathing")
	elif accuracy < 0.35:
		lean(T.EMITTER, 0.8, "restless breathing")


## Ten balance: how often the correction overshot, and how long it took.
func balancing(overshoots: int, seconds: float) -> void:
	if overshoots <= 2:
		lean(T.CONJURER, 1.0, "fine corrections")
	elif overshoots > 8:
		lean(T.ENHANCER, 0.8, "heavy-handed corrections")
	if seconds < 14.0:
		lean(T.MANIPULATOR, 0.5, "found Ten quickly")


## Zetsu stalk: `circled` = approached in arcs rather than a line; `spooked`
## = times the birds were startled.
func stalking(circled: bool, spooked: int, seconds: float) -> void:
	if circled:
		lean(T.TRANSMUTER, 1.0, "stalked in arcs")
	elif spooked == 0:
		lean(T.MANIPULATOR, 0.8, "clean approach")
	if spooked >= 3:
		lean(T.ENHANCER, 0.6 + 0.2 * mini(spooked - 3, 4), "charged the birds")
	if seconds > 60.0:
		lean(T.CONJURER, 0.6, "waited them out")


## Ren against the mentor: `held_full` = share of time at full output;
## `timed` = share of the mentor's surges met; `let_go` = early releases.
func pushing(held_full: float, timed: float, let_go: int) -> void:
	if held_full > 0.7:
		lean(T.ENHANCER, 1.5, "all-out Ren")
	if timed > 0.7:
		lean(T.MANIPULATOR, 1.2, "met the surges")
	if let_go >= 4:
		lean(T.EMITTER, 0.9, "kept letting go")


## The awakening chosen: forcing it open is impatient; meditating is careful.
func awakening(forced: bool) -> void:
	if forced:
		lean(T.EMITTER, 0.9, "chose the fast way")
		lean(T.ENHANCER, 0.4, "chose the fast way")
	else:
		lean(T.CONJURER, 0.6, "chose the slow way")
		lean(T.MANIPULATOR, 0.4, "chose the slow way")


## Folds the movement samples into the scores (call once, before result()).
func settle_movement() -> void:
	var moving := sprint_time + run_time + walk_time
	if moving < 5.0:
		return
	var sprint_share := sprint_time / moving
	var walk_share := walk_time / moving
	if sprint_share > 0.45:
		lean(T.ENHANCER, 1.5 * sprint_share, "sprinted everywhere")
	if walk_share > 0.3:
		lean(T.CONJURER, 1.2 * walk_share, "walked carefully")
	if idle_time > 120.0:
		odd("stood still for minutes")


## The type this play leans to; ties go to the canon hexagon order.
## Specialist is gated apart: it needs SPECIALIST_MIN_ODDITIES distinct
## oddities, and their weight must reach SPECIALIST_SHARE of the leading
## type's score. `decision` explains the outcome for the log.
func result() -> int:
	var best := T.ENHANCER
	var best_score := -INF
	for type: int in NenType.LIST_ORDER:
		if type == T.SPECIALIST:
			continue
		var value: float = score[type]
		if value > best_score:
			best = type
			best_score = value
	var odd_score: float = score[T.SPECIALIST]
	var needed := maxf(best_score, 0.0) * SPECIALIST_SHARE
	if oddities.size() >= SPECIALIST_MIN_ODDITIES and odd_score >= needed:
		decision = "Specialist: %d distinct oddities, %.1f >= %.1f (%.0f%% of %s %.1f)" % [oddities.size(),
			odd_score, needed, SPECIALIST_SHARE * 100.0, NenType.USER_NAMES[best], best_score]
		return T.SPECIALIST
	decision = "%s %.1f leads; Specialist gate %s (%d/%d oddities, %.1f vs %.1f needed)" % [
		NenType.USER_NAMES[best], best_score,
		"closed" if oddities.size() < SPECIALIST_MIN_ODDITIES or odd_score < needed else "open",
		oddities.size(), SPECIALIST_MIN_ODDITIES, odd_score, needed]
	return best


## Why result() chose what it did (set by result()).
var decision := ""


## A one-line summary for the log.
func describe() -> String:
	var parts: Array[String] = []
	for type: int in NenType.LIST_ORDER:
		parts.append("%s %.1f" % [NenType.USER_NAMES[type], score[type]])
	var reasons: Array = traits.keys()
	reasons.sort_custom(func(a: String, b: String) -> bool: return traits[a] > traits[b])
	return "%s | %s" % [", ".join(parts), ", ".join(reasons.slice(0, 6))]


## The strongest single reason, for the mentor to name.
func strongest_trait(for_type: int) -> String:
	var best := ""
	var best_amount := 0.0
	for name: String in traits:
		if traits[name] > best_amount and _trait_type(name) == for_type:
			best = name
			best_amount = traits[name]
	return best


static func _trait_type(name: String) -> int:
	if name.begins_with("odd:"):
		return T.SPECIALIST
	var map := {
		"straight path": T.ENHANCER, "hurried": T.ENHANCER, "sprinted everywhere": T.ENHANCER,
		"all-out Ren": T.ENHANCER, "charged the birds": T.ENHANCER, "heavy-handed corrections": T.ENHANCER,
		"detour": T.TRANSMUTER, "bouncing around": T.TRANSMUTER, "climbing things": T.TRANSMUTER, "stalked in arcs": T.TRANSMUTER,
		"skipped a line": T.EMITTER, "button mashing": T.EMITTER, "restless breathing": T.EMITTER, "kept letting go": T.EMITTER,
		"unhurried": T.CONJURER, "lingered on a line": T.CONJURER, "patient breathing": T.CONJURER, "fine corrections": T.CONJURER,
		"waited them out": T.CONJURER, "walked carefully": T.CONJURER,
		"metronome breathing": T.MANIPULATOR, "found Ten quickly": T.MANIPULATOR, "clean approach": T.MANIPULATOR, "met the surges": T.MANIPULATOR,
	}
	return map.get(name, -1)


func to_dict() -> Dictionary:
	return {"score": score, "traits": traits, "oddities": oddities.keys(), "sprint": sprint_time, "walk": walk_time,
		"run": run_time, "idle": idle_time, "jumps": jumps, "ledges": ledge_grabs, "skips": skips, "spam": spam_presses}


static func from_dict(data: Dictionary) -> Temperament:
	var t := Temperament.new()
	for key in data.get("score", {}):
		t.score[int(key)] = float(data.score[key])
	for key in data.get("traits", {}):
		t.traits[str(key)] = float(data.traits[key])
	for name in data.get("oddities", []):
		t.oddities[str(name)] = true
	t.sprint_time = data.get("sprint", 0.0)
	t.walk_time = data.get("walk", 0.0)
	t.run_time = data.get("run", 0.0)
	t.idle_time = data.get("idle", 0.0)
	t.jumps = data.get("jumps", 0)
	t.ledge_grabs = data.get("ledges", 0)
	t.skips = data.get("skips", 0)
	t.spam_presses = data.get("spam", 0)
	return t
