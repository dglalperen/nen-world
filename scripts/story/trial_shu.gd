class_name StoryTrialShu
extends RefCounted
## Shu: a breaking stand on the dojo mat, three pine boards across two stone
## pillars. Oboro hands over a bamboo stave and asks for the boards. Bare, the
## stave snaps on the first board (wood is wood). Then again, with Ten spread
## into the stave ({shu}): the coat has to settle all the way to the tip
## before the blow, or it snaps all the same. All three boards with the stave
## whole: Shu is learned.
##
## Until it is learned the trial reads Shu itself ({shu}, or guard + {ten_toggle}).

## At the far edge of the mat, clear of the dummies and the sparring partner.
const STAND := Vector3(12.6, 0, 5.7)
## Where the apprentice starts (facing the stand) and where Oboro watches from.
const PLAYER_SPOT := Vector3(12.6, 0, 7.1)
const MENTOR_SPOT := Vector3(14.9, 0, 6.6)

var d: StoryDirector
var stand: HeldObjectStack
var stave: HeldObject
## Staves snapped (bare and coated); cleared once all boards went with the
## stave whole.
var snapped := 0
var cleared := false


func run(director: StoryDirector) -> void:
	d = director
	d.set_meta("lesson", self)
	var player := d.player
	var mentor := d.mentor
	var nen := d.nen
	mentor.aura.sight = 1.0
	d.show_aura_hud(true)
	_build_stand()
	if d.resumed():
		mentor.place(MENTOR_SPOT, 0.0)
	else:
		mentor.gesture("talk")
		await d.say("Shu. There's a stand on the mat. Come and break something.")
		mentor.gesture("")
		mentor.walk_to(d._route(mentor.global_position, MENTOR_SPOT))
	d.ui.objective = "Go to the breaking stand"
	d.ui.marker = PLAYER_SPOT + Vector3.UP * 0.3
	await d.until(func() -> bool: return not mentor.is_walking(), 60.0)
	mentor.face_point(PLAYER_SPOT)
	await d.until(func() -> bool: return StoryDirector._flat_distance(player.global_position, PLAYER_SPOT) < 1.2, 600.0)
	d.ui.objective = ""
	d.ui.marker = null
	d.lock_player()
	d.lesson_input = true
	d.face_player_toward(mentor.global_position)
	d.frame_between(player.global_position, mentor.global_position, 24.0, -4.0, 2.6, 1.5)
	if nen.aura.mode != AuraState.Mode.TEN and nen.aura.mode != AuraState.Mode.REN:
		nen.aura.set_mode(AuraState.Mode.TEN)
	mentor.gesture("palm")
	await d.say("Take this. Bamboo. Light, and it breaks if you look at it wrong.")
	_hand_stave()
	mentor.gesture("talk")
	await d.say("Three boards. Hit them with it. Go on.")
	mentor.gesture("behind")
	d.release_camera()
	d.unlock_player()
	d.face_player_toward(STAND)
	# Bare: it snaps.
	d.ui.prompt("{attack} strike the boards")
	await d.until(func() -> bool: return snapped > 0 or stand.remaining == 0, 1e9)
	d.ui.prompt("")
	await d.wait(0.9)
	d.lock_player()
	d.frame_between(player.global_position, mentor.global_position, 24.0, -4.0, 2.6, 1.5)
	mentor.face_point(player.global_position)
	mentor.gesture("talk")
	if snapped > 0:
		await d.say("Snapped. Of course it did. Wood is wood, and boards are boards.")
	else:
		await d.say("Hm. Strong arm. The stave won't always be so lucky.")
	await d.say("Now do what you do with your body every waking minute: Ten. Only spread it into the stave as if it were your arm. That's Shu.")
	await d.say("{shu}, or guard and {ten_toggle} together. Watch the coat creep to the tip. Strike before it's there and you'll snap another.")
	stand.restack()
	_hand_stave()
	mentor.gesture("behind")
	d.release_camera()
	d.unlock_player()
	d.face_player_toward(STAND)
	d.ui.gauges.mode = StoryGauges.Mode.ROUNDS
	d.ui.gauges.caption = "boards broken with the stave whole"
	d.ui.gauges.rounds_total = stand.board_count
	d.ui.gauges.rounds_ok.clear()
	await _coated()
	d.ui.gauges.mode = StoryGauges.Mode.NONE
	d.ui.prompt("")
	d.lesson_input = false
	print("[story] shu trial: through with %d snapped staves" % snapped)
	await d.wait(0.8)
	await _after_bark()
	d.lock_player()
	Progress.data.unlock(NenProgress.Technique.SHU)
	Progress.data.train(NenProgress.Technique.SHU, NenProgress.Quality.CONTROL, 0.8, 15.0)
	await d.await_unlock_moment()
	d.frame_between(player.global_position, mentor.global_position, 24.0, -4.0, 2.6, 1.5)
	mentor.face_point(player.global_position)
	mentor.gesture("talk")
	mentor.nod("agree")
	await d.say("Through all three, and the stave's still whole. A stick that cuts, a stone that doesn't shatter. Anything you hold can be you.")
	await d.say("Keep that one. There are more on the rack west of the yard, and stones. Throw one with Shu in it and see what it does.")
	nen.set_shu(false)
	d.release_camera()
	d.free_player()
	_clear_stand()
	d.remove_meta("lesson")


## The coated attempts: until all boards go with the stave whole. A stave
## that snaps (coat not settled) is replaced and the stand restacked.
func _coated() -> void:
	var tree := d.get_tree()
	var nen := d.nen
	var hands := d.player.combat.hands
	var tries := snapped
	while not cleared:
		await tree.process_frame
		_read_shu()
		if stand.remaining == 0 and snapped == tries:
			# Through: but only if the stave came out of it whole.
			await d.wait(0.2)
			if snapped == tries and hands.holding and nen.shu_on:
				cleared = true
				break
			if snapped == tries:
				# Through without Shu (a strong arm): that's not the lesson.
				d.bark("Strong. Now with Shu.", 1.8)
				await d.wait(1.0)
				stand.restack()
				d.ui.gauges.rounds_ok.clear()
				continue
		if snapped > tries:
			tries = snapped
			d.bark("Too soon — it hadn't reached the tip. Another." if nen.shu_on else "No Shu, no stave. Another.", 2.4)
			await d.wait(1.6)
			stand.restack()
			d.ui.gauges.rounds_ok.clear()
			_hand_stave()
			continue
		if not hands.holding:
			d.ui.prompt("")
		elif not nen.shu_on:
			d.ui.prompt("{shu} Shu  ·  or guard + {ten_toggle}")
		elif hands.coat < 0.98:
			d.ui.prompt("the coat is spreading…")
		else:
			d.ui.prompt("{attack} strike the boards")


## Lets a passing remark run out before the next line: the director hides
## the box when a bark's time is up, which would swallow a line said over it.
func _after_bark() -> void:
	await d.until(func() -> bool: return float(d.get(&"_bark_left")) <= 0.0, 6.0)


## Shu, read by the trial until it is learned.
func _read_shu() -> void:
	var nen := d.nen
	var guard := Input.is_action_pressed(&"guard")
	var shu_tap := d.tapped(&"shu")
	var ten_tap := d.tapped(&"ten_toggle")
	if shu_tap or (ten_tap and guard):
		nen.set_shu(not nen.shu_on)


func _hand_stave() -> void:
	if stave and is_instance_valid(stave) and not stave.broken:
		if stave.held:
			return
		stave.queue_free()
	stave = HeldObject.new()
	stave.kind = HeldObject.Kind.STICK
	d.get_tree().current_scene.add_child(stave)
	stave.global_position = d.player.global_position + Vector3.UP
	stave.broke.connect(func() -> void: snapped += 1)
	d.player.combat.hands.give(stave)
	NenSfx.play(&"guard_up", d.player, -8.0, 0.9)


func _build_stand() -> void:
	stand = HeldObjectStack.new()
	stand.name = "ShuTrialStand"
	stand.auto_restack = false
	d.get_tree().current_scene.add_child(stand)
	var at := STAND
	var space := d.player.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(STAND + Vector3.UP * 3.0, STAND + Vector3.DOWN * 3.0))
	if not hit.is_empty():
		at.y = (hit.position as Vector3).y
	stand.global_position = at
	stand.boards_broken.connect(_on_boards_broken)


## Lights a round per board (whether the stave survives is known a moment
## later, in _coated).
func _on_boards_broken(count: int, _remaining: int) -> void:
	for i in count:
		d.ui.gauges.rounds_ok.append(d.nen.shu_on)


func _clear_stand() -> void:
	if stand and is_instance_valid(stand):
		stand.queue_free()
