class_name ChallengeStats
extends RefCounted
## What happened in one challenge bout, as numbers: the debrief's "what
## happened" block and the input of ChallengeLessons. ChallengeBout fills it
## from the bout's signals, the opponent's OpponentNotebook and KnowledgeWatch,
## and a per-frame look at the player; tests fill it by hand. Pure data.
##
## "You" is the player, "them" the opponent throughout.

var opponent := ""
var opponent_name := ""
var level := 0
var outcome := ""
var seconds := 0.0
## Clean hits (not blocked, not parried) each way, and blows blocked.
var hits_landed := 0
var hits_taken := 0
var you_blocked := 0
var they_blocked := 0
## Parries each way (yours of their blows, theirs of yours).
var parries_you := 0
var parries_them := 0
## Guards broken: yours, theirs.
var guard_breaks_you := 0
var guard_breaks_them := 0
## Your heavies and kicks that whiffed, the ones they punished, and their
## heavies you punished in its recovery.
var whiffs_you := 0
var whiffs_punished := 0
var punished_them := 0
## Ko: blows thrown with a Ko gathered, ones that landed, and clean hits
## taken while a Ko was gathering (everything else bare).
var ko_attempts := 0
var ko_landed := 0
var hit_while_charging := 0
## Seconds in Zetsu or spent dry (a bare body), with Gyo up, with Ken held,
## behind a guard, the longest single guard hold.
var bare_time := 0.0
var gyo_time := 0.0
var ken_time := 0.0
var guard_time := 0.0
var longest_guard := 0.0
## Seconds your Ryu split leaned to offence while they pressed you, and clean
## hits taken while it did.
var offence_pressed := 0.0
var hit_leaning := 0
## Thrown out of a held guard (their grabs that threw you).
var thrown := 0
## Your blows' beat as they read it (0..1) and how often you threw one move.
var rhythm := 0.0
var repeats := 0.0
## Feints of yours, and the ones that fooled them.
var feints := 0
var feints_bit := 0
## Your Hatsu casts, and how often they read or answered yours (a known tell
## answered, a known move braced).
var casts_you := 0
var casts_read := 0
## Their casts under In, and the ones that got past you unseen.
var hidden_casts := 0
var hidden_missed := 0
## Your Ren flares that shoved them, and the times they ran winded.
var flares_you := 0
var winded_them := 0
## Modifiers the bout ran with.
var knowledge := 0
var aura_halved := false


var won: bool:
	get: return outcome == "yielded"


## Every number as a Dictionary (the debrief, logs, tests).
func to_dict() -> Dictionary:
	var out := {}
	for prop in get_property_list():
		if int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[prop.name] = get(prop.name)
	return out


## The "what happened" lines of the debrief: [label, value] pairs, the ones
## that say something (a zero Ko line is left out if no Ko was tried).
func lines() -> Array[Array]:
	var out: Array[Array] = []
	out.append(["Clean hits", "%d landed  ·  %d taken" % [hits_landed, hits_taken]])
	out.append(["Parries", "%d yours  ·  %d theirs" % [parries_you, parries_them]])
	out.append(["Guards broken", "%d yours  ·  %d theirs" % [guard_breaks_you, guard_breaks_them]])
	out.append(["Whiffs punished", "yours %d of %d  ·  theirs %d" % [whiffs_punished, whiffs_you, punished_them]])
	if ko_attempts > 0 or hit_while_charging > 0:
		out.append(["Ko", "%d thrown, %d landed  ·  hit %d× gathering" % [ko_attempts, ko_landed, hit_while_charging]])
	out.append(["Zetsu or bare", "%.0f s" % bare_time])
	if casts_you > 0 or casts_read > 0:
		out.append(["Your Hatsu", "%d cast  ·  read or answered %d×" % [casts_you, casts_read]])
	if hidden_casts > 0:
		out.append(["Their hidden casts", "%d under In  ·  %d missed" % [hidden_casts, hidden_missed]])
	if feints > 0:
		out.append(["Feints", "%d thrown  ·  %d fooled them" % [feints, feints_bit]])
	return out
