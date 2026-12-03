class_name StoryTrialGyo
extends RefCounted
## Gyo: on the dojo mat the mentor writes a number in the air with a finger
## of aura, hidden with In. Without Gyo there is nothing there. Gather aura in
## the eyes and read it before it disperses; each round leaves it up for less
## time. Two of three right passes; otherwise the mentor goes again.

const SHOW_TIMES := [5.0, 3.5, 2.2]
const NEEDED := 2

var d: StoryDirector
var digit: StoryAuraDigit
## For the scripted test: the number on show (or "").
var showing := ""


func run(director: StoryDirector) -> void:
	d = director
	d.set_meta("lesson", self)
	var player := d.player
	var mentor := d.mentor
	var nen := d.nen
	mentor.aura.sight = 1.0
	d.show_aura_hud(true)
	if d.resumed():
		mentor.place(StoryDirector.GYO_MENTOR, 0.0)
	else:
		mentor.gesture("talk")
		await d.say("Now, the dojo. I want to show you something you've walked past already.")
		mentor.gesture("")
		mentor.walk_to(d._route(mentor.global_position, StoryDirector.GYO_MENTOR))
	d.ui.objective = "Meet Oboro on the dojo mat"
	d.ui.marker = StoryDirector.GYO_PLAYER + Vector3.UP * 0.3
	await d.until(func() -> bool: return not mentor.is_walking(), 60.0)
	mentor.face_point(StoryDirector.GYO_PLAYER)
	await d.until(func() -> bool: return StoryDirector._flat_distance(player.global_position, StoryDirector.GYO_PLAYER) < 1.4, 600.0)
	d.ui.objective = ""
	d.ui.marker = null
	d.lock_player()
	d.lesson_input = true
	d.face_player_toward(mentor.global_position)
	d.frame_between(player.global_position, mentor.global_position, 20.0, -3.0, 2.3, 1.6)
	mentor.gesture("talk")
	await d.say("Aura can be hidden. It's called In — a thinned-out Zetsu for your aura alone. Most people walk past half the world because of it.")
	await d.say("Gather some aura in your eyes and you'll see it. That's Gyo: {gyo}. Press it again to let go.")
	await d.say("I'll write a number in the air. Read it. Quickly — I'm not patient, and neither is hidden aura.")
	var tree := d.get_tree()
	var passed := false
	var attempt := 0
	while not passed:
		attempt += 1
		var correct := 0
		d.ui.gauges.mode = StoryGauges.Mode.ROUNDS
		d.ui.gauges.caption = "read what Oboro writes"
		d.ui.gauges.rounds_total = SHOW_TIMES.size()
		d.ui.gauges.rounds_ok.clear()
		for round in SHOW_TIMES.size():
			var value := _pick_number(round, attempt)
			await _write(value, SHOW_TIMES[round], tree)
			var options := _options(value)
			var answer := await d.ask("What did I write?", options)
			var ok: bool = options[answer] == str(value)
			if ok:
				correct += 1
				StorySounds.play(&"bell_small", -12.0)
			d.ui.gauges.rounds_ok.append(ok)
			d.ui.gauges.countdown = 0.0
			if round < SHOW_TIMES.size() - 1:
				d.bark("Good. Faster now." if ok else "No. Again — faster.", 1.6)
				await d.wait(1.0)
		passed = correct >= NEEDED
		print("[story] gyo trial attempt %d: %d/%d" % [attempt, correct, SHOW_TIMES.size()])
		d.ui.gauges.mode = StoryGauges.Mode.NONE
		if not passed:
			mentor.nod("headShake")
			await d.say("Your eyes are open but you're not looking. {gyo} first, then look at my hand. Again.")
	d.lesson_input = false
	if nen.flow.gyo:
		nen.flow.gyo = false
	Progress.data.unlock(NenProgress.Technique.GYO)
	Progress.data.train(NenProgress.Technique.GYO, NenProgress.Quality.CONTROL, 0.8, 15.0)
	await d.await_unlock_moment()
	mentor.gesture("talk")
	mentor.nod("agree")
	await d.say("Your eyes are open now. Look at the long wall by the gate some time, with Gyo. Somebody left a message there.")
	d.release_camera()
	d.free_player()
	d.remove_meta("lesson")


func _pick_number(round: int, attempt: int) -> int:
	var sets := [[7, 3, 9], [4, 8, 2], [6, 1, 5]]
	return sets[(attempt - 1) % sets.size()][round]


func _options(value: int) -> Array:
	var pool := [1, 2, 3, 4, 5, 6, 7, 8, 9]
	pool.erase(value)
	# Look-alikes first, so a glance isn't enough.
	var alike := {1: [7, 4], 2: [7, 5], 3: [8, 5], 4: [1, 9], 5: [6, 3], 6: [5, 8], 7: [1, 2], 8: [3, 6], 9: [4, 6]}
	var picks: Array = alike[value].duplicate()
	for n in pool:
		if picks.size() >= 3:
			break
		if not n in picks:
			picks.append(n)
	picks.append(value)
	picks.sort()
	var out := []
	for n in picks:
		out.append(str(n))
	return out


## The mentor writes `value` with a fingertip of hidden aura, and it hangs in
## the air for `seconds`.
func _write(value: int, seconds: float, tree: SceneTree) -> void:
	var mentor := d.mentor
	var nen := d.nen
	mentor.gesture("write")
	d.ui.prompt("" if nen.flow.gyo else "{gyo} Gyo — aura into your eyes")
	var t := 0.0
	while t < 1.5:
		await tree.process_frame
		var delta := d.get_process_delta_time()
		t += delta
		_read_gyo()
		# A quick loop-and-stroke, roughly the shape of a numeral.
		var k := t / 1.5
		mentor.pen = Vector2(sin(k * TAU * 1.2) * 0.6, lerpf(-0.6, 0.6, k) + cos(k * TAU * 1.2) * 0.25)
	mentor.gesture("talk")
	digit = StoryAuraDigit.new()
	digit.text = str(value)
	digit.size = 1.1
	digit.name = "AuraDigit"
	var to_player := d.player.global_position - mentor.global_position
	to_player.y = 0.0
	var at := mentor.global_position + to_player.normalized() * 0.6 + Vector3.UP * 1.65
	# Hang it beside the mentor, on the side away from the apprentice on screen,
	# so the apprentice's own head never hides it.
	var camera := d.get_viewport().get_camera_3d()
	if camera:
		var side := camera.global_basis.x
		side.y = 0.0
		var mentor_x := camera.unproject_position(mentor.global_position + Vector3.UP * 1.4).x
		var player_x := camera.unproject_position(d.player.global_position + Vector3.UP * 1.4).x
		at += side.normalized() * (0.8 if mentor_x >= player_x else -0.8)
	d.get_tree().current_scene.add_child(digit)
	digit.global_position = at
	digit.global_basis = Basis.looking_at(-to_player.normalized(), Vector3.UP)
	showing = str(value)
	t = 0.0
	while t < seconds:
		await tree.process_frame
		t += d.get_process_delta_time()
		_read_gyo()
		d.ui.gauges.countdown = 1.0 - t / seconds
		d.ui.prompt("" if nen.flow.gyo else "{gyo} Gyo — aura into your eyes")
	showing = ""
	digit.queue_free()
	digit = null
	d.ui.prompt("")
	mentor.gesture("behind")


## Gyo, read by the trial until it's learned.
func _read_gyo() -> void:
	if d.tapped(&"gyo"):
		d.nen.flow.gyo = not d.nen.flow.gyo
