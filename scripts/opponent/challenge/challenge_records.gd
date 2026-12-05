class_name ChallengeRecords
extends RefCounted
## The challenge board's best results, per opponent and level: bouts won and
## lost, the fastest win, the fewest hits taken in a win, how the last one
## went. Saved to user://challenges.cfg (never under autotest), the
## WandererLog pattern: `ChallengeRecords.shared()` is the game's; tests make
## their own with a path of their choosing. Pure (tests/test_challenge.gd).

signal changed

const PATH := "user://challenges.cfg"

## key "opponent__level" -> {wins, losses, best_time (s, -1 none), fewest_hits
## (-1 none), last ("won" / "lost" / ""), at (unix s)}.
var entries := {}
var persist := false
var path := PATH

static var _shared: ChallengeRecords


static func shared() -> ChallengeRecords:
	if _shared == null:
		_shared = ChallengeRecords.new()
		var autotest := false
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--autotest="):
				autotest = true
		_shared.persist = not autotest
		if _shared.persist:
			_shared.load_file()
	return _shared


static func key(opponent: String, level: int) -> String:
	return "%s__%d" % [opponent, level]


## The entry for `opponent` at `level` (a blank one if never fought).
func entry(opponent: String, level: int) -> Dictionary:
	var e: Dictionary = entries.get(key(opponent, level), {})
	if e.is_empty():
		return {"wins": 0, "losses": 0, "best_time": -1.0, "fewest_hits": -1, "last": "", "at": 0}
	return e


func fought(opponent: String, level: int) -> bool:
	return entries.has(key(opponent, level))


## Writes one bout: `won`, its length (s) and the hits taken. The fastest
## win and the cleanest win are kept separately (a slow perfect bout and a
## quick bloody one are both worth remembering).
func record(opponent: String, level: int, won: bool, seconds: float, hits_taken: int) -> Dictionary:
	var e := entry(opponent, level).duplicate()
	if won:
		e["wins"] = int(e.wins) + 1
		if float(e.best_time) < 0.0 or seconds < float(e.best_time):
			e["best_time"] = seconds
		if int(e.fewest_hits) < 0 or hits_taken < int(e.fewest_hits):
			e["fewest_hits"] = hits_taken
	else:
		e["losses"] = int(e.losses) + 1
	e["last"] = "won" if won else "lost"
	e["at"] = int(Time.get_unix_time_from_system())
	entries[key(opponent, level)] = e
	save()
	changed.emit()
	return e


## One line for the board ("2 won · 5 lost · best 1:42 · fewest hits 6").
static func summary(e: Dictionary) -> String:
	var wins := int(e.get("wins", 0))
	var losses := int(e.get("losses", 0))
	if wins == 0 and losses == 0:
		return "not fought yet"
	var parts: Array[String] = ["%d won" % wins, "%d lost" % losses]
	if float(e.get("best_time", -1.0)) >= 0.0:
		parts.append("best " + clock(float(e.best_time)))
	if int(e.get("fewest_hits", -1)) >= 0:
		parts.append("fewest hits %d" % int(e.fewest_hits))
	return "  ·  ".join(parts)


static func clock(seconds: float) -> String:
	var s := maxi(0, roundi(seconds))
	return "%d:%02d" % [s / 60, s % 60]


func save() -> void:
	if not persist:
		return
	var file := ConfigFile.new()
	for k: String in entries:
		file.set_value("records", k, entries[k])
	file.save(path)


func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	entries.clear()
	if not file.has_section("records"):
		return
	for k: String in file.get_section_keys("records"):
		var v: Variant = file.get_value("records", k, {})
		if v is Dictionary:
			entries[k] = v
