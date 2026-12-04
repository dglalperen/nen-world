class_name StoryTrialKen
extends RefCounted
## Ken: at the sparring dummy on the dojo mat. Oboro sets it swinging at the
## apprentice and asks for Ren held still, as a wall, while it hits. Every
## blow that lands inside Ken counts; a blow taken bare is felt (and shown).
## A novice's Ken lasts seconds: when it gives out, Ten, breathe, and raise
## it again once the body allows. NEEDED blows inside Ken: Ken is learned.
##
## Until it is learned the trial reads the Ken input itself ({ken}, or guard
## plus {ren}; {ren} alone or {ken} again lets it go).

const NEEDED := 5
## The dummy swings a little more often than in free sparring.
const SPAR_INTERVAL := Vector2(1.3, 2.0)
## Where the apprentice stands, in front of the dummy (m along its facing).
const STAND_OFF := 1.35

var d: StoryDirector
var dummy: Node3D
## Blows taken inside Ken / bare, and the longest unbroken Ken (s).
var held_blows := 0
var bare_blows := 0
var longest := 0.0
var _hold := 0.0
var _broke := false
var _interval := Vector2.ZERO


func run(director: StoryDirector) -> void:
	d = director
	d.set_meta("lesson", self)
	var player := d.player
	var mentor := d.mentor
	var nen := d.nen
	mentor.aura.sight = 1.0
	d.show_aura_hud(true)
	dummy = _nearest_dummy(StoryDirector.GYO_MENTOR)
	if dummy == null:
		await d.say("Ken needs something to hit you with, and every training post is gone. Ask me again when there is one.")
		d.remove_meta("lesson")
		return
	var spot := dummy.global_position + _forward(dummy) * STAND_OFF
	spot.y = 0.0
	var watch := dummy.global_position + _forward(dummy) * 1.1 + _side(dummy) * 2.4
	watch.y = 0.0
	if d.resumed():
		mentor.place(watch, 0.0)
	else:
		mentor.gesture("talk")
		await d.say("Ken. Come to the dummy. The one that hits back.")
		mentor.gesture("")
		mentor.walk_to(d._route(mentor.global_position, watch))
	d.ui.objective = "Stand in front of the sparring dummy"
	d.ui.marker = spot + Vector3.UP * 0.3
	await d.until(func() -> bool: return not mentor.is_walking(), 60.0)
	mentor.face_point(spot)
	await d.until(func() -> bool: return StoryDirector._flat_distance(player.global_position, spot) < 1.0, 600.0)
	d.ui.objective = ""
	d.ui.marker = null
	d.lock_player()
	d.lesson_input = true
	d.face_player_toward(dummy.global_position)
	d.frame_between(player.global_position, mentor.global_position, 28.0, -4.0, 2.8, 1.5)
	mentor.gesture("talk")
	await d.say("Ren pushes aura out. It's loud and it's brief. Ken is the same push, held — not a flare, a wall. Even, all the way round.")
	await d.say("Raise it with {ken}, or guard and {ren} together. Let it go with {ren}. Don't push harder; push longer.")
	await d.say("It costs, and it tires you in a way Ten doesn't. You'll last seconds. Everybody does, at first.")
	await d.say("When it gives out, step back into Ten and breathe. Then put it up again. I want to see it take %d blows." % NEEDED)
	mentor.gesture("behind")
	if nen.aura.mode != AuraState.Mode.TEN and not nen.ken_active:
		nen.aura.set_mode(AuraState.Mode.TEN)
	_interval = dummy.get(&"spar_interval")
	dummy.set(&"spar_interval", SPAR_INTERVAL)
	dummy.connect(&"spar_strike", _on_spar_strike)
	nen.ken_broke.connect(_on_ken_broke)
	d.release_camera()
	d.frame_between(player.global_position, dummy.global_position, -40.0, -8.0, 3.2, 1.4)
	d.ui.gauges.mode = StoryGauges.Mode.ROUNDS
	d.ui.gauges.caption = "blows taken inside Ken"
	d.ui.gauges.rounds_total = NEEDED
	d.ui.gauges.rounds_ok.clear()
	dummy.call(&"start_sparring", player)
	# Stopped mid-drill (free training): the drill parks for good, so the
	# dummy stops swinging and gets its own pace back here.
	d.story_stopped.connect(_end_drill, CONNECT_ONE_SHOT)
	await _drill()
	if d.story_stopped.is_connected(_end_drill):
		d.story_stopped.disconnect(_end_drill)
	_end_drill()
	d.ui.gauges.mode = StoryGauges.Mode.NONE
	d.ui.prompt("")
	await d.wait(1.0)
	await _after_bark()
	nen.set_ken(false)
	d.lesson_input = false
	print("[story] ken trial: %d blows in Ken, %d bare, longest hold %.1f s" % [held_blows, bare_blows, longest])
	Progress.data.unlock(NenProgress.Technique.KEN)
	Progress.data.train(NenProgress.Technique.KEN, NenProgress.Quality.QUANTITY, 0.8, 15.0)
	await d.await_unlock_moment()
	d.frame_between(player.global_position, mentor.global_position, 20.0, -3.0, 2.4, 1.6)
	mentor.face_point(player.global_position)
	mentor.gesture("talk")
	mentor.nod("agree")
	if bare_blows == 0:
		await d.say("Not one landed on bare Ten. Good. Now do it for longer than %d seconds." % maxi(1, roundi(longest)))
	else:
		await d.say("%d of them found you bare. Feel the difference? That's what Ken is for." % bare_blows)
	await d.say("Hold it every day until it's boring. The seconds turn into minutes. That's the whole secret, and nobody likes it.")
	d.release_camera()
	d.free_player()
	d.remove_meta("lesson")


## The dummy back to itself: no more swings, its own pace, our hooks off.
func _end_drill() -> void:
	if dummy == null or not is_instance_valid(dummy):
		return
	if dummy.is_connected(&"spar_strike", _on_spar_strike):
		dummy.disconnect(&"spar_strike", _on_spar_strike)
	if d.nen.ken_broke.is_connected(_on_ken_broke):
		d.nen.ken_broke.disconnect(_on_ken_broke)
	dummy.call(&"stop_sparring")
	dummy.set(&"spar_interval", _interval)


## Until NEEDED blows have landed inside Ken: reads the Ken input, prompts,
## and times the holds.
func _drill() -> void:
	var nen := d.nen
	while held_blows < NEEDED:
		await d.next_frame()
		var delta := d.get_process_delta_time()
		_read_ken()
		if nen.ken_active:
			_hold += delta
			longest = maxf(longest, _hold)
		else:
			_hold = 0.0
		var spent := nen.aura.ken_fatigue >= AuraState.KEN_RESTART
		if nen.ken_active:
			d.ui.prompt("")
		elif spent:
			d.ui.prompt("Ken spent — Ten, and breathe")
		else:
			d.ui.prompt("{ken} Ken  ·  or guard + {ren}")


## Ken, read by the trial until it is learned.
func _read_ken() -> void:
	var nen := d.nen
	var guard := Input.is_action_pressed(&"guard")
	var ken_tap := d.tapped(&"ken")
	var ren_tap := d.tapped(&"ren")
	if nen.ken_active:
		if ken_tap or (ren_tap and not guard):
			nen.set_ken(false)
	elif ken_tap or (ren_tap and guard):
		if nen.aura.mode != AuraState.Mode.TEN and nen.aura.mode != AuraState.Mode.REN:
			nen.aura.set_mode(AuraState.Mode.TEN)
		if not nen.set_ken(true):
			d.bark("Not yet. Breathe first.", 1.4)


func _on_spar_strike(result: DamageModel.Result, _high: bool) -> void:
	if result == null:
		return
	if d.nen.ken_active:
		held_blows += 1
		d.ui.gauges.rounds_ok.append(true)
		StorySounds.play(&"bell_small", -14.0)
		if held_blows < NEEDED:
			d.bark(["One.", "Two. Even — don't flare.", "Three.", "Four. Hold.", ""][mini(held_blows - 1, 4)], 1.2)
	else:
		bare_blows += 1
		d.bark("That one you felt. Ken first, then the blow.", 1.8)


func _on_ken_broke() -> void:
	_broke = true
	d.bark("There it goes. Ten. Breathe. Again when you can.", 2.2)


## Lets a passing remark run out before the next line: the director hides
## the box when a bark's time is up, which would swallow a line said over it.
func _after_bark() -> void:
	await d.until(func() -> bool: return float(d.get(&"_bark_left")) <= 0.0, 6.0)


## The training dummy nearest `point`.
func _nearest_dummy(point: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for node in d.get_tree().get_nodes_in_group(&"training_dummy"):
		var dummy_node := node as Node3D
		if dummy_node == null:
			continue
		var distance := StoryDirector._flat_distance(dummy_node.global_position, point)
		if distance < best_d:
			best_d = distance
			best = dummy_node
	return best


static func _forward(node: Node3D) -> Vector3:
	var f := node.global_basis.z
	f.y = 0.0
	return f.normalized()


static func _side(node: Node3D) -> Vector3:
	var s := node.global_basis.x
	s.y = 0.0
	return s.normalized()
