extends RefCounted
## Oboro's En and Hatsu trials, scripted through the real StoryDirector: an
## apprentice (slow awakening, Ten / Zetsu / Ren / Gyo learned, a Conjurer)
## is set at the TRIALS beat, walks up to Oboro and picks each trial from
## his menu. En: eyes closed, the three hidden things found by walking to
## each with En spread. Hatsu: the talk, the builder driven to a sealed
## Conjuration design with a condition and a vow, the test on the dummy and
## Oboro's verdict. Then a rewrite through Oboro, which scars the memory.
##
## TRIALS_ONLY=en or =hatsu runs one of them.

var t
var d: StoryDirector
var player: Player
## Oboro's rewrite, kept while it runs.
var rewrite_lesson: StoryTrialHatsu


func run(t_) -> void:
	t = t_
	player = t.player
	d = player.get_tree().current_scene.get_node(^"Story") as StoryDirector
	_setup()
	var only := OS.get_environment("TRIALS_ONLY").to_lower()
	if only == "" or "en" in only.split(","):
		await _en()
	if only == "" or "hatsu" in only.split(","):
		await _hatsu()
		if Progress.data.is_unlocked(NenProgress.Technique.HATSU):
			await _rewrite()
	d.start_free_training()
	player.nen.apply_design(null)
	await t.wait(0.5)


func _check(label: String, ok: bool, detail: String) -> void:
	t.log_line("%s %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[trials_hatsu_en] check failed: " + label)


## An apprentice who has been through the onboarding, at the trials.
func _setup() -> void:
	Progress.start_apprenticeship()
	var p := Progress.data
	p.awaken(NenProgress.Awakening.SLOW)
	for technique in [NenProgress.Technique.TEN, NenProgress.Technique.ZETSU, NenProgress.Technique.REN, NenProgress.Technique.GYO]:
		p.unlock(technique)
	d.temperament = Temperament.new()
	d._enter_story()
	d._story_type = NenType.Type.CONJURER
	d._type_known = true
	player.nen.set_nen_type(NenType.Type.CONJURER)
	player.nen.reveal_type()
	d.autoplay = 0.3
	d.ui.dialogue.type_speed = 4.0
	d.pace = 0.5
	d._resumed = true
	d._run(StoryDirector.Beat.TRIALS)


## Walks up to Oboro and picks trial `index` from his menu.
func _ask_for(index: int, label: String) -> void:
	# The setup's unlocks scroll past first.
	await t.wait_until(func() -> bool: return not _revealing(), 40.0)
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Ask Oboro"), 20.0)
	await t.wait_until(func() -> bool: return not d.ui.dialogue.showing, 20.0)
	d.scripted_choices = [index]
	player.teleport(d.mentor.global_position + Vector3(0, 0, 1.8), PI)
	_look_at(d.mentor.global_position, -8.0)
	await t.wait(0.8)
	await _tap("interact")
	await t.wait_until(func() -> bool: return not d.ui.dialogue.choices.is_empty(), 10.0)
	await t.wait(0.15)
	await t.shot(label)


# --- En ------------------------------------------------------------------------------------

func _en() -> void:
	await _ask_for(2, "te01_trial_menu")
	await t.wait_until(func() -> bool: return d.has_meta("lesson"), 20.0)
	var lesson: StoryTrialEn = d.get_meta("lesson")
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Stand"), 20.0)
	player.teleport(StoryTrialEn.START, PI)
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing, 20.0)
	await t.wait(0.8)
	await t.shot("te02_en_talk")
	await t.wait_until(func() -> bool: return lesson.eyes != null and lesson.eyes.closed > 0.95, 40.0)
	await t.wait(0.5)
	await t.shot("te03_eyes_closed_hiding")
	await t.wait_until(func() -> bool: return d.ui.gauges.mode == StoryGauges.Mode.ROUNDS, 60.0)
	await t.wait(0.3)
	# Spread En and look around in the dark.
	Input.action_press("en")
	await t.wait(1.6)
	_look_at(lesson.objects[0].global_position, -22.0)
	await t.wait(0.4)
	await t.shot("te04_en_spread_dark")
	# Walk to each, in turn, with En held.
	for i in lesson.objects.size():
		var target := lesson.objects[i].global_position
		# En is let go on the long walks and spread again near the spot (the
		# way Oboro tells you to when it empties you).
		if i > 0:
			Input.action_release("en")
			await _walk_to(target, 2.4, false)
			Input.action_press("en")
			await t.wait(1.2)
		await _walk_to(target, 0.7, i == 0)
		await t.wait_until(func() -> bool: return lesson.found[i], 4.0)
		await t.wait(0.25)
		await t.shot("te%02d_found_%d" % [5 + i, i + 1])
		_check("found thing %d" % (i + 1), lesson.found[i], "at %.1f s" % lesson.search_time)
	Input.action_release("en")
	# Look the overlay up each time: capturing it would leave the lambda
	# holding a freed object once the trial removes it.
	var eyes_id: int = lesson.eyes.get_instance_id() if is_instance_valid(lesson.eyes) else 0
	await t.wait_until(func() -> bool:
		var eyes = instance_from_id(eyes_id)
		return eyes == null or eyes.closed < 0.05, 20.0)
	await t.wait(0.6)
	await t.shot("te08_eyes_open")
	await t.wait_until(func() -> bool: return Progress.data.is_unlocked(NenProgress.Technique.EN), 20.0)
	await t.wait(1.2)
	await t.shot("te09_en_unlocked")
	_check("En learned", Progress.data.is_unlocked(NenProgress.Technique.EN), "")
	await t.wait_until(func() -> bool: return not d.has_meta("lesson"), 40.0)
	var left := 0
	for o in lesson.objects:
		if is_instance_valid(o) and not o.is_queued_for_deletion():
			left += 1
	_check("hidden things cleared", left == 0, "%d left" % left)


## Steers the player to `target` with the move keys (camera behind them).
func _walk_to(target: Vector3, within: float, shoot: bool) -> void:
	var started := Time.get_ticks_msec()
	var shot_taken := not shoot
	while StoryDirector._flat_distance(player.global_position, target) > within and Time.get_ticks_msec() - started < 20000:
		var to := target - player.global_position
		to.y = 0.0
		player.camera_rig.set_view(atan2(-to.x, -to.z), deg_to_rad(-20))
		Input.action_press("move_forward", 0.6)
		await player.get_tree().process_frame
		if not shot_taken and to.length() < 2.0:
			shot_taken = true
			await t.shot("te04b_felt_approaching")
	Input.action_release("move_forward")


# --- Hatsu ------------------------------------------------------------------------------

func _hatsu() -> void:
	await _ask_for(6, "th01_trial_menu_hatsu")
	await t.wait_until(func() -> bool: return d.has_meta("lesson") and d.get_meta("lesson") is StoryTrialHatsu, 20.0)
	var lesson := d.get_meta("lesson", null) as StoryTrialHatsu
	_check("Hatsu trial started", lesson != null, "")
	if lesson == null:
		return
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Sit"), 20.0)
	player.teleport(StoryTrialHatsu.PLAYER_SEAT, PI)
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing, 20.0)
	await t.wait(2.0)
	await t.shot("th02_seated_talk")
	d.scripted_choices = [2]
	await t.wait_until(func() -> bool: return not d.ui.dialogue.choices.is_empty(), 60.0)
	await t.wait(0.2)
	await t.shot("th03_questions")
	await t.wait_until(func() -> bool: return lesson.builder != null and lesson.builder.is_open(), 60.0)
	var builder := lesson.builder
	await t.wait(0.9)
	await t.shot("th04_builder_story")
	# Story rules: no walking away before it is sealed.
	await _event("ui_cancel")
	await t.wait(0.2)
	_check("story builder can't be closed unsealed", builder.is_open(), "")
	await t.shot("th05_cannot_leave")
	_check("no trying before sealing in story", not builder.try_refusal().is_empty(), builder.try_refusal())
	# Conjuration (own type): from a blank sheet, a Rising Pillar that strikes,
	# a precondition and a vow, a name.
	builder._choose_card(0)
	await t.wait(0.3)
	_check("blank sheet opens on the carrier", builder._step == HatsuBuilder.Step.MOVES and builder._zone == HatsuBuilder.Zone.PICK
		and builder._slot_kind() == &"carrier", "step %d zone %d" % [builder._step, builder._zone])
	_pick_option(builder, &"pillar")
	await t.wait(0.3)
	_check("straight on to what it does", builder._zone == HatsuBuilder.Zone.PICK and builder._slot_kind() == &"effect", "")
	_pick_option(builder, &"impact")
	await t.wait(0.3)
	builder._set_tunable(0, 0.75)
	await t.shot("th05b_story_move")
	builder._go(HatsuBuilder.Step.BINDS)
	await t.wait(0.3)
	var catalog := HatsuConditions.catalog()
	for i in catalog.size():
		if catalog[i].id == &"stillness":
			builder._set_level(i, 0)
		elif catalog[i].id == &"vow_no_gyo":
			builder._set_level(i, 1)
	builder._bind_cursor = catalog.size()
	builder._activate()
	await t.wait(0.3)
	builder._name_edit.text = "Patient Column"
	builder._on_name_changed("Patient Column")
	builder._go(HatsuBuilder.Step.SEAL)
	await t.wait(0.5)
	await t.shot("th06_story_seal")
	builder._begin_seal()
	await t.wait_until(func() -> bool: return not builder.is_open(), 20.0)
	_check("design sealed in story", player.nen.design != null and player.nen.design.ability_name == "Patient Column",
		str(player.nen.design.to_dict() if player.nen.design else {}))
	await t.wait_until(func() -> bool: return Progress.data.is_unlocked(NenProgress.Technique.HATSU), 5.0)
	_check("Hatsu learned", Progress.data.is_unlocked(NenProgress.Technique.HATSU), "")
	await t.wait(1.5)
	await t.shot("th07_hatsu_unlocked")
	# The dummy.
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Use"), 30.0)
	player.teleport(StoryTrialHatsu.TEST_SPOT, 0.0)
	var to_dummy := StoryTrialHatsu.DUMMY - player.global_position
	player.camera_rig.set_view(atan2(-to_dummy.x, -to_dummy.z) + 0.5, deg_to_rad(-12))
	await t.wait(1.2)
	await t.shot("th08_at_the_dummy")
	# Rooted: stand still, then use it.
	player.camera_rig.set_view(atan2(-to_dummy.x, -to_dummy.z), deg_to_rad(-12))
	await t.wait(0.6)
	Input.action_press("hatsu")
	await t.wait(0.5)
	Input.action_release("hatsu")
	await t.wait(0.4)
	await t.shot("th09_used_on_dummy")
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing, 30.0)
	_check("used on the dummy", lesson.used, "")
	await t.wait(0.8)
	await t.shot("th10_oboro_reacts")
	await t.wait_until(func() -> bool: return not d.has_meta("lesson"), 90.0)
	await t.wait(0.5)


# --- Rewrite, through Oboro -------------------------------------------------------------

func _rewrite() -> void:
	var before := player.nen.design
	var used_before := before.capacity_used(player.nen.nen_type) if before else 0.0
	# The director's menu doesn't route a learned Hatsu here yet (requested):
	# Oboro's rewrite is started the way that hook would start it.
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Ask Oboro") and not d.ui.dialogue.showing, 20.0)
	player.teleport(d.mentor.global_position + Vector3(0, 0, 1.8), PI)
	_look_at(d.mentor.global_position, -8.0)
	d.scripted_choices = [0]
	rewrite_lesson = StoryTrialHatsu.new()
	rewrite_lesson.rewrite(d)
	t.log_line("rewrite started: dialogue showing %s" % d.ui.dialogue.showing)
	await t.wait_until(func() -> bool: return d.ui.dialogue.choices.size() == 2, 30.0)
	await t.wait(0.2)
	await t.shot("tr02_forget_it")
	var builder := HatsuBuilder.summon(player.get_tree())
	await t.wait_until(func() -> bool: return builder.is_open(), 20.0)
	await t.wait(1.0)
	await t.shot("tr03_rewrite_scar_pending")
	_check("rewrite mode", builder.mode == HatsuBuilder.Mode.REWRITE and builder._pending_scar > 0.0, "scar %.1f" % builder._pending_scar)
	_check("rewrite opens on the moves", builder._step == HatsuBuilder.Step.MOVES and builder.draft().is_composed(), "")
	HatsuDraft.set_carrier(builder.draft().moves[0], &"slab")
	builder.draft().sync_category()
	builder._name_edit.text = "Second Wall"
	builder._on_name_changed("Second Wall")
	builder._go(HatsuBuilder.Step.SEAL)
	await t.wait(0.4)
	await t.shot("tr04_rewrite_seal")
	builder._begin_seal()
	await t.wait_until(func() -> bool: return not builder.is_open(), 20.0)
	var scar := HatsuBuilder.scar_of(Progress.data)
	_check("rewritten, and the memory scarred", player.nen.design != null and player.nen.design.ability_name == "Second Wall"
		and absf(scar - used_before * HatsuBuilder.FORGET_SHARE) < 0.01, "scar %.1f" % scar)
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing, 10.0)
	await t.wait(0.5)
	await t.shot("tr05_after_rewrite")
	await t.wait(2.0)


# --- Helpers ----------------------------------------------------------------------------

## Chooses option `id` in the builder's open picker, as a click would.
func _pick_option(builder: HatsuBuilder, id: StringName) -> void:
	var options := builder._options()
	for i in options.size():
		if options[i].id == id:
			builder._zone = HatsuBuilder.Zone.PICK
			builder._pick = i
			builder._choose_option()
			return
	_check("option %s offered" % id, false, "")

func _revealing() -> bool:
	for node in player.get_tree().root.find_children("*", "ProgressUnlockReveal", true, false):
		if node.has_method("is_playing") and node.is_playing():
			return true
	return false


func _tap(action: String) -> void:
	Input.action_press(action)
	for i in 3:
		await player.get_tree().process_frame
	Input.action_release(action)


func _event(action: String) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await player.get_tree().process_frame


func _look_at(point: Vector3, pitch_deg: float) -> void:
	var dir := point - player.global_position
	player.camera_rig.set_view(atan2(-dir.x, -dir.z), deg_to_rad(pitch_deg))
