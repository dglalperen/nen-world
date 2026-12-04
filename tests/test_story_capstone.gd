extends SceneTree
## Unit tests for the capstone chapter's logic (round 4): Oboro's habits per
## phase of the graduation bout (MentorProfile), Oboro's Hatsu design
## (OboroHatsu: valid, within capacity, three moves), the chapter's record
## (GraduationRecord round trip, menu lines), the advice built
## from a bout (GraduationRecord.Watch.advice), when the chapter opens
## (GraduationRecord.ready), the per-user aim override every carrier reads
## (HatsuCarrier.set_aim_override / user_aim) and the Gyo reveal reading (GyoReading). Run headless:
##   godot --headless --path . --script res://tests/test_story_capstone.gd
## Exits with code 1 if any check fails.

const Phase := MentorProfile.Phase

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_test_mentor_profile_phases()
	_test_mentor_phase_order()
	_test_mentor_stronger_than_adept()
	_test_oboro_design()
	_test_record_round_trip()
	_test_menu_labels()
	_test_advice()
	_test_ready_to_graduate()
	_test_aim_override()
	_test_gyo_reading()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_mentor_profile_phases() -> void:
	var test := MentorProfile.profile(Phase.TEST)
	var veil := MentorProfile.profile(Phase.VEIL)
	var last := MentorProfile.profile(Phase.LAST)
	_check(not test.uses_in and test.hatsu_chance == 0.0, "the first phase tests Ken and Ryu: no In, no Hatsu")
	_check(veil.uses_in and veil.hatsu_chance > 0.0, "the second hides everything under In and uses the Hatsu")
	_check(veil.feint_chance > test.feint_chance, "…and feints more (%.2f > %.2f)" % [veil.feint_chance, test.feint_chance])
	_check(last.uses_ko, "the last exchange gathers a Ko")
	_check(last.tell_scale > test.tell_scale, "…in the open: its tell is longer (%.2f)" % last.tell_scale)
	for p: OpponentTier.Profile in [test, veil, last]:
		_check(p.yield_at < 0.0, "Oboro never yields on health (%.2f)" % p.yield_at)


func _test_mentor_phase_order() -> void:
	_check(MentorProfile.phase_for(1.0, Phase.TEST) == Phase.TEST, "full health: still testing")
	_check(MentorProfile.phase_for(MentorProfile.VEIL_BELOW - 0.01, Phase.TEST) == Phase.VEIL, "below %.2f: the veil" % MentorProfile.VEIL_BELOW)
	_check(MentorProfile.phase_for(MentorProfile.LAST_BELOW - 0.01, Phase.VEIL) == Phase.LAST, "below %.2f: the last exchange" % MentorProfile.LAST_BELOW)
	_check(MentorProfile.phase_for(0.9, Phase.VEIL) == Phase.VEIL, "a phase never goes back")
	_check(MentorProfile.phase_for(0.1, Phase.TEST) == Phase.VEIL, "one phase at a time, even after a big blow")
	_check(MentorProfile.FLOOR < MentorProfile.LAST_BELOW, "the floor sits under the last threshold")


func _test_mentor_stronger_than_adept() -> void:
	var adept := OpponentTier.profile(OpponentTier.Level.ADEPT)
	var oboro := MentorProfile.profile(Phase.VEIL)
	_check(oboro.max_health > adept.max_health, "more health than an Adept (%.0f > %.0f)" % [oboro.max_health, adept.max_health])
	_check(oboro.reaction >= 0.18 and oboro.reaction <= 0.3, "reacts quickly, but not inhumanly (%.2f; an Adept %.2f)" % [oboro.reaction, adept.reaction])
	_check(oboro.stats.reserve_max >= adept.stats.reserve_max, "a deeper reserve (%.0f)" % oboro.stats.reserve_max)
	_check(oboro.tell_scale >= 0.9, "but the tells stay readable (%.2f)" % oboro.tell_scale)


func _test_oboro_design() -> void:
	var design := OboroHatsu.oboro_design()
	var problems := design.validate(OboroHatsu.OBORO_TYPE)
	_check(problems.is_empty(), "Oboro's design is valid (%s)" % ", ".join(problems))
	var used := design.capacity_used(OboroHatsu.OBORO_TYPE)
	_check(used <= HatsuDesign.CAPACITY, "…within capacity (%.1f / %.0f)" % [used, HatsuDesign.CAPACITY])
	_check(design.moves.size() == 3, "three moves: lantern, well, ripple (%d)" % design.moves.size())
	_check(OboroHatsu.ROLES.size() == design.moves.size(), "a role for each move")
	_check(OboroHatsu.ROLES.has(OboroHatsu.WELL), "the well is one of them")
	var hatsu := OboroHatsu.new()
	_check(hatsu.is_thrown(OboroHatsu.WELL) and not hatsu.is_thrown(OboroHatsu.LANTERN), "the well is thrown at the ground, the lantern isn't")
	hatsu.hide = 0.85
	_check(hatsu.move_name(OboroHatsu.WELL) == "", "under In the move's name isn't called")
	hatsu.free()


func _test_record_round_trip() -> void:
	var r := GraduationRecord.new()
	r.night_seen = true
	r.attempts = 3
	r.wins = 1
	r.losses = 2
	r.graduated = true
	r.last_advice = ["Look.", "Gather while you move."]
	r.add("月", "The stone", "Heard.")
	var back := GraduationRecord.from_dict(r.to_dict())
	_check(back.night_seen and back.attempts == 3 and back.wins == 1 and back.losses == 2 and back.graduated,
		"the record survives a round trip")
	_check(back.last_advice.size() == 2 and back.last_advice[1] == "Gather while you move.", "…with the advice")
	_check(back.log.size() == 1 and String(back.log[0].get("kanji")) == "月", "…and the journal entries")
	var empty := GraduationRecord.from_dict({})
	_check(not empty.graduated and empty.attempts == 0, "an old save without the chapter starts fresh")
	for i in 20:
		r.add("敗", "x", "y")
	_check(r.log.size() <= 12, "the log keeps the latest entries (%d)" % r.log.size())


func _test_menu_labels() -> void:
	var r := GraduationRecord.new()
	_check(GraduationRecord.menu_label(r) == "Am I ready?", "first: \"Am I ready?\"")
	r.attempts = 1
	_check(GraduationRecord.menu_label(r).contains("Again"), "after a loss: again")
	r.graduated = true
	_check(GraduationRecord.menu_label(r).contains("own sake"), "after graduating: a bout for its own sake")


func _test_advice() -> void:
	var w := GraduationRecord.Watch.new()
	w.phase_reached = Phase.TEST
	w.time_in = [40.0, 0.0, 0.0]
	w.ken_time = 2.0
	w.hits_taken = [8, 0, 0]
	w.hits_guarded = [1, 0, 0]
	var a := w.advice()
	_check(a.size() >= 1 and a[0].contains("Ken"), "no Ken in the first part: told to hold Ken (%s)" % a[0])
	_check(a.size() >= 2 and a[1].contains("Ryu"), "…and to guard with Ryu")
	w = GraduationRecord.Watch.new()
	w.phase_reached = Phase.VEIL
	w.wells_sprung = 2
	w.gyo_time_veil = 0.5
	a = w.advice()
	_check(a[0].contains("twice") and a[0].contains("Gyo"), "walked into the well twice without Gyo (%s)" % a[0])
	w.gyo_time_veil = 12.0
	a = w.advice()
	_check(not a[0].contains("never looked"), "looked with Gyo: a different lesson (%s)" % a[0])
	w = GraduationRecord.Watch.new()
	w.phase_reached = Phase.LAST
	w.ko_attempts = 2
	w.ko_whiffs = 2
	w.hit_gathering = 1
	a = w.advice(["Your guard drops after a kick."])
	_check(a[0].contains("twice"), "a missed Ko is named (%s)" % a[0])
	_check(a.size() == 3 and a[2] == "Your guard drops after a kick.", "a habit from the notebook rounds it off")
	w = GraduationRecord.Watch.new()
	w.phase_reached = Phase.LAST
	a = w.advice(["a", "b", "c", "d"])
	_check(a.size() <= 3, "never more than three things at once")


func _test_ready_to_graduate() -> void:
	var p := NenProgress.apprentice()
	_check(not GraduationRecord.ready(p), "a beginner isn't ready")
	p.awaken(NenProgress.Awakening.SLOW)
	for t in NenProgress.TECHNIQUE_NAMES.size():
		p.unlock(t)
	_check(GraduationRecord.ready(p), "everything learned: ready")


func _test_aim_override() -> void:
	var user := Node3D.new()
	_check(HatsuCarrier.user_aim(user, Vector3.ZERO) == Vector3.ZERO, "no override, no aim of its own: none")
	HatsuCarrier.set_aim_override(user, func(from: Vector3) -> Vector3: return from + Vector3(0, 0, 4))
	_check(HatsuCarrier.user_aim(user, Vector3(1, 0, 0)).is_equal_approx(Vector3(1, 0, 4).normalized()), "an override decides the aim (unit)")
	_check(HatsuCarrier.aim_override(user).is_valid(), "…and can be read back")
	HatsuCarrier.set_aim_override(user, Callable())
	_check(not HatsuCarrier.aim_override(user).is_valid(), "an empty Callable clears it")
	user.free()


func _test_gyo_reading() -> void:
	_check(GyoReading.at(1.0, 1.0, 5.0) > 0.99, "a master's Gyo reads fully up close")
	_check(GyoReading.at(1.0, 1.0, GyoReading.FAR + 1.0) < 0.01, "…and nothing past %.0f m" % GyoReading.FAR)
	_check(GyoReading.at(1.0, 0.4, 20.0) < GyoReading.at(1.0, 1.0, 20.0), "a novice reads less far")


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL  " + label)
	else:
		print("ok    " + label)
