class_name RivalLines
extends RefCounted
## What AI rival hunters say on Fudajima: short barks over their heads
## (OpponentBarks keys) for the island's moments, their greeting in the
## dialogue box, and the line Gyo reads off their aura about how full their
## slip case is. All original; the shape of the valley's barks, never their
## words. Pure data: tests/test_island_rivals.gd checks every temperament
## covers every key.

const H := RivalIdentity.Hunt

## Keys every temperament answers (the brain and the body call these).
const KEYS: Array[StringName] = [&"took_slip", &"spot_player", &"nod", &"bargain", &"challenge",
	&"challenge_dropped", &"yield", &"won_island", &"lost_island", &"lift_done", &"lift_failed",
	&"beast", &"recall", &"grace_refuse", &"ferry", &"loose_lost"]

const COMMON := {
	&"took_slip": ["One more for the case.", "There you are.", "Mine."],
	&"spot_player": ["Another hunter.", "Ah. Company."],
	&"nod": ["Good hunting.", "Walk well."],
	&"bargain": ["A slip for a slip? I have spares.", "Trade with me. Spares for spares."],
	&"challenge": ["Your case, or your pride. Bow in.", "Let's see who leaves with more."],
	&"challenge_dropped": ["Run, then.", "Another time."],
	&"yield": ["Enough. Keep your slips.", "I yield. The loose ones are gone anyway."],
	&"won_island": ["The register is whole. The island is mine.", "Every slip. It's done."],
	&"lost_island": ["So someone finished it.", "It's over, then."],
	&"lift_done": ["I'll take that.", "Light fingers, heavy case."],
	&"lift_failed": ["Latched? Clever.", "Hm. Locked tight."],
	&"beast": ["Come on, then.", "That one's carrying something."],
	&"recall": ["Not today.", "Back to the pier."],
	&"grace_refuse": ["You've only just landed. Find your feet first.", "Not while the island still shields you."],
	&"ferry": ["Too far to walk.", "The slip knows the way."],
	&"loose_lost": ["It dissolved. Careless.", "Gone. I should have pocketed it."],
}

const BY_HUNT := {
	H.GREEDY: {
		&"took_slip": ["Mine. All of them, in the end.", "Ha! Another!", "Come to me."],
		&"spot_player": ["How many have you got? More than me?", "You're hunting my slips."],
		&"bargain": ["I'll buy any slip you have. Name it.", "Got a spare? I'll trade two workings."],
		&"challenge": ["Hand me your case or fight for it.", "Your slips look heavy. Let me carry them."],
		&"won_island": ["All of it! Every last slip!", "The whole register. Mine!"],
		&"lost_island": ["No... it was supposed to be mine.", "Robbed. That's what it is."],
	},
	H.CAUTIOUS: {
		&"took_slip": ["Pocket it. Now.", "Careful... sealed."],
		&"spot_player": ["Keep your distance, please.", "I see you. Stay there."],
		&"nod": ["Pass in peace.", "I've no quarrel with you."],
		&"challenge": ["If we must. Then let's be quick.", "I'd rather not. But fine."],
		&"yield": ["I yield. I pocketed what mattered.", "Enough. I'd like to live."],
		&"won_island": ["Slowly, carefully... done.", "The register's whole. I can breathe."],
	},
	H.RUTHLESS: {
		&"took_slip": ["Hm.", "Next."],
		&"spot_player": ["Fresh case on legs.", "You. Stop there."],
		&"nod": ["Not worth it. Yet.", "Go."],
		&"challenge": ["Fight. Your slips are mine either way.", "Bow in, or I take them anyway."],
		&"yield": ["...Fine. Take it.", "This once."],
		&"won_island": ["Done. Nobody else gets off this island with a case.", "Whole. Get out of my way."],
		&"lift_done": ["Yours was mine anyway.", "Thanks for carrying it."],
	},
	H.SCHOLAR: {
		&"took_slip": ["So that's how the seal answers.", "Noted. And taken."],
		&"spot_player": ["Oh, a visitor. What have you found?", "Have you mapped the shrine yet?"],
		&"bargain": ["I'll trade you what I know of a source for a slip.", "A fair exchange? I keep good notes."],
		&"challenge": ["A practical test, then.", "Let's compare methods. Bow in."],
		&"won_island": ["The register is complete. Remarkable work, old master.", "Whole. I understand it now."],
		&"lost_island": ["Ah. Someone read the island faster.", "Well. I'll publish anyway."],
	},
	H.SLY: {
		&"took_slip": ["Nobody saw that.", "Shh."],
		&"spot_player": ["Fancy meeting you here.", "Oh! Didn't see you there."],
		&"nod": ["Just passing, just passing.", "Lovely day for it."],
		&"bargain": ["Psst. Workings, cheap. Interested?", "Trade? I always have a little something."],
		&"challenge": ["Shall we dance?", "Oh, alright, let's play."],
		&"lift_done": ["Oops. Was that yours?", "Finders keepers."],
		&"won_island": ["Ta-da. Every slip.", "And nobody saw it coming."],
	},
}


## Barks for a temperament: COMMON with its own lines on top.
static func lines_for(hunt: int) -> Dictionary:
	var out := COMMON.duplicate(true)
	var own: Dictionary = BY_HUNT.get(hunt, {})
	for key: StringName in own:
		out[key] = own[key]
	return out


## The greeting in the dialogue box: who they are, why they came.
static func greeting(id: RivalIdentity) -> Array[String]:
	var hello := ""
	match id.hunt:
		H.GREEDY: hello = "%s. People call me %s. You're after the register too? Bad luck for you." % [id.given, id.epithet]
		H.CAUTIOUS: hello = "Easy. I'm %s, from %s. I keep my case shut and my distance." % [id.given, id.place]
		H.RUTHLESS: hello = "%s. Remember the name when your case is lighter." % id.given
		H.SCHOLAR: hello = "Oh, hello. %s. I'm studying the island. You've seen the shrine?" % id.given
		H.SLY: hello = "%s, %s, at your service. Mostly my own service." % [id.given, id.epithet]
	return [hello, id.hunter_line]


static func idle(id: RivalIdentity, rng: RandomNumberGenerator) -> String:
	var options := ["The island's slips don't wait. Neither do I.",
		"Yield, and the loose ones go. Die, and everything goes. Pocket early.",
		"Bow in if you mean it. Otherwise, good hunting."]
	if id.hunt == H.SCHOLAR:
		options.append("Seals answer to Ko. Hidden slips to Gyo. Buried ones to En. Write that down.")
	return options[rng.randi() % options.size()]


## What Gyo shows of a hunter's case, from the share of the register they
## hold (0..1): a vague read, never a count (a glance working gives that).
static func case_read(fraction: float) -> String:
	if fraction <= 0.0:
		return "Their aura carries no sealed slips yet."
	if fraction < 0.25:
		return "A few sealed slips hum in their aura."
	if fraction < 0.5:
		return "Their aura is weighted: a fair stack of slips."
	if fraction < 0.8:
		return "Their aura drags heavy: most of a register."
	return "Their aura is thick with slips. Nearly the whole register."
