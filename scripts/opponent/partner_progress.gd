class_name PartnerProgress
extends RefCounted
## Tsumugi's own training, kept between sessions: the level she fights at
## (raised by beating her, as SparringPartner._on_yielded always did) and a
## small record of your bouts with her (bouts, wins, losses, draws), once for
## free training and once for the apprenticeship, since the story's Tsumugi
## starts again with every new apprenticeship while the free one remembers.
##
## The earned road to MASTER (free training only): beat her at Adept
## ADEPT_WINS_FOR_MASTER times and she stops holding back. She asks for a
## real bout (OpponentBarks "ask_real") and every free bout after that is at
## Master. In the story she stays a fellow apprentice, capped at Adept.
##
## Challenge-board bouts never reach this: the board lends her at its own
## level with `trains_up` off and puts her back afterwards (ChallengeBout).
##
## Saved to user://partner.cfg (never under autotest), the WandererLog /
## ChallengeRecords pattern: `PartnerProgress.shared()` is the game's (the
## PartnerSpawner hands it to Tsumugi); tests make their own with a path of
## their choosing. Pure (tests/test_partner_progress.gd).

signal changed

const PATH := "user://partner.cfg"
const FREE := "free"
const STORY := "story"
## Adept wins it takes before she asks for a real bout (free training).
const ADEPT_WINS_FOR_MASTER := 3

## mode (FREE / STORY) -> {level, bouts, wins, losses, draws, adept_wins,
## master (earned), master_wins}.
var entries := {}
var persist := false
var path := PATH

static var _shared: PartnerProgress


static func shared() -> PartnerProgress:
	if _shared == null:
		_shared = PartnerProgress.new()
		var autotest := false
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--autotest="):
				autotest = true
		# Headless unit tests flag Settings.autotest instead of the argument.
		var tree := Engine.get_main_loop() as SceneTree
		var settings: Node = tree.root.get_node_or_null(^"Settings") if tree else null
		if settings and bool(settings.get(&"autotest")):
			autotest = true
		_shared.persist = not autotest
		if _shared.persist:
			_shared.load_file()
	return _shared


static func blank() -> Dictionary:
	return {"level": OpponentTier.Level.NOVICE, "bouts": 0, "wins": 0, "losses": 0, "draws": 0,
		"adept_wins": 0, "master": false, "master_wins": 0}


## The record for `mode`, every key present (a blank one if never fought).
func entry(mode: String) -> Dictionary:
	var e := blank()
	var stored: Dictionary = entries.get(mode, {})
	for k: String in stored:
		e[k] = stored[k]
	return e


## The level she fights at in `mode`.
func level_of(mode: String) -> int:
	var e := entry(mode)
	return clampi(int(e.level), 0, max_level_of(mode))


## The highest level she may be set to in `mode`: Master once earned.
func max_level_of(mode: String) -> int:
	return OpponentTier.Level.MASTER if bool(entry(mode).master) else OpponentTier.Level.ADEPT


## One bout with her in `mode`, fought at `level`, ended with `outcome` (as
## SparringPartner.bout_ended: "yielded" = you won, "stopped" = she won,
## "time" = a draw on the clock; "abandoned" counts for nothing). Returns
## {counted, level (what she fights at next), asked (she just asked for a
## real bout: the third Adept win in free training)}.
func note_bout(mode: String, level: int, outcome: String) -> Dictionary:
	if not outcome in ["yielded", "stopped", "time"]:
		return {"counted": false, "level": level, "asked": false}
	var e := entry(mode)
	var asked := false
	var after := level
	e["bouts"] = int(e.bouts) + 1
	match outcome:
		"yielded":
			e["wins"] = int(e.wins) + 1
			if level < OpponentTier.Level.ADEPT:
				after = level + 1
			elif level == OpponentTier.Level.ADEPT:
				e["adept_wins"] = int(e.adept_wins) + 1
				if mode == FREE and not bool(e.master) and int(e.adept_wins) >= ADEPT_WINS_FOR_MASTER:
					e["master"] = true
					asked = true
					after = OpponentTier.Level.MASTER
			else:
				e["master_wins"] = int(e.master_wins) + 1
		"stopped":
			e["losses"] = int(e.losses) + 1
		"time":
			e["draws"] = int(e.draws) + 1
	after = clampi(after, 0, OpponentTier.Level.MASTER if bool(e.master) else OpponentTier.Level.ADEPT)
	e["level"] = after
	entries[mode] = e
	save()
	changed.emit()
	return {"counted": true, "level": after, "asked": asked}


## Forgets `mode` (a new apprenticeship: the story's Tsumugi starts over).
func reset(mode: String) -> void:
	if not entries.has(mode):
		return
	entries.erase(mode)
	save()
	changed.emit()


## A short line for her bow-in prompt ("won 4 of 7"; "" before any bout).
static func summary(e: Dictionary) -> String:
	var bouts := int(e.get("bouts", 0))
	if bouts <= 0:
		return ""
	return "won %d of %d" % [int(e.get("wins", 0)), bouts]


func save() -> void:
	if not persist:
		return
	var file := ConfigFile.new()
	for mode: String in entries:
		file.set_value("partner", mode, entries[mode])
	file.save(path)


func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	entries.clear()
	if not file.has_section("partner"):
		return
	for mode: String in file.get_section_keys("partner"):
		var v: Variant = file.get_value("partner", mode, {})
		if v is Dictionary:
			entries[mode] = v
