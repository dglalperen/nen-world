class_name StoryDirector
extends Node
## The apprenticeship: how a new player meets Nen. Runs the story as a chain
## of beats (coroutines), each one saved when it starts so "Continue" picks
## up there:
##
##   ARRIVE      walk in through the south gate, learn to move
##   MEET        the mentor; a question; their Ren, felt but unseen; the choice
##   AWAKEN      slow (meditation) or forced (aura fired in), then Ten
##   SEE         the mentor's Ren again, now visible, and Ten holding
##   ZETSU       creep up on sparrows that flee from aura
##   REN         push back against the mentor's pressure
##   DIVINATION  the glass decides the type the play leaned to (Temperament)
##   GYO         read numbers written in hidden aura
##   TRIALS      free; the mentor offers what can be learned next
##   GRADUATION  every technique learned and a Hatsu sealed: a night by the
##               meditation stone, then Oboro fights you for real
##               (StoryChapterGraduation). Win or lose, back to TRIALS: the
##               valley stays open (a graduate wears Oboro's cord).
##
## Outside autotest a StartScreen comes first. In autotest nothing happens
## unless a suite calls begin_apprenticeship().

signal beat_started(beat: int)
signal finished_onboarding

signal story_stopped

enum Beat { NONE, ARRIVE, MEET, AWAKEN, SEE, ZETSU, REN, DIVINATION, GYO, TRIALS, GRADUATION }
const BEAT_NAMES := ["none", "arrive", "meet", "awaken", "see", "zetsu", "ren", "divination", "gyo", "trials", "graduation"]
const SAVE_PATH := "user://story.cfg"
const T := NenProgress.Technique

## Where things happen (the valley floor is y = 0).
const ARRIVAL := Vector3(0.6, 0, 38.0)
const GATE := Vector3(0, 0, 28.0)
const MEADOW_MENTOR := Vector3(15.0, 0, 19.6)
const MEADOW_PLAYER := Vector3(15.0, 0, 23.7)
const BIRDS_AT := Vector3(24.5, 0, 13.0)
const GYO_MENTOR := Vector3(10.0, 0, 12.0)
const GYO_PLAYER := Vector3(10.0, 0, 15.0)

var player: Player
var nen: NenController
var mentor: StoryMentor
var ui: StoryUI
var station: DivinationStation
var temperament := Temperament.new()
var beat := Beat.NONE
## True while the story owns the game (an apprenticeship is running).
var active := false
## Set by a lesson that reads some Nen input itself (the technique isn't
## learned yet, so the controller would refuse it): keeps the controller's
## own input reading off even while the player walks free.
var lesson_input := false:
	set(value):
		lesson_input = value
		if nen:
			nen.read_input = not value
## Testing: dialogue advances on its own after this many seconds (< 0 = off),
## choices are taken from `scripted_choices` in order.
var autoplay := -1.0
var scripted_choices: Array[int] = []
## Testing: shortens waiting set pieces (meditation breaths, pauses). 1 = real.
var pace := 1.0

var _hud: CanvasLayer
var _locked := 0
var _push := Vector3.ZERO
var _push_decay := 6.0
var _face_yaw := NAN
var _body_weights := {"seiza": 0.0, "post": 0.0, "brace": 0.0, "collapse": 0.0}
var _body_targets := {"seiza": 0.0, "post": 0.0, "brace": 0.0, "collapse": 0.0}
var post_sway := Vector2.ZERO
var _overlay_added := false
var _camera_driven := false
var _camera_target := {}
var _camera_now := {}
var _camera_saved := {}
var _camera_sharpness := 2.5
var _rumble := 0.0
var _bark_left := 0.0
var _bark_line := -1
var _resumed := false
var _run_id := 0
# Temperament watching.
var _watch := false
var _journey_from := Vector3.ZERO
var _journey_length := 0.0
var _journey_time := 0.0
var _last_position := Vector3.ZERO
var _sky_time := 0.0
var _spin := 0.0
var _last_yaw := 0.0
var _press_times: Array[float] = []
var _was_hanging := false
var _type_known := false
var _story_type := -1
## The graduation chapter (StoryChapterGraduation): asked for (the trials
## loop hands over to it), and what is kept of it between runs.
var graduation_requested := false
var chapter := GraduationRecord.new()
## Things a beat put into the scene (add_prop): freed if the story stops.
var _props: Array[Node] = []


func _ready() -> void:
	process_priority = 5
	ui = StoryUI.new()
	ui.name = "StoryUI"
	add_child(ui)
	_find_nodes.call_deferred()


func _find_nodes() -> void:
	var scene := get_tree().current_scene
	player = scene.get_node_or_null(^"Player") as Player
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Player
	nen = player.nen
	_hud = scene.get_node_or_null(^"HUD") as CanvasLayer
	station = scene.get_node_or_null(^"DivinationStation") as DivinationStation
	player.jumped.connect(func() -> void: if _watch: temperament.jumped())
	if Progress.autotest:
		return
	# A graduate wears Oboro's cord, in the story and out of it.
	chapter = GraduationRecord.load_saved()
	if chapter.graduated:
		GraduationCord.attach(player)
	var start := StartScreen.new()
	start.name = "StartScreen"
	start.director = self
	add_child(start)


# --- Entry points --------------------------------------------------------------

## A fresh apprenticeship from the gate.
func begin_apprenticeship() -> void:
	Progress.start_apprenticeship()
	temperament = Temperament.new()
	_story_type = -1
	_type_known = false
	chapter = GraduationRecord.new()
	graduation_requested = false
	GraduationCord.detach(player)
	_enter_story()
	_run(Beat.ARRIVE)


## Resumes a saved apprenticeship at its last beat.
func continue_story() -> void:
	var file := ConfigFile.new()
	var from := Beat.ARRIVE
	if file.load(SAVE_PATH) == OK:
		from = file.get_value("story", "beat", Beat.ARRIVE)
		temperament = Temperament.from_dict(file.get_value("story", "temperament", {}))
		_story_type = file.get_value("story", "nen_type", -1)
		_type_known = file.get_value("story", "type_known", false)
		awakening_path = file.get_value("story", "path", NenProgress.Awakening.SLOW)
		chapter = GraduationRecord.from_dict(file.get_value("story", "chapter", {}))
	else:
		from = _beat_from_progress()
	if Progress.data.awakening != NenProgress.Awakening.NONE:
		awakening_path = Progress.data.awakening
	_enter_story()
	if _story_type >= 0:
		nen.set_nen_type(_story_type)
		if _type_known:
			nen.reveal_type()
	_resumed = true
	_run(from)


## Everything unlocked, no story: the sandbox as it always was.
func start_free_training() -> void:
	Progress.start_free_training()
	var was_running := active
	active = false
	_run_id += 1
	graduation_requested = false
	if was_running:
		story_stopped.emit()
	_free_props()
	if has_meta("lesson"):
		remove_meta("lesson")
	# A drill or a story bout left running stops with the story.
	for partner in get_tree().get_nodes_in_group(&"sparring_partner"):
		if partner is SparringPartner and (partner as SparringPartner).drilling:
			(partner as SparringPartner).end_drill()
	if mentor:
		if was_running:
			# A beat may still be mid-way through a frame loop that touches the
			# mentor: hide them rather than free them (they're reused later).
			mentor.visible = false
			mentor.process_mode = Node.PROCESS_MODE_DISABLED
			mentor.global_position = Vector3(0, -50, 0)
		else:
			mentor.queue_free()
			mentor = null
	ui.gauges.mode = StoryGauges.Mode.NONE
	ui.dialogue.hide_box()
	ui.prompt("")
	ui.cinematic_target = 0.0
	ui.fade_target = 0.0
	release_camera()
	free_player()
	if not Progress.autotest:
		WorldTime.release()
	_show_hud(true, true)
	if station:
		station.story_locked = false
	ui.objective = ""
	ui.marker = null


func has_saved_story() -> bool:
	return Progress.has_apprenticeship()


func _enter_story() -> void:
	active = true
	_run_id += 1
	if station:
		station.story_locked = true
	if mentor:
		mentor.visible = true
		mentor.process_mode = Node.PROCESS_MODE_INHERIT
	if mentor == null:
		mentor = StoryMentor.new()
		mentor.name = "Mentor"
		get_tree().current_scene.add_child(mentor)
		# (No SpringArm exclusion needed: the rig resolves its own occlusion,
		# with the arm's mask at 0, and fades people in the way.)
	mentor.look_target = player
	if not _overlay_added:
		player.animator.pose.add_overlay(_player_overlay)
		_overlay_added = true
	_show_hud(false, false)


func _beat_from_progress() -> int:
	var p := Progress.data
	if not p.awakened:
		return Beat.ARRIVE
	if not p.is_unlocked(T.TEN):
		return Beat.AWAKEN
	if not p.is_unlocked(T.ZETSU):
		return Beat.SEE
	if not p.is_unlocked(T.REN):
		return Beat.REN
	if not p.is_unlocked(T.GYO):
		return Beat.DIVINATION
	return Beat.TRIALS


func _run(from: int) -> void:
	var id := _run_id
	var b := from
	while b != Beat.NONE:
		if id != _run_id or not active:
			return
		beat = b as Beat
		save_story()
		print("[story] beat ", BEAT_NAMES[b], " | ", temperament.describe())
		beat_started.emit(b)
		_hold_story_hour(b)
		match b:
			Beat.ARRIVE: await _beat_arrive()
			Beat.MEET: await _beat_meet()
			Beat.AWAKEN: await StoryLessonAwakening.new().run(self)
			Beat.SEE: await _beat_see()
			Beat.ZETSU: await StoryLessonZetsu.new().run(self)
			Beat.REN: await StoryLessonRen.new().run(self)
			Beat.DIVINATION: await _beat_divination()
			Beat.GYO: await StoryTrialGyo.new().run(self)
			Beat.TRIALS: await _beat_trials()
			Beat.GRADUATION: await StoryChapterGraduation.new().run(self)
		_resumed = false
		b = _next_beat(b)


## The beat after `b`: the apprenticeship in order up to the trials; the
## trials hand over to the graduation when it is asked for, and it hands
## back to them (the valley stays open). NONE ends the run.
func _next_beat(b: int) -> int:
	if b < Beat.TRIALS:
		return b + 1
	if b == Beat.TRIALS:
		return Beat.GRADUATION if graduation_requested else Beat.NONE
	if b == Beat.GRADUATION:
		return Beat.TRIALS
	return Beat.NONE


## The day moves with the apprenticeship: morning at the gate, noon for the
## first lessons, late afternoon for the divination and golden light for Gyo.
## From the trials on the clock is the player's again (settings).
const BEAT_HOURS := {
	Beat.ARRIVE: 7.4, Beat.MEET: 7.8, Beat.AWAKEN: 8.6, Beat.SEE: 10.5,
	Beat.ZETSU: 11.5, Beat.REN: 12.5, Beat.DIVINATION: 15.5, Beat.GYO: 17.6,
}


func _hold_story_hour(b: int) -> void:
	if Progress.autotest:
		return
	if BEAT_HOURS.has(b):
		WorldTime.hold(BEAT_HOURS[b], 0.0 if b == Beat.ARRIVE or resumed() else 20.0)
	else:
		WorldTime.release()


func save_story() -> void:
	if Progress.autotest:
		return
	var file := ConfigFile.new()
	file.set_value("story", "beat", beat)
	file.set_value("story", "temperament", temperament.to_dict())
	file.set_value("story", "nen_type", _story_type)
	file.set_value("story", "type_known", _type_known)
	file.set_value("story", "path", awakening_path)
	file.set_value("story", "chapter", chapter.to_dict())
	file.save(SAVE_PATH)
	Progress.save_progress()


## True if this beat was entered by Continue (stage it from scratch).
func resumed() -> bool:
	return _resumed


# --- Beats -----------------------------------------------------------------------

func _beat_arrive() -> void:
	ui.fade = 1.0
	ui.fade_target = 1.0
	player.teleport(ARRIVAL, PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-12))
	mentor.place(MEADOW_MENTOR, deg_to_rad(200))
	mentor.gesture("palm")
	await wait(0.6)
	ui.fade_speed = 0.5
	ui.fade_target = 0.0
	ui.title_card("The Valley of Still Water", "An apprenticeship")
	_watch = true
	_start_journey()
	var kata := _kata_loop()
	await wait(2.0)
	ui.objective = "Walk through the gate"
	ui.marker = GATE + Vector3.UP * 3.2
	ui.prompt("{move} walk  ·  mouse to look")
	await until(func() -> bool: return player.move_input.length() > 0.2, 30.0)
	await wait(2.5)
	ui.prompt("hold {sprint} to run faster  ·  {jump} jump")
	await until(func() -> bool: return player.global_position.z < GATE.z + 0.5, 120.0)
	ui.prompt("")
	ui.objective = "Someone is training by the dojo"
	ui.marker = MEADOW_MENTOR + Vector3.UP * 2.3
	await until(func() -> bool: return _flat_distance(player.global_position, mentor.global_position) < 5.5, 300.0)
	kata.call()
	_end_journey()


## The mentor's slow form while waiting: a palm drifting out and back.
func _kata_loop() -> Callable:
	var state := {"on": true}
	var loop := func() -> void:
		var t := 0.0
		while state.on and is_instance_valid(mentor):
			t += get_process_delta_time()
			mentor.palm_reach = 0.5 + 0.5 * sin(t * 0.9)
			await get_tree().process_frame
	loop.call()
	return func() -> void: state.on = false


func _beat_meet() -> void:
	if resumed():
		player.teleport(MEADOW_PLAYER, PI)
		mentor.place(MEADOW_MENTOR, 0.0)
	ui.objective = ""
	ui.marker = null
	mentor.gesture("behind")
	mentor.face_point(player.global_position)
	# A conversation: hold the apprentice and frame the two of them.
	lock_player()
	face_player_toward(mentor.global_position)
	_frame_talk()
	await wait(0.6)
	mentor.gesture("bow")
	await wait(0.9)
	mentor.gesture("behind")
	var detour: float = temperament.traits.get("detour", 0.0)
	if detour > 0.0:
		await say("You took the long way round. Good. The short way is usually a wall.")
	else:
		await say("Hm. Straight through the gate and straight to me. Most people at least look at the view.")
	await say("I'm Oboro. I teach the thing nobody in this valley can see.")
	await say(AppearanceStore.current().mentor_remark())
	var why := await ask("So. Why did you come all the way out here?", [
		"To get stronger.",
		"To understand how it works.",
		"To make something that's mine.",
		"Honestly? I got lost.",
		"Can we skip to the fighting?",
	])
	match why:
		0:
			temperament.lean(NenType.Type.ENHANCER, 0.8, "wants strength")
			await say("Simple. I like simple. Simple people go far, if they don't fall off anything first.")
		1:
			temperament.lean(NenType.Type.MANIPULATOR, 0.8, "wants to understand")
			await say("Understanding. Careful — it's a bottomless well. I've been falling down it for thirty years.")
		2:
			temperament.lean(NenType.Type.CONJURER, 0.8, "wants to make")
			await say("Something of your own. Then you'll need patience more than talent.")
		3:
			temperament.lean(NenType.Type.TRANSMUTER, 0.8, "got lost")
			await say("Lost, and you ended up here. Funny how that works.")
		4:
			temperament.lean(NenType.Type.EMITTER, 0.8, "wants to fight")
			await say("Ha! No. But I'll show you why you'd lose.")
	mentor.gesture("talk")
	await say("Everybody carries life energy. Aura. Yours is seeping out of you right now, all day, every day, and you've never noticed.")
	await say("Held, it's armour. Pushed out, it's this. Stand where you are — whatever you feel, it's only air.")
	await _ren_demonstration()
	_frame_talk()
	mentor.gesture("talk")
	await say("Felt that? That was Ren. And you didn't see a thing, did you.")
	await say("Your nodes — the doors your aura leaks from — are still shut to you. Two ways to open them.")
	await say("The slow way: you sit, you breathe, and over a few sessions they open by themselves. Good control. Not much aura to control.")
	await say("The fast way: I push my aura into you and the doors blow off. More aura than you know what to do with — and about a minute to stop it pouring out of you before you drop.")
	var path := await ask("Which will it be?", ["The slow way. Teach me to breathe.", "The fast way. Open them."])
	var forced := path == 1
	temperament.awakening(forced)
	if forced:
		await say("Brave or impatient. We'll find out which.")
	else:
		await say("Sensible. Boring, but sensible.")
	awakening_path = NenProgress.Awakening.FORCED if forced else NenProgress.Awakening.SLOW
	release_camera()
	unlock_player()


## Over the apprentice's shoulder, the mentor in the middle of the frame.
func _frame_talk() -> void:
	frame_between(player.global_position, mentor.global_position, 24.0, -3.0, 2.7, 1.55)


## The path chosen in MEET (or the saved one, on Continue).
var awakening_path := NenProgress.Awakening.SLOW


## The mentor's Ren, felt by someone who cannot see aura: a pressure wave,
## the grass flattened, dust, a shove, the camera kicked. `seen` = the
## apprentice can see aura now (Ten holds them in place).
func _ren_demonstration(seen := false) -> void:
	lock_player()
	face_player_toward(mentor.global_position)
	ui.cinematic_target = 1.0
	frame_between(player.global_position, mentor.global_position, 18.0, -6.0, 3.4, 1.45)
	mentor.gesture("")
	mentor.aura.sight = 1.0 if seen else 0.0
	await wait(1.0)
	# Gathering: the air goes heavy.
	StorySounds.play_at(&"rumble", mentor.global_position, -4.0)
	MusicDirector.duck(-14.0, 6.0)
	var t := 0.0
	while t < 1.3:
		t += get_process_delta_time()
		var k := t / 1.3
		mentor.ren = k
		mentor.aura.intensity = lerpf(1.0, 1.6, k)
		_rumble = 0.12 * k
		await next_frame()
	# Release.
	mentor.ren = 1.0
	mentor.aura.intensity = 3.5
	mentor.aura.burst(1.0)
	StorySounds.play(&"boom", 0.0)
	grass_burst(mentor.global_position, 1.0)
	player.camera_rig.add_trauma(0.85)
	player.camera_rig.kick_fov(14.0)
	ui.vignette_target = 0.55
	var away := player.global_position - mentor.global_position
	away.y = 0.0
	if seen and nen.aura.mode == AuraState.Mode.TEN:
		push_player(away.normalized() * 1.2, 8.0)
		set_body("brace", 0.35)
	else:
		push_player(away.normalized() * 4.2, 3.2)
		set_body("brace", 1.0)
	_rumble = 0.38
	await wait(0.9)
	grass_burst(mentor.global_position, 0.7)
	await wait(1.6)
	# Let go.
	mentor.ren = 0.0
	mentor.aura.intensity = 1.0
	_rumble = 0.0
	ui.vignette_target = 0.0
	set_body("brace", 0.0)
	await wait(0.9)
	ui.cinematic_target = 0.0
	release_camera()
	unlock_player()


func _beat_see() -> void:
	if resumed():
		player.teleport(MEADOW_PLAYER, PI)
		mentor.place(MEADOW_MENTOR, 0.0)
	mentor.aura.sight = 1.0
	mentor.face_point(player.global_position)
	mentor.gesture("talk")
	await say("Now. Look at me.")
	await _ren_demonstration(true)
	mentor.gesture("talk")
	await say("Same Ren as before. This time you saw it — and it didn't knock you over. Your Ten held.")
	await say("Ten keeps it in. Its opposite is Zetsu: shut every node, and your aura is gone. You're gone, as far as anything that senses aura is concerned.")


func _beat_divination() -> void:
	mentor.aura.sight = 1.0
	_show_hud(true, true)
	var stand := station.stand_point()
	var side := station.global_position + station.global_basis.x * 1.15 + station.global_basis.z * 0.35
	side.y = 0.0
	if resumed():
		player.teleport(stand + station.global_basis.z * 3.0, 0.0)
		mentor.place(side, 0.0)
	else:
		mentor.gesture("talk")
		await say("Come. There's a glass of water by the path. It will tell us what you are.")
		mentor.gesture("")
		mentor.walk_to(_route(mentor.global_position, side))
		_start_journey()
		ui.objective = "Follow Oboro to the glass of water"
		ui.marker = station.glass_centre() + Vector3.UP * 0.6
		await until(func() -> bool: return not mentor.is_walking(), 60.0)
		await until(func() -> bool: return _flat_distance(player.global_position, station.global_position) < 2.6, 240.0)
		_end_journey()
	mentor.face_point(player.global_position)
	ui.objective = ""
	ui.marker = null
	mentor.gesture("point")
	mentor.point_target = station.glass_centre()
	await say("Six kinds of Nen user. Pour Ren into the glass — gently, it's water, not a wall — and it will show which one you are.")
	# The type the apprenticeship leaned to: set before the water speaks.
	temperament.settle_movement()
	_story_type = temperament.result()
	print("[story] temperament -> %s | %s" % [NenType.USER_NAMES[_story_type], temperament.describe()])
	print("[story] type decision: ", temperament.decision)
	nen.set_nen_type(_story_type)
	save_story()
	mentor.gesture("behind")
	station.story_locked = false
	ui.objective = "Hold Ren over the glass"
	ui.prompt("face the glass and hold {ren}")
	await until(func() -> bool: return nen.type_known, 600.0)
	ui.prompt("")
	ui.objective = ""
	_type_known = true
	await until(func() -> bool: return station.phase == DivinationStation.Phase.IDLE, 20.0)
	station.story_locked = true
	save_story()
	mentor.face_point(player.global_position)
	mentor.gesture("talk")
	await say(_type_line(_story_type))
	var reason := temperament.strongest_trait(_story_type)
	if not reason.is_empty():
		await say(_reason_line(reason))
	await say("It's not a cage. It's where you're strongest. You can learn the others — just never quite as well.")
	station.story_locked = false


func _type_line(type: int) -> String:
	match type:
		NenType.Type.ENHANCER: return "The water rose and spilled. Enhancer. Of course — you go at everything head first. The water just agrees."
		NenType.Type.TRANSMUTER: return "Sweet, you said? Transmuter. You never take the straight road, and your aura won't either. It'll want to become something else."
		NenType.Type.EMITTER: return "The colour changed. Emitter. Impatient — your aura wants to leave you and be somewhere else. We'll teach it to come back."
		NenType.Type.CONJURER: return "Impurities, out of nothing. Conjurer. You read every word I said. Your aura will want to become something real."
		NenType.Type.MANIPULATOR: return "The leaf moved. Manipulator. Everything in order, everything on rhythm. Your aura will want to steer things."
		NenType.Type.SPECIALIST: return "...I've seen that twice in thirty years. Specialist. Whatever you are, it isn't in any book I own."
	return "Interesting."


func _reason_line(reason: String) -> String:
	var map := {
		"straight path": "You walked here in a straight line. Didn't even look at the view.",
		"sprinted everywhere": "You haven't walked anywhere since you arrived.",
		"all-out Ren": "When I pushed, you pushed back with everything. Every time.",
		"detour": "You came the long way round. Of course you did.",
		"stalked in arcs": "You circled those sparrows like a cat.",
		"skipped a line": "You kept cutting me off, by the way. I noticed.",
		"chose the fast way": "You wanted the doors blown off rather than wait.",
		"lingered on a line": "You let every word land before the next. Rare.",
		"fine corrections": "Your Ten was all small, careful touches.",
		"patient breathing": "You breathed like you had all the time in the world.",
		"metronome breathing": "Your breathing kept time like a metronome.",
		"met the surges": "You met every one of my surges, on the beat.",
		"clean approach": "You walked up to those birds like you'd planned the route the night before.",
	}
	return map.get(reason, "")


func _beat_trials() -> void:
	mentor.aura.sight = 1.0
	free_player()
	_show_hud(true, true)
	station.story_locked = false
	graduation_requested = false
	if resumed():
		mentor.place(GYO_MENTOR, 0.0)
	elif chapter.attempts > 0:
		pass # Back from the graduation bout: the chapter has said its piece.
	else:
		await say("That's the foundation. Everything else, one thing at a time. Come and ask me when you think you're ready for more.")
		await say("Between trials, the valley teaches too. The stone by the pond for breath. The falls up the stream for Ten. The boulders past the dojo for Ren. The candles at the shrine for a fine hand.")
	finished_onboarding.emit()
	ui.objective = _trials_objective()
	var id := _run_id
	var gone := func() -> bool: return not active or id != _run_id or mentor == null or graduation_requested
	while not gone.call():
		ui.marker = mentor.global_position + Vector3.UP * 2.2
		await until(func() -> bool: return gone.call() or _flat_distance(player.global_position, mentor.global_position) < 2.6, 1e9)
		if gone.call():
			return
		ui.prompt("{interact} talk to Oboro")
		await until(func() -> bool:
			return gone.call() or tapped(&"interact") or _flat_distance(player.global_position, mentor.global_position) > 3.2, 1e9)
		ui.prompt("")
		if gone.call():
			return
		if _flat_distance(player.global_position, mentor.global_position) <= 3.2:
			await _offer_trials()
			ui.objective = _trials_objective()
		if graduation_requested:
			ui.marker = null
			return
		await wait(0.5)


## Every technique learned (a Hatsu sealed among them): ready for the graduation.
static func ready_to_graduate(progress: NenProgress) -> bool:
	return GraduationRecord.ready(progress)


func _trials_objective() -> String:
	if chapter.graduated:
		return "Ask Oboro anything · the valley is yours"
	if ready_to_graduate(Progress.data):
		return "Ask Oboro if you're ready" if chapter.attempts == 0 else "Ask Oboro for the bout again"
	return "Ask Oboro for your next trial"


func _offer_trials() -> void:
	mentor.face_point(player.global_position)
	mentor.gesture("talk")
	var offers := [[T.KEN, "Ken: hold Ren like a wall"], [T.SHU, "Shu: put your aura into a thing"],
		[T.EN, "En: find what I've hidden, eyes closed"], [T.IN, "In: hide your aura from eyes"],
		[T.RYU, "Ryu: move your guard where the blow lands"], [T.KO, "Ko: everything in one fist"],
		[T.HATSU, "Hatsu: an ability of your own"]]
	var labels: Array = []
	# Everything learned: the graduation (or, once it is won, a bout for its own sake).
	var ready := ready_to_graduate(Progress.data)
	if ready:
		labels.append(StoryChapterGraduation.menu_label(chapter))
	for offer: Array in offers:
		var learned := Progress.data.is_unlocked(offer[0])
		labels.append(("✓ " if learned else "") + String(offer[1]))
	labels.append("Nothing for now.")
	var pick := await ask("Well? What do you want to try?", labels)
	if ready:
		if pick == 0:
			if await StoryChapterGraduation.answer_ready(self):
				graduation_requested = true
			mentor.gesture("behind")
			return
		pick -= 1
	if pick >= offers.size():
		await say("Then go and practise. Ten while you walk. Zetsu while you sleep.")
		mentor.gesture("behind")
		return
	var technique: int = offers[pick][0]
	if technique == T.HATSU and Progress.data.is_unlocked(technique):
		await load("res://scripts/story/trial_hatsu.gd").new().rewrite(self)
	elif Progress.data.is_unlocked(technique):
		await say("You already have that one. Use it until it's boring.")
	elif not Progress.data.can_learn(technique):
		var missing: Array[String] = []
		for required: int in NenProgress.PREREQUISITES[technique]:
			if not Progress.data.is_unlocked(required):
				missing.append(NenProgress.TECHNIQUE_NAMES[required])
		await say("Not yet. You'll need %s first." % " and ".join(missing))
	else:
		await _run_trial(technique)
	mentor.gesture("behind")


## Trials live in res://scripts/story/trial_<technique>.gd (trial_ken.gd,
## trial_en.gd, trial_ryu.gd, trial_ko.gd, trial_hatsu.gd, ...): a RefCounted
## with `func run(director: StoryDirector) -> void` that teaches, tests, and
## on a pass unlocks the technique (Progress.data.unlock) before returning.
## The last one passed opens the graduation.
func _run_trial(technique: int) -> void:
	var path := "res://scripts/story/trial_%s.gd" % NenProgress.TECHNIQUE_NAMES[technique].to_lower()
	await load(path).new().run(self)
	# The finished trial no longer leads; tests look for the next one.
	if has_meta("lesson"):
		remove_meta("lesson")
	if ready_to_graduate(Progress.data) and chapter.attempts == 0 and not chapter.graduated:
		await StoryChapterGraduation.after_last_trial(self)
		graduation_requested = true


# --- Dialogue -----------------------------------------------------------------------

## A line from the mentor; returns when the player advances it.
func say(text: String, speaker := StoryMentor.NAME, kanji := StoryMentor.KANJI) -> void:
	var id := _run_id
	# A bark still on its timer would hide this line when it runs out.
	_bark_left = 0.0
	ui.dialogue.auto_advance = autoplay
	ui.dialogue.show_line(speaker, kanji, text)
	var result: Array = await ui.dialogue.advanced
	await _halt_if_stopped(id)
	temperament.dialogue(result[0], result[1])
	ui.dialogue.hide_box()


## A question with answers; returns the index picked. Holds the player still
## while choosing (the move keys pick).
func ask(text: String, options: Array) -> int:
	var id := _run_id
	_bark_left = 0.0
	ui.dialogue.auto_advance = autoplay
	ui.dialogue.auto_choice = scripted_choices.pop_front() if not scripted_choices.is_empty() else 0
	ui.dialogue.show_line(StoryMentor.NAME, StoryMentor.KANJI, text)
	await until(func() -> bool: return not ui.dialogue.typing, 30.0)
	lock_player()
	ui.dialogue.show_choices(options)
	var index: int = await ui.dialogue.chosen
	await _halt_if_stopped(id)
	ui.dialogue.hide_box()
	unlock_player()
	return index


## A passing remark that doesn't wait for the player.
func bark(text: String, seconds := 3.2) -> void:
	if ui.dialogue.showing and _bark_left <= 0.0:
		return
	ui.dialogue.auto_advance = -1.0
	ui.dialogue.show_line(StoryMentor.NAME, StoryMentor.KANJI, text)
	_bark_left = seconds
	_bark_line = ui.dialogue.line_serial


## A wanderer's bout ended (scripts/wanderers/wanderer.gd). `info`: name,
## full_name, archetype, level (0 Novice .. 2 Adept), outcome ("yielded" =
## they gave the bout, "stopped" = the player was spent, "time"), type,
## ability. Oboro remarks on it when near and nothing else is being said.
func on_wanderer_bout(info: Dictionary) -> void:
	if not active or mentor == null or not mentor.visible or player == null or _locked > 0 or has_meta("lesson") or ui == null:
		return
	if ui.dialogue.showing or _flat_distance(mentor.global_position, player.global_position) > 40.0:
		return
	var who := str(info.get("name", "them"))
	var level := int(info.get("level", 0))
	var ability := str(info.get("ability", ""))
	var lines: Array[String] = []
	match str(info.get("outcome", "")):
		"yielded":
			if level >= 2:
				lines = ["%s gave the bout to you. People walk a long way to say they've done that." % who,
					"An Adept bowed out first. Don't let it go to your head; let it go to your Ryu."]
			elif level == 1:
				lines = ["%s yielded. You read their aura before they used it. Good." % who,
					"A clean win. Now remember what it cost you."]
			else:
				lines = ["%s was still learning. So are you; be kind about it." % who]
		"stopped":
			lines = ["You emptied yourself against %s. Rest, then think about where the aura went." % who,
				"Losing to a stranger teaches faster than winning against me."]
			if not ability.is_empty():
				lines.append("%s. Hm. Next time watch it with Gyo before you walk into it." % ability)
		"time":
			lines = ["Neither of you gave ground. That's a bout worth remembering.",
				"%s will remember you, too." % who]
	if lines.is_empty():
		return
	bark(lines.pick_random(), 4.5)


# --- Player control -----------------------------------------------------------------

## Holds the player in place (stacked: every lock needs an unlock). Pushes and
## the story poses still move them; Nen input is the story's to read.
func lock_player() -> void:
	_locked += 1
	if _locked == 1:
		_face_yaw = NAN
		player.take_movement(_held_mover)
		nen.read_input = false


func unlock_player() -> void:
	_locked = maxi(0, _locked - 1)
	if _locked == 0:
		player.release_movement(_held_mover)
		nen.read_input = not lesson_input


func is_locked() -> bool:
	return _locked > 0


## Lets go of every lock and story pose: the player walks free.
func free_player() -> void:
	lesson_input = false
	_locked = 1
	unlock_player()
	for key: String in _body_targets:
		_body_targets[key] = 0.0


## A shove: `velocity` (m/s, horizontal) decaying at `decay` per second.
func push_player(velocity: Vector3, decay: float) -> void:
	_push = velocity
	_push_decay = decay


func face_player_toward(point: Vector3) -> void:
	var d := point - player.global_position
	_face_yaw = atan2(d.x, d.z)


func _held_mover(delta: float) -> void:
	var p := player
	if p.is_on_floor():
		p.velocity.y = -0.5
	else:
		p.velocity.y -= 20.0 * delta
	_push = _push.move_toward(Vector3.ZERO, _push_decay * delta)
	p.velocity.x = _push.x
	p.velocity.z = _push.z
	p.move_and_slide()
	if not is_nan(_face_yaw):
		p.face(lerp_angle(p.visual.rotation.y, _face_yaw, 1.0 - exp(-6.0 * delta)))
	var sit: float = _smooth(_body_weights.seiza)
	var kneel: float = _smooth(_body_weights.collapse)
	p.set_body_pose(0.0, Vector3.DOWN * (StoryPoses.SEIZA_DROP * sit + 0.32 * kneel))


## Eases a story pose on the player ("seiza", "post", "brace", "collapse").
func set_body(pose_name: String, weight: float) -> void:
	_body_targets[pose_name] = weight


func _player_overlay(pose: ProceduralPose, delta: float) -> void:
	for key: String in _body_targets:
		var rate := 2.2 if key in ["seiza", "collapse"] else 6.0
		_body_weights[key] = lerpf(_body_weights[key], _body_targets[key], 1.0 - exp(-rate * delta))
	StoryPoses.seiza(pose, _smooth(_body_weights.seiza), sin(Time.get_ticks_msec() * 0.001 * 1.1))
	StoryPoses.post(pose, _smooth(_body_weights.post), post_sway)
	StoryPoses.brace(pose, _smooth(_body_weights.brace))
	StoryPoses.collapse(pose, _smooth(_body_weights.collapse))


# --- Camera ---------------------------------------------------------------------------

## Eases the camera rig to a framing until release_camera().
func frame(yaw: float, pitch_deg: float, distance: float, height := 1.5) -> void:
	var rig := player.camera_rig
	if not _camera_driven:
		var now := {"yaw": rig.yaw, "pitch": rig.pitch, "distance": rig.distance, "height": rig.height_offset}
		# Still easing back from the last framing: keep the player's own values.
		if _camera_releasing <= 0.0:
			_camera_saved = now
		_camera_now = now
		_camera_releasing = 0.0
		_camera_driven = true
	_camera_target = {"yaw": yaw, "pitch": deg_to_rad(pitch_deg), "distance": distance, "height": height}


## Frames `subject` (the player) looking toward `focus`, swung `side_deg`
## around to the side.
func frame_between(subject: Vector3, focus: Vector3, side_deg: float, pitch_deg: float, distance: float, height := 1.5) -> void:
	var d := focus - subject
	frame(atan2(-d.x, -d.z) + deg_to_rad(side_deg), pitch_deg, distance, height)


func release_camera() -> void:
	if not _camera_driven:
		return
	var rig := player.camera_rig
	_camera_target = {"yaw": rig.yaw, "pitch": _camera_now.pitch, "distance": _camera_saved.distance, "height": _camera_saved.height}
	_camera_driven = false
	_camera_releasing = 1.2


var _camera_releasing := 0.0


func _update_camera(delta: float) -> void:
	var rig := player.camera_rig
	if not _camera_driven and _camera_releasing <= 0.0:
		return
	var k := 1.0 - exp(-_camera_sharpness * delta)
	_camera_now.yaw = lerp_angle(_camera_now.yaw, _camera_target.yaw, k)
	for key: String in ["pitch", "distance", "height"]:
		_camera_now[key] = lerpf(_camera_now[key], _camera_target[key], k)
	if _camera_releasing > 0.0:
		_camera_releasing -= delta
		# Hand the look back to the player: only distance and height still ease.
		rig.distance = _camera_now.distance
		rig.height_offset = _camera_now.height
		if _camera_releasing <= 0.0:
			rig.distance = _camera_saved.distance
			rig.height_offset = _camera_saved.height
		return
	rig.set_view(_camera_now.yaw, _camera_now.pitch)
	rig.distance = _camera_now.distance
	rig.height_offset = _camera_now.height


# --- World ---------------------------------------------------------------------------

## Puts `node` into the scene for the beat running now; if the story stops
## first (free training) it is freed with it. Returns `node`.
func add_prop(node: Node) -> Node:
	get_tree().current_scene.add_child(node)
	for i in range(_props.size() - 1, -1, -1):
		if not is_instance_valid(_props[i]):
			_props.remove_at(i)
	_props.append(node)
	return node


func _free_props() -> void:
	for node in _props:
		if is_instance_valid(node):
			node.queue_free()
	_props.clear()


## Flattens the grass outward from `at` (the vegetation's Ren burst).
func grass_burst(at: Vector3, strength: float) -> void:
	var vegetation := get_tree().current_scene.get_node_or_null(^"Vegetation")
	if vegetation == null:
		return
	if vegetation.has_method("burst_at"):
		vegetation.burst_at(at, strength)
	elif "_burst_age" in vegetation:
		vegetation.set("_burst_origin", Vector2(at.x, at.z))
		vegetation.set("_burst_strength", clampf(strength, 0.3, 1.0))
		vegetation.set("_burst_age", 0.0)


## A walking route between two points on the valley floor that keeps off the
## dojo posts and the long south wall.
func _route(from: Vector3, to: Vector3) -> Array:
	var points: Array = []
	# Around the east end of the south wall when crossing it.
	if (from.z > 22.5) != (to.z > 22.5) and (absf(from.x) < 11.5 or absf(to.x) < 11.5):
		points.append(Vector3(11.8, 0, 22.0))
	# Past the dojo on its south side.
	if (from.x > 6.0 or to.x > 6.0) and minf(from.x, to.x) < 6.0 and maxf(from.z, to.z) > 4.0:
		points.append(Vector3(4.6, 0, 17.6))
	points.append(to)
	return points


func _show_hud(panels: bool, controls: bool) -> void:
	if _hud == null:
		return
	var panel_node := _hud.get_node_or_null(^"Panels") as CanvasItem
	var controls_node := _hud.get_node_or_null(^"Controls") as CanvasItem
	if panel_node:
		panel_node.visible = panels
	if controls_node:
		controls_node.visible = controls


## Shows the aura panels once the nodes are open (called by the lessons).
func show_aura_hud(on: bool) -> void:
	_show_hud(on, false)


# --- Frame ------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if player == null:
		return
	_update_camera(delta)
	if _rumble > 0.0:
		var trauma: float = player.camera_rig.get("_trauma")
		player.camera_rig.add_trauma(maxf(0.0, sqrt(_rumble) - trauma))
	if _bark_left > 0.0:
		_bark_left -= delta
		# Only take down our own remark: someone else (a wanderer) may have
		# spoken into the shared box since.
		if _bark_left <= 0.0 and ui.dialogue.line_serial == _bark_line:
			ui.dialogue.hide_box()
	if _hud and active:
		# Cinematics and the focused exercises (their own gauges) hide the HUD.
		var cinematic := ui.cinematic_target > 0.5 or ui.fade > 0.5
		var talking := ui.dialogue.showing and _bark_left <= 0.0
		_hud.visible = not cinematic and not talking and ui.gauges.mode == StoryGauges.Mode.NONE
		var panels := _hud.get_node_or_null(^"Panels") as Control
		ui.hud_clearance = 0.0
		if _hud.visible and panels and panels.visible:
			ui.hud_clearance = ui.get_viewport().get_visible_rect().size.y - panels.get_global_rect().position.y


func _physics_process(delta: float) -> void:
	if not active or player == null or not _watch or is_locked():
		return
	var speed := player.planar_velocity.length()
	temperament.sample_movement(delta, speed, Input.is_action_pressed("sprint"), Input.is_action_pressed("walk"))
	var p := player.global_position
	_journey_length += Vector2(p.x - _last_position.x, p.z - _last_position.z).length()
	_journey_time += delta
	_last_position = p
	# Unusual play, for the rare Specialist.
	if player.camera_rig.pitch > deg_to_rad(25.0):
		_sky_time += delta
		if _sky_time > 8.0:
			temperament.odd("watched the clouds")
	else:
		_sky_time = maxf(0.0, _sky_time - delta)
	var yaw := player.camera_rig.yaw
	_spin += absf(angle_difference(_last_yaw, yaw))
	_last_yaw = yaw
	if _spin > TAU * 8.0:
		temperament.odd("spun in circles")
		_spin = 0.0
	if p.y > 2.6:
		temperament.odd("climbed up high")
	if Vector2(p.x, p.z).length() > 46.0 and not temperament.oddities.has("wandered off"):
		# Exploring past the valley's edge: a mild detour habit, and one oddity.
		temperament.lean(NenType.Type.TRANSMUTER, 0.4, "explored the edges")
		temperament.odd("wandered off")
	var hanging := player.ledge.state == LedgeClimber.State.HANGING
	if hanging and not _was_hanging:
		temperament.grabbed_ledge()
	_was_hanging = hanging
	if mentor and Input.is_action_just_pressed("attack") and _flat_distance(p, mentor.global_position) < 2.0:
		temperament.odd("swung at the teacher")


func _unhandled_input(event: InputEvent) -> void:
	if not active or not _watch:
		return
	if event.is_action_pressed("interact") and not ui.dialogue.showing:
		var now := Time.get_ticks_msec() * 0.001
		_press_times.append(now)
		while not _press_times.is_empty() and now - _press_times[0] > 2.0:
			_press_times.pop_front()
		if _press_times.size() >= 3:
			temperament.spam_press()


func _start_journey() -> void:
	_journey_from = player.global_position
	_journey_length = 0.0
	_journey_time = 0.0
	_last_position = player.global_position


func _end_journey() -> void:
	temperament.journey(_journey_length, _flat_distance(_journey_from, player.global_position), _journey_time)


# --- Helpers -----------------------------------------------------------------------------

func wait(seconds: float) -> void:
	var id := _run_id
	await get_tree().create_timer(seconds * pace).timeout
	await _halt_if_stopped(id)


## The next rendered frame, for a beat's (or a lesson's) own per-frame loop:
## a story stopped or restarted meanwhile parks the loop here instead of
## letting it carry on into the next run.
func next_frame() -> void:
	var id := _run_id
	await get_tree().process_frame
	await _halt_if_stopped(id)


## A story that was stopped (free training) never resumes: its coroutines park
## here at their next wait instead of carrying on with a scene that's gone.
## The same once a new run has begun since `id` (the run the coroutine
## belongs to): the dialogue's signals and the timers are shared, and a line
## of the new run would otherwise wake a stale beat inside it (a stopped
## beat's say() resuming mid-trial, taking the player and the box over).
signal _never

func _halt_if_stopped(id := -1) -> void:
	if not active or (id >= 0 and id != _run_id):
		await _never


## True on the frame `action` goes down, for code polling once a frame from a
## coroutine (robust where is_action_just_pressed can miss a frame).
func tapped(action: StringName) -> bool:
	var now := Input.is_action_pressed(action)
	var was: bool = _held_actions.get(action, false)
	_held_actions[action] = now
	return now and not was


var _held_actions := {}


## Waits until `condition` is true (or `timeout` seconds pass).
func until(condition: Callable, timeout: float) -> void:
	var id := _run_id
	var waited := 0.0
	while not condition.call() and waited < timeout:
		await get_tree().process_frame
		waited += get_process_delta_time()
		if not active or id != _run_id:
			await _never


## Waits for the progression's unlock scroll (if one is playing) to finish.
func await_unlock_moment() -> void:
	await wait(0.4)
	var reveal: Node = null
	for node in get_tree().root.find_children("*", "ProgressUnlockReveal", true, false):
		reveal = node
	if reveal == null or not reveal.has_method("is_playing"):
		await wait(2.0)
		return
	await until(func() -> bool: return not reveal.is_playing(), 12.0)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
