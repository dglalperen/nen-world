class_name StoryLessonAwakening
extends RefCounted
## Opening the nodes, then Ten.
##
## SLOW: kneeling opposite the mentor, breathe with a guide circle: hold
## interact (or Ren) while it grows, let go while it shrinks. Three short
## sessions; the nodes then open by themselves, gently.
##
## FORCED: the mentor drives a palm of aura into your back. Every node bursts
## open and aura pours off you; a minute to find Ten before the reserve is
## gone. Running dry isn't death: you go down, wake up, and the mentor steadies
## you while you try again.
##
## TEN (both): a balance exercise. Your aura's centre (a bead in a ring)
## drifts as the aura tries to run; nudge it back with the move input and keep
## it in the still zone. Moving the camera stirs it. Calm fills while it stays
## centred; full calm is Ten, and the pouring smoke settles into a shroud.

const PACE_SESSIONS := [3.4, 3.9, 4.4]
const GOOD_BREATHS := 4
const MAX_BREATHS := 7

var d: StoryDirector
var plume: StoryLeakPlume
## Exposed for the scripted test: the guide (0..1) and whether it's inhaling.
var guide := 0.0
var inhale := true
var balancing := false
var dot := Vector2.ZERO


func run(director: StoryDirector) -> void:
	d = director
	d.set_meta("lesson", self)
	plume = _plume()
	var forced := d.awakening_path == NenProgress.Awakening.FORCED
	if not Progress.data.awakened:
		if forced:
			await _forced()
		else:
			await _slow()
	else:
		_stage(forced)
	d.show_aura_hud(true)
	var success := await _ten(forced, 1.25 if forced else 0.75, 60.0 if forced else 0.0)
	if not success:
		await _collapse_and_wake()
		success = await _ten(forced, 0.5, 0.0)
	await _learned_ten(forced)
	d.remove_meta("lesson")


func _plume() -> StoryLeakPlume:
	var existing := d.get_node_or_null(^"LeakPlume") as StoryLeakPlume
	if existing:
		return existing
	var p := StoryLeakPlume.new()
	p.name = "LeakPlume"
	d.add_child(p)
	p.setup(d.player)
	return p


func _stage(forced: bool) -> void:
	if d.resumed():
		d.player.teleport(StoryDirector.MEADOW_PLAYER, PI)
		d.mentor.place(StoryDirector.MEADOW_MENTOR, 0.0)
	d.mentor.aura.sight = 1.0
	if not forced:
		d.lock_player()
		d.set_body("seiza", 1.0)
		d.mentor.gesture("seiza")


# --- Slow: breathing -----------------------------------------------------------

func _slow() -> void:
	var player := d.player
	var mentor := d.mentor
	mentor.gesture("talk")
	await d.say("Kneel. Back straight, hands on your thighs. No — on your thighs. There.")
	d.lock_player()
	d.lesson_input = true
	var spot := player.global_position
	var to := mentor.global_position - spot
	to.y = 0.0
	# The mentor kneels facing you, close enough to hear you breathe.
	var kneel_at := spot + to.normalized() * 1.75
	mentor.walk_to([kneel_at])
	await d.until(func() -> bool: return not mentor.is_walking(), 6.0)
	mentor.face_point(spot)
	d.face_player_toward(kneel_at)
	d.set_body("seiza", 1.0)
	mentor.gesture("seiza")
	d.ui.cinematic_target = 1.0
	d.frame_between(spot, kneel_at, 70.0, -12.0, 3.6, 1.0)
	await d.wait(2.0)
	d.ui.cinematic_target = 0.0
	await d.say("When the circle grows, breathe in: hold {interact}. When it shrinks, let it go. Nothing else.")
	var accuracies: Array[float] = []
	for session in PACE_SESSIONS.size():
		var result := await _session(session)
		accuracies.append_array(result)
		match session:
			0: await d.say("Slower. Your lungs aren't late for anything.")
			1:
				d.ui.vignette_color = Color(0.25, 0.2, 0.1)
				d.ui.vignette_target = 0.25
				await d.say("There. That warmth on your skin? It's been there your whole life. You were just never quiet enough to notice.")
			2: await d.say("...and let the last one go.")
	# Breathing quality for the temperament.
	var mean := 0.0
	for a in accuracies:
		mean += a
	mean /= maxf(accuracies.size(), 1.0)
	var spread := 0.0
	for a in accuracies:
		spread += (a - mean) * (a - mean)
	spread = sqrt(spread / maxf(accuracies.size(), 1.0))
	d.temperament.breathing(mean, spread)
	print("[story] breathing: accuracy %.2f spread %.2f" % [mean, spread])
	# The nodes open on their own.
	d.ui.vignette_target = 0.0
	StorySounds.play(&"bell_small", -8.0)
	Progress.data.awaken(NenProgress.Awakening.SLOW)
	Progress.data.train(-1, NenProgress.Quality.CONTROL, clampf(mean, 0.0, 1.0), 30.0)
	_ensure_leaking()
	mentor.aura.sight = 1.0
	d.ui.flash(0.25)
	plume.strength = 0.3
	d.frame_between(spot, kneel_at, 40.0, -10.0, 3.0, 1.0)
	await d.await_unlock_moment()
	await d.say("Open your eyes. Look at your hands.")
	await d.say("That smoke is you. It's leaking — gently, you did this the slow way. Now hold it to you. That's Ten.")


## One breathing session; returns each breath's accuracy (0..1).
func _session(index: int) -> Array[float]:
	var gauges := d.ui.gauges
	var half: float = PACE_SESSIONS[index] * d.pace
	gauges.mode = StoryGauges.Mode.BREATH
	gauges.session = index
	gauges.sessions = PACE_SESSIONS.size()
	gauges.breaths_total = GOOD_BREATHS
	gauges.breaths_done = 0
	gauges.caption = "hold %s while the circle grows" % Settings.hint(&"interact")
	var accuracies: Array[float] = []
	var good := 0
	var breath := 0.0
	var tree := d.get_tree()
	while good < GOOD_BREATHS and accuracies.size() < MAX_BREATHS:
		var error := 0.0
		var samples := 0
		for phase in 2:
			inhale = phase == 0
			StorySounds.play(&"breath_in" if inhale else &"breath_out", -10.0, 1.0 / maxf(d.pace, 0.2) if d.pace < 1.0 else 1.0)
			var t := 0.0
			while t < half:
				await tree.process_frame
				var delta := d.get_process_delta_time()
				t += delta
				var k := clampf(t / half, 0.0, 1.0)
				k = k * k * (3.0 - 2.0 * k)
				guide = k if inhale else 1.0 - k
				var held := Input.is_action_pressed("interact") or Input.is_action_pressed("ren")
				breath = move_toward(breath, 1.0 if held else 0.0, delta / (half * 0.85))
				error += absf(breath - guide)
				samples += 1
				gauges.guide = guide
				gauges.breath = breath
				gauges.inhale = inhale
				gauges.quality = clampf(1.0 - absf(breath - guide) * 2.5, 0.0, 1.0)
		var accuracy := clampf(1.0 - (error / maxf(samples, 1)) * 2.2, 0.0, 1.0)
		accuracies.append(accuracy)
		if accuracy > 0.5:
			good += 1
			gauges.breaths_done = good
		print("[story] breath %d.%d accuracy %.2f" % [index, accuracies.size(), accuracy])
	gauges.mode = StoryGauges.Mode.NONE
	return accuracies


# --- Forced: opened by force -----------------------------------------------------

func _forced() -> void:
	var player := d.player
	var mentor := d.mentor
	mentor.gesture("talk")
	await d.say("Turn around. Back to me. Feet apart.")
	d.lock_player()
	d.lesson_input = true
	var spot := player.global_position
	var to_mentor := mentor.global_position - spot
	to_mentor.y = 0.0
	var away := -to_mentor.normalized()
	d.face_player_toward(spot + away * 3.0)
	var behind := spot - away * 0.95
	mentor.walk_to([behind])
	d.ui.cinematic_target = 1.0
	d.frame_between(spot, spot + away * 3.0, 95.0, -8.0, 3.4, 1.35)
	await d.until(func() -> bool: return not mentor.is_walking(), 6.0)
	mentor.face_point(spot)
	mentor.gesture("palm")
	mentor.palm_reach = 0.0
	await d.say("This will feel like being hit by a river.")
	# Gather, then strike.
	mentor.aura.sight = 0.0
	mentor.aura.intensity = 2.0
	StorySounds.play_at(&"rumble", mentor.global_position, -6.0)
	MusicDirector.duck(-18.0, 8.0)
	await d.wait(0.9)
	var t := 0.0
	while t < 0.12:
		t += d.get_process_delta_time()
		mentor.palm_reach = clampf(t / 0.12, 0.0, 1.0)
		await d.get_tree().process_frame
	mentor.palm_reach = 1.0
	# Impact: the nodes burst open.
	d.ui.flash(1.0)
	StorySounds.play(&"boom", 2.0, 0.85)
	StorySounds.play(&"whoosh", -2.0)
	player.camera_rig.add_trauma(1.0)
	player.camera_rig.kick_fov(18.0)
	mentor.aura.burst(0.8)
	d.grass_burst(spot, 0.9)
	d.push_player(away * 3.0, 4.5)
	d.set_body("brace", 0.6)
	Progress.data.awaken(NenProgress.Awakening.FORCED)
	_ensure_leaking()
	mentor.aura.sight = 1.0
	mentor.aura.intensity = 1.0
	plume.strength = 1.0
	await d.wait(0.5)
	StorySounds.play(&"heartbeat", -2.0)
	d.set_body("brace", 0.0)
	mentor.gesture("talk")
	await d.await_unlock_moment()
	d.face_player_toward(mentor.global_position)
	d.frame_between(player.global_position, mentor.global_position, 30.0, -6.0, 3.6, 1.4)
	await d.say("There. Every node, wide open. Look at yourself.")
	d.ui.cinematic_target = 0.0
	await d.say("That smoke is you, pouring out. When it's gone, so are you. Hold it in — find Ten. You have about a minute.")


func _ensure_leaking() -> void:
	var aura := d.nen.aura
	if aura.mode == AuraState.Mode.DORMANT or aura.mode == AuraState.Mode.ZETSU:
		if aura.has_method("force_mode"):
			aura.force_mode(AuraState.Mode.LEAK)
		else:
			aura.set_mode(AuraState.Mode.LEAK)


# --- Ten: balance -------------------------------------------------------------------

## Returns false if the time ran out (forced only).
func _ten(forced: bool, drift: float, limit: float) -> bool:
	var player := d.player
	var gauges := d.ui.gauges
	d.lock_player()
	d.lesson_input = true
	if not forced:
		d.set_body("seiza", 1.0)
	else:
		d.set_body("post", 1.0)
	d.release_camera()
	# The mentor steps out from behind to watch from the side.
	var mentor := d.mentor
	var facing := player.visual.rotation.y
	var forward := Vector3(sin(facing), 0.0, cos(facing))
	var right := Vector3(forward.z, 0.0, -forward.x)
	# `right` here is screen-right for a camera in front of the apprentice:
	# the mentor watches from screen-left, the gauge sits on the right.
	var watch_from := player.global_position - forward * 0.4 - right * 2.2
	watch_from.y = 0.0
	if forced and mentor.current_gesture() != "seiza" \
			and StoryDirector._flat_distance(mentor.global_position, watch_from) > 0.6:
		mentor.walk_to(d._route(mentor.global_position, watch_from))
		await d.until(func() -> bool: return not mentor.is_walking(), 4.0)
		mentor.face_point(player.global_position)
		mentor.gesture("behind")
	await d.wait(0.3)
	# From in front, a little to the side: the face, the smoke, and the gauge beside.
	# (Slow: the mentor kneels in front, so swing the other way to keep him on
	# screen-left, clear of the gauge.)
	d.frame(facing + deg_to_rad(-32.0 if forced else 48.0), -8.0, 3.4, 1.0 if not forced else 1.35)
	d.ui.prompt("nudge {move} to keep the bead in the centre  ·  keep the camera still")
	gauges.mode = StoryGauges.Mode.BALANCE
	gauges.show_reserve = limit > 0.0
	gauges.caption = "Ten — hold your aura still"
	balancing = true
	var aura := d.nen.aura
	var calm := 0.0
	var velocity := Vector2.ZERO
	dot = Vector2(0.55, -0.2)
	var time_left := limit
	var elapsed := 0.0
	var overshoots := 0
	var last_side := Vector2.ZERO
	var rig := player.camera_rig
	var last_view := Vector2(rig.yaw, rig.pitch)
	var seed_ := randf() * 100.0
	var tree := d.get_tree()
	var beat_timer := 0.0
	var nudged := 0.0
	var result := true
	while calm < 1.0:
		await tree.process_frame
		var delta := d.get_process_delta_time()
		elapsed += delta
		var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var view := Vector2(rig.yaw, rig.pitch)
		var camera_speed := (view - last_view).length() / maxf(delta, 0.001)
		last_view = view
		# The aura pulls one way, then another: a slowly turning, gusting drift.
		var angle := seed_ + elapsed * 0.45 + 2.2 * sin(elapsed * 0.23 + seed_)
		var gust := drift * (0.55 + 0.45 * sin(elapsed * 1.7 + seed_ * 3.0)) * (1.0 - 0.45 * calm)
		var force := Vector2(cos(angle), sin(angle)) * gust + input * 1.7
		force += Vector2(sin(elapsed * 31.0), cos(elapsed * 27.0)) * minf(camera_speed, 6.0) * 0.6
		velocity = velocity * exp(-2.8 * delta) + force * delta * 2.2
		dot = (dot + velocity * delta).limit_length(1.2)
		var inside := dot.length() < gauges.still_zone
		if inside:
			calm = minf(1.0, calm + delta / (7.0 * d.pace))
		else:
			calm = maxf(0.0, calm - delta * 0.1)
		# An overshoot: the correction carried the bead clean across the zone.
		if input.length() > 0.2 and dot.length() > gauges.still_zone:
			var side := dot.normalized()
			if last_side != Vector2.ZERO and side.dot(last_side) < -0.5:
				overshoots += 1
			last_side = side
		if input.length() > 0.2:
			nudged += delta
		gauges.dot = dot
		gauges.calm = calm
		d.post_sway = dot
		plume.strength = (1.0 if forced else 0.35) * (1.0 - calm * 0.85) * (0.7 + 0.5 * dot.length())
		if limit > 0.0:
			time_left -= delta
			gauges.time_left = time_left
			gauges.reserve = clampf(time_left / limit, 0.0, 1.0)
			aura.reserve = aura.stats.reserve_max * gauges.reserve
			beat_timer -= delta
			if time_left < limit * 0.5 and beat_timer <= 0.0:
				StorySounds.play(&"heartbeat", lerpf(-12.0, 0.0, 1.0 - gauges.reserve * 2.0))
				beat_timer = lerpf(0.55, 1.2, gauges.reserve * 2.0)
				MusicDirector.duck(-12.0, 1.5)
				if gauges.reserve < 0.25:
					d.ui.vignette_color = Color(0.25, 0.02, 0.02)
					d.ui.vignette_target = 0.5
			if time_left <= 0.0:
				result = false
				break
	balancing = false
	gauges.mode = StoryGauges.Mode.NONE
	d.ui.prompt("")
	d.ui.vignette_target = 0.0
	if result:
		d.temperament.balancing(overshoots, elapsed)
		print("[story] Ten found in %.1f s, %d overshoots" % [elapsed, overshoots])
	return result


func _collapse_and_wake() -> void:
	var player := d.player
	var mentor := d.mentor
	d.nen.aura.reserve = 0.0
	plume.strength = 0.0
	d.set_body("post", 0.0)
	d.set_body("collapse", 1.0)
	StorySounds.play(&"heartbeat", -4.0, 0.8)
	await d.wait(1.2)
	d.ui.fade_speed = 0.8
	d.ui.fade_target = 1.0
	await d.wait(1.8)
	await d.say("...", StoryMentor.NAME)
	# Waking: kneeling, the mentor's hand steadying the shoulder.
	d.set_body("collapse", 0.0)
	d.set_body("seiza", 1.0)
	d.nen.aura.reserve = d.nen.aura.stats.reserve_max * 0.4
	await d.until(func() -> bool: return not d.nen.aura.is_exhausted, 8.0)
	_ensure_leaking()
	# Kneeling at the apprentice's side, away from the camera's side.
	var side := player.global_position - player.visual.global_basis.x * 0.75 + player.visual.global_basis.z * 0.35
	var to_player := player.global_position - side
	mentor.place(Vector3(side.x, 0.0, side.z), atan2(to_player.x, to_player.z))
	mentor.gesture("seiza")
	d.ui.fade_target = 0.0
	plume.strength = 0.35
	await d.wait(1.2)
	await d.say("Easy. You're back. You ran dry — everybody does, the first time. The ones who say they didn't are lying.")
	await d.say("I'll hold the edges for you. Small corrections. Again.")


func _learned_ten(forced: bool) -> void:
	var mentor := d.mentor
	Progress.data.unlock(NenProgress.Technique.TEN)
	Progress.data.train(NenProgress.Technique.TEN, NenProgress.Quality.CONTROL, 0.8, 20.0)
	if d.nen.aura.mode == AuraState.Mode.LEAK:
		d.nen.aura.set_mode(AuraState.Mode.TEN)
	plume.strength = 0.0
	StorySounds.play(&"bell_small", -6.0)
	d.set_body("post", 0.0)
	await d.await_unlock_moment()
	if mentor.current_gesture() != "seiza":
		mentor.gesture("talk")
	await d.say("There. Feel how it clings to you instead of running off? That's Ten. Hold it like that for the rest of your life." if forced
		else "There. It settles on you like a coat instead of drifting off. That's Ten. You'll hold it for the rest of your life.")
	# Up again.
	d.set_body("seiza", 0.0)
	mentor.gesture("behind")
	await d.wait(1.4)
	if mentor.global_position.distance_to(StoryDirector.MEADOW_MENTOR) > 1.0:
		mentor.walk_to([StoryDirector.MEADOW_MENTOR])
		await d.until(func() -> bool: return not mentor.is_walking(), 8.0)
	mentor.face_point(d.player.global_position)
	d.lesson_input = false
	d.release_camera()
	d.free_player()
