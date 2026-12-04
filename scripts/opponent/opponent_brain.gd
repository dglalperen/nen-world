class_name OpponentBrain
extends RefCounted
## What a sparring partner decides, from what it can see of its opponent.
## Pure logic: SparringPartner fills a Seen snapshot (only what its eyes and
## its Gyo allow), asks for a Plan every so often, and asks for a reflex when
## a blow starts. Unit-tested in tests/test_opponent.gd.
##
## Its reading of Nen, in the canon spirit (information decides fights):
## - Ko charging leaves every other region nearly bare: it steps in at once
##   and strikes the thinnest spot it can see.
## - A strong Ren raises the opponent's offence and defence: a novice backs
##   off, a trained partner keeps its distance and waits for it to cost.
## - Ken is a wall that drains its holder: it circles and feints, making it last.
## - Where the aura sits (Ryu) shows where a blow would land soft or hard: if it
##   reads it, it aims at the thinnest region (a guard on the forearms leaves
##   the legs and body thin). In hides that from it, until it looks with Gyo.

enum Action { HOLD, CIRCLE, APPROACH, RETREAT, ATTACK, GYO }
enum Move { JAB, HEAVY, KICK, FEINT }
enum Reflex { NONE, GUARD, SLIP }

const R := AuraFlow.Region
const MOVE_NAMES := ["jab", "heavy", "kick", "feint"]
const ACTION_NAMES := ["hold", "circle", "approach", "retreat", "attack", "gyo"]
## Target zones it chooses between (legs read as the lead leg).
const ZONES := [R.HEAD, R.TORSO, R.LEFT_LEG]


## What it can see of its opponent right now.
class Seen:
	var distance := 3.0
	## A blow of theirs is on its way (wind-up or extension), and how heavy.
	var striking := false
	var strike_heavy := false
	var guarding := false
	## Ren power 0..1 and Ko charge 0..1, as far as visible.
	var ren := 0.0
	var ko := 0.0
	var ken := false
	## 0..1 how strongly they hide their aura with In.
	var in_strength := 0.0
	## Region -> density as read; empty when it can't read them.
	var densities := {}
	var health := 1.0
	var exhausted := false


## Its own state.
class Own:
	var health := 1.0
	var reserve := 1.0
	var gyo := false
	## Seconds since its last attack ended.
	var since_attack := 10.0
	var circle := 1.0


class Plan:
	var action := Action.HOLD
	var move := Move.JAB
	var target := R.HEAD
	## +1 circles to its left, -1 to its right.
	var circle := 1.0
	## The heavy blow is a true Ko this time.
	var ko := false
	var reason := ""


var profile: OpponentTier.Profile
var rng := RandomNumberGenerator.new()


func _init(profile_: OpponentTier.Profile = null, seed_ := -1) -> void:
	profile = profile_ if profile_ else OpponentTier.profile(OpponentTier.Level.NOVICE)
	if seed_ >= 0:
		rng.seed = seed_
	else:
		rng.randomize()


## True if `seen`'s aura is hidden from it right now (In, and no Gyo of its own).
static func hidden_from(seen: Seen, me: Own) -> bool:
	return seen.in_strength > 0.3 and not me.gyo


## The next thing to do in neutral.
func decide(seen: Seen, me: Own) -> Plan:
	var plan := Plan.new()
	plan.circle = me.circle
	if rng.randf() < 0.18:
		plan.circle = -me.circle
	var outside := profile.outside
	var reach := profile.reach

	# Their Ko: everything else bare. Go now.
	if seen.ko > 0.12:
		plan.target = _thinnest(seen, [R.TORSO, R.HEAD])
		plan.move = Move.JAB
		plan.action = Action.ATTACK if seen.distance < reach + 1.4 else Action.APPROACH
		plan.reason = "ko is bare"
		return plan
	# They hide their aura: look with Gyo now and then.
	if hidden_from(seen, me) and me.reserve > 0.3 and rng.randf() < 0.25 + 0.5 * profile.read_chance:
		plan.action = Action.GYO
		plan.reason = "in hides it"
		return plan
	# A strong Ren: respect it.
	if seen.ren > 0.45:
		if seen.distance < outside + 0.4:
			plan.action = Action.RETREAT
			plan.reason = "ren pressure"
			return plan
		plan.action = Action.CIRCLE
		plan.reason = "waiting out ren"
		return plan
	# Too close: step out (unless it's time to hit).
	if seen.distance < reach - 0.35:
		plan.action = Action.RETREAT
		plan.reason = "too close"
		return plan
	if seen.distance > outside + 0.7:
		plan.action = Action.APPROACH
		plan.reason = "closing"
		return plan
	# Ken: make them hold it.
	var patience := 1.3 if seen.ken else 0.0
	var eager := clampf((me.since_attack - 0.9 - patience) / 2.2, 0.0, 0.85)
	if seen.exhausted or seen.health < 0.3:
		eager *= 0.5 # A spent partner gets a breather, not a beating.
	if rng.randf() < eager:
		_choose_attack(seen, me, plan)
		plan.action = Action.ATTACK
		return plan
	plan.action = Action.CIRCLE if rng.randf() < 0.75 else Action.HOLD
	plan.reason = "measuring"
	return plan


## Which blow to throw and where.
func _choose_attack(seen: Seen, me: Own, plan: Plan) -> void:
	var read := not seen.densities.is_empty() and not hidden_from(seen, me) and rng.randf() < profile.read_chance
	plan.target = _thinnest(seen, ZONES) if read else ZONES[rng.randi() % ZONES.size()]
	if not read and seen.guarding:
		# A raised guard covers head and body: go low, or through it.
		plan.target = R.LEFT_LEG if rng.randf() < 0.6 else R.TORSO
	var feint := rng.randf() < profile.feint_chance * (1.6 if seen.ken or seen.guarding else 1.0)
	if feint:
		plan.move = Move.FEINT
		plan.reason = "feint"
		return
	match plan.target:
		R.LEFT_LEG, R.RIGHT_LEG:
			plan.move = Move.KICK
		R.TORSO:
			plan.move = Move.HEAVY if rng.randf() < 0.55 else Move.JAB
		_:
			plan.move = Move.JAB if rng.randf() < 0.65 else Move.HEAVY
	plan.ko = plan.move == Move.HEAVY and profile.uses_ko and me.reserve > 0.5 and rng.randf() < 0.35
	plan.reason = "read %s" % AuraFlow.REGION_NAMES[plan.target] if read else "guess"


## The zone (of `zones`) where their aura is thinnest. Legs read as both legs.
static func _thinnest(seen: Seen, zones: Array) -> int:
	if seen.densities.is_empty():
		return zones[0]
	var best: int = zones[0]
	var lowest := INF
	for zone: int in zones:
		var d := _zone_density(seen.densities, zone)
		if d < lowest:
			lowest = d
			best = zone
	return best


static func _zone_density(densities: Dictionary, zone: int) -> float:
	if zone == R.LEFT_LEG or zone == R.RIGHT_LEG:
		return minf(densities.get(R.LEFT_LEG, 1.0), densities.get(R.RIGHT_LEG, 1.0))
	return densities.get(zone, 1.0)


## A blow of theirs has started: guard, slip back, or get caught.
## `in_reach` = it would land if nothing is done.
func reflex(seen: Seen, in_reach: bool) -> Reflex:
	if not in_reach:
		return Reflex.NONE
	if rng.randf() > profile.guard_chance:
		return Reflex.NONE
	# A heavy blow is better not to be there for at all, if there's time.
	if seen.strike_heavy and rng.randf() < 0.35 + 0.4 * profile.read_chance:
		return Reflex.SLIP
	return Reflex.GUARD
