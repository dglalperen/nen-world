class_name GraduationRecord
extends RefCounted
## What is kept of the capstone chapter (StoryChapterGraduation) between
## runs, in the story save ("story"/"chapter"), and read by the journal's
## Graduation spread (GraduationJournalPage). Watch is what happened in one
## bout, for Oboro's advice after a loss. Pure (tests/test_story_capstone.gd):
## nothing here needs the scene or the autoloads.

## The story save (StoryDirector.SAVE_PATH).
const SAVE_PATH := "user://story.cfg"
const BoutPhase := MentorProfile.Phase

var night_seen := false
var attempts := 0
var wins := 0
var losses := 0
var graduated := false
## Oboro's last advice after a lost bout.
var last_advice: Array[String] = []
## Journal entries, oldest first: {kanji, title, text}.
var log: Array[Dictionary] = []


func add(kanji: String, title: String, text: String) -> void:
	log.append({"kanji": kanji, "title": title, "text": text})
	while log.size() > 12:
		log.pop_front()


func to_dict() -> Dictionary:
	return {"night_seen": night_seen, "attempts": attempts, "wins": wins, "losses": losses,
		"graduated": graduated, "advice": Array(last_advice), "log": Array(log)}


static func from_dict(data: Dictionary) -> GraduationRecord:
	var r := GraduationRecord.new()
	r.night_seen = bool(data.get("night_seen", false))
	r.attempts = int(data.get("attempts", 0))
	r.wins = int(data.get("wins", 0))
	r.losses = int(data.get("losses", 0))
	r.graduated = bool(data.get("graduated", false))
	for line: Variant in data.get("advice", []):
		r.last_advice.append(str(line))
	for entry: Variant in data.get("log", []):
		if entry is Dictionary:
			r.log.append(entry)
	return r


## The chapter as saved in the story file (a fresh one if there is none).
static func load_saved() -> GraduationRecord:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) != OK:
		return GraduationRecord.new()
	return from_dict(file.get_value("story", "chapter", {}))


## Every technique learned (a Hatsu sealed among them): ready for the graduation.
static func ready(progress: NenProgress) -> bool:
	for technique in NenProgress.TECHNIQUE_NAMES.size():
		if not progress.is_unlocked(technique):
			return false
	return true


## The trials menu's first line once every technique is learned.
static func menu_label(r: GraduationRecord) -> String:
	if r.graduated:
		return "A bout with you, for its own sake."
	if r.attempts > 0:
		return "I'm ready. Again."
	return "Am I ready?"


## What happened in one bout, for Oboro's advice (and the tests).
class Watch:
	var phase_reached := BoutPhase.TEST
	var time_in := [0.0, 0.0, 0.0]
	var ken_time := 0.0
	var guard_time := 0.0
	var gyo_time_veil := 0.0
	var hits_taken := [0, 0, 0]
	var hits_guarded := [0, 0, 0]
	var wells_sprung := 0
	var wells_set := 0
	var lantern_caught := 0
	var ko_attempts := 0
	var ko_whiffs := 0
	var ko_landed := 0
	var hit_gathering := 0
	var exchanges := 0
	var outcome := ""

	## Oboro's advice: the two or three things that decided it, most telling first.
	func advice(notes: Array = []) -> Array[String]:
		var out: Array[String] = []
		var test_time: float = maxf(time_in[BoutPhase.TEST], 0.01)
		match phase_reached:
			BoutPhase.TEST:
				if ken_time / test_time < 0.25:
					out.append("You stood in front of me with nothing held up. Ken is a wall all round you: hold it while I'm close, and let it cost you.")
				if hits_taken[0] > 0 and hits_guarded[0] * 2 < hits_taken[0]:
					out.append("Most of my blows landed clean. Watch where my aura goes before the hand does, and send yours there first. That's Ryu.")
				if out.is_empty():
					out.append("You held up well and still went down. You were waiting for me. Hit back between my blows, not after them.")
			BoutPhase.VEIL:
				if wells_sprung > 0 and gyo_time_veil < 2.0:
					out.append("You walked onto the Moon in the Well %s. It isn't invisible. You just never looked: Gyo, when you can't see what I'm doing." % _times(wells_sprung))
				elif wells_sprung > 0:
					out.append("You looked with Gyo, then forgot what you saw. Seeing the well is half of it; the other half is not stepping in it.")
				if lantern_caught > 0:
					out.append("You watched the lantern. That's what it's for. The bright thing is never the thing.")
				if hits_taken[1] > hits_guarded[1] + 2:
					out.append("Once I hid my Ryu you guessed where my blows would land, and guessed wrong. Don't guess. Look.")
				if out.is_empty():
					out.append("You saw through the veil and still ran out of breath. Spend less on what you can see coming.")
			BoutPhase.LAST:
				if ko_attempts == 0:
					out.append("One exchange, and you never put everything in one place. Ko is a decision: make it.")
				if ko_whiffs > 0:
					out.append("Your Ko went into the air %s. Let it go when you're close enough to touch me, not when you're afraid." % _times(ko_whiffs))
				if hit_gathering > 0:
					out.append("You gathered standing still where I could watch it fill. Gather while you move, or gather quickly.")
				if out.is_empty():
					out.append("My Ko was slower than yours could have been. You waited for it. Never wait for a Ko.")
		for n: Variant in notes:
			if out.size() >= 3:
				break
			var line := str(n)
			if not line.is_empty() and not line.contains("thread") and not line.contains("Cocoon") and not line.contains("my line"):
				out.append(line)
		while out.size() > 3:
			out.pop_back()
		return out

	static func _times(n: int) -> String:
		match n:
			1: return "once"
			2: return "twice"
		return "%d times" % n
