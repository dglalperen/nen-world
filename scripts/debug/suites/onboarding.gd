extends RefCounted
## The onboarding, scripted end to end through the real StoryDirector: a new
## apprenticeship from the gate, the meeting and the mentor's unseen Ren, the
## FORCED awakening in full (first left to run dry and collapse, then Ten
## found with the mentor's help), Zetsu with the sparrows, Ren against the
## mentor, water divination with the type the play leaned to, the Gyo trial
## and the trials menu. A second, accelerated run takes the SLOW path.
##
## STORY_ONLY=<parts> (comma list) limits it: temperament (pure logic),
## start (the title screen), mentor (look and gestures), forced, slow.

var t
var d: StoryDirector
var player: Player


func run(t_) -> void:
	t = t_
	player = t.player
	d = player.get_tree().current_scene.get_node(^"Story") as StoryDirector
	var only := OS.get_environment("STORY_ONLY").to_lower()
	if only == "" or "temperament" in only:
		_temperament_checks()
	if only == "" or "start" in only:
		await _start_screen()
	if only == "" or "mentor" in only:
		await _mentor_preview()
	if only == "" or "forced" in only:
		await _forced_run()
	if only == "" or "slow" in only:
		await _slow_run()
	d.start_free_training()
	await t.wait(0.5)


# --- Temperament (pure logic) ------------------------------------------------------

func _temperament_checks() -> void:
	var rusher := Temperament.new()
	for i in 600:
		rusher.sample_movement(0.1, 7.0, true, false)
	rusher.journey(20.0, 19.0, 3.0)
	rusher.pushing(0.9, 0.2, 0)
	rusher.settle_movement()
	_check("rusher leans Enhancer", rusher.result() == NenType.Type.ENHANCER, rusher.describe())
	var careful := Temperament.new()
	for i in 400:
		careful.sample_movement(0.1, 1.6, false, true)
	for i in 10:
		careful.dialogue(false, 3.5)
	careful.balancing(1, 30.0)
	careful.breathing(0.7, 0.2)
	careful.settle_movement()
	_check("careful leans Conjurer", careful.result() == NenType.Type.CONJURER, careful.describe())
	var odd := Temperament.new()
	odd.odd("watched the clouds")
	odd.odd("spun in circles")
	_check("two oddities are not a Specialist", odd.result() != NenType.Type.SPECIALIST, odd.describe())
	odd.odd("climbed up high")
	odd.odd("swung at the teacher")
	_check("four oddities can be", odd.result() == NenType.Type.SPECIALIST, odd.describe())


func _check(label: String, ok: bool, detail: String) -> void:
	t.log_line("%s %s  (%s)" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[onboarding] check failed: " + label)


# --- The title screen ------------------------------------------------------------------

func _start_screen() -> void:
	var screen := StartScreen.new()
	screen.director = d
	d.add_child(screen)
	await t.wait(2.5)
	await t.shot("t01_start_screen")
	screen._choose("free")
	await t.wait(1.2)
	await t.shot("t02_free_training")
	t.log_line("start screen: free training -> sandbox=%s hud=%s" % [Progress.data.sandbox, d._hud.visible if d._hud else false])


# --- The forced path, in full ---------------------------------------------------------

func _start(choices: Array[int], pace: float) -> void:
	d.autoplay = 0.35
	d.ui.dialogue.type_speed = 4.0
	d.scripted_choices = choices
	d.pace = pace
	d.begin_apprenticeship()


func _forced_run() -> void:
	# Why: "to understand how it works"; path: the fast way.
	_start([1, 1], 1.0)
	await t.wait(0.4)
	await t.shot("o01_arrival_fade")
	await t.wait(2.2)
	await t.shot("o02_arrival_title")
	player.camera_rig.set_view(0.0, deg_to_rad(-10))
	Input.action_press("move_forward")
	await t.wait(2.2)
	await t.shot("o03_walking_prompt")
	await t.wait_until(func() -> bool: return player.global_position.z < 27.5, 8.0)
	Input.action_release("move_forward")
	await t.wait(0.6)
	await t.shot("o04_objective_marker")
	# Round the wall towards the mentor.
	player.teleport(Vector3(8.0, 0, 27.0), PI * 0.75)
	_look_at(d.mentor.global_position, -6.0)
	await t.wait(1.0)
	await t.shot("o05_mentor_kata")
	player.teleport(StoryDirector.MEADOW_PLAYER + Vector3(0.3, 0, 0.6), PI)
	await t.wait_until(func() -> bool: return d.beat == StoryDirector.Beat.MEET, 5.0)
	await t.wait(1.3)
	await t.shot("o06_meet_bow")
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing and not d.ui.dialogue.typing, 10.0)
	await t.shot("o07_dialogue")
	await t.wait_until(func() -> bool: return not d.ui.dialogue.choices.is_empty(), 30.0)
	await t.wait(0.15)
	await t.shot("o08_question_choices")
	# The unseen Ren.
	await t.wait_until(func() -> bool: return d.mentor.ren > 0.5, 60.0)
	await t.wait(0.3)
	await t.shot("o09_ren_gathering")
	await t.wait_until(func() -> bool: return d.mentor.ren >= 1.0, 5.0)
	await t.wait(0.08)
	await t.shot("o10_ren_burst_felt")
	await t.wait(0.4)
	await t.shot("o11_pushed_back")
	await t.wait(1.2)
	await t.shot("o12_pressure_held")
	await t.wait_until(func() -> bool: return d.ui.dialogue.choices.size() == 2, 60.0)
	await t.wait(0.15)
	await t.shot("o13_awakening_choice")
	# Forced: the palm.
	await t.wait_until(func() -> bool: return d.mentor.current_gesture() == "palm", 30.0)
	await t.wait(1.0)
	await t.shot("o14_mentor_behind")
	await t.wait_until(func() -> bool: return Progress.data.awakened, 30.0)
	await t.wait(0.05)
	await t.shot("o15_forced_impact")
	await t.wait(0.7)
	await t.shot("o16_leaking")
	var lesson: StoryLessonAwakening = await _lesson()
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing, 10.0)
	await t.wait(1.0)
	await t.shot("o16b_leaking_talk")
	await t.wait_until(func() -> bool: return lesson.balancing, 40.0)
	await t.wait(1.5)
	await t.shot("o17_balance_forced")
	# First try: do nothing and run dry.
	await t.wait(36.0)
	await t.shot("o18_balance_running_dry")
	await t.wait_until(func() -> bool: return not lesson.balancing, 40.0)
	await t.wait(1.0)
	await t.shot("o19_collapsed")
	await t.wait(2.2)
	await t.shot("o20_blackout")
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing and d.ui.fade < 0.2, 20.0)
	await t.shot("o20b_woken")
	await t.wait_until(func() -> bool: return lesson.balancing, 40.0)
	await t.wait(0.6)
	await t.shot("o21_assisted_retry")
	await _balance(lesson, "o21b_balancing")
	await t.wait(0.3)
	await t.shot("o22_ten_found")
	await t.wait(1.6)
	await t.shot("o23_ten_unlock")
	# SEE: the mentor's Ren, visible this time.
	await t.wait_until(func() -> bool: return d.beat == StoryDirector.Beat.SEE, 60.0)
	await t.wait_until(func() -> bool: return d.mentor.ren >= 1.0, 60.0)
	await t.wait(0.12)
	await t.shot("o24_ren_seen_burst")
	await t.wait(1.0)
	await t.shot("o25_ren_seen_full")
	await _zetsu()
	await _ren()
	await _divination()
	await _gyo()
	await t.wait_until(func() -> bool: return d.beat == StoryDirector.Beat.TRIALS, 30.0)
	await t.wait_until(func() -> bool: return not d.ui.dialogue.showing, 20.0)
	await t.wait(1.0)
	await t.shot("o60_trials_free")
	# "Nothing for now" (the last entry): the trials have suites of their own.
	d.scripted_choices = [7]
	player.teleport(d.mentor.global_position + Vector3(0, 0, 1.8), PI)
	_look_at(d.mentor.global_position, -8.0)
	await t.wait(0.8)
	await t.shot("o61_talk_prompt")
	await _tap("interact")
	await t.wait_until(func() -> bool: return not d.ui.dialogue.choices.is_empty(), 10.0)
	await t.wait(0.2)
	await t.shot("o62_trial_menu")
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing and d.ui.dialogue.choices.is_empty(), 10.0)
	await t.wait(0.6)
	await t.shot("o63_trial_declined")
	await t.wait(2.0)
	t.log_line("forced run done: type=%s unlocked=%s" % [NenType.USER_NAMES[player.nen.nen_type], Progress.data.unlocked])


func _lesson() -> Object:
	await t.wait_until(func() -> bool: return d.has_meta("lesson"), 60.0)
	return d.get_meta("lesson")


## Plays the Ten balance: nudge against the bead's offset until calm is full.
func _balance(lesson: StoryLessonAwakening, shot_label: String) -> void:
	var shot_taken := false
	var started := Time.get_ticks_msec()
	var last := lesson.dot
	while lesson.balancing:
		var dt := maxf(player.get_process_delta_time(), 0.001)
		var vel := (lesson.dot - last) / dt
		last = lesson.dot
		var push := -lesson.dot * 1.6 - vel * 0.6
		_press_axis("move_left", "move_right", push.x)
		_press_axis("move_forward", "move_back", push.y)
		await player.get_tree().process_frame
		if not shot_taken and Time.get_ticks_msec() - started > 4000:
			shot_taken = true
			await t.shot(shot_label)
		if Time.get_ticks_msec() - started > 90000:
			push_error("[onboarding] Ten balance never settled")
			break
	for action: String in ["move_left", "move_right", "move_forward", "move_back"]:
		Input.action_release(action)
	t.log_line("ten balance took %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))


## Presses an action across a few rendered frames (two physics ticks can fall
## inside one frame when the frame rate dips, and the story polls per frame).
func _tap(action: String) -> void:
	Input.action_press(action)
	for i in 3:
		await player.get_tree().process_frame
	Input.action_release(action)


func _press_axis(negative: String, positive: String, value: float) -> void:
	var v := clampf(value, -1.0, 1.0)
	if v > 0.05:
		Input.action_press(positive, v)
		Input.action_release(negative)
	elif v < -0.05:
		Input.action_press(negative, -v)
		Input.action_release(positive)
	else:
		Input.action_release(negative)
		Input.action_release(positive)


func _zetsu() -> void:
	await t.wait_until(func() -> bool: return d.has_meta("birds"), 90.0)
	var birds: StoryBirds = d.get_meta("birds")
	await t.wait(1.0)
	await t.shot("o29_mentor_points_birds")
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Creep"), 30.0)
	# Barge in with aura first: the flock goes up.
	var flock := birds.global_position
	player.teleport(flock + Vector3(-3.6, 0, 4.6), 0.0)
	_look_at(flock, -16.0)
	await t.wait(0.8)
	await t.shot("o30_sparrows")
	Input.action_press("move_forward")
	await t.wait_until(func() -> bool: return birds.startle_count > 0, 5.0)
	Input.action_release("move_forward")
	await t.wait(0.35)
	await t.shot("o31_sparrows_flee")
	await t.wait_until(func() -> bool: return birds.landed_count() >= 6, 25.0)
	await t.wait(1.0)
	# Now in Zetsu, walking slowly.
	await _tap("zetsu")
	await t.wait(1.5)
	player.teleport(flock + Vector3(-2.0, 0, 2.4), 0.0)
	_look_at(flock, -20.0)
	await t.wait(0.5)
	await t.shot("o32_zetsu")
	var startled := birds.startle_count
	var shot_taken := false
	var started := Time.get_ticks_msec()
	Input.action_press("walk")
	while d.has_meta("birds") and birds.close_time < StoryLessonZetsu.REACH_TIME and Time.get_ticks_msec() - started < 60000:
		var nearest := _nearest_bird(birds)
		var to := nearest - player.global_position
		to.y = 0.0
		if to.length() > 1.3:
			_look_at(nearest, -14.0)
			Input.action_press("move_forward", 0.45)
		else:
			Input.action_release("move_forward")
		await player.get_tree().process_frame
		if not shot_taken and birds.close_time > 0.6:
			shot_taken = true
			await t.shot("o33_within_reach")
	Input.action_release("move_forward")
	Input.action_release("walk")
	t.log_line("zetsu: startled in zetsu %d times" % (birds.startle_count - startled))
	await t.wait(1.2)
	await t.shot("o34_zetsu_learned")
	await t.wait_until(func() -> bool: return not d.has_meta("birds") or birds.landed_count() == 0, 30.0)
	await t.wait(0.3)
	await t.shot("o35_mentor_scares_flock")


func _nearest_bird(birds: StoryBirds) -> Vector3:
	var best := birds.global_position
	var best_d := INF
	for bird: Dictionary in birds._birds:
		if bird.state in ["peck", "hop", "alert"]:
			var at: Vector3 = (bird.root as Node3D).global_position
			var dist := at.distance_to(player.global_position)
			if dist < best_d:
				best_d = dist
				best = at
	return best


func _ren() -> void:
	await t.wait_until(func() -> bool: return d.beat == StoryDirector.Beat.REN, 60.0)
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Stand"), 30.0)
	await t.wait(0.4)
	await t.shot("o39_ren_mark")
	var spot := StoryDirector.MEADOW_MENTOR + Vector3(0, 0, StoryLessonRen.DISTANCE)
	player.teleport(spot, PI)
	var lesson: StoryLessonRen = await _lesson()
	await t.wait_until(func() -> bool: return d.ui.gauges.mode == StoryGauges.Mode.CLASH, 30.0)
	var stage := 0
	var started := Time.get_ticks_msec()
	while d.ui.gauges.mode == StoryGauges.Mode.CLASH and Time.get_ticks_msec() - started < 90000:
		# Meet the surges in full; between them push at about half.
		Input.action_press("ren", 1.0 if lesson.surging or d.ui.gauges.surge else 0.55)
		await player.get_tree().process_frame
		var elapsed := Time.get_ticks_msec() - started
		if stage == 0 and elapsed > 2500:
			stage += 1
			await t.shot("o40_ren_clash")
		elif stage == 1 and lesson.surging:
			stage += 1
			await t.wait(0.4)
			await t.shot("o41_ren_surge")
		elif stage == 2 and lesson.front > 0.6:
			stage += 1
			await t.shot("o42_ren_winning")
	Input.action_release("ren")
	t.log_line("ren clash took %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	await t.wait(1.5)
	await t.shot("o43_ren_learned")


func _divination() -> void:
	await t.wait_until(func() -> bool: return d.beat == StoryDirector.Beat.DIVINATION, 60.0)
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Follow"), 30.0)
	await t.wait(1.5)
	await t.shot("o50_follow_to_glass")
	var station := d.station
	await t.wait_until(func() -> bool: return not d.mentor.is_walking(), 40.0)
	var away := station.away_direction()
	var start := station.stand_point() - away * 0.45
	start.y = 0.0
	var facing := atan2(away.x, away.z)
	player.teleport(start, facing)
	player.camera_rig.set_view(facing + PI + deg_to_rad(25.0), deg_to_rad(-14))
	await t.wait_until(func() -> bool: return not station.story_locked, 40.0)
	player.nen.aura.reserve = player.nen.aura.stats.reserve_max
	await t.wait(0.8)
	await t.shot("o51_at_the_glass")
	Input.action_press("ren")
	await t.wait_until(func() -> bool: return station.phase == DivinationStation.Phase.SIGN, 10.0)
	await t.wait(2.0)
	await t.shot("o52_sign")
	await t.wait_until(func() -> bool: return player.nen.type_known, 15.0)
	Input.action_release("ren")
	await t.wait(1.2)
	await t.shot("o53_type_brushed")
	await t.wait_until(func() -> bool: return d.ui.dialogue.showing and station.phase == DivinationStation.Phase.IDLE, 20.0)
	await t.wait(0.6)
	await t.shot("o54_mentor_reads_type")
	t.log_line("divination: type=%s | %s" % [NenType.USER_NAMES[player.nen.nen_type], d.temperament.describe()])


func _gyo() -> void:
	await t.wait_until(func() -> bool: return d.beat == StoryDirector.Beat.GYO, 60.0)
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Meet"), 30.0)
	await t.wait(1.5)
	player.teleport(StoryDirector.GYO_PLAYER, PI)
	var lesson: StoryTrialGyo = await _lesson()
	var rounds := 0
	while d.beat == StoryDirector.Beat.GYO and rounds < 6:
		await t.wait_until(func() -> bool: return lesson.showing != "" or d.beat != StoryDirector.Beat.GYO, 60.0)
		if lesson.showing == "":
			break
		var value := lesson.showing
		var options: Array = lesson._options(int(value))
		d.scripted_choices = [options.find(value)]
		if rounds == 0:
			await t.wait(0.5)
			await t.shot("o55_gyo_nothing_there")
		if not player.nen.flow.gyo:
			await _tap("gyo")
		await t.wait(1.6)
		if rounds == 0:
			await t.shot("o56_gyo_number_revealed")
		await t.wait_until(func() -> bool: return lesson.showing == "", 10.0)
		await t.wait_until(func() -> bool: return not d.ui.dialogue.choices.is_empty(), 10.0)
		if rounds == 0:
			await t.wait(0.15)
			await t.shot("o57_gyo_answer")
		rounds += 1
	await t.wait(1.0)
	await t.shot("o58_gyo_learned")


# --- The slow path, accelerated ---------------------------------------------------------

func _slow_run() -> void:
	# Why: "to make something of my own"; path: the slow way.
	_start([2, 0], 0.35)
	await t.wait_until(func() -> bool: return d.ui.objective.begins_with("Walk"), 10.0)
	player.teleport(StoryDirector.MEADOW_PLAYER + Vector3(0.3, 0, 0.6), PI)
	Input.action_press("move_forward")
	await t.wait(0.2)
	Input.action_release("move_forward")
	await t.wait_until(func() -> bool: return d.beat == StoryDirector.Beat.AWAKEN, 120.0)
	var lesson: StoryLessonAwakening = await _lesson()
	await t.wait_until(func() -> bool: return d.ui.gauges.mode == StoryGauges.Mode.BREATH, 40.0)
	await t.wait(0.4)
	await t.shot("s01_kneeling_breath")
	var shot_taken := false
	while not Progress.data.awakened:
		if d.ui.gauges.mode == StoryGauges.Mode.BREATH:
			if lesson.inhale:
				Input.action_press("interact")
			else:
				Input.action_release("interact")
			if not shot_taken and lesson.inhale and lesson.guide > 0.85:
				shot_taken = true
				await t.shot("s02_breath_full")
		else:
			Input.action_release("interact")
		await player.get_tree().process_frame
	Input.action_release("interact")
	await t.wait(0.5)
	await t.shot("s03_nodes_open_gently")
	await t.wait_until(func() -> bool: return lesson.balancing, 40.0)
	await t.wait(0.8)
	await t.shot("s04_ten_seated")
	await _balance(lesson, "s04b_balancing_seated")
	await t.wait(0.6)
	await t.shot("s05_ten_found_seated")
	t.log_line("slow run: awakening=%d | %s" % [Progress.data.awakening, d.temperament.describe()])
	await t.wait_until(func() -> bool: return d.beat == StoryDirector.Beat.SEE, 30.0)
	await t.wait(1.0)


func _look_at(point: Vector3, pitch_deg: float) -> void:
	var dir := point - player.global_position
	player.camera_rig.set_view(atan2(-dir.x, -dir.z), deg_to_rad(pitch_deg))


# --- Mentor look and gestures --------------------------------------------------------------

func _mentor_preview() -> void:
	var mentor := StoryMentor.new()
	mentor.name = "PreviewMentor"
	player.get_tree().current_scene.add_child(mentor)
	mentor.place(Vector3(13, 0, 22.5), PI)
	player.teleport(Vector3(13.9, 0, 21.0), 0.0)
	var rig := player.camera_rig
	var saved_distance := rig.distance
	var saved_height := rig.height_offset
	var dir := mentor.global_position - player.global_position
	rig.set_view(atan2(-dir.x, -dir.z) - 0.35, deg_to_rad(-4))
	rig.distance = 1.0
	rig.height_offset = 1.05
	player.visible = false
	mentor.look_target = player
	await t.wait(1.5)
	for g: String in ["behind", "talk", "point", "bow", "palm", "write", "seiza", ""]:
		mentor.gesture(g)
		mentor.point_target = Vector3(9, 1.2, 25)
		mentor.palm_reach = 1.0
		mentor.pen = Vector2(0.3, 0.2)
		await t.wait(1.4)
		await t.shot("m_%s" % (g if g != "" else "relaxed"))
	mentor.gesture("behind")
	mentor.aura.sight = 1.0
	mentor.aura.intensity = 1.0
	await t.wait(2.0)
	await t.shot("m_ten_visible")
	mentor.ren = 1.0
	mentor.aura.intensity = 3.5
	mentor.aura.burst(1.0)
	await t.wait(0.15)
	await t.shot("m_ren_burst")
	await t.wait(1.2)
	await t.shot("m_ren_full")
	mentor.ren = 0.0
	mentor.aura.intensity = 1.0
	mentor.aura.sight = 0.0
	mentor.walk_to([Vector3(10, 0, 18), Vector3(8, 0, 22)])
	await t.wait(1.0)
	await t.shot("m_walking")
	await t.wait_until(func() -> bool: return not mentor.is_walking(), 8.0)
	mentor.queue_free()
	player.visible = true
	rig.distance = saved_distance
	rig.height_offset = saved_height
