class_name StoryTrialRyu
extends RefCounted
## Ryu: on the dojo mat, squared up to Tsumugi (Oboro's other apprentice).
## She throws slowly, with long readable tells: her lead hand goes for the
## head, her rear hand drives into the body, her hips turn for a low kick to
## the lead leg. The apprentice stands their ground and moves most of their
## aura to where the blow will land before it lands: the move keys pick the
## place (up = head, left / right = body, down = the lead leg). A round
## counts when the struck region is clearly thicker than the rest at contact.
## Four of six; otherwise Oboro has her go again, a touch slower.
##
## Ryu isn't learned yet, so for the trial the flow is let move (the stats
## stay a novice's: slow and partial), and the trial reads the keys itself.

const T := NenProgress.Technique
const R := AuraFlow.Region
const Move := OpponentBrain.Move

const PLAYER_SPOT := Vector3(13.3, 0, 13.4)
const PARTNER_SPOT := Vector3(14.65, 0, 13.4)
const MENTOR_SPOT := Vector3(13.9, 0, 15.15)
const ROUNDS := 6
const NEEDED := 4
## Struck region's density over what it would be with Ryu off, at contact.
const ENOUGH := 1.25
## Tell length (s) per round; later attempts are a little slower.
const TELLS := [1.25, 1.15, 1.05, 0.95, 0.9, 0.85]
## The blows of each attempt (move, zone); she always means the same thing
## by the same move, so the tell is honest.
const SETS := [
	[[Move.JAB, R.HEAD], [Move.HEAVY, R.TORSO], [Move.KICK, R.LEFT_LEG], [Move.HEAVY, R.TORSO], [Move.JAB, R.HEAD], [Move.KICK, R.LEFT_LEG]],
	[[Move.KICK, R.LEFT_LEG], [Move.JAB, R.HEAD], [Move.HEAVY, R.TORSO], [Move.JAB, R.HEAD], [Move.KICK, R.LEFT_LEG], [Move.HEAVY, R.TORSO]],
	[[Move.HEAVY, R.TORSO], [Move.KICK, R.LEFT_LEG], [Move.JAB, R.HEAD], [Move.KICK, R.LEFT_LEG], [Move.HEAVY, R.TORSO], [Move.JAB, R.HEAD]],
]

var d: StoryDirector
var partner: SparringPartner
## Where the apprentice is sending their aura (-1 = even Ten). Read by the test.
var guard := -1
## The blow in the air (zone, -1 = none) and how each round went.
var incoming := -1
var outcomes: Array[bool] = []
var _result: DamageModel.Result
var _resolved := false
var _overlay_on := false


func run(director: StoryDirector) -> void:
	d = director
	d.set_meta("lesson", self)
	var player := d.player
	var mentor := d.mentor
	var nen := d.nen
	partner = d.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	mentor.aura.sight = 1.0
	d.show_aura_hud(true)
	if partner == null:
		await d.say("Ryu needs someone to hit you, and there's nobody here today. Another time.")
		d.remove_meta("lesson")
		return
	if d.resumed():
		mentor.place(MENTOR_SPOT, PI)
		partner.reset_to(PARTNER_SPOT, -PI * 0.5)
	else:
		mentor.gesture("talk")
		await d.say("Ryu. Good. For that you need someone to hit you. Tsumugi! Come here.")
		mentor.gesture("")
		mentor.walk_to(d._route(mentor.global_position, MENTOR_SPOT))
		partner.walk_to(PARTNER_SPOT)
	d.ui.objective = "Stand across from Tsumugi"
	d.ui.marker = PLAYER_SPOT + Vector3.UP * 0.3
	await d.until(func() -> bool: return not mentor.is_walking() and not partner.is_walking(), 40.0)
	mentor.face_point(PLAYER_SPOT.lerp(PARTNER_SPOT, 0.5))
	await d.until(func() -> bool: return StoryDirector._flat_distance(player.global_position, PLAYER_SPOT) < 1.0, 600.0)
	d.ui.objective = ""
	d.ui.marker = null
	d.lock_player()
	d.lesson_input = true
	player.combat.guarding = false
	d.face_player_toward(PARTNER_SPOT)
	partner.begin_drill(player, PARTNER_SPOT, 1.3)
	d.frame_between(player.global_position, partner.global_position, -64.0, -6.0, 3.4, 1.4)
	mentor.gesture("talk")
	await d.say("This is Tsumugi. She came up the valley two winters before you did. She's going to hit you. Slowly, and not hard.")
	await d.say("Pleased to meet you. I'll go slowly. Mostly.", SparringPartner.NAME, SparringPartner.KANJI)
	await d.say("Your Ten covers you evenly. In a fight even is wasteful: you know where the blow is going before it gets there, so the aura should be there first. Moving it is Ryu.")
	await d.say("Watch her, not her fist. The lead hand goes for your head, the rear hand drives into your body, and when her hips turn it's your leg.")
	await d.say("{move_forward} sends your aura up into your head. {move_left} or {move_right} into your body. {move_back} down into your lead leg. Don't move your feet. Move what's around them.")
	await d.say("If you can't read her, look with {gyo}. Her aura gets to her fist before her fist moves.")
	mentor.gesture("behind")

	var passed := false
	var attempt := 0
	_set_overlay(true)
	while not passed:
		attempt += 1
		outcomes.clear()
		d.ui.gauges.mode = StoryGauges.Mode.ROUNDS
		d.ui.gauges.caption = "move your aura where the blow lands"
		d.ui.gauges.rounds_total = ROUNDS
		d.ui.gauges.rounds_ok.clear()
		var blows: Array = SETS[(attempt - 1) % SETS.size()]
		for round in ROUNDS:
			var ok := await _round(blows[round][0], blows[round][1], TELLS[round] + 0.12 * (attempt - 1))
			outcomes.append(ok)
			d.ui.gauges.rounds_ok.append(ok)
		var correct := outcomes.count(true)
		passed = correct >= NEEDED
		print("[story] ryu trial attempt %d: %d/%d" % [attempt, correct, ROUNDS])
		d.ui.gauges.mode = StoryGauges.Mode.NONE
		_set_guard(-1)
		if not passed:
			mentor.nod("headShake")
			mentor.gesture("talk")
			await d.say("You're watching her fist. By the time the fist moves it's too late. Watch her shoulders and her hips. Again.")
			mentor.gesture("behind")
	_set_overlay(false)
	d.ui.prompt("")
	d.lesson_input = false
	if nen.flow.gyo:
		nen.flow.gyo = false
	nen.flow.clear_ryu()
	partner.end_drill()
	Progress.data.unlock(T.RYU)
	Progress.data.train(T.RYU, NenProgress.Quality.CONTROL, 0.8, 20.0)
	nen.flow.ryu_enabled = nen.knows(T.RYU)
	player.combat.health = player.combat.max_health
	await d.await_unlock_moment()
	mentor.gesture("talk")
	mentor.nod("agree")
	await d.say("That's Ryu. Now you've felt it standing still. In a real fight you'll be moving, and so will she, and nobody will tell you where it's going.")
	await d.say("Spar with her when you like. She's always on the mat.", StoryMentor.NAME, StoryMentor.KANJI)
	mentor.gesture("behind")
	d.release_camera()
	d.free_player()
	d.remove_meta("lesson")


## One blow: she shows it, the apprentice moves their aura, it lands.
## Returns whether the struck region was covered in time.
func _round(move: int, zone: int, tell: float) -> bool:
	var tree := d.get_tree()
	var player := d.player
	var nen := d.nen
	# A moment at rest first: aura back to even, guard back to nowhere.
	_set_guard(-1)
	player.combat.health = player.combat.max_health
	var settle := 0.0
	while settle < 1.1:
		await tree.process_frame
		settle += d.get_process_delta_time()
		_frame_input()
	_resolved = false
	_result = null
	incoming = zone
	if not partner.strike_resolved.is_connected(_on_resolved):
		partner.strike_resolved.connect(_on_resolved)
	partner.throw(move, zone, tell)
	var waited := 0.0
	while not _resolved and waited < tell + 2.5:
		await tree.process_frame
		var delta := d.get_process_delta_time()
		waited += delta
		_frame_input()
		d.ui.gauges.countdown = clampf(1.0 - waited / (tell + 0.25), 0.0, 1.0)
	d.ui.gauges.countdown = 0.0
	incoming = -1
	var ok := false
	var note := ""
	if _result == null:
		note = "She pulled it. Again."
	else:
		var rest := _rest_density(nen.flow)
		var covered := _result.defender_density / maxf(rest, 0.01)
		ok = covered >= ENOUGH
		if ok:
			note = ["There.", "Good. It was waiting for her.", "Yes. Before, not after."][randi() % 3]
		elif guard == -1:
			note = "Nothing moved. Pick a place."
		elif guard != _result.region and not (guard == R.LEFT_LEG and _result.region == R.RIGHT_LEG):
			note = {R.HEAD: "She went high.", R.TORSO: "Body. She went to the body.", R.LEFT_LEG: "Low. Her hips told you."}.get(_result.region, "Wrong place.")
		else:
			note = "Right place, too late."
		print("[story] ryu round: zone=%s guard=%s density=%.2f rest=%.2f -> %s" % [AuraFlow.REGION_NAMES.get(zone, "?"),
			AuraFlow.REGION_NAMES.get(guard, "none"), _result.defender_density, rest, ok])
	if ok:
		StorySounds.play(&"bell_small", -12.0)
	d.bark(note, 1.5)
	# Let the hit settle before the next one.
	var after := 0.0
	while after < 0.9:
		await tree.process_frame
		after += d.get_process_delta_time()
		_frame_input()
	return ok


func _on_resolved(result: DamageModel.Result, _target: int, _move: int) -> void:
	_result = result
	_resolved = true


## Reads the keys the trial owns while the player is held: where the aura
## goes, and Gyo (learned, but the controller isn't reading input now).
func _frame_input() -> void:
	var nen := d.nen
	nen.flow.ryu_enabled = true
	if Input.is_action_pressed("move_forward"):
		_set_guard(R.HEAD)
	elif Input.is_action_pressed("move_back"):
		_set_guard(R.LEFT_LEG)
	elif Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right"):
		_set_guard(R.TORSO)
	if d.tapped(&"gyo") and nen.knows(T.GYO):
		nen.flow.gyo = not nen.flow.gyo
	# Held in place, the player's combat doesn't run: keep the hands up.
	d.player.animator.pose.fight = 1.0
	d.player.animator.pose.guard = 0.0
	d.ui.prompt(_prompt_text())


func _set_guard(region: int) -> void:
	if region == guard:
		return
	guard = region
	if region < 0:
		d.nen.flow.clear_ryu()
	else:
		d.nen.flow.set_ryu(region, 1.0)


func _prompt_text() -> String:
	var place: String = {R.HEAD: "head", R.TORSO: "body", R.LEFT_LEG: "lead leg"}.get(guard, "even")
	return "{move_forward} head  ·  {move_left} body  ·  {move_back} lead leg      aura: %s" % place


## What a region's density would be with the aura even: intensity, less what
## Gyo has drawn into the eyes.
static func _rest_density(flow: AuraFlow) -> float:
	var eyes: float = flow.share[R.EYES] - AuraFlow.BASE_SHARE[R.EYES]
	return flow.intensity * (1.0 - maxf(0.0, eyes))


## A small layer on the player while the trial holds them: weight settles
## onto the leg that's guarded, the chin tucks for the head.
func _set_overlay(on: bool) -> void:
	var pose := d.player.animator.pose
	if on and not _overlay_on:
		pose.add_overlay(_overlay)
		_overlay_on = true
	elif not on and _overlay_on:
		pose.remove_overlay(_overlay)
		_overlay_on = false


var _lean := Vector3.ZERO

func _overlay(p: ProceduralPose, delta: float) -> void:
	var want := Vector3(1.0 if guard == R.HEAD else 0.0, 1.0 if guard == R.TORSO else 0.0, 1.0 if guard == R.LEFT_LEG else 0.0)
	_lean = _lean.lerp(want, 1.0 - exp(-10.0 * delta))
	# Head: chin down behind the shoulders.
	p.add_rotation("Neck", Vector3.RIGHT, 9.0 * _lean.x)
	p.add_rotation("Head", Vector3.RIGHT, 6.0 * _lean.x)
	# Body: a little curl over the middle, as if to take it.
	p.add_rotation("Spine", Vector3.RIGHT, 6.0 * _lean.y)
	p.add_rotation("Spine1", Vector3.RIGHT, 4.0 * _lean.y)
	# Lead leg: weight onto it, knee bent.
	p.add_rotation("LeftUpLeg", Vector3.RIGHT, -10.0 * _lean.z)
	p.add_rotation("LeftLeg", Vector3.RIGHT, 14.0 * _lean.z)
	p.add_crouch(6.0 * _lean.z)
