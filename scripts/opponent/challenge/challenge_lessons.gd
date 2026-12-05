class_name ChallengeLessons
extends RefCounted
## The "learn" half of a challenge bout: from what actually happened
## (ChallengeStats), the two or three things that beat you and what to
## practise for each, and one thing you did well. Pure, unit-tested
## (tests/test_challenge.gd); ChallengeDebrief draws it.
##
## Each candidate lesson has a weight from how much it cost you (a Ko gathered
## in reach and punished six times outweighs one broken guard). The heaviest
## two or three are kept. Lessons about a MASTER's weaknesses (its heavy's
## recovery, the aura it spends, the feints it believes, its fixed tell) come
## up when you never used them, so the debrief also teaches how it is beaten.

const MIN_LESSONS := 2
const MAX_LESSONS := 3


## The lessons for `s`, heaviest first: [{id, title, text}], 2..3 of them.
static func pick(s: ChallengeStats, count := MAX_LESSONS) -> Array[Dictionary]:
	var found := candidates(s)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.weight) > float(b.weight))
	var out: Array[Dictionary] = []
	for c in found:
		if out.size() >= clampi(count, 1, MAX_LESSONS):
			break
		out.append(c)
	# Too clean a bout to have lost much: the general lessons fill in.
	for c in _fallbacks(s):
		if out.size() >= MIN_LESSONS:
			break
		if not _has(out, String(c.id)):
			out.append(c)
	return out


static func _has(list: Array[Dictionary], id: String) -> bool:
	for c in list:
		if String(c.id) == id:
			return true
	return false


## Every lesson that applies to `s`, unsorted: {id, weight, title, text}.
static func candidates(s: ChallengeStats) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var master := s.level >= OpponentTier.Level.MASTER
	if s.hit_while_charging >= 2:
		out.append(_c("ko_charging", 1.0 + 0.35 * s.hit_while_charging, "Hit while gathering Ko",
			"You were hit %s while gathering Ko, with the rest of you bare. Gather out of their reach, or behind a feint." % times(s.hit_while_charging)))
	if s.guard_breaks_you >= 1:
		out.append(_c("guard_broken", 0.9 + 0.4 * s.guard_breaks_you, "Guard broken",
			"Your guard broke %s. Lower it between their blows, and parry the one that matters instead of holding through all of them." % times(s.guard_breaks_you)))
	if s.hidden_missed >= 1:
		if s.gyo_time < 1.5:
			out.append(_c("no_gyo", 1.0 + 0.4 * s.hidden_missed, "Never looked",
				"You never used Gyo, and they hid %s under In. When they go quiet or start a name you can't see, look." % _count(s.hidden_missed, "cast")))
		else:
			out.append(_c("gyo_late", 0.7 + 0.3 * s.hidden_missed, "Looked at the wrong moment",
				"You used Gyo, but %s still slipped past under In. Look as the gather begins, not after it lands." % _count(s.hidden_missed, "cast")))
	if s.whiffs_punished >= 2:
		out.append(_c("whiff_punished", 0.9 + 0.3 * s.whiffs_punished, "Heavies into the air",
			"Your heavy whiffed and was punished %s. Throw it when they are committed, or from where it lands." % times(s.whiffs_punished)))
	if s.offence_pressed > 3.0 and s.hit_leaning >= 2:
		out.append(_c("lean_offence", 0.8 + 0.08 * s.offence_pressed + 0.15 * s.hit_leaning, "Leaning the wrong way",
			"Your Ryu split leaned to offence while they pressed you, and %s landed on the thin side. Lean to defence when you're on the back foot." % _count(s.hit_leaning, "blow")))
	if s.parries_them >= 2 and s.rhythm > 0.35:
		out.append(_c("rhythm", 0.9 + 0.3 * s.parries_them, "One beat",
			"They parried %s: your blows came on one beat, so they timed the next before you threw it. Hold half a beat, or feint." % _count(s.parries_them, "blow")))
	elif s.parries_them >= 3:
		out.append(_c("parried", 0.7 + 0.25 * s.parries_them, "Read and parried",
			"They parried %s. Mix the blow and the timing: a kick after two jabs, a heavy held a moment longer." % _count(s.parries_them, "blow")))
	if s.thrown >= 1 or s.longest_guard > 2.5:
		var n := maxi(s.thrown, 1)
		out.append(_c("turtle", 0.8 + 0.35 * s.thrown + 0.1 * s.longest_guard, "Turtled",
			("You held your guard and were thrown %s. A guard doesn't stop hands: step out, or strike first." % times(n)) if s.thrown > 0
			else "You held your guard for %.0f s at a stretch. A held guard wears and invites a charge or a grab." % s.longest_guard))
	if s.bare_time > 4.0:
		out.append(_c("bare", 0.6 + 0.08 * s.bare_time, "Bare",
			"You spent %.0f s in Zetsu or run dry. A bare body takes three times as much. Keep Ten up, and keep AP for the moment." % s.bare_time))
	if s.hits_taken >= 8 and s.ken_time < 2.0 and s.flares_you == 0:
		out.append(_c("no_ken", 0.75 + 0.05 * s.hits_taken, "Strings walked through you",
			"Their strings walked through you. Flare Ren when they crowd you, or hold Ken through the string and let it cost you."))
	if s.casts_read >= 2:
		out.append(_c("hatsu_read", 0.7 + 0.2 * s.casts_read, "Your Hatsu was read",
			"They read or answered your Hatsu %s. Cast it under In, show a false tell first, or save it for when they've committed." % times(s.casts_read)))
	if s.ko_attempts == 0 and not s.won and s.seconds > 40.0 and s.level >= OpponentTier.Level.ADEPT:
		out.append(_c("no_ko", 0.5, "No Ko",
			"You never threw a Ko. Wait for an opening (a whiff, a broken guard, their recovery), then put everything in one limb."))
	elif s.ko_attempts >= 2 and s.ko_landed == 0:
		out.append(_c("ko_whiffed", 0.65 + 0.2 * s.ko_attempts, "Ko into the air",
			"None of your %d Ko blows landed. Let it go when you can touch them, not when you're afraid." % s.ko_attempts))
	# A master's weaknesses, named when they went unused.
	if master and not s.won:
		if s.punished_them == 0 and s.seconds > 25.0:
			out.append(_c("master_recovery", 0.85, "Their heavy is the opening",
				"Their heavy leaves them open for over half a second, longer when it misses. Step back from it, then hit the recovery."))
		if s.feints_bit == 0:
			out.append(_c("master_feint", 0.75 if s.feints == 0 else 0.6, "They believe what they read",
				"They commit a guard to every blow they see start. Start one, step out of it, and hit the guard they raised for nothing."))
		if s.winded_them == 0:
			out.append(_c("master_aura", 0.7, "Make them spend",
				"Every parry, flare and Ken costs them aura. Keep them working and they run winded: slower, no flares, no Ko."))
		if s.parries_you == 0:
			out.append(_c("master_tell", 0.65, "Their tell is always the same",
				"Their heavy comes on one fixed coil, Ren flaring as it commits. Learn that beat and parry it."))
	return out


## The general lessons, when the bout left fewer than two of its own.
static func _fallbacks(s: ChallengeStats) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.won:
		out.append(_c("next_level", 0.1, "Up a level",
			"That level holds nothing more for you. Take the next one, or the same with your aura halved."))
		out.append(_c("unknown", 0.1, "Fight blind",
			"Try it with their Hatsu unknown to you, and learn it with Gyo as the bout goes."))
	else:
		out.append(_c("patience", 0.1, "Patience",
			"Let them throw first. A blow that misses is the safest opening there is."))
		out.append(_c("look", 0.1, "Look",
			"Keep Gyo for the quiet moments: that is when something is being laid under In."))
	return out


## One thing you did well, the best of what happened.
static func praise(s: ChallengeStats) -> String:
	if s.won and s.hits_taken <= 2:
		return "Barely touched. That was a clean bout."
	if s.ko_landed >= 1:
		return "Your Ko landed. Everything in one place, at the right moment."
	if s.parries_you >= 3:
		return "You parried %d of their blows. Clean timing." % s.parries_you
	if s.feints_bit >= 1:
		return "Your feints fooled them %s. They believed what they saw." % times(s.feints_bit)
	if s.punished_them >= 2:
		return "You made their heavy pay for itself %s." % times(s.punished_them)
	if s.winded_them >= 1:
		return "You ran them out of breath. Their aura is finite too."
	if s.hidden_casts > 0 and s.hidden_missed == 0:
		return "Nothing they hid under In got past your Gyo."
	if s.guard_breaks_them >= 1:
		return "You broke their guard %s." % times(s.guard_breaks_them)
	if s.parries_you >= 1:
		return "You parried them. Once is the hardest."
	if s.hits_landed > s.hits_taken:
		return "You landed more than you took."
	return "You stayed in it to the end. That is where it starts."


static func _c(id: String, weight: float, title: String, text: String) -> Dictionary:
	return {"id": id, "weight": weight, "title": title, "text": text}


static func times(n: int) -> String:
	match n:
		1: return "once"
		2: return "twice"
	return "%d times" % n


static func _count(n: int, noun: String) -> String:
	return "%d %s%s" % [n, noun, "" if n == 1 else "s"]
