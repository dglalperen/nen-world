class_name OpponentTier
extends RefCounted
## How good a sparring partner is, as Nen training rather than as a dial:
## each level is a NenProgress (experience in the three qualities, techniques
## learned and how well), and the partner's live NenStats are derived from it
## exactly as the player's are. Its fighting habits (how fast it reacts, how
## long its tells are, how often it feints, how well it reads aura) are then
## read off those same stats, so a partner with a quicker Ryu also guards in
## time more often. Pure logic.

enum Level { NOVICE, STEADY, ADEPT }

const NAMES := ["Novice", "Steady", "Adept"]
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
}


## The fighting habits that follow from a body of training.
class Profile:
	var level := 0
	var stats: NenStats
	var progress: NenProgress
	## Seconds from seeing a blow start to the guard (or a step back) beginning.
	var reaction := 0.35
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


static func progress_for(level: int) -> NenProgress:
	var p := NenProgress.apprentice()
	p.awaken(NenProgress.Awakening.SLOW)
	var spec: Dictionary = TRAINING[clampi(level, 0, Level.ADEPT)]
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
	out.level = clampi(level, 0, Level.ADEPT)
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
	out.combo_chance = [0.0, 0.3, 0.5][tier]
	out.broken_rhythm = [0.0, 0.15, 0.45][tier]
	out.hatsu_chance = [0.0, 0.2, 0.32][tier]
	out.hatsu_gap = [99.0, 7.0, 4.5][tier]
	out.ren_break = [0.0, 0.7, 1.05][tier]
	out.compel_resist = lerpf(0.12, 0.45, control)
	out.adapts = [0.2, 0.6, 1.0][tier]
	# Defence as a skill: a parry needs the guard to arrive exactly with the
	# blow, which is Ryu flowing fast and a mind that reads the shoulder.
	out.parry_chance = lerpf(0.03, 0.42, 0.6 * ryu + 0.4 * control)
	out.parried_time = lerpf(0.85, 0.55, control)
	out.parry_tell = lerpf(1.0, 0.45, control)
	out.grab_chance = [0.08, 0.3, 0.45][tier]
	out.grab_break = lerpf(0.08, 0.6, control)
	out.kick_share = [0.25, 0.35, 0.45][tier]
	out.high_low = [0.0, 0.45, 0.65][tier]
	out.punish_chance = [0.2, 0.5, 0.8][tier]
	out.bait_chance = [0.0, 0.3, 0.55][tier]
	out.bias_skill = [0.35, 0.7, 1.0][tier]
	var ren := p.skill(T.REN)
	out.flare_chance = [0.04, 0.3, 0.5][tier] * clampf(0.5 + ren, 0.0, 1.2)
	out.armour_chance = [0.0, 0.25, 0.45][tier]
	out.ko_kick_chance = [0.0, 0.25, 0.45][tier]
	out.charge_chance = [0.1, 0.3, 0.45][tier]
	out.launch_chance = [0.0, 0.3, 0.5][tier]
	out.juggle_hits = [0, 1, 3][tier]
	out.tech_chance = lerpf(0.1, 0.85, control)
	out.kip_up = [0.0, 0.25, 0.6][tier]
	out.roll_away = [0.15, 0.35, 0.3][tier]
	cunning(out)
	return out


## The information war by tier: a novice honest and readable, a steady
## fighter starting to use what it learns, an adept who hides its Hatsu,
## probes yours first, baits with false tells and saves its best.
static func cunning(out: Profile) -> void:
	var tier := out.level
	out.probe_time = [0.0, 3.0, 7.0][tier]
	out.cloak_chance = [0.0, 0.0, 0.55][tier] if out.uses_in else 0.0
	out.hatsu_feint = [0.0, 0.12, 0.3][tier]
	out.save_best = [0.0, 0.3, 0.85][tier]
	out.gyo_quiet = [0.0, 0.2, 0.55][tier]
	out.prefers_unseen = [0.0, 0.35, 0.8][tier]
	out.learns = lerpf(0.5, 1.2, out.read_chance)
	out.counters_known = [0.15, 0.6, 1.0][tier]
