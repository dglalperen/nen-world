extends RefCounted
## Oboro's Ken, In and Shu trials, scripted through the real StoryDirector:
## an apprentice (slow awakening, Ten / Zetsu / Ren / Gyo learned) is set at
## the TRIALS beat, walks up to Oboro and picks each trial from his menu.
## Ken: the dummy swings while Ken is raised (and raised again whenever it
## gives out) until five blows land inside it. In: In drawn in while Oboro's
## back is turned, his Gyo glances, then the full-Gyo demonstration. Shu: a
## bare stave snaps on the boards, a coated one goes through all three.
##
## TRIALS_ONLY=ken, =in or =shu runs one of them.

var t
var d: StoryDirector
var player: Player


func run(t_) -> void:
	t = t_
	player = t.player
	d = player.get_tree().current_scene.get_node(^"Story") as StoryDirector
	_setup()
	var only := OS.get_environment("TRIALS_ONLY").to_lower()
	if only == "" or "ken" in only.split(","):
		await _ken()
	if only == "" or "in" in only.split(","):
		await _in()
	if only == "" or "shu" in only.split(","):
		await _shu()
	d.start_free_training()
	await t.wait(0.5)


func _check(label: String, ok: bool, detail: String) -> void:
	t.log_line("%s %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[trials_ken_in_shu] check failed: " + label)


## An apprentice who has been through the onboarding, at the trials.
func _setup() -> void:
	Progress.start_apprenticeship()
	var p := Progress.data
	p.awaken(NenProgress.Awakening.SLOW)
	for technique in [NenProgress.Technique.TEN, NenProgress.Technique.ZETSU, NenProgress.Technique.REN, NenProgress.Technique.GYO]:
		p.unlock(technique)
	d.temperament = Temperament.new()
	d._enter_story()
	d.autoplay = 0.3
	d.ui.dialogue.type_speed = 4.0
	d.pace = 0.5
	d._resumed = true
	d._run(StoryDirector.Beat.TRIALS)


## Walks up to Oboro and picks trial `index` from his menu.
func _ask_for(index: int, label: String) -> void:
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Ask Oboro"), 30.0)
	await t.wait_until(func() -> bool: return not d.ui.dialogue.showing, 20.0)
	d.scripted_choices = [index]
	player.teleport(d.mentor.global_position + Vector3(0, 0, 1.8), PI)
	_look_at(d.mentor.global_position, -8.0)
	await t.wait(0.8)
	await _tap("interact")
	await t.wait_until(func() -> bool: return not d.ui.dialogue.choices.is_empty(), 10.0)
	await t.wait(0.15)
	await t.shot(label)


# --- Ken -------------------------------------------------------------------------------------

func _ken() -> void:
	t.log_line("apprentice Ken endurance %.1f s" % player.nen.aura.stats.ken_endurance)
	await _ask_for(0, "tk01_trial_menu")
	await t.wait_until(func() -> bool: return d.has_meta("lesson") and d.get_meta("lesson") is StoryTrialKen, 20.0)
	var lesson: StoryTrialKen = d.get_meta("lesson")
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Stand"), 30.0)
	var dummy := lesson.dummy
	var spot := dummy.global_position + StoryTrialKen._forward(dummy) * StoryTrialKen.STAND_OFF
	player.teleport(Vector3(spot.x, 0.0, spot.z), atan2(dummy.global_position.x - spot.x, dummy.global_position.z - spot.z))
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing, 20.0)
	await t.wait(0.6)
	await t.shot("tk02_ken_talk")
	await t.wait_until(func() -> bool: return d.ui.gauges.mode == StoryGauges.Mode.ROUNDS, 90.0)
	await t.wait(0.4)
	var nen := player.nen
	var shots := 0
	var started := Time.get_ticks_msec()
	var broke := false
	var bare_shot := false
	while not Progress.data.is_unlocked(NenProgress.Technique.KEN) and Time.get_ticks_msec() - started < 150000:
		if d.has_meta("lesson") and d.ui.gauges.mode == StoryGauges.Mode.ROUNDS:
			if not nen.ken_active and nen.aura.ken_fatigue < AuraState.KEN_RESTART - 0.05:
				await _tap("ken")
			if nen.ken_active and shots == 0 and nen.aura.ken_fatigue > 0.2:
				shots += 1
				await t.shot("tk03_ken_held")
			if nen.ken_active and shots == 1 and nen.aura.ken_fatigue > 0.7:
				shots += 1
				await t.shot("tk04_ken_tiring")
			if not nen.ken_active and nen.aura.ken_fatigue > 0.9 and not broke:
				broke = true
				await t.shot("tk05_ken_gave_out")
			if not bare_shot and lesson.bare_blows > 0:
				bare_shot = true
				await t.shot("tk06_bare_blow")
		await player.get_tree().process_frame
	await t.wait(0.6)
	await t.shot("tk07_ken_learned")
	_check("Ken learned", Progress.data.is_unlocked(NenProgress.Technique.KEN),
		"%d blows in Ken, %d bare, longest %.1f s" % [lesson.held_blows, lesson.bare_blows, lesson.longest])
	_check("five blows taken inside Ken", lesson.held_blows >= StoryTrialKen.NEEDED, "%d" % lesson.held_blows)
	await t.wait_until(func() -> bool: return not d.has_meta("lesson"), 60.0)
	_check("the dummy stops sparring", not lesson.dummy.get(&"sparring"), "")
	_check("the dummy's pace is restored", lesson.dummy.get(&"spar_interval") != StoryTrialKen.SPAR_INTERVAL, "")


# --- In ----------------------------------------------------------------------------------------

func _in() -> void:
	await _ask_for(3, "ti01_trial_menu")
	await t.wait_until(func() -> bool: return d.has_meta("lesson") and d.get_meta("lesson") is StoryTrialIn, 20.0)
	var lesson: StoryTrialIn = d.get_meta("lesson")
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Meet"), 30.0)
	player.teleport(StoryDirector.GYO_PLAYER, PI)
	await t.wait_until(func() -> bool: return d.ui.gauges.mode == StoryGauges.Mode.ROUNDS, 90.0)
	await t.wait(0.3)
	await t.shot("ti02_back_turned")
	await _tap("in")
	await t.wait_until(func() -> bool: return lesson.eyes != null and lesson.eyes.shown > 0.2, 20.0)
	await t.wait(0.3)
	await t.shot("ti03_glance")
	t.log_line("In strength %.2f, seen by the glance %.2f" % [player.nen.in_strength, player.nen.visibility_to(StoryTrialIn.GLANCE_GYO[0])])
	await t.wait_until(func() -> bool: return d.ui.gauges.mode == StoryGauges.Mode.NONE, 60.0)
	await t.wait_until(func() -> bool: return lesson.eyes.target > 0.9, 30.0)
	await t.wait(0.8)
	await t.shot("ti04_full_gyo")
	await t.wait_until(func() -> bool: return Progress.data.is_unlocked(NenProgress.Technique.IN), 60.0)
	await t.wait(1.0)
	await t.shot("ti05_in_learned")
	_check("In learned", Progress.data.is_unlocked(NenProgress.Technique.IN), "rounds %s" % [lesson.results])
	_check("two of three hidden", lesson.results.count(true) >= StoryTrialIn.NEEDED, "%s" % [lesson.results])
	await t.wait_until(func() -> bool: return not d.has_meta("lesson"), 60.0)
	_check("In let go after the trial", not player.nen.in_active, "")


# --- Shu ---------------------------------------------------------------------------------------

func _shu() -> void:
	await _ask_for(1, "ts01_trial_menu")
	await t.wait_until(func() -> bool: return d.has_meta("lesson") and d.get_meta("lesson") is StoryTrialShu, 20.0)
	var lesson: StoryTrialShu = d.get_meta("lesson")
	var hands := player.combat.hands
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Go to"), 30.0)
	player.teleport(StoryTrialShu.PLAYER_SPOT, PI)
	await t.wait_until(func() -> bool: return hands.holding, 60.0)
	await t.wait(0.4)
	await t.shot("ts02_stave_given")
	# Bare: strike the boards, the stave snaps.
	await t.wait_until(func() -> bool: return not d.is_locked() and not d.ui.dialogue.showing, 60.0)
	await _strike(lesson)
	await t.wait_until(func() -> bool: return lesson.snapped > 0, 4.0)
	await t.wait(0.2)
	await t.shot("ts03_bare_snapped")
	_check("a bare stave snaps", lesson.snapped > 0, "boards left %d" % lesson.stand.remaining)
	# Coated.
	await t.wait_until(func() -> bool: return d.ui.gauges.mode == StoryGauges.Mode.ROUNDS and hands.holding and not d.is_locked(), 90.0)
	await t.wait(0.3)
	await _tap("shu")
	await t.wait(0.4)
	await t.shot("ts04_coat_spreading")
	await t.wait_until(func() -> bool: return hands.coat > 0.99, 10.0)
	await t.wait(0.2)
	await t.shot("ts05_coated")
	await _strike(lesson)
	await t.wait(0.25)
	await t.shot("ts06_through")
	await t.wait_until(func() -> bool: return Progress.data.is_unlocked(NenProgress.Technique.SHU), 30.0)
	_check("Shu learned", Progress.data.is_unlocked(NenProgress.Technique.SHU), "snapped %d" % lesson.snapped)
	_check("through all boards with the stave whole", lesson.cleared and hands.holding, "")
	await t.wait(1.0)
	await t.shot("ts07_shu_learned")
	await t.wait_until(func() -> bool: return not d.has_meta("lesson"), 60.0)
	_check("the trial stand is cleared", not is_instance_valid(lesson.stand) or lesson.stand.is_queued_for_deletion(), "")
	_check("Shu let go after the trial", not player.nen.shu_on, "")


## Steps up to the stand and swings once.
func _strike(lesson: StoryTrialShu) -> void:
	var stand := lesson.stand
	var at := stand.global_transform * Vector3(0, 0, 1.4)
	player.teleport(Vector3(at.x, stand.global_position.y, at.z), atan2(stand.global_position.x - at.x, stand.global_position.z - at.z))
	_look_at(stand.global_position, -12.0)
	await t.wait(0.5)
	await _tap("attack")
	await t.wait_until(func() -> bool: return player.combat.seq.current == null or player.combat.seq.time > 0.24, 2.0)
	var stats := player.nen.aura.stats
	t.log_line("strike: coat %.2f, shu_density %.2f, stand force %.2f, boards left %d, staves snapped %d" % [
		player.combat.hands.coat, stats.shu_density, stand.last_force, stand.remaining, lesson.snapped])


# --- Helpers ----------------------------------------------------------------------------

func _tap(action: String) -> void:
	Input.action_press(action)
	for i in 3:
		await player.get_tree().process_frame
	Input.action_release(action)


func _look_at(point: Vector3, pitch_deg: float) -> void:
	var dir := point - player.global_position
	player.camera_rig.set_view(atan2(-dir.x, -dir.z), deg_to_rad(pitch_deg))
