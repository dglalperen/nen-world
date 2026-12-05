class_name MentorProfile
extends RefCounted
## Oboro's fighting habits for the graduation bout, per phase. Pure logic
## (tests/test_story_capstone.gd). Built like OpponentTier's: a body of
## training (more than an Adept's: thirty years of it) and the habits read off
## it by OpponentTier.profile_from(), then seasoned for what each phase tests.
##
##   TEST  tests your Ken and Ryu: plain blows, honest tells, combinations
##         into the guard, no Hatsu, no In (Gyo shows where the aura goes).
##   VEIL  In over everything: the Ryu hidden, feints, and Oboro's Hatsu laid
##         under In (MentorFighter drives the Moon in the Well): read it with
##         Gyo or walk into it.
##   LAST  one exchange: Oboro stands off and gathers a Ko in the open (no
##         In), a lantern drifted in from the side to pull the eye. Only a
##         Ko of yours that lands ends it.
##
## Stronger than you, but beatable: Oboro's blows hit as an Adept's do (the
## damage is a partner's), the reserve and health are larger, the reactions
## quicker; the tells stay readable (an old teacher's honesty) and in the
## first phase the In stays off.

enum Phase { TEST, VEIL, LAST }
const PHASE_NAMES := ["test", "veil", "last"]
const T := NenProgress.Technique
const Q := NenProgress.Quality

## Health share at which the bout moves on to VEIL, then to LAST.
const VEIL_BELOW := 0.68
const LAST_BELOW := 0.36
## Oboro never yields on health: the last exchange decides (a floor keeps
## the body standing until then).
const FLOOR := 0.12

## Oboro's training.
const TRAINING := {
	"xp": {Q.QUANTITY: 420.0, Q.OUTPUT: 330.0, Q.CONTROL: 560.0},
	"skill": {T.TEN: 1.0, T.ZETSU: 0.95, T.REN: 0.9, T.GYO: 0.95, T.RYU: 0.9, T.KEN: 0.9,
		T.KO: 0.7, T.IN: 0.9, T.SHU: 0.8, T.EN: 0.85},
}


static func progress() -> NenProgress:
	var p := NenProgress.apprentice()
	p.awaken(NenProgress.Awakening.SLOW)
	for quality: int in TRAINING.xp:
		p.experience[quality] = TRAINING.xp[quality]
	for technique: int in [T.TEN, T.ZETSU, T.REN, T.KEN, T.GYO, T.IN, T.SHU, T.EN, T.RYU, T.KO]:
		if TRAINING.skill.has(technique):
			p.unlock(technique)
			p.proficiency[technique] = TRAINING.skill[technique]
	return p


## The habits for `phase` (MentorProfile.Phase).
static func profile(phase: int) -> OpponentTier.Profile:
	var p := OpponentTier.profile_from(progress(), OpponentTier.Level.ADEPT)
	p.max_health = 240.0
	p.yield_at = -1.0 # Never on health: MentorFighter keeps the floor.
	p.ren_break = 1.2
	p.adapts = 1.0
	# An old teacher's tells are honest: readable, never long.
	p.tell_scale = 1.0
	p.reaction = 0.24
	p.guard_chance = 0.8
	p.speed = 1.9
	# Parries often, but you can see each one coming: the lead palm opens
	# a beat before. Breaks most grabs; punishes a careless heavy.
	p.parry_chance = 0.5
	p.parry_tell = 0.85
	p.parried_time = 0.6
	p.grab_break = 0.65
	p.punish_chance = 0.85
	p.bias_skill = 1.0
	match phase:
		Phase.TEST:
			p.uses_in = false
			p.uses_ko = false
			p.hatsu_chance = 0.0
			p.hatsu_gap = 99.0
			p.feint_chance = 0.08
			p.combo_chance = 0.55
			p.broken_rhythm = 0.2
			p.read_chance = 0.9
			p.think = 0.4
			p.grab_chance = 0.35
			p.bait_chance = 0.2
			p.bias_lean = -0.1 # Testing your offence: he leans to defend.
			# Round 6, as a teacher: holds Ren through your lights to show
			# they don't move him, flares once you crowd him, charges a heavy
			# into a turtle; launches but follows with one air blow only.
			p.armour_chance = 0.5
			p.flare_chance = 0.4
			p.charge_chance = 0.4
			p.launch_chance = 0.25
			p.juggle_hits = 1
			p.ko_kick_chance = 0.0
			p.kip_up = 0.7
		Phase.VEIL:
			p.uses_in = true
			p.uses_ko = false
			p.hatsu_chance = 0.3
			p.hatsu_gap = 6.0
			p.feint_chance = 0.32
			p.combo_chance = 0.45
			p.broken_rhythm = 0.45
			p.think = 0.32
			p.grab_chance = 0.4
			p.bait_chance = 0.5
			p.parry_chance = 0.4
			# Under In: the Ko-kicks you'd only read with Gyo, full juggles.
			p.ko_kick_chance = 0.5
			p.launch_chance = 0.4
			p.juggle_hits = Strike.JUGGLE_CAP
			p.flare_chance = 0.45
		Phase.LAST:
			p.uses_in = false
			p.uses_ko = true
			p.hatsu_chance = 0.0
			p.hatsu_gap = 99.0
			p.feint_chance = 0.0
			p.combo_chance = 0.0
			p.tell_scale = 1.45 # The Ko comes slowly: the window to land yours.
			# The exchange is Ko against Ko: no parries, no grabs.
			p.parry_chance = 0.0
			p.grab_chance = 0.0
			p.bait_chance = 0.0
			# Nothing but the exchange: no flares, charges or juggles.
			p.flare_chance = 0.0
			p.armour_chance = 0.0
			p.charge_chance = 0.0
			p.launch_chance = 0.0
			p.juggle_hits = 0
			p.ko_kick_chance = 0.0
	return p


## A free-training rematch (the challenge board): Oboro at `level`
## (OpponentTier.Level). At ADEPT he is the graduation bout's Oboro. Below it
## he holds back (slower eyes, longer tells, fewer parries and punishes);
## at MASTER he fights with a master's habits (OpponentTier.master_habits)
## on top of each phase, its weaknesses included. The last exchange stays
## Ko against Ko whatever the level: no parries, no grabs there.
static func rematch(phase: int, level: int) -> OpponentTier.Profile:
	var p := profile(phase)
	match level:
		OpponentTier.Level.NOVICE, OpponentTier.Level.STEADY:
			var soft := 1.0 if level == OpponentTier.Level.NOVICE else 0.5
			p.reaction = lerpf(0.3, 0.4, soft)
			p.guard_chance = lerpf(0.7, 0.55, soft)
			p.tell_scale = maxf(p.tell_scale, lerpf(1.2, 1.45, soft))
			p.parry_chance *= lerpf(0.55, 0.25, soft)
			p.punish_chance = lerpf(0.55, 0.3, soft)
			p.combo_chance *= lerpf(0.6, 0.3, soft)
			p.grab_chance *= lerpf(0.6, 0.3, soft)
			p.charge_chance *= lerpf(0.6, 0.3, soft)
			p.flare_chance *= lerpf(0.6, 0.3, soft)
			p.feint_chance *= lerpf(0.6, 0.4, soft)
			p.bait_chance *= lerpf(0.5, 0.2, soft)
			p.hatsu_chance *= lerpf(0.75, 0.5, soft)
			p.hatsu_gap = maxf(p.hatsu_gap, lerpf(8.0, 11.0, soft))
			p.juggle_hits = mini(p.juggle_hits, 1)
			p.max_health = lerpf(210.0, 180.0, soft)
		OpponentTier.Level.MASTER:
			var keep_last := phase == Phase.LAST
			OpponentTier.master_habits(p)
			p.level = OpponentTier.Level.MASTER
			p.max_health = 260.0
			if keep_last:
				p.parry_chance = 0.0
				p.anticipate = 0.0
				p.rhythm_parry = 0.0
				p.grab_chance = 0.0
				p.ken_strings = 0.0
				p.tell_scale = 1.45
	return p


## The phase the bout should be in at a health share (it never goes back).
static func phase_for(health_share: float, current: int) -> int:
	var want := Phase.TEST
	if health_share < LAST_BELOW:
		want = Phase.LAST
	elif health_share < VEIL_BELOW:
		want = Phase.VEIL
	# One phase at a time (each has its set piece), never back.
	return clampi(want, current, mini(current + 1, Phase.LAST))
