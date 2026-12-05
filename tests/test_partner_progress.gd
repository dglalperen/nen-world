extends SceneTree
## Tsumugi's saved training (PartnerProgress) and the earned road to Master:
## the record's rules (levels up to Adept, the third free Adept win asks for
## a real bout and opens Master, the story never does, draws and losses
## counted, an abandoned bout not), saving and loading, a new
## apprenticeship forgetting only the story's record; then on a real partner
## body: her saved level taken up, the third Adept win in a bout lifting her
## to Master with her "ask_real" line, a bow-in at Master opening on its own
## line, and challenge-board bouts counting for nothing and handing her back
## with her own level and cap. Run headless:
##   godot --headless --path . --script res://tests/test_partner_progress.gd
## Its save file goes to $NEN_TEST_TMP when set (else the OS cache dir) and
## is removed again.

var _failures := 0
var _checks := 0
var _world: Node3D
var LV: Dictionary
var FREE := ""
var STORY := ""


func _initialize() -> void:
	await process_frame
	root.get_node("Settings").autotest = true # never touch the player's files
	LV = OpponentTier.Level
	FREE = PartnerProgress.FREE
	STORY = PartnerProgress.STORY
	_world = Node3D.new()
	_world.name = "World"
	root.add_child(_world)
	current_scene = _world
	_box(Vector3(0, -0.5, 0), Vector3(40, 1, 40))
	_test_rules()
	_test_story_never_master()
	_test_save_load()
	await _test_partner_body()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	_world.queue_free()
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)
	body.global_position = at
	return body


# --- The record ---------------------------------------------------------------------------

func _test_rules() -> void:
	var r := PartnerProgress.new()
	_check(r.level_of(FREE) == LV.NOVICE and r.max_level_of(FREE) == LV.ADEPT, "a fresh record: Novice, capped at Adept")
	var n := r.note_bout(FREE, LV.NOVICE, "yielded")
	_check(bool(n.counted) and int(n.level) == LV.STEADY and not bool(n.asked), "a Novice win trains her to Steady")
	n = r.note_bout(FREE, LV.STEADY, "yielded")
	_check(int(n.level) == LV.ADEPT, "a Steady win trains her to Adept")
	n = r.note_bout(FREE, LV.ADEPT, "stopped")
	_check(int(n.level) == LV.ADEPT and int(r.entry(FREE).losses) == 1, "a loss is counted and changes nothing else")
	n = r.note_bout(FREE, LV.ADEPT, "time")
	_check(int(r.entry(FREE).draws) == 1 and int(r.entry(FREE).adept_wins) == 0, "a draw on the clock is a draw, not a win")
	n = r.note_bout(FREE, LV.ADEPT, "abandoned")
	_check(not bool(n.counted) and int(r.entry(FREE).bouts) == 4, "an abandoned bout counts for nothing (%d bouts)" % int(r.entry(FREE).bouts))
	n = r.note_bout(FREE, LV.ADEPT, "yielded")
	_check(int(n.level) == LV.ADEPT and not bool(n.asked), "first Adept win: still Adept")
	n = r.note_bout(FREE, LV.ADEPT, "yielded")
	_check(int(n.level) == LV.ADEPT and not bool(n.asked), "second Adept win: still Adept")
	n = r.note_bout(FREE, LV.ADEPT, "yielded")
	_check(bool(n.asked) and int(n.level) == LV.MASTER, "the third Adept win: she asks for a real bout, at Master")
	_check(r.level_of(FREE) == LV.MASTER and r.max_level_of(FREE) == LV.MASTER and bool(r.entry(FREE).master),
		"from then on her free bouts are at Master")
	n = r.note_bout(FREE, LV.MASTER, "yielded")
	_check(not bool(n.asked) and int(n.level) == LV.MASTER and int(r.entry(FREE).master_wins) == 1,
		"a Master win is kept; she asks only once")
	var e := r.entry(FREE)
	_check(int(e.bouts) == 8 and int(e.wins) == 6, "the tally: %d bouts, %d won" % [int(e.bouts), int(e.wins)])
	_check(PartnerProgress.summary(e) == "won 6 of 8" and PartnerProgress.summary(PartnerProgress.blank()) == "",
		"the bow-in tally line (%s)" % PartnerProgress.summary(e))
	_check(r.level_of(STORY) == LV.NOVICE, "free training and the story are kept apart")


func _test_story_never_master() -> void:
	var r := PartnerProgress.new()
	var level: int = LV.NOVICE
	for i in 8:
		level = int(r.note_bout(STORY, level, "yielded").level)
	_check(level == LV.ADEPT and r.max_level_of(STORY) == LV.ADEPT and not bool(r.entry(STORY).master),
		"in the story she stays at Adept however often she's beaten (%d Adept wins)" % int(r.entry(STORY).adept_wins))
	r.note_bout(FREE, LV.NOVICE, "yielded")
	r.reset(STORY)
	_check(r.level_of(STORY) == LV.NOVICE and r.level_of(FREE) == LV.STEADY, "a new apprenticeship forgets only the story's Tsumugi")


func _test_save_load() -> void:
	var dir := OS.get_environment("NEN_TEST_TMP")
	if dir.is_empty():
		dir = OS.get_cache_dir()
	var path := dir.path_join("nen_world_test_partner_%d.cfg" % Time.get_ticks_usec())
	var r := PartnerProgress.new()
	r.persist = true
	r.path = path
	for i in 5:
		r.note_bout(FREE, r.level_of(FREE), "yielded")
	r.note_bout(STORY, LV.NOVICE, "stopped")
	var back := PartnerProgress.new()
	back.path = path
	back.load_file()
	_check(back.level_of(FREE) == LV.MASTER and back.max_level_of(FREE) == LV.MASTER,
		"her level and the earned Master survive a restart (%s)" % OpponentTier.NAMES[back.level_of(FREE)])
	_check(int(back.entry(FREE).wins) == 5 and int(back.entry(STORY).losses) == 1, "so does the record of both modes")
	var off := PartnerProgress.new()
	off.path = path + ".never"
	off.note_bout(FREE, LV.NOVICE, "yielded")
	_check(not FileAccess.file_exists(off.path), "a record that doesn't persist writes nothing")
	DirAccess.remove_absolute(path)


# --- On a real partner -------------------------------------------------------------------
# (A -s script compiles before the autoloads the partner and the board name
# exist, so they are loaded and used untyped here.)

func _partner(record: PartnerProgress) -> Node3D:
	var p: Node3D = (load("res://scripts/opponent/sparring_partner.gd") as GDScript).new()
	p.set(&"training", record)
	p.set(&"record_mode_override", FREE)
	p.set(&"home", Vector3(1.6, 0, 0))
	p.set(&"home_yaw", -PI * 0.5)
	_world.add_child(p)
	p.call(&"place", Vector3(1.6, 0, 0), -PI * 0.5)
	return p


## A bout with `who` that has reached its fighting phase, ended with `outcome`.
func _end_bout(p: Node3D, who: Node3D, outcome: String) -> void:
	var phase: Dictionary = (p.get_script() as GDScript).get_script_constant_map()["Phase"]
	p.set(&"opponent", who)
	p.set(&"phase", phase.FIGHTING)
	p.call(&"end_bout", outcome)
	await process_frame
	p.set(&"phase", phase.WAITING) # Ready for the next one (the bow and walk are skipped).


## The board's clean-up after a bout (ChallengeBout._finish), waited out.
func _finish(bout: Node, fighter: Node3D) -> void:
	var done := [false]
	bout.connect(&"finished", func(_s: Variant) -> void: done[0] = true, CONNECT_ONE_SHOT)
	bout.set(&"fighter", fighter)
	bout.call(&"_finish")
	for i in 240:
		if done[0]:
			break
		await process_frame


func _lv(p: Node3D) -> int:
	return int(p.get(&"level"))


func _cap(p: Node3D) -> int:
	return int(p.get(&"max_level"))


func _test_partner_body() -> void:
	var record := PartnerProgress.new()
	record.entries[FREE] = {"level": LV.ADEPT, "bouts": 6, "wins": 4, "adept_wins": 2}
	var p := _partner(record)
	_check(_lv(p) == LV.ADEPT and _cap(p) == LV.ADEPT, "she takes up her saved level (%s)" % OpponentTier.NAMES[_lv(p)])
	var prompt := String(p.call(&"_prompt_text"))
	_check(prompt.contains("won 4 of 6"), "her bow-in prompt carries the tally (%s)" % prompt)
	var you := Node3D.new()
	you.add_to_group(&"player")
	_world.add_child(you)
	you.global_position = Vector3(-1.0, 0, 0)
	var tsumugi_kind: int = (load("res://scripts/opponent/challenge/challenge_roster.gd") as GDScript).get_script_constant_map()["Kind"].TSUMUGI

	# The challenge board lends her at Master: nothing it does is counted.
	var bout: Node = (load("res://scripts/opponent/challenge/challenge_bout.gd") as GDScript).new()
	bout.set(&"records", (load("res://scripts/opponent/challenge/challenge_records.gd") as GDScript).new())
	_world.add_child(bout)
	bout.set(&"entry", {"kind": tsumugi_kind, "id": "tsumugi", "name": "Tsumugi"})
	bout.set(&"level", LV.MASTER)
	var lent: Variant = bout.call(&"_make_fighter")
	_check(lent == p and _lv(p) == LV.MASTER and not bool(p.get(&"trains_up")), "the board lends her at its own level, training off")
	var before := (record.entry(FREE) as Dictionary).duplicate()
	await _end_bout(p, you, "yielded")
	_check(record.entry(FREE) == before, "a board win doesn't touch her saved record")
	await _end_bout(p, you, "stopped")
	_check(record.entry(FREE) == before, "nor does a board loss")
	await _finish(bout, p)
	_check(_lv(p) == LV.ADEPT and _cap(p) == LV.ADEPT and bool(p.get(&"trains_up")),
		"after the board she's back at her own Adept, cap and all (%s)" % OpponentTier.NAMES[_lv(p)])

	# Someone else (not the local player) beating her counts for nothing either.
	var stranger := Node3D.new()
	_world.add_child(stranger)
	await _end_bout(p, stranger, "yielded")
	_check(int(record.entry(FREE).adept_wins) == 2, "only bouts with the local player count")

	# The third Adept win: she asks for a real bout and goes to Master.
	await _end_bout(p, you, "yielded")
	_check(_lv(p) == LV.MASTER and _cap(p) == LV.MASTER, "the third Adept win lifts her to Master (%s)" % OpponentTier.NAMES[_lv(p)])
	var barks: Node = p.get(&"barks")
	_check(barks.get(&"last_key") == &"ask_real", "she asks for a real bout (%s: \"%s\")" % [barks.get(&"last_key"), barks.get(&"last_line")])
	var card: Dictionary = p.get(&"last_card")
	_check(card.get("tier", []) == [LV.ADEPT, LV.MASTER], "the card shows Adept → Master (%s)" % str(card.get("tier", [])))
	_check(bool(record.entry(FREE).master) and record.level_of(FREE) == LV.MASTER, "the record keeps it")

	# The board again, at Novice this time: she comes back at her earned Master.
	bout.set(&"level", LV.NOVICE)
	lent = bout.call(&"_make_fighter")
	_check(lent == p and _lv(p) == LV.NOVICE, "lent to the board at Novice")
	await _finish(bout, p)
	_check(_lv(p) == LV.MASTER and _cap(p) == LV.MASTER, "and handed back at her earned Master, cap kept")

	# A fresh body on the same record (a new session) starts at Master.
	p.queue_free()
	await process_frame
	var again := _partner(record)
	_check(_lv(again) == LV.MASTER and _cap(again) == LV.MASTER, "a new session's Tsumugi fights at Master")
	var lines: Dictionary = (again.get(&"barks") as Node).get(&"lines")
	_check(lines.has(&"bow_in_real") and lines.has(&"ask_real"), "her real-bout lines exist")
	again.queue_free()
	bout.queue_free()
	you.queue_free()
	stranger.queue_free()
	await process_frame
