extends RefCounted
## The capstone chapter (StoryChapterGraduation), scripted through the real
## StoryDirector: an apprentice with every technique learned and a Hatsu
## sealed asks Oboro "Am I ready?".
##
##   first try   the night by the stone (Oboro's past, Tsumugi comes), the
##               bout: the first part, the veil set piece, Oboro's Hatsu under
##               In (the well unseen, then seen with Gyo; the ripple), then a
##               scripted loss (the apprentice spent) and Oboro's advice.
##   second try  straight to the bout ("Again"), pushed through the veil to
##               the last exchange (dusk, the gust), the lantern and Oboro's
##               open gather, then the apprentice's Ko landing: the ending,
##               the cord, the credits card, the valley open again; the
##               journal's Graduation spread.

const T := NenProgress.Technique
const BoutPhase := MentorProfile.Phase

var t
var d: StoryDirector
var player: Player
var partner: SparringPartner
var chapter: StoryChapterGraduation


func run(t_) -> void:
	t = t_
	player = t.player
	d = player.get_tree().current_scene.get_node(^"Story") as StoryDirector
	partner = player.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	if WorldTime.current:
		WorldTime.current.drive(true)
	_setup()
	await _reveals_done()
	await _first_try()
	await _second_try()
	await _journal()
	_check("Oboro's teacher body is back", d.mentor.visible and d.mentor.process_mode != Node.PROCESS_MODE_DISABLED, "")
	_check("the fighter is gone", chapter == null or not is_instance_valid(chapter.fighter), "")
	await _stopped_mid_bout()
	# Leave no graduation behind for the suites after this one.
	d.chapter = GraduationRecord.new()
	GraduationCord.detach(player)
	WorldTime.release()
	if WorldTime.current:
		WorldTime.current.drive(false)
	await t.wait(0.5)


func _check(label: String, ok: bool, detail: String) -> void:
	t.log_line("%s %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[capstone] check failed: " + label)


## Everything learned, a Hatsu sealed, at Oboro's trials menu.
func _setup() -> void:
	Progress.start_apprenticeship()
	var p := Progress.data
	p.awaken(NenProgress.Awakening.SLOW)
	for technique in NenProgress.TECHNIQUE_NAMES.size():
		p.unlock(technique)
	d.temperament = Temperament.new()
	d._enter_story()
	d._story_type = NenType.Type.ENHANCER
	d._type_known = true
	player.nen.set_nen_type(NenType.Type.ENHANCER)
	player.nen.reveal_type()
	player.nen.apply_design(HatsuPresets.design(&"anvil_fall"), false)
	d.chapter = GraduationRecord.new()
	GraduationCord.detach(player)
	d.autoplay = 0.3
	d.ui.dialogue.type_speed = 4.0
	d.pace = 0.5
	d._resumed = true
	d._run(StoryDirector.Beat.TRIALS)


## The setup's eleven unlocks queue eleven scrolls: let the first show, skip the rest.
func _reveals_done() -> void:
	await t.wait(0.5)
	for node in player.get_tree().root.find_children("*", "ProgressUnlockReveal", true, false):
		if node.has_method("is_playing"):
			node._queue.clear()
			if node.is_playing():
				node._time = node.duration() - 0.05
			await t.wait_until(func() -> bool: return not node.is_playing(), 30.0)


## Walks up to Oboro and picks the first line of his menu ("Am I ready?").
func _ask_ready(choices: Array[int], label: String) -> void:
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Ask Oboro"), 40.0)
	await t.wait_until(func() -> bool: return not d.ui.dialogue.showing, 20.0)
	_check("the objective offers the chapter", d.ui.objective.contains("ready") or d.ui.objective.contains("again")
		or d.ui.objective.contains("valley"), d.ui.objective)
	d.scripted_choices = choices
	player.teleport(d.mentor.global_position + Vector3(0, 0, 1.8), PI)
	_look_at(d.mentor.global_position, -8.0)
	await t.wait(0.8)
	await _tap("interact")
	await t.wait_until(func() -> bool: return not d.ui.dialogue.choices.is_empty(), 10.0)
	await t.wait(0.15)
	await t.shot(label)


func _advice_showing() -> bool:
	return d.ui.dialogue.showing and not d.chapter.last_advice.is_empty() and d.chapter.last_advice.has(d.ui.dialogue._text.text)


func _dialogue_has(text: String) -> bool:
	return d.ui.dialogue.showing and d.ui.dialogue._text.text.contains(text)


# --- First try: the night, the bout, a loss -------------------------------------------------

func _first_try() -> void:
	await _ask_ready([0, 0, 0], "cap01_menu_am_i_ready")
	await t.wait_until(func() -> bool: return d.has_meta("lesson") and d.get_meta("lesson") is StoryChapterGraduation, 40.0)
	chapter = d.get_meta("lesson")
	_check("the chapter starts", chapter != null, "")
	# The night.
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Meet Oboro"), 40.0)
	await t.wait(1.2)
	player.teleport(WorldSites.MEDITATION + Vector3(5.5, 0, 2.0), 0.0)
	_look_at(WorldSites.MEDITATION + Vector3.UP * 0.8, -10.0)
	await t.wait(0.6)
	await t.shot("cap02_night_the_stone")
	_check("night falls", WorldTime.current == null or absf(WorldTime.current.hour - StoryChapterGraduation.NIGHT_HOUR) < 0.3,
		"%.2f h" % (WorldTime.current.hour if WorldTime.current else -1.0))
	player.teleport(WorldSites.MEDITATION + Vector3(2.5, 0, 1.0), 0.0)
	await t.wait_until(func() -> bool: return _dialogue_has("bound it with a vow"), 60.0)
	await t.wait(0.5)
	await t.shot("cap03_night_oboros_past")
	await t.wait_until(func() -> bool: return _dialogue_has("never told me"), 60.0)
	await t.wait(0.4)
	await t.shot("cap04_night_tsumugi_comes")
	_check("Tsumugi comes to the stone", partner == null or StoryDirector._flat_distance(partner.global_position, StoryChapterGraduation.NIGHT_TSUMUGI_AT) < 1.5,
		str(partner.global_position) if partner else "-")
	# The bout.
	await _bout_begins("cap05_bout_bow_in", "cap06_bout_first_part")
	await _veil()
	# The scripted loss: spent in the veil.
	player.combat.health = player.combat.max_health * 0.1
	await t.wait_until(func() -> bool: return not chapter.outcome.is_empty(), 10.0)
	_check("a spent apprentice loses", chapter.outcome == "stopped", chapter.outcome)
	await t.wait_until(func() -> bool: return _dialogue_has("Breathe"), 20.0)
	await t.wait(0.4)
	await t.shot("cap14_loss_advice_begins")
	await t.wait_until(func() -> bool: return _advice_showing(), 20.0)
	await t.wait(0.4)
	await t.shot("cap15_loss_advice")
	t.log_line("advice: " + " | ".join(d.chapter.last_advice))
	_check("Oboro's advice was built from the bout", d.chapter.last_advice.size() >= 1, str(d.chapter.last_advice))
	await t.wait_until(func() -> bool: return not d.has_meta("lesson"), 60.0)
	_check("lost: not graduated, one attempt, one loss", not d.chapter.graduated and d.chapter.attempts == 1 and d.chapter.losses == 1,
		"attempts %d losses %d" % [d.chapter.attempts, d.chapter.losses])
	_check("the night is remembered", d.chapter.night_seen, "")
	var round_trip := GraduationRecord.from_dict(d.chapter.to_dict())
	_check("the chapter's record round-trips (saving is off in autotest)", round_trip.attempts == 1 and round_trip.night_seen,
		"attempts %d" % round_trip.attempts)


## Waits for the bout to begin; shoots the bow and the first exchanges.
func _bout_begins(bow_label: String, fight_label: String) -> void:
	await t.wait_until(func() -> bool: return is_instance_valid(chapter.fighter), 60.0)
	var fighter := chapter.fighter
	await t.wait_until(func() -> bool: return fighter.phase == SparringPartner.Phase.BOWING_IN, 60.0)
	_look_at(fighter.global_position, -6.0)
	await t.wait(0.5)
	await t.shot(bow_label)
	await t.wait_until(func() -> bool: return fighter.phase == SparringPartner.Phase.FIGHTING, 20.0)
	_check("Oboro fights for real", fighter.phase == SparringPartner.Phase.FIGHTING and fighter.bout_phase == BoutPhase.TEST,
		SparringPartner.PHASE_NAMES[fighter.phase])
	# A little of the first part: Ken up, Oboro's honest blows.
	player.nen.set_ken(true)
	await t.wait(2.5)
	_look_at(fighter.global_position, -6.0)
	await t.shot(fight_label)
	player.nen.set_ken(false)
	t.log_line("first part: player %.0f/%.0f, oboro %.0f/%.0f" % [player.combat.health, player.combat.max_health,
		fighter.health, fighter.profile.max_health])
	player.combat.health = player.combat.max_health


## Pushes the bout into the veil; shoots the set piece and Oboro's Hatsu.
func _veil() -> void:
	var fighter := chapter.fighter
	fighter.health = fighter.profile.max_health * (MentorProfile.VEIL_BELOW - 0.04)
	await t.wait_until(func() -> bool: return fighter.bout_phase == BoutPhase.VEIL, 5.0)
	_check("the veil comes at two thirds", fighter.bout_phase == BoutPhase.VEIL, MentorProfile.PHASE_NAMES[fighter.bout_phase])
	await t.wait(0.5)
	await t.shot("cap07_veil_setpiece_wide")
	await t.wait_until(func() -> bool: return _dialogue_has("look properly"), 20.0)
	await t.shot("cap08_veil_setpiece_line")
	await t.wait_until(func() -> bool: return not chapter._staging, 30.0)
	await t.wait(3.5)
	_check("the light goes toward sunset", WorldTime.current == null or WorldTime.current.hour > StoryChapterGraduation.BOUT_HOUR + 0.3,
		"%.2f h" % (WorldTime.current.hour if WorldTime.current else -1.0))
	# The well, laid under In: first unseen, then read with Gyo.
	player.combat.health = player.combat.max_health
	var before := fighter.wells_set
	await t.wait_until(func() -> bool: return fighter.wells_set > before, 14.0)
	if fighter.wells_set == before:
		fighter.use_hatsu(OboroHatsu.WELL, OboroHatsu.TELL)
		await t.wait_until(func() -> bool: return fighter.act == SparringPartner.Act.NONE, 4.0)
	await t.wait(0.9)
	var well := _carrier_of(OboroHatsu.WELL) as HatsuCarrier
	_check("a well was laid", well != null, "set %d" % fighter.wells_set)
	if well:
		_look_at(well.global_position, -24.0)
		_check("…under In", well.concealment > 0.5, "concealment %.2f" % well.concealment)
	player.nen.flow.gyo = false
	await t.wait(0.4)
	await t.shot("cap09_well_hidden_no_gyo")
	var unseen: float = well.call(&"visibility") if well and well.has_method(&"visibility") else 0.0
	player.nen.flow.gyo = true
	await t.wait(1.0)
	if well:
		_look_at(well.global_position, -24.0)
	await t.wait(0.2)
	await t.shot("cap10_well_seen_with_gyo")
	var seen: float = well.call(&"visibility") if well and well.has_method(&"visibility") else 1.0
	_check("Gyo reads the well", well == null or seen > unseen + 0.2, "visibility %.2f -> %.2f" % [unseen, seen])
	player.nen.flow.gyo = false
	# Walk onto it.
	if well:
		player.teleport(Vector3(well.global_position.x, 0.0, well.global_position.z) + Vector3(0, 0, 1.2), 0.0)
		Input.action_press("move_forward")
		await t.wait(0.6)
		Input.action_release("move_forward")
		await t.wait(0.3)
		await t.shot("cap11_well_sprung")
	t.log_line("wells set %d sprung %d" % [fighter.wells_set, fighter.wells_sprung])
	# The ripple (Oboro's answer up close).
	player.combat.health = player.combat.max_health
	player.teleport(fighter.global_position + (player.global_position - fighter.global_position).normalized() * 1.6, 0.0)
	await t.wait_until(func() -> bool: return fighter.act == SparringPartner.Act.NONE, 3.0)
	var rippled := false
	for i in 32:
		rippled = fighter.use_hatsu(OboroHatsu.RIPPLE, 0.3)
		# Oboro's own choice a moment ago counts too: the brain arms it when
		# the apprentice comes close (lying in wait under the skin), or it
		# is already out.
		var out := _carrier_of(OboroHatsu.RIPPLE)
		rippled = rippled or fighter.hatsu.is_armed(OboroHatsu.RIPPLE) or (out != null and out.is_active())
		if rippled:
			break
		await t.wait(0.25)
	player.nen.flow.gyo = true
	await t.wait(0.7)
	_look_at(fighter.global_position, -10.0)
	await t.shot("cap12_ripple")
	player.nen.flow.gyo = false
	_check("the ripple can be used", rippled, "")
	await t.wait(1.5)
	await t.shot("cap13_veil_fight")
	player.combat.health = player.combat.max_health


func _carrier_of(id: StringName) -> HatsuCarrier:
	var h := chapter.fighter.hatsu
	for i in OboroHatsu.ROLES.size():
		if h.id_at(i) == id:
			var c := h.carrier_of_index(i)
			if c:
				return c
	return null


# --- Second try: the last exchange, the Ko, the graduation ------------------------------------

func _second_try() -> void:
	await _ask_ready([0, 0], "cap16_menu_again")
	await t.wait_until(func() -> bool: return d.has_meta("lesson") and d.get_meta("lesson") is StoryChapterGraduation, 40.0)
	chapter = d.get_meta("lesson")
	await _bout_begins("cap17_rematch_bow", "cap18_rematch_first_part")
	var fighter := chapter.fighter
	fighter.health = fighter.profile.max_health * (MentorProfile.VEIL_BELOW - 0.04)
	await t.wait_until(func() -> bool: return fighter.bout_phase == BoutPhase.VEIL and not chapter._staging, 30.0)
	await t.wait(2.0)
	player.combat.health = player.combat.max_health
	fighter.health = fighter.profile.max_health * (MentorProfile.LAST_BELOW - 0.04)
	await t.wait_until(func() -> bool: return fighter.bout_phase == BoutPhase.LAST, 5.0)
	_check("the last exchange at a third", fighter.bout_phase == BoutPhase.LAST, MentorProfile.PHASE_NAMES[fighter.bout_phase])
	await t.wait(0.7)
	await t.shot("cap19_last_setpiece_gust")
	await t.wait_until(func() -> bool: return _dialogue_has("One exchange"), 20.0)
	await t.shot("cap20_last_setpiece_line")
	await t.wait_until(func() -> bool: return not chapter._staging, 30.0)
	_check("dusk for the last exchange", WorldTime.current == null or WorldTime.current.hour > StoryChapterGraduation.VEIL_HOUR - 0.05,
		"%.2f h" % (WorldTime.current.hour if WorldTime.current else -1.0))
	# Oboro stands off, lets the lantern go, gathers in the open.
	player.combat.health = player.combat.max_health
	await t.wait_until(func() -> bool: return fighter.lanterns > 0, 6.0)
	await t.wait(0.5)
	var lantern := _carrier_of(OboroHatsu.LANTERN)
	_look_at(lantern.global_position if lantern else fighter.global_position, -8.0)
	await t.shot("cap21_lantern")
	_check("the lantern is let go", fighter.lanterns > 0, "%d" % fighter.lanterns)
	await t.wait_until(func() -> bool: return fighter.flow.ko_held, 6.0)
	await t.wait(0.8)
	_look_at(fighter.global_position, -6.0)
	await t.shot("cap22_oboro_gathers_ko")
	# The apprentice's Ko: gathered, in close, let go.
	var tries := 0
	while fighter.ko_hits == 0 and tries < 4 and is_instance_valid(fighter) and fighter.phase == SparringPartner.Phase.FIGHTING:
		tries += 1
		player.combat.health = player.combat.max_health
		Input.action_press("ko")
		var limit := player.nen.flow.ko_limit
		await t.wait_until(func() -> bool: return player.nen.flow.ko_charge >= limit * 0.9, 5.0)
		if tries == 1:
			await t.shot("cap23_player_gathers")
		var to := fighter.global_position - player.global_position
		to.y = 0.0
		player.teleport(fighter.global_position - to.normalized() * 1.05, atan2(to.x, to.z))
		_look_at(fighter.global_position + Vector3.UP * 1.1, -6.0)
		await t.wait(0.05)
		await t.press_once("attack")
		Input.action_release("ko")
		await t.wait(0.35)
		if tries == 1 or fighter.ko_hits > 0:
			await t.shot("cap24_ko_%s" % ("lands" if fighter.ko_hits > 0 else "try%d" % tries))
		await t.wait(1.2)
	_check("the Ko lands and ends it", fighter.ko_hits > 0, "tries %d" % tries)
	await t.wait(0.4)
	await t.shot("cap25_ko_still_moment")
	await t.wait_until(func() -> bool: return chapter.outcome == "yielded", 10.0)
	_check("Oboro bows out", chapter.outcome == "yielded", chapter.outcome)
	# The graduation.
	await t.wait_until(func() -> bool: return _dialogue_has("Nobody hits Oboro"), 30.0)
	await t.shot("cap26_tsumugi_runs_over")
	await t.wait_until(func() -> bool: return GraduationCord.worn(player), 40.0)
	await t.wait(0.6)
	await t.shot("cap27_the_cord")
	_check("the cord is tied on", GraduationCord.worn(player), "")
	var hand := _hand_point()
	var cord := GraduationCord._find(player)
	if cord:
		t.log_line("cord at %s, hand at %s (%.3f m), scale %.3f" % [cord.global_position, hand,
			cord.global_position.distance_to(hand), (cord.get_child(0) as Node3D).global_basis.get_scale().x])
	var fwd := player.visual.global_basis.z
	fwd.y = 0.0
	var left := Vector3.UP.cross(fwd.normalized())
	d.frame_between(player.global_position, player.global_position - left * 3.0, 15.0, -10.0, 1.1, hand.y - player.global_position.y)
	await t.wait(1.2)
	await t.shot("cap28_cord_closeup")
	await t.wait_until(func() -> bool: return player.get_tree().root.find_children("GraduationCredits", "", true, false).size() > 0, 60.0)
	await t.wait(2.6 * d.pace)
	await t.shot("cap29_credits_title")
	await t.wait(3.4 * 3.0 * d.pace)
	await t.shot("cap30_credits_player")
	await t.wait_until(func() -> bool: return not d.has_meta("lesson"), 60.0)
	await t.wait(0.8)
	await t.shot("cap31_valley_stays_open")
	_check("graduated", d.chapter.graduated and d.chapter.wins == 1 and d.chapter.attempts == 2,
		"wins %d attempts %d" % [d.chapter.wins, d.chapter.attempts])
	_check("the valley stays open", d.ui.objective.contains("valley is yours"), d.ui.objective)
	_check("Tsumugi back at home", partner == null or partner.home.distance_to(chapter._partner_home) < 0.1, "")


## The left wrist, in the world.
func _hand_point() -> Vector3:
	var skel := CharacterDresser.find_skeleton(player)
	if skel == null:
		return player.global_position + Vector3.UP
	var bone := skel.find_bone("mixamorig_LeftHand")
	return skel.global_transform * skel.get_bone_global_pose(bone).origin


func _journal() -> void:
	var journals := player.get_tree().root.find_children("*", "Journal", true, false)
	if journals.is_empty():
		_check("journal found", false, "")
		return
	var j: Journal = journals[0]
	j.open()
	j.show_graduation(true)
	await t.wait(1.6)
	await t.shot("cap32_journal_graduation")
	_check("the journal's Graduation spread", j._graduation_spread, "")
	j.close()
	await t.wait(0.6)


## A bout for its own sake, then the story stopped in the middle of it.
func _stopped_mid_bout() -> void:
	await _ask_ready([0], "cap33_menu_own_sake")
	await t.wait_until(func() -> bool: return d.has_meta("lesson") and d.get_meta("lesson") is StoryChapterGraduation, 40.0)
	chapter = d.get_meta("lesson")
	await t.wait_until(func() -> bool: return is_instance_valid(chapter.fighter) and chapter.fighter.phase == SparringPartner.Phase.FIGHTING, 60.0)
	var fighter := chapter.fighter
	await t.wait(1.0)
	d.start_free_training()
	await t.wait(1.0)
	_check("stopping the story mid-bout frees Oboro's fighter", not is_instance_valid(fighter), "")
	_check("…and sends Tsumugi home", partner == null or partner.home.distance_to(chapter._partner_home) < 0.1, str(partner.home) if partner else "-")
	_check("…and the player is free", not d.is_locked(), "")


func _tap(action: String) -> void:
	Input.action_press(action)
	for i in 3:
		await player.get_tree().process_frame
	Input.action_release(action)


func _look_at(point: Vector3, pitch_deg: float) -> void:
	var dir := point - player.global_position
	player.camera_rig.set_view(atan2(-dir.x, -dir.z), deg_to_rad(pitch_deg))
