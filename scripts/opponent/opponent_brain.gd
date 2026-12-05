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
##
## Defence and the mix-up (GuardState on both sides):
## - A guard held too long (turtling) is grabbed: guards don't stop hands.
## - A heavy or a kick of theirs that whiffs leaves them open in its recovery:
##   it steps in and punishes (trained fighters far more often).
## - Once it knows they parry, it feints to bait the parry and hits as the
##   guard comes down (GuardState gives no new window for PARRY_REARM).
## - Kicks go high and low as well as at the thigh; a trained fighter strings
##   a low kick into a blow to the head and back.
## - Reflexes by their move: a light can be parried, a low kick checked on
##   the shin, a grab stepped out of, a heavy slipped.
## - The Ryu split (AuraFlow.set_bias): offence when they turtle or their
##   guard is broken, defence when it is low, under their Ren, or when their
##   Ko gathers out of its reach (choose_bias).
##
## Ren in the fight (round 6, the same mechanics the player has):
## - Pressed up close (they keep swinging inside FLARE_RANGE), a trained
##   fighter raises Ren as a flare: the burst shoves them off and breaks their
##   windup (Action.FLARE, or Reflex.FLARE as their blow starts).
## - Against a flurry of lights it holds Ren and trades through them (Plan.
##   armour): light blows don't flinch a body in Ren.
## - A strong Ren of theirs up close is respected: a novice backs off; a
##   trained fighter backs off or braces in Ren with the split to defence
##   (Ken, Ren held evenly), and waits for it to cost them.
## - Through Gyo it sees a leg or the body run thin and puts a Ko into a kick
##   there (a Ko-kick, Plan.ko on a kick move).
## - A turtle that isn't grabbed gets a charged heavy (Plan.charge), whose
##   full charge breaks any guard short of a Ryu wall.
## - An opening (broken guard, whiff) is launched (Move.LAUNCH) and juggled
##   with air blows (Move.AIR) up to profile.juggle_hits while they're up.

##
## The information war (HatsuKnowledge; the numbers by tier in
## OpponentTier.cunning, by temper in WandererIdentity._season_cunning):
## - It keeps its own knowledge of the opponent's Hatsu (`knowledge`, fed by
##   KnowledgeWatch) and answers a tell it knows: steps off a thrown line,
##   backs out of a field, guards a blow-borne move, braces in Ren against a
##   hold (tell_reflex). A tell it has seen come to nothing often (a bluffer)
##   it believes less.
## - It knows which of its own moves the opponent has seen (`shown`, the
##   opponent's record of it): an adept prefers what they haven't seen,
##   saves its strongest for a moment they have committed, and once they
##   know a tell it begins the name and breaks it off (Plan.feint_hatsu) to
##   bait the dodge.
## - It opens with probes: for profile.probe_time it keeps its Hatsu back
##   (unless they commit), feints more, and waits to see theirs.
## - It looks with Gyo when they go quiet, or when something of theirs may be
##   lying hidden (a trap laid where it couldn't see, a move cast under In).
## - A known hold it breaks sooner and more surely (break_hold).
##
## MASTER (OpponentTier.master_habits; every branch below is gated on a
## profile field that is zero for the other tiers, so they are unchanged):
## - It times a parry into the beat it has read in your blows (anticipates,
##   OpponentNotebook "rhythm"), and parries a rhythm reactively more often.
## - A guard held past turtle_read gets a charged heavy (it breaks guards);
##   past turtle_grab, the hands.
## - Ko only into an opening (ko_open_only), Ken through your strings
##   (ken_strings), and your Ryu split read with Gyo is answered hard
##   (bias_read): your offence lean is hit, your defence lean is grabbed.
## - Its weaknesses are part of the design: winded below winded_at (no
##   flares, no Ko, no Ken), and it bites on feints (bites_on_feint), less
##   once it has seen a few, never not at all.

enum Action { HOLD, CIRCLE, APPROACH, RETREAT, ATTACK, GYO, HATSU, FLARE }
enum Move { JAB, HEAVY, KICK, FEINT, LOW_KICK, HIGH_KICK, GRAB, LAUNCH, AIR }
enum Reflex { NONE, GUARD, SLIP, PARRY, CHECK, FLARE }

const R := AuraFlow.Region
const MOVE_NAMES := ["jab", "heavy", "kick", "feint", "low kick", "high kick", "grab", "launch", "air"]
const REFLEX_NAMES := ["none", "guard", "slip", "parry", "check", "flare"]
## A Ren flare reaches this far (m; NenController.FLARE_RADIUS): it is only
## worth raising with them inside it.
const FLARE_RANGE := 2.3
## Their moves (StrikeMove ids) that land low (a high guard doesn't cover the
## legs), that grab (a guard doesn't stop them), that are heavy (better not
## to be there), and that commit the body (a whiff is a punishable recovery).
const THEIR_LOW := [&"low_kick"]
const THEIR_GRABS := [&"grab", &"throw"]
const THEIR_HEAVY := [&"heavy", &"uppercut", &"ko", &"roundhouse", &"axe_kick", &"dash_strike", &"air_stomp"]
const THEIR_COMMITTED := [&"heavy", &"uppercut", &"ko", &"roundhouse", &"axe_kick", &"low_kick",
	&"dash_strike", &"air_strike", &"air_stomp"]
## A guard held this long (s) without throwing anything reads as turtling.
const TURTLE_TIME := 1.1
const ACTION_NAMES := ["hold", "circle", "approach", "retreat", "attack", "gyo", "hatsu", "flare"]
const LINE := &"line"
const COCOON := &"cocoon"
## A move for up close (a wanderer's field round the body; Tsumugi has none).
const CLOSE := &"close"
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
	## Her own Hatsu holds them: bind strength on them from her (0 = none), slowed by her.
	var bound := 0.0
	var slowed := false
	## Their own field (or trap): metres from her to its edge (< 0 inside; INF if none).
	var their_field := INF
	## Their ranged Hatsu is gathering or flying.
	var their_ranged := false
	## Their blow just ended (the beat after it), and they have swung lately.
	var recovering := false
	var pressing := false
	## Keeping out of reach.
	var kiting := false
	## Seconds their guard has been up without a blow (0 when down), and
	## whether that is turtling.
	var guard_time := 0.0
	var turtling := false
	## Their guard is broken right now (GuardState), or their heavy or kick
	## just whiffed: open, for a moment.
	var guard_broken := false
	var whiffed := false
	## The move id of their blow in progress (&"" none): StrikeMove.id or
	## the kind's name.
	var their_move: StringName = &""
	## Their Ryu split as read (AuraFlow.read_bias: honest only with Gyo).
	var bias := 0.0
	## Off their feet from its own launch (a juggle window), right now.
	var airborne := false
	## A tell of their Hatsu is showing right now, the move (if it reads which
	## one), and how well it knows that move (HatsuKnowledge.edge, 0 unknown).
	var their_tell := false
	var their_tell_move: Dictionary = {}
	var their_tell_known := 0.0
	## Seconds since they last threw a blow or a Hatsu.
	var quiet := 0.0
	## Something of theirs may be lying hidden: traps laid it doesn't know
	## about, a cast under In it couldn't read (0..1).
	var suspect := 0.0
	## They have used their Hatsu this bout.
	var shown_hatsu := false
	## Committed: in their own cast, recovering from a blow, whiffed, guard
	## broken. The moment for a saved move.
	var committed := false


## Its own state.
class Own:
	var health := 1.0
	var reserve := 1.0
	var gyo := false
	## Seconds since its last attack ended.
	var since_attack := 10.0
	var circle := 1.0
	## Hatsu moves ready to use now (ids), Cocoon lying armed, seconds since
	## its last Hatsu move, seconds into the bout, how far its line reaches.
	var hatsu_ready: Array[StringName] = []
	var cocoon_armed := false
	var since_hatsu := 99.0
	var bout_time := 99.0
	var line_range := 8.0
	## A Ren flare could go off now (off cooldown, the AP for it).
	var flare_ready := false
	## Air blows it has landed on their current launch.
	var juggle := 0
	## Its strongest move (OpponentHatsu.strongest), how well the opponent
	## knows each of its moves (id -> HatsuKnowledge.edge), and the ones whose
	## tell they would recognise (id -> true).
	var hatsu_best: StringName = &""
	var hatsu_known := {}
	var hatsu_tell_known := {}


class Plan:
	var action := Action.HOLD
	var move := Move.JAB
	var target := R.HEAD
	## +1 circles to its left, -1 to its right.
	var circle := 1.0
	## The heavy blow is a true Ko this time.
	var ko := false
	var reason := ""
	## Action.HATSU: which move (OpponentHatsu id).
	var hatsu: StringName = &""
	## A combination: the blows that follow (Move) and the pause before each (s).
	var combo: Array[int] = []
	var rhythm: Array[float] = []
	## Keep the guard up while doing it (against their ranged Hatsu).
	var guard := false
	## The Ryu split to lean into while doing it (-1 defence .. +1 offence).
	var bias := 0.0
	## Hold Ren through it (armour against lights; with a defence split it is
	## the brace against their Ren).
	var armour := false
	## The heavy is held as a charged heavy (a long, coiled wind-up).
	var charge := false
	## Action.HATSU: the name is begun and broken off, a false tell (bait).
	var feint_hatsu := false
	## Action.HATSU: cast under In (cloaked).
	var cloak := false


var profile: OpponentTier.Profile
var rng := RandomNumberGenerator.new()
## What it has noticed this bout (null = nothing): turns habits against them.
var notebook: OpponentNotebook
## What it knows of their Hatsu (KnowledgeWatch.mine), and what they know of
## its own (KnowledgeWatch.you: the moves it has shown them). Null = nothing.
var knowledge: HatsuKnowledge
var shown: HatsuKnowledge


func _init(profile_: OpponentTier.Profile = null, seed_ := -1) -> void:
	profile = profile_ if profile_ else OpponentTier.profile(OpponentTier.Level.NOVICE)
	if seed_ >= 0:
		rng.seed = seed_
	else:
		rng.randomize()


## True if `seen`'s aura is hidden from it right now (In, and no Gyo of its own).
static func hidden_from(seen: Seen, me: Own) -> bool:
	return seen.in_strength > 0.3 and not me.gyo


## The next thing to do in neutral, with the Ryu split to lean into for it.
func decide(seen: Seen, me: Own) -> Plan:
	var plan := _decide(seen, me)
	plan.bias = choose_bias(seen, me, plan)
	return plan


func _decide(seen: Seen, me: Own) -> Plan:
	var plan := Plan.new()
	plan.circle = me.circle
	if rng.randf() < 0.18:
		plan.circle = -me.circle
	var outside := profile.outside
	var reach := profile.reach
	var winded := is_winded(me)

	# Their Ko: everything else bare. Go now.
	if seen.ko > 0.12:
		plan.target = _thinnest(seen, [R.TORSO, R.HEAD])
		plan.move = Move.JAB
		plan.action = Action.ATTACK if seen.distance < reach + 1.4 else Action.APPROACH
		plan.reason = "ko is bare"
		return plan
	# Held by its silk: punish it now, before it wears off.
	if seen.bound > 0.25 or (seen.slowed and seen.distance < reach + 1.0):
		plan.target = _thinnest(seen, [R.TORSO, R.HEAD])
		plan.move = Move.HEAVY
		plan.ko = profile.uses_ko and me.reserve > 0.45 and rng.randf() < 0.4
		plan.action = Action.ATTACK if seen.distance < reach + 1.4 else Action.APPROACH
		plan.reason = "punish the held"
		return plan
	# Launched by it and still up: follow them into the air.
	if seen.airborne and me.juggle < profile.juggle_hits and seen.distance < profile.reach + 1.3:
		plan.action = Action.ATTACK
		plan.move = Move.AIR
		plan.target = R.TORSO
		plan.reason = "juggle %d" % (me.juggle + 1)
		return plan
	# Their field: don't stand in it.
	if seen.their_field < 0.8:
		plan.action = Action.RETREAT
		plan.reason = "out of the field"
		return plan
	# Their ranged Hatsu coming: guard turned to it, moving off the line.
	if seen.their_ranged and seen.distance > reach + 0.4:
		plan.guard = profile.level >= OpponentTier.Level.STEADY
		plan.action = Action.APPROACH if habit(&"ranged") > 0.5 else Action.CIRCLE
		plan.circle = me.circle if rng.randf() < 0.5 else -me.circle
		plan.reason = "shield vs shot"
		return plan
	# They hide their aura: look with Gyo now and then (sooner once it knows they do).
	if hidden_from(seen, me) and me.reserve > 0.3 and rng.randf() < 0.25 + 0.5 * profile.read_chance + 0.4 * habit(&"in_user"):
		plan.action = Action.GYO
		plan.reason = "in hides it"
		return plan
	# They've gone quiet, or something of theirs may lie hidden: look.
	if not me.gyo and me.reserve > 0.3 and profile.gyo_quiet > 0.0 \
			and (seen.quiet > 2.5 or seen.suspect > 0.0 or seen.in_strength > 0.12) \
			and rng.randf() < profile.gyo_quiet * (0.5 + 0.5 * maxf(seen.suspect, clampf((seen.quiet - 2.5) / 3.0, 0.0, 1.0))):
		plan.action = Action.GYO
		plan.reason = "something hidden" if seen.suspect > 0.0 else "they went quiet"
		return plan
	# A strong Ren: respect it.
	if seen.ren > 0.45:
		if seen.distance < outside + 0.4:
			# Trained: brace in Ren with the split to defence (Ken) and give
			# a little ground, rather than turning to run.
			if profile.level >= OpponentTier.Level.STEADY and me.reserve > 0.35 \
					and rng.randf() < 0.25 + 0.4 * profile.bias_skill:
				plan.action = Action.CIRCLE
				plan.armour = true
				plan.reason = "ken vs ren"
				return plan
			plan.action = Action.RETREAT
			plan.reason = "ren pressure"
			return plan
		plan.action = Action.CIRCLE
		plan.reason = "waiting out ren"
		return plan
	# Their guard just broke, or their big blow whiffed: open. Hit it now.
	if (seen.guard_broken or seen.whiffed) and seen.distance < reach + profile.punish_reach \
			and rng.randf() < (0.9 if seen.guard_broken else profile.punish_chance):
		plan.action = Action.ATTACK
		plan.target = _thinnest(seen, [R.TORSO, R.HEAD])
		plan.move = Move.HEAVY
		if profile.level >= OpponentTier.Level.STEADY and rng.randf() < profile.high_low * 0.4:
			plan.move = Move.HIGH_KICK
			plan.target = R.HEAD
		plan.reason = "guard broken" if seen.guard_broken else "punish whiff"
		# A master puts its Ko into the opening (only there: ko_open_only).
		if profile.ko_open_only and profile.uses_ko and not winded and me.reserve > 0.45 and rng.randf() < 0.5:
			plan.move = Move.HEAVY
			plan.target = _thinnest(seen, [R.TORSO, R.HEAD])
			plan.ko = true
			plan.reason = "ko the opening"
			return plan
		# Launch the open body and follow it up into the air.
		if profile.juggle_hits > 0 and rng.randf() < profile.launch_chance:
			plan.move = Move.LAUNCH
			plan.target = R.HEAD
			plan.reason = "launch " + plan.reason
		return plan
	# A master reads a held guard sooner: a charged heavy first (it breaks a
	# guard), the hands once it has been held long; a split leaned to defence
	# (read with Gyo) is grabbed sooner too.
	if profile.turtle_grab > 0.0 and seen.turtling:
		var lean_def := clampf(-seen.bias, 0.0, 1.0) * profile.bias_read
		if seen.guard_time > profile.turtle_grab and seen.distance < reach + 0.7 \
				and rng.randf() < profile.grab_chance + 0.3 * habit(&"turtles") + 0.3 * lean_def:
			plan.action = Action.ATTACK
			plan.move = Move.GRAB
			plan.target = R.TORSO
			plan.reason = "grab the turtle"
			return plan
		if seen.distance < reach + 1.2 and rng.randf() < profile.charge_chance + 0.2 * habit(&"turtles"):
			plan.action = Action.ATTACK
			plan.move = Move.HEAVY
			plan.charge = true
			plan.target = R.TORSO
			plan.reason = "break the guard"
			return plan
	# Turtling behind a guard: hands go round a guard. Grab it. (A master
	# keeps its hands for a guard held past turtle_grab; 0 below MASTER.)
	if seen.turtling and seen.guard_time >= profile.turtle_grab and seen.distance < reach + 0.7 and rng.randf() < profile.grab_chance + 0.3 * habit(&"turtles"):
		plan.action = Action.ATTACK
		plan.move = Move.GRAB
		plan.target = R.TORSO
		plan.reason = "grab the turtle"
		return plan
	# ...or wind a charged heavy into it: full charge goes through a guard.
	if seen.turtling and seen.distance < reach + 1.2 and rng.randf() < profile.charge_chance + 0.2 * habit(&"turtles"):
		plan.action = Action.ATTACK
		plan.move = Move.HEAVY
		plan.charge = true
		plan.target = R.TORSO
		plan.reason = "charge the turtle"
		return plan
	# Pressed up close: burst Ren out and shove them off.
	if seen.pressing and me.flare_ready and not winded and seen.distance < FLARE_RANGE and seen.ren < 0.45 \
			and rng.randf() < profile.flare_chance + 0.25 * habit(&"rushes"):
		plan.action = Action.FLARE
		plan.reason = "flare off pressure"
		return plan
	# A master holds Ken through a string it can't flare off: the lights
	# don't move a body in Ren, and the split leans to defence.
	if profile.ken_strings > 0.0 and seen.pressing and not winded and seen.distance < FLARE_RANGE \
			and not seen.strike_heavy and me.reserve > 0.35 and rng.randf() < profile.ken_strings:
		plan.action = Action.CIRCLE
		plan.armour = true
		plan.reason = "ken vs string"
		return plan
	# Too close: step out (unless it's time to hit).
	if seen.distance < reach - 0.35:
		plan.action = Action.RETREAT
		plan.reason = "too close"
		return plan
	# The ability, when the moment is right for it.
	var hatsu := choose_hatsu(seen, me)
	if hatsu != &"":
		plan.action = Action.HATSU
		plan.hatsu = hatsu
		plan.reason = "hatsu %s" % hatsu
		# They know this tell: show it, break it off, and hit the dodge.
		if bool(me.hatsu_tell_known.get(hatsu, false)) and rng.randf() < profile.hatsu_feint:
			plan.feint_hatsu = true
			plan.reason = "false tell %s" % hatsu
		elif rng.randf() < profile.cloak_chance * (1.0 - 0.5 * float(me.hatsu_known.get(hatsu, 0.0))):
			# Hidden while it matters: a move they don't know yet, cast under In.
			plan.cloak = true
		return plan
	# Their field is up and she is just outside it: wait at its edge rather
	# than walking back in (her line still reaches across).
	if seen.their_field < 1.6:
		plan.action = Action.CIRCLE if rng.randf() < 0.6 else Action.HOLD
		plan.reason = "edge of the field"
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
	# Bait: it knows they parry, so it shows a blow that isn't there.
	if rng.randf() < profile.bait_chance * habit(&"parries"):
		plan.move = Move.FEINT
		plan.reason = "bait parry"
		return
	var feint_chance := profile.feint_chance * (1.6 if seen.ken or seen.guarding else 1.0)
	if probing(seen, me):
		feint_chance += 0.25 # Probing: shows them blows to see what they answer with.
	var feint := rng.randf() < feint_chance
	if feint:
		plan.move = Move.FEINT
		plan.reason = "probe" if probing(seen, me) else "feint"
		return
	# Through Gyo a leg or the body reads thin: a Ko into the kick there.
	if read and me.gyo and profile.uses_ko and me.reserve > 0.5 and plan.target != R.HEAD and _ko_allowed(seen, me) \
			and _zone_density(seen.densities, plan.target) < 0.75 * _mean_density(seen.densities) \
			and rng.randf() < profile.ko_kick_chance:
		plan.move = Move.KICK if plan.target == R.TORSO else Move.LOW_KICK
		if plan.move == Move.LOW_KICK and rng.randf() < 0.5:
			plan.move = Move.KICK
		plan.ko = true
		plan.reason = "ko-kick thin %s" % AuraFlow.REGION_NAMES[plan.target]
		return
	# Against a flurry of lights: hold Ren and trade through them.
	if seen.pressing and not seen.strike_heavy and rng.randf() < profile.armour_chance:
		plan.armour = true
	match plan.target:
		R.LEFT_LEG, R.RIGHT_LEG:
			# The thigh kick, or (trained) a sweep at the shin under the guard.
			plan.move = Move.LOW_KICK if rng.randf() < profile.high_low * 0.6 else Move.KICK
		R.TORSO:
			plan.move = Move.HEAVY if rng.randf() < 0.55 else Move.JAB
			if profile.juggle_hits > 0 and rng.randf() < profile.launch_chance * 0.35:
				plan.move = Move.LAUNCH
		_:
			plan.move = Move.JAB if rng.randf() < 0.65 else Move.HEAVY
			# High: a roundhouse to the head now and then (never a novice's).
			if rng.randf() < profile.kick_share * profile.high_low * 0.5:
				plan.move = Move.HIGH_KICK
	plan.ko = plan.move == Move.HEAVY and profile.uses_ko and me.reserve > 0.5 and _ko_allowed(seen, me) and rng.randf() < 0.35
	# A heavy into a raised guard is sometimes held as a charged heavy.
	if plan.move == Move.HEAVY and not plan.ko and seen.guarding and rng.randf() < profile.charge_chance * 0.5:
		plan.charge = true
	plan.reason = "read %s" % AuraFlow.REGION_NAMES[plan.target] if read else "guess"
	_add_combo(plan)


## A trained fighter strings blows together, and varies the beat between
## them: mostly a quick follow, now and then a held half-beat that catches a
## guard coming down too early.
func _add_combo(plan: Plan) -> void:
	if plan.ko or rng.randf() >= profile.combo_chance:
		return
	var follow: Array[int] = []
	match plan.move:
		Move.JAB:
			var r := rng.randf()
			follow.append(Move.JAB if r < 0.35 else (Move.HEAVY if r < 0.75 else Move.KICK))
			# High then low: the jab draws the guard up, the sweep goes under.
			if follow[0] == Move.KICK and rng.randf() < profile.high_low:
				follow[0] = Move.LOW_KICK
		Move.KICK, Move.LOW_KICK:
			follow.append(Move.JAB)
		Move.HIGH_KICK:
			follow.append(Move.LOW_KICK if rng.randf() < profile.high_low else Move.JAB)
		Move.HEAVY:
			if plan.charge:
				return
			follow.append(Move.KICK if rng.randf() < 0.5 else Move.JAB)
		Move.LAUNCH:
			return # The juggle follows on its own (Seen.airborne).
		_:
			return
	if profile.level >= OpponentTier.Level.ADEPT and follow[0] == Move.JAB and rng.randf() < 0.45:
		follow.append(Move.HEAVY)
	for m in follow:
		plan.combo.append(m)
		plan.rhythm.append(rng.randf_range(0.26, 0.42) if rng.randf() < profile.broken_rhythm else rng.randf_range(0.02, 0.09))


## A Ko needs the moment: always, below MASTER; for a master only into an
## opening (they committed, whiffed, broke, are recovering) and never winded.
func _ko_allowed(seen: Seen, me: Own) -> bool:
	if not profile.ko_open_only:
		return true
	return not is_winded(me) and (seen.committed or seen.recovering or seen.whiffed or seen.guard_broken)


## True when its reserve has run low enough to fight winded (MASTER only:
## the aura it spends is the weakness a learner can make it pay).
func is_winded(me: Own) -> bool:
	return profile.winded_at > 0.0 and me.reserve < profile.winded_at


## Their blows have come on a beat it has read: does it time a parry into
## the next one (before it starts)? MASTER only (profile.anticipate).
func anticipates() -> bool:
	if profile.anticipate <= 0.0:
		return false
	return rng.randf() < profile.anticipate * clampf(habit(&"rhythm"), 0.0, 1.0)


## A blow of theirs has started: does it commit a defence to it so fully
## that, if it is a feint, it reels (MASTER: it believes the tells it reads)?
## It learns feints a little, never all the way: half of `bites` at worst.
func bites_on_feint() -> bool:
	if profile.bites <= 0.0:
		return false
	return rng.randf() < profile.bites * (1.0 - 0.5 * clampf(habit(&"feints"), 0.0, 1.0))


## How sure it is of one of their habits, as far as it turns habits against them.
func habit(id: StringName) -> float:
	return notebook.habit(id) * profile.adapts if notebook else 0.0


## Which Hatsu move to use now (&"" for none). The line from range (an
## opener, against someone keeping away, into a recovering or spent body),
## Cocoon armed against someone who keeps rushing in. Never into a guard it
## can see costing it, never when its reserve can't spare it, never on a
## partner already beaten.
func choose_hatsu(seen: Seen, me: Own) -> StringName:
	if me.hatsu_ready.is_empty() or me.since_hatsu < profile.hatsu_gap or seen.health < 0.3:
		return &""
	# Probing: its own Hatsu stays back until it has seen theirs (or they commit).
	if probing(seen, me) and not seen.committed:
		return &""
	var pick := _choose_hatsu(seen, me)
	if pick == &"":
		return pick
	# The strongest is kept for when they have committed (while it has others).
	if pick == me.hatsu_best and me.hatsu_ready.size() > 1 and not seen.committed and rng.randf() < profile.save_best:
		return &""
	# A move they already know well is used less; one they haven't seen, gladly.
	var known := float(me.hatsu_known.get(pick, 0.0))
	if known > 0.4 and rng.randf() < profile.prefers_unseen * (known - 0.4):
		return &""
	return pick


## True while it is still probing: early in the bout, before their Hatsu shows.
func probing(seen: Seen, me: Own) -> bool:
	return profile.probe_time > 0.0 and me.bout_time < profile.probe_time and not seen.shown_hatsu


func _choose_hatsu(seen: Seen, me: Own) -> StringName:
	if LINE in me.hatsu_ready and seen.distance > profile.reach + 1.2 and seen.distance < me.line_range:
		var chance := profile.hatsu_chance + 0.35 * habit(&"kites") + 0.2 * habit(&"ranged")
		if seen.recovering or seen.exhausted:
			chance += 0.25
		if me.bout_time < 4.0 and profile.level >= OpponentTier.Level.ADEPT and profile.probe_time <= 0.0:
			chance += 0.3 # An opener (a fighter who doesn't probe).
		if seen.committed and LINE == me.hatsu_best:
			chance += 0.25 * profile.save_best # The saved move, now they've committed.
		if seen.guarding:
			chance *= 0.45 # Ryu on the forearms takes the gum.
		if seen.ken:
			chance *= 0.5
		if rng.randf() < chance:
			return LINE
	if COCOON in me.hatsu_ready and not me.cocoon_armed and seen.distance < profile.outside + 0.6:
		var chance := 0.06 + 0.45 * habit(&"rushes") + (0.2 if seen.pressing else 0.0)
		if rng.randf() < chance:
			return COCOON
	if CLOSE in me.hatsu_ready and seen.distance < profile.reach + 0.9:
		var chance := profile.hatsu_chance + (0.2 if seen.pressing else 0.0) + 0.25 * habit(&"rushes")
		if seen.guarding:
			chance += 0.1 # A field doesn't care about forearms.
		if rng.randf() < chance:
			return CLOSE
	return &""


## Their blow has just ended near it: is the guard down long enough to hit?
func counter_after_strike(seen: Seen) -> bool:
	if profile.level < OpponentTier.Level.STEADY or seen.distance > profile.reach + 0.45:
		return false
	var h := habit(&"drops_guard")
	return h > 0.25 and rng.randf() < 0.35 + 0.5 * h


## Held by someone's Nen (bind or compel of `strength`): flare Ren to break it?
## `known` (0..1, HatsuKnowledge.edge of the move holding it): a hold it has
## read is met with the flare ready, a little stronger and surer.
func break_hold(strength: float, reserve: float, known := 0.0) -> bool:
	var k := clampf(known, 0.0, 1.0) * profile.counters_known
	return profile.ren_break + 0.25 * k > strength and reserve > 0.25 and rng.randf() < 0.6 + 0.3 * k


## Their Hatsu tell is showing (`seen.their_tell_move`): what to do about it,
## if it knows the move (HatsuKnowledge.edge in seen.their_tell_known). A
## thrown line or shot: step off it; a field or trap: back out; a hold:
## brace in Ren (FLARE); blows that carry it: guard. Unknown: nothing (the
## move lands at full surprise). A tell that has often come to nothing is
## believed less (`knowledge.bluff_rate`).
func tell_reflex(seen: Seen, flare_ready := false) -> Reflex:
	if not seen.their_tell or seen.their_tell_move.is_empty() or seen.their_tell_known < HatsuKnowledge.TELL_AT:
		return Reflex.NONE
	var believe := 1.0 - (knowledge.bluff_rate() * profile.adapts if knowledge else 0.0)
	if rng.randf() > profile.counters_known * seen.their_tell_known * believe:
		return Reflex.NONE
	var move := seen.their_tell_move
	for e in HatsuParts.effects_of(move):
		if StringName(e.get("id", &"")) in [&"bind", &"compel", &"seal"] and flare_ready and seen.distance < FLARE_RANGE:
			return Reflex.FLARE
	match HatsuParts.reach(HatsuParts.carrier_of(move)):
		HatsuParts.Reach.RANGED, HatsuParts.Reach.AREA, HatsuParts.Reach.TRAP, HatsuParts.Reach.CONTROL:
			return Reflex.SLIP
	return Reflex.GUARD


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


static func _mean_density(densities: Dictionary) -> float:
	if densities.is_empty():
		return 1.0
	var total := 0.0
	for zone: int in densities:
		total += float(densities[zone])
	return total / densities.size()


static func _zone_density(densities: Dictionary, zone: int) -> float:
	if zone == R.LEFT_LEG or zone == R.RIGHT_LEG:
		return minf(densities.get(R.LEFT_LEG, 1.0), densities.get(R.RIGHT_LEG, 1.0))
	return densities.get(zone, 1.0)


## A blow of theirs has started: guard, parry, check, slip back, or get
## caught. `in_reach` = it would land if nothing is done. `seen.their_move`
## says what it is: a grab is stepped out of (a guard doesn't stop hands),
## a low kick checked on the shin or stepped back from, a light or a heavy
## parried by a skilled fighter (a heavy less often: more to read, more to
## lose), a heavy otherwise better slipped.
func reflex(seen: Seen, in_reach: bool, guard_ready := true, flare_ready := false) -> Reflex:
	if not in_reach:
		return Reflex.NONE
	if rng.randf() > profile.guard_chance:
		return Reflex.NONE
	var move := seen.their_move
	# Pressed with blow after blow, a trained fighter bursts Ren out as the
	# next one starts: the flare breaks the windup and shoves them off.
	if flare_ready and seen.pressing and seen.distance < FLARE_RANGE and not (move in THEIR_GRABS) \
			and rng.randf() < profile.flare_chance * 0.6:
		return Reflex.FLARE
	if move in THEIR_GRABS:
		return Reflex.SLIP if rng.randf() < 0.3 + 0.5 * profile.read_chance else Reflex.NONE
	if move in THEIR_LOW:
		if profile.level >= OpponentTier.Level.STEADY and rng.randf() < 0.6:
			return Reflex.CHECK
		return Reflex.SLIP if rng.randf() < 0.5 else Reflex.NONE
	if not guard_ready:
		return Reflex.SLIP if rng.randf() < 0.6 else Reflex.NONE
	var parry := profile.parry_chance * (0.6 if seen.strike_heavy else 1.0) + 0.25 * habit(&"repeats") \
		+ profile.rhythm_parry * clampf(habit(&"rhythm"), 0.0, 1.0)
	if rng.randf() < parry:
		return Reflex.PARRY
	# A heavy blow is better not to be there for at all, if there's time.
	if seen.strike_heavy and rng.randf() < 0.35 + 0.4 * profile.read_chance:
		return Reflex.SLIP
	return Reflex.GUARD


## Grabbed: does it break out? Only if it reacts inside the window, and
## then on its skill (a novice is mostly thrown).
func breaks_grab(reaction: float, window := OpponentMoves.GRAB_BREAK_WINDOW) -> bool:
	if reaction > window:
		return false
	return rng.randf() < profile.grab_break


## The Ryu split to lean into (-1 all defence .. +1 all offence) for `plan`
## in this situation, before the user's own limit (AuraFlow clamps to its
## bias_limit). A trained fighter leans hard and with the moment; a novice
## barely leans. Their read split (`seen.bias`) is answered too: someone
## leaning all into offence is met with a guard that holds.
func choose_bias(seen: Seen, me: Own, plan: Plan = null) -> float:
	var want := profile.bias_lean
	var attacking := plan != null and plan.action == Action.ATTACK
	if seen.ko > 0.12:
		# Their Ko: everything else of theirs is bare, but the fist is death.
		# In reach and striking first: offence; otherwise brace.
		want = 0.6 if attacking and seen.distance < profile.reach + 0.6 else -0.75
	elif me.health < 0.35:
		want = -0.6
	elif seen.guard_broken or seen.turtling or seen.exhausted:
		want = 0.65
	elif seen.ren > 0.45:
		want = -0.45 if plan == null or not plan.armour else -0.7
	elif attacking:
		want += 0.35 if plan.move != Move.FEINT else 0.0
	elif plan != null and plan.action == Action.RETREAT:
		want -= 0.3
	elif seen.pressing:
		want -= 0.2
	# Their lean, as far as it is read: offence against offence is a race.
	want -= 0.25 * clampf(seen.bias, 0.0, 1.0) * profile.read_chance
	# A master answers the read lean hard: their offence lean leaves the body
	# thin, so its own blow goes in heavy; out of a blow it braces for theirs.
	if profile.bias_read > 0.0 and seen.bias > 0.3:
		want += (0.4 if attacking else -0.3) * profile.bias_read
	want *= profile.bias_skill
	# A little of its own mood, so bouts don't repeat.
	want += rng.randf_range(-0.08, 0.08) * (1.0 - profile.bias_skill * 0.5)
	return clampf(want, -1.0, 1.0)
