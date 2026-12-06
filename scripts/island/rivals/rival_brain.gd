class_name RivalBrain
extends RefCounted
## The decisions of an AI rival hunter, as a cheap goal-driven planner:
## which place to work next, whether it is time to rest (the pace), which
## working slip to spend on whom, and what to do on meeting someone. Pure
## logic on plain dictionaries (the RivalHunter gathers them from the world),
## deterministic per seed: the same rival in the same situation chooses the
## same thing, which keeps it readable and testable.
##
## The hunt loop it serves: choose a place (its missing register slips
## against the sources there it can actually work, the danger, the hour and
## the walk), travel, work the place with Gyo / En / Ko, pocket, repeat. A
## hunter who is ahead of its pace lingers (rests at the inn, meditates) so
## that, left alone, it needs roughly PACE_MINUTES to finish the register.

# --- The pace (tune here) ------------------------------------------------------------

## Minutes an uninterrupted rival needs for the whole register, before its
## temperament (RivalIdentity.PACE: 0.86 greedy .. 1.15 scholar, so about
## 64..86 minutes). It is a floor on the time between register slips: a
## rival ahead of it rests; a rival slowed by fights or empty sources simply
## takes longer.
const PACE_MINUTES := 75.0
## How far ahead of the pace a rival may run before it rests (a share of
## one slip's gap), so it doesn't stop dead after every take.
const PACE_SLACK := 0.35
## Running speed between places (m/s; the body's run blend tops at 3.7).
const RUN_SPEED := 3.1
## Seconds spent working a place (looking with Gyo, spreading En) before
## moving on if nothing answers.
const SEARCH_SECONDS := 18.0
## Seconds of rest when ahead of the pace, and after a yield.
const REST_SECONDS := Vector2(25.0, 60.0)
const LICK_WOUNDS := 70.0
## Greedy ones sometimes keep a slip loose this long before pocketing (a
## risk: a yield in the meantime dissolves it).
const GREEDY_POCKET_DELAY := 20.0
const GREEDY_DELAY_CHANCE := 0.35

# --- Reaches and limits --------------------------------------------------------------

## A trip longer than this is worth a ferry slip (to a place visited before).
const FERRY_TRIP := 140.0
## Reach for a lift, and for a glance.
const LIFT_REACH := 3.5
const GLANCE_REACH := 12.0
## Register share from which a rival guards its case with a latch.
const LATCH_AT := 0.5
## Seconds before the same two meet "for the first time" again.
const ENCOUNTER_COOLDOWN := 240.0
## Health share under which a rival won't start a fight.
const FIGHT_HEALTH := 0.55

const PLACE_TOWN: Array[StringName] = [&"pier", &"town_square", &"market", &"inn"]
const PLACE_FOREST: Array[StringName] = [&"forest_edge", &"forest_shrine"]

var rng := RandomNumberGenerator.new()
var weights := {"greed": 1.0, "risk": 1.0, "fight": 0.5, "social": 0.5, "steal": 0.5}
var can := {"gyo": true, "en": false, "ko": false, "ren": true, "zetsu": true, "in": false}
var power := 0.5
var pace := 1.0
var hunt := 0
## The last scores choose_place() worked out (place -> score), for tests and debugging.
var last_scores := {}


func _init(seed_ := 0) -> void:
	rng.seed = seed_ ^ 0x2545F491


## A brain for `id` (weights, techniques, power and pace from the identity).
static func for_identity(id: RivalIdentity) -> RivalBrain:
	var b := RivalBrain.new(id.seed)
	b.weights = id.weights.duplicate()
	b.can = id.can.duplicate()
	b.power = id.power
	b.pace = id.pace
	b.hunt = id.hunt
	return b


# --- Pace ---------------------------------------------------------------------------

## Seconds per register slip at this rival's pace.
func gap_seconds(register_size: int) -> float:
	return PACE_MINUTES * 60.0 * pace / float(maxi(register_size, 1))


## True if, `hunting_for` seconds into its hunt with `gained` register slips
## so far, the rival may go for the next one now (false: rest a while).
func pace_allows(hunting_for: float, gained: int, register_size: int) -> bool:
	return hunting_for >= (float(gained) - PACE_SLACK) * gap_seconds(register_size)


func rest_seconds() -> float:
	return rng.randf_range(REST_SECONDS.x, REST_SECONDS.y)


## A greedy hunter now and then holds a fresh slip loose (seconds; 0 = pocket now).
func pocket_delay() -> float:
	if hunt == RivalIdentity.Hunt.GREEDY and rng.randf() < GREEDY_DELAY_CHANCE:
		return GREEDY_POCKET_DELAY
	return 0.0


# --- Where to go --------------------------------------------------------------------

## How well this rival can work a source of kind `source` (0..1).
func workable(source: StringName, health := 1.0) -> float:
	match source:
		&"hidden": return 1.0 if can.get("gyo", false) else 0.0
		&"felt": return 1.0 if can.get("en", false) else 0.1
		&"sealed": return 1.0 if can.get("ko", false) else 0.0
		&"beast": return (0.3 + 0.7 * float(weights.fight)) * clampf(health, 0.0, 1.0) * (0.5 + power)
		&"trial": return clampf(power + 0.1, 0.0, 1.0)
		&"task": return 0.6
		&"market": return 0.5
		&"drift": return 0.4
	return 0.5


## How much a source is worth to someone missing `missing` (ids), knowing
## which source kinds the missing slips come from (`missing_kinds`).
func useful(src: Dictionary, missing: Array, missing_kinds: Dictionary) -> float:
	var slip: StringName = src.get("slip", &"")
	var kind: StringName = src.get("source", &"")
	if bool(src.get("available", false)):
		if slip != &"" and slip in missing:
			return 3.0
		if slip != &"":
			return 0.3 # A working or a duplicate: some use, little.
		return 1.2 if missing_kinds.has(kind) else 0.4
	return 0.35 if missing_kinds.has(kind) else 0.1


## Danger of place `place` at `hour` (0..1+): the forest after dusk is
## beast country, the marsh at night is no better.
static func danger(place: StringName, hour: float) -> float:
	var night := hour >= 20.0 or hour < 5.0
	var dusk := hour >= 17.0 and hour < 20.0
	if place in PLACE_FOREST:
		return 1.0 if night else (0.6 if dusk else 0.15)
	if place == &"marsh":
		return 0.45 if night else 0.1
	if place in PLACE_TOWN:
		return 0.0
	return 0.25 if night else 0.05


## Picks the place to work next. `ctx`:
##   at: Vector3, missing: Array of slip ids, missing_kinds: {source kind: n},
##   sources: Array of {place, source, slip, available}, hour: float,
##   health: float share, last: StringName, visited: Array, places: {id: {at}}
##   (IslandLayout.PLACES if absent).
## Returns the place id (&"" if there is no place at all).
func choose_place(ctx: Dictionary) -> StringName:
	var places: Dictionary = ctx.get("places", IslandLayout.PLACES)
	var at: Vector3 = ctx.get("at", Vector3.ZERO)
	var missing: Array = ctx.get("missing", [])
	var kinds: Dictionary = ctx.get("missing_kinds", {})
	var sources: Array = ctx.get("sources", [])
	var hour: float = ctx.get("hour", 12.0)
	var health: float = ctx.get("health", 1.0)
	var last: StringName = ctx.get("last", &"")
	var visited: Array = ctx.get("visited", [])
	var by_place := {}
	for src: Dictionary in sources:
		var p: StringName = src.get("place", &"")
		if not by_place.has(p):
			by_place[p] = []
		(by_place[p] as Array).append(src)
	last_scores.clear()
	var best: StringName = &""
	var best_score := -INF
	for p: StringName in places:
		if p == &"pier" and places.size() > 1:
			continue
		var value := 0.0
		if sources.is_empty():
			value = 1.0 if not p in visited else 0.4 # Nothing known: explore.
		else:
			for src: Dictionary in by_place.get(p, []):
				value += useful(src, missing, kinds) * workable(src.get("source", &""), health)
		var point: Vector3 = (places[p] as Dictionary).get("at", Vector3.ZERO)
		var walk := Vector2(point.x - at.x, point.z - at.z).length()
		var score := value * float(weights.greed) \
			- danger(p, hour) * float(weights.risk) * (1.5 - clampf(health, 0.0, 1.0)) * 2.0 \
			- walk / 150.0 * 0.6 \
			+ (0.35 if hunt == RivalIdentity.Hunt.SCHOLAR and not p in visited else (0.1 if not p in visited else 0.0)) \
			- (0.9 if p == last else 0.0) \
			+ rng.randf() * 0.05
		last_scores[p] = score
		if score > best_score:
			best_score = score
			best = p
	return best


## Where to rest: the inn when hurt, otherwise the square.
func rest_place(health: float) -> StringName:
	return &"inn" if health < 0.6 else &"town_square"


# --- Workings -----------------------------------------------------------------------

## The working to spend now, or {} for none: {"effect", "slip", "target"}.
## `ctx`:
##   held: {effect: slip id} workings in its pockets, progress: register share,
##   mine: register slips held, in_bout: bool, health / opp_health: shares,
##   near: Array of {id, dist, grace: bool, known: int (-1 unknown)},
##   leader: visitor id thought to lead ("" unknown), leader_count: int,
##   leader_near: bool, trip: metres to the next place, trip_visited: bool,
##   latched: bool, targeted: bool (a working was used on it lately),
##   mirror_up: bool.
func choose_working(ctx: Dictionary) -> Dictionary:
	var held: Dictionary = ctx.get("held", {})
	if held.is_empty():
		return {}
	var health: float = ctx.get("health", 1.0)
	var steal := float(weights.steal)
	# Losing badly in a fight: out, back to the pier.
	if held.has(&"recall") and bool(ctx.get("in_bout", false)) and health < 0.35 \
			and float(ctx.get("opp_health", 0.0)) > health + 0.15:
		return {"effect": &"recall", "slip": held[&"recall"], "target": ""}
	if held.has(&"mirror") and bool(ctx.get("targeted", false)) and not bool(ctx.get("mirror_up", false)):
		return {"effect": &"mirror", "slip": held[&"mirror"], "target": ""}
	if held.has(&"latch") and float(ctx.get("progress", 0.0)) >= LATCH_AT and not bool(ctx.get("latched", false)):
		return {"effect": &"latch", "slip": held[&"latch"], "target": ""}
	if bool(ctx.get("in_bout", false)):
		return {}
	var near: Array = ctx.get("near", [])
	var leader: String = ctx.get("leader", "")
	if held.has(&"lift"):
		for n: Dictionary in near:
			if float(n.dist) <= LIFT_REACH and not bool(n.grace) and int(n.known) != 0 \
					and rng.randf() < 0.3 + 0.6 * steal:
				return {"effect": &"lift", "slip": held[&"lift"], "target": n.id}
	if held.has(&"glance"):
		var pick := ""
		for n: Dictionary in near:
			if float(n.dist) <= GLANCE_REACH and not bool(n.grace) and int(n.known) < 0:
				if pick == "" or n.id == leader:
					pick = n.id
		if pick != "" and rng.randf() < 0.4 + 0.4 * maxf(steal, float(weights.social)):
			return {"effect": &"glance", "slip": held[&"glance"], "target": pick}
	if held.has(&"trace") and held.has(&"lift") and leader != "" and not bool(ctx.get("leader_near", false)) \
			and int(ctx.get("leader_count", 0)) > int(ctx.get("mine", 0)):
		return {"effect": &"trace", "slip": held[&"trace"], "target": leader}
	if held.has(&"ferry") and float(ctx.get("trip", 0.0)) > FERRY_TRIP and bool(ctx.get("trip_visited", false)):
		return {"effect": &"ferry", "slip": held[&"ferry"], "target": ""}
	if held.has(&"census") and hunt == RivalIdentity.Hunt.SCHOLAR and float(ctx.get("progress", 0.0)) >= 0.7 \
			and rng.randf() < 0.2:
		return {"effect": &"census", "slip": held[&"census"], "target": ""}
	return {}


# --- Meeting someone ----------------------------------------------------------------

## What to do on meeting another visitor: &"nod", &"bargain" or &"challenge".
## `ctx`: grace: bool (either of them in arrival grace: never a fight),
## health: own share, their_power: 0..1 (-1 unknown), their_known: register
## slips they are known to hold (-1 unknown), mine: own register slips.
func encounter(ctx: Dictionary) -> StringName:
	if bool(ctx.get("grace", false)):
		return &"nod"
	var health: float = ctx.get("health", 1.0)
	var theirs: float = ctx.get("their_power", -1.0)
	if theirs < 0.0:
		theirs = 0.6
	var fight := float(weights.fight) * (1.0 + 1.2 * (power - theirs))
	var known: int = ctx.get("their_known", -1)
	if known > int(ctx.get("mine", 0)):
		fight *= 1.0 + 0.5 * float(weights.greed) # They hold what it lacks.
	if health < FIGHT_HEALTH:
		fight = 0.0
	var options := [maxf(fight, 0.0), float(weights.social) * 0.7, 0.45]
	return [&"challenge", &"bargain", &"nod"][WandererIdentity.pick_weighted(rng, options)]
