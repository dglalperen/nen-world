class_name OpponentTier
extends RefCounted
## How good a sparring partner is, as Nen training rather than as a dial:
## each level is a NenProgress (experience in the three qualities, techniques
## learned and how well), and the partner's live NenStats are derived from it
## exactly as the player's are. Its fighting habits (how fast it reacts, how
## long its tells are, how often it feints, how well it reads aura) are then
## read off those same stats, so a partner with a quicker Ryu also guards in
## time more often. Pure logic.
##
## MASTER sits above ADEPT and is never reached by training up a partner:
## only the challenge board (ChallengeBoard) sets it. It is the opponent you
## beat by using the whole system, so its habits are written out in
## master_habits() below, and so are its weaknesses (a learner has to be able
## to find them; the debrief names them too, ChallengeLessons):
## - its tells are short but always the same: its heavy is one fixed coil,
##   Ren flaring on the commit, never a broken rhythm;
## - its own heavy leaves it open: a long recovery, longer still on a miss;
## - its aura is finite: every parry, flare, Ken and Ko is paid for, and once
##   its reserve runs low it fights winded (slower, no flares, no Ko);
## - it believes tells it has read: a feint it bites on (a guard raised for a
##   blow that never comes) leaves it reeling for a beat.

enum Level { NOVICE, STEADY, ADEPT, MASTER }

const NAMES := ["Novice", "Steady", "Adept", "Master"]
const T := NenProgress.Technique
const Q := NenProgress.Quality

## Experience per quality and proficiency per technique for each level.
const TRAINING := {
	Level.NOVICE: {
		"xp": {Q.QUANTITY: 60.0, Q.OUTPUT: 30.0, Q.CONTROL: 50.0},
		"skill": {T.TEN: 0.45, T.ZETSU: 0.3, T.REN: 0.3, T.GYO: 0.2, T.RYU: 0.12, T.KEN: 0.1},
	},
	Level.STEADY: {
		"xp": {Q.QUANTITY: 160.0, Q.OUTPUT: 120.0, Q.CONTROL: 180.0},
		"skill": {T.TEN: 0.75, T.ZETSU: 0.6, T.REN: 0.6, T.GYO: 0.5, T.RYU: 0.45, T.KEN: 0.4, T.KO: 0.2},
	},
	Level.ADEPT: {
		"xp": {Q.QUANTITY: 360.0, Q.OUTPUT: 300.0, Q.CONTROL: 460.0},
		"skill": {T.TEN: 0.95, T.ZETSU: 0.85, T.REN: 0.85, T.GYO: 0.85, T.RYU: 0.85, T.KEN: 0.8,
			T.KO: 0.6, T.IN: 0.6},
	},
	# Near the top of all three qualities and every technique: a notch above an
	# adept's numbers, not a different game (stats still come from NenProgress).
	Level.MASTER: {
		"xp": {Q.QUANTITY: 600.0, Q.OUTPUT: 520.0, Q.CONTROL: 820.0},
		"skill": {T.TEN: 1.0, T.ZETSU: 0.95, T.REN: 0.95, T.GYO: 0.95, T.RYU: 0.95, T.KEN: 0.95,
			T.KO: 0.85, T.IN: 0.9, T.SHU: 0.85, T.EN: 0.8},
	},
}


## The fighting habits that follow from a body of training.
class Profile:
	var level := 0
	var stats: NenStats
	var progress: NenProgress
	## Seconds from seeing a blow start to the guard (or a step back) beginning.
	var reaction := 0.35
	## The random spread on each reaction (× reaction): nobody reacts in the
	## same frame twice. A master's spread is tighter, never frame-perfect.
	var reaction_jitter := Vector2(0.85, 1.2)
	## Chance it reacts to a blow at all (a novice is often caught flat).
	var guard_chance := 0.6
	## Multiplies every tell (wind-up) length: a novice telegraphs long.
	var tell_scale := 1.0
	## Chance a committed attack is a feint instead.
	var feint_chance := 0.1
	## Chance it reads where the player's aura sits (and aims at the thin spot).
	var read_chance := 0.5
	## Ryu share it moves into a striking limb, and into an expected target.
	var strike_ryu := 0.4
	var guard_ryu := 0.4
	## Seconds between decisions in neutral.
	var think := 0.4
	## Hides its Ryu with In (only Gyo shows where its aura sits).
	var uses_in := false
	## Throws a true Ko for its heavy blow sometimes (everything in the fist).
	var uses_ko := false
	## Ko charge it builds for one (0..1).
	var ko_charge := 0.5
	## Seconds it keeps Gyo up when it decides to look.
	var gyo_hold := 3.0
	var max_health := 140.0
	## Health share at which it stops and yields.
	var yield_at := 0.2
	## Preferred distance (m) between bodies while measuring, and striking range.
	var outside := 2.25
	var reach := 1.05
	## Top footwork speed (m/s).
	var speed := 1.6
	## Chance a committed attack carries on into a combination, and how often
	## a combination breaks its rhythm (a held half-beat before the next blow).
	var combo_chance := 0.0
	var broken_rhythm := 0.0
	## How readily it reaches for its Hatsu when the moment is right (0 = never).
	var hatsu_chance := 0.0
	## Seconds it waits between Hatsu moves.
	var hatsu_gap := 8.0
	## Strongest hold (bind/compel strength) a Ren flare breaks (0 = can't).
	var ren_break := 0.0
	## Share of a compel's steering its own legs fight off.
	var compel_resist := 0.15
	## Turns habits it has seen against the opponent (0..1).
	var adapts := 0.0
	## Defence as a skill (GuardState): chance it times a guard into a parry
	## when it reacts to a blow in time, and how long a parry of the
	## opponent's leaves it reeling (s): the opponent's counter window.
	var parry_chance := 0.1
	var parried_time := 0.75
	## 0..1 how plainly it shows a parry coming (the lead palm opens, the
	## forearm's aura gathers a beat early). An honest teacher shows it.
	var parry_tell := 0.6
	## Grabs: chance it grabs a turtling opponent, chance it breaks out of
	## a grab of theirs (if it reacts in time).
	var grab_chance := 0.0
	var grab_break := 0.1
	## Share of its attacks thrown as kicks, and of those how many go high or
	## low (a mix-up), rather than the plain leg kick.
	var kick_share := 0.3
	var high_low := 0.0
	## Chance it punishes a whiffed heavy or kick of theirs in its recovery.
	var punish_chance := 0.2
	## Chance it feints to bait a parry once it knows the opponent parries.
	var bait_chance := 0.0
	## The Ryu split (AuraFlow.set_bias): its resting lean (- defence,
	## + offence: a temperament) and how fully it leans with the situation.
	var bias_lean := 0.0
	var bias_skill := 0.5
	## Ren in the fight (round 6): chance it flares Ren when pressed up close,
	## chance it holds Ren to trade through a flurry of lights, chance it puts
	## a Ko into a kick at a region Gyo shows thin, chance it charges a heavy
	## into a turtle (or a raised guard), chance it launches an opening, how
	## many air blows it follows a launch with, and on its own landing from
	## one, the chance it techs (rolls up at once) rather than lying.
	var flare_chance := 0.0
	var armour_chance := 0.0
	var ko_kick_chance := 0.0
	var charge_chance := 0.1
	var launch_chance := 0.0
	var juggle_hits := 0
	var tech_chance := 0.15
	## Get-up when floored: chance of a kip-up (skilled) and of a roll-away.
	var kip_up := 0.0
	var roll_away := 0.2
	## The information war (HatsuKnowledge, KnowledgeWatch). A novice is
	## honest and readable: every one of these is 0 for it.
	## Seconds at the start of a bout it keeps its own Hatsu back and probes
	## (measures, feints, waits) to see yours first.
	var probe_time := 0.0
	## Chance a Hatsu move is cast under In (cloaked: only Gyo sees it).
	var cloak_chance := 0.0
	## Chance it fakes a Hatsu tell (begins the name, breaks it off, hits the
	## opening) once you know that move's tell.
	var hatsu_feint := 0.0
	## Chance it keeps its strongest move back until you have committed (a
	## whiff, a broken guard, a cast of your own, a recovery).
	var save_best := 0.0
	## Chance per decision it looks with Gyo when you go quiet or it suspects
	## something laid under In.
	var gyo_quiet := 0.0
	## How strongly it prefers moves you haven't seen yet (surprise).
	var prefers_unseen := 0.0
	## How fast it learns your Hatsu (HatsuKnowledge.acuity): a reader's skill.
	var learns := 1.0
	## How fully it turns what it knows of your Hatsu into answers (reacting
	## to a known tell, breaking a known hold sooner).
	var counters_known := 0.0
	## Master habits (all off below MASTER, so the other tiers fight exactly
	## as they always have; see master_habits for the numbers and the why).
	## Seconds it stands open after its own heavy (and extra on a miss).
	var heavy_recover := 0.25
	var whiff_recover := 0.0
	## Chance it times a parry into the beat it has read in your blows
	## (OpponentNotebook habit "rhythm"), and extra reactive parry per rhythm.
	var anticipate := 0.0
	var rhythm_parry := 0.0
	## Chance it commits to a defence when a blow of yours starts and turns out
	## to be a feint: it reels for bite_reel (it believes the tells it reads).
	var bites := 0.0
	var bite_reel := 0.34
	## Seconds a held guard reads as turtling (OpponentBrain.TURTLE_TIME
	## below MASTER), and how long until it grabs rather than charges (0: the
	## old order, grab first).
	var turtle_read := 1.1
	var turtle_grab := 0.0
	## Ko only into an opening (a whiff, a broken guard, a recovery, a hold).
	var ko_open_only := false
	## AP spent on each defensive reflex (Ryu snapped into the forearm).
	var reflex_cost := 0.0
	## Reserve share below which it fights winded: slower, no flares, no Ko.
	var winded_at := 0.0
	## How hard it answers your Ryu split read with Gyo (0 = the old small lean).
	var bias_read := 0.0
	## Chance it holds Ken (Ren held, split to defence) through a string of yours.
	var ken_strings := 0.0
	## Metres past its reach it will cover to punish a whiff or a broken guard
	## (a master closes the ground; the others only hit what is in front).
	var punish_reach := 1.0


static func progress_for(level: int) -> NenProgress:
	var p := NenProgress.apprentice()
	p.awaken(NenProgress.Awakening.SLOW)
	var spec: Dictionary = TRAINING[clampi(level, 0, Level.MASTER)]
	for quality: int in spec.xp:
		p.experience[quality] = spec.xp[quality]
	# Unlock in canon order so prerequisites are always met.
	for technique: int in [T.TEN, T.ZETSU, T.REN, T.KEN, T.GYO, T.IN, T.SHU, T.EN, T.RYU, T.KO, T.HATSU]:
		if spec.skill.has(technique):
			p.unlock(technique)
			p.proficiency[technique] = spec.skill[technique]
	return p


static func profile(level: int) -> Profile:
	return profile_from(progress_for(level), level)


## The habits that follow from any body of training `p` (a mentor's, say),
## fighting with the sense of tier `level` (combinations, Hatsu, holds).
static func profile_from(p: NenProgress, level: int) -> Profile:
	var out := Profile.new()
	out.level = clampi(level, 0, Level.MASTER)
	out.progress = p
	out.stats = p.derive_stats(NenStats.new())
	var control := p.level(Q.CONTROL)
	var quantity := p.level(Q.QUANTITY)
	var ryu := p.skill(T.RYU)
	var gyo := p.skill(T.GYO)
	# Reflexes follow how fast its aura moves: a guard that can't fill in time
	# is a guard it doesn't bother raising.
	var flow := clampf(out.stats.ryu_flow_rate / 10.0, 0.0, 1.0)
	out.reaction = lerpf(0.46, 0.17, flow)
	out.guard_chance = lerpf(0.45, 0.9, 0.5 * flow + 0.5 * control)
	out.tell_scale = lerpf(1.55, 0.75, control)
	out.feint_chance = lerpf(0.04, 0.3, ryu)
	out.read_chance = lerpf(0.3, 0.95, 0.5 * gyo + 0.5 * control)
	out.strike_ryu = out.stats.ryu_max_focus * 0.9
	out.guard_ryu = out.stats.ryu_max_focus * 0.8
	out.think = lerpf(0.55, 0.25, control)
	out.uses_in = p.is_unlocked(T.IN) and p.skill(T.IN) > 0.3
	out.uses_ko = p.is_unlocked(T.KO) and p.skill(T.KO) > 0.4
	out.ko_charge = clampf(lerpf(0.3, 0.7, p.skill(T.KO)), 0.0, 1.0 - 0.45 * out.stats.ko_spill)
	out.gyo_hold = lerpf(2.0, 4.0, gyo)
	out.max_health = roundf(lerpf(120.0, 220.0, quantity))
	out.speed = lerpf(1.3, 2.1, control)
	# Fighting sense that comes with the same training.
	var tier := out.level
	out.combo_chance = [0.0, 0.3, 0.5, 0.6][tier]
	out.broken_rhythm = [0.0, 0.15, 0.45, 0.5][tier]
	out.hatsu_chance = [0.0, 0.2, 0.32, 0.36][tier]
	out.hatsu_gap = [99.0, 7.0, 4.5, 4.0][tier]
	out.ren_break = [0.0, 0.7, 1.05, 1.15][tier]
	out.compel_resist = lerpf(0.12, 0.45, control)
	out.adapts = [0.2, 0.6, 1.0, 1.3][tier]
	# Defence as a skill: a parry needs the guard to arrive exactly with the
	# blow, which is Ryu flowing fast and a mind that reads the shoulder.
	out.parry_chance = lerpf(0.03, 0.42, 0.6 * ryu + 0.4 * control)
	out.parried_time = lerpf(0.85, 0.55, control)
	out.parry_tell = lerpf(1.0, 0.45, control)
	out.grab_chance = [0.08, 0.3, 0.45, 0.6][tier]
	out.grab_break = lerpf(0.08, 0.6, control)
	out.kick_share = [0.25, 0.35, 0.45, 0.45][tier]
	out.high_low = [0.0, 0.45, 0.65, 0.7][tier]
	out.punish_chance = [0.2, 0.5, 0.8, 1.0][tier]
	out.bait_chance = [0.0, 0.3, 0.55, 0.7][tier]
	out.bias_skill = [0.35, 0.7, 1.0, 1.0][tier]
	var ren := p.skill(T.REN)
	out.flare_chance = [0.04, 0.3, 0.5, 0.6][tier] * clampf(0.5 + ren, 0.0, 1.2)
	out.armour_chance = [0.0, 0.25, 0.45, 0.55][tier]
	out.ko_kick_chance = [0.0, 0.25, 0.45, 0.5][tier]
	out.charge_chance = [0.1, 0.3, 0.45, 0.6][tier]
	out.launch_chance = [0.0, 0.3, 0.5, 0.55][tier]
	out.juggle_hits = [0, 1, 3, 3][tier]
	out.tech_chance = lerpf(0.1, 0.85, control)
	out.kip_up = [0.0, 0.25, 0.6, 0.8][tier]
	out.roll_away = [0.15, 0.35, 0.3, 0.3][tier]
	cunning(out)
	if tier == Level.MASTER:
		master_habits(out)
	return out


## The information war by tier: a novice honest and readable, a steady
## fighter starting to use what it learns, an adept who hides its Hatsu,
## probes yours first, baits with false tells and saves its best.
static func cunning(out: Profile) -> void:
	var tier := out.level
	out.probe_time = [0.0, 3.0, 7.0, 5.0][tier]
	out.cloak_chance = [0.0, 0.0, 0.55, 0.75][tier] if out.uses_in else 0.0
	out.hatsu_feint = [0.0, 0.12, 0.3, 0.4][tier]
	out.save_best = [0.0, 0.3, 0.85, 0.9][tier]
	out.gyo_quiet = [0.0, 0.2, 0.55, 0.75][tier]
	out.prefers_unseen = [0.0, 0.35, 0.8, 0.9][tier]
	out.learns = lerpf(0.5, 1.2, out.read_chance)
	out.counters_known = [0.15, 0.6, 1.0, 1.0][tier]


## MASTER: the habits of someone who has used the whole system for years, at
## a skilled human's speed, never a machine's. Every number here is a habit a
## learner can read and answer; every weakness listed in the class comment is
## kept on purpose (and named in the debrief, ChallengeLessons).
static func master_habits(out: Profile) -> void:
	# Reflexes: about a fifth of a second, with a little spread (0.18..0.22 s;
	# an adept's run 0.17..0.24). A jab arrives faster than that, so it can't
	# parry one on sight: it parries the jab it has *predicted* (your
	# rhythm), or a heavy it sees coming.
	out.reaction = 0.19
	out.reaction_jitter = Vector2(0.95, 1.15)
	out.guard_chance = 0.95
	out.think = minf(out.think, 0.27)
	# Short tells, but readable: never under 0.8 of the base (a tell that
	# can't be seen is not a tell).
	out.tell_scale = maxf(out.tell_scale, 0.8)
	# Parries what is predictable; punishes every whiff it can reach.
	out.anticipate = 0.85
	out.rhythm_parry = 0.5
	out.parry_tell = 0.55
	out.parried_time = 0.6
	out.punish_reach = 1.6
	# Breaks a held guard: past 0.6 s a charged heavy, past 1.2 s the hands.
	out.turtle_read = 0.6
	out.turtle_grab = 1.2
	# Ko only into an opening, and Ken through your strings.
	out.ko_open_only = true
	out.ken_strings = 0.6
	out.bias_read = 1.0
	# The weaknesses: its heavy commits it (0.6 s open, 0.85 s on a miss);
	# every defence costs aura and a low reserve slows it; it bites on feints.
	out.heavy_recover = 0.6
	out.whiff_recover = 0.25
	out.reflex_cost = 2.5
	out.winded_at = 0.28
	out.bites = 0.8
	out.bite_reel = 0.34
