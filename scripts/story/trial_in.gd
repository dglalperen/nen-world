class_name StoryTrialIn
extends RefCounted
## In: on the dojo mat. Oboro turns his back and the apprentice hides their
## aura; then he turns and looks, with a little Gyo in his eyes (they light
## up). If the shroud still shows to that glance the round is lost; if it
## only just hides, he says so (a weak In is a thin one). Each round leaves
## less time to settle it. Two of three hidden: then he looks with full Gyo
## and sees straight through it, because that is what Gyo does to In.
##
## Until In is learned the trial reads it itself ({in}, or guard + {zetsu}).

## Seconds to raise and settle In before Oboro turns, per round.
const HIDE_TIMES := [5.0, 3.6, 2.6]
## How hard he looks each round (Gyo 0..1), and for how long.
const GLANCE_GYO := [0.25, 0.35, 0.45]
const LOOK_TIME := 1.4
## Visibility (NenController.visibility_to) below which a glance misses it,
## and above which a passing In is called thin.
const HIDDEN_BELOW := 0.62
const THIN_ABOVE := 0.42
const NEEDED := 2

var d: StoryDirector
var eyes: MentorEyes
## The worst visibility of the last look (for tests), and per-round results.
var last_seen := 1.0
var results: Array[bool] = []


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
		await d.say("In. Back to the mat. Bring your shroud — you're about to lose it.")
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
	eyes = MentorEyes.new()
	eyes.attach(mentor)
	mentor.gesture("talk")
	await d.say("You've read my hidden numbers. That was In: Zetsu, but only for what you show. The aura stays on; it just stops being seen.")
	await d.say("{in} draws it in, or guard and {zetsu} together. It takes a breath to settle. Push — Ren, a strike — and it tears.")
	await d.say("I'll turn my back. Hide it. When I turn round, I'll look — not hard. If I see you, you lose the round.")
	if nen.aura.mode != AuraState.Mode.TEN and nen.aura.mode != AuraState.Mode.REN:
		nen.aura.set_mode(AuraState.Mode.TEN)
	var passed := false
	var attempt := 0
	while not passed:
		attempt += 1
		results.clear()
		d.ui.gauges.mode = StoryGauges.Mode.ROUNDS
		d.ui.gauges.caption = "hidden from Oboro's glance"
		d.ui.gauges.rounds_total = HIDE_TIMES.size()
		d.ui.gauges.rounds_ok.clear()
		for round in HIDE_TIMES.size():
			var ok := await _round(round)
			results.append(ok)
			d.ui.gauges.rounds_ok.append(ok)
			await d.wait(0.6)
		var hidden := results.count(true)
		passed = hidden >= NEEDED
		print("[story] in trial attempt %d: %d/%d hidden" % [attempt, hidden, HIDE_TIMES.size()])
		d.ui.gauges.mode = StoryGauges.Mode.NONE
		await _after_bark()
		if not passed:
			mentor.nod("headShake")
			await d.say("I could see you from across the yard. Draw it in sooner, and keep still while it settles. Again.")
	# The other side of it: Gyo looks straight through In.
	mentor.face_point(player.global_position)
	mentor.gesture("talk")
	await d.say("Keep it up. Now watch what real Gyo does.")
	d.ui.prompt("" if nen.in_active else "{in} In — hide it")
	eyes.target = 1.0
	NenSfx.play(&"gyo_on", mentor.global_position + Vector3.UP * 1.6, -6.0, 0.9)
	await d.wait(1.0)
	var seen := nen.visibility_to(1.0)
	await d.say("There you are. Plain as day." if seen > 0.45 else "Mm. Faint, but there.")
	eyes.target = 0.0
	await d.say("In hides you from eyes. It doesn't hide you from Gyo. Remember that both ways: when it's yours, and when it's someone else's.")
	d.ui.prompt("")
	nen.set_in(false)
	d.lesson_input = false
	Progress.data.unlock(NenProgress.Technique.IN)
	Progress.data.train(NenProgress.Technique.IN, NenProgress.Quality.CONTROL, 0.8, 15.0)
	await d.await_unlock_moment()
	mentor.nod("agree")
	await d.say("Your Hatsu, your En, whatever you make: In covers it too. A thin In is a lie anyone with Gyo can read. Make it thick.")
	eyes.remove()
	d.release_camera()
	d.free_player()
	d.remove_meta("lesson")


## One round: back turned while the apprentice hides, then a look. True if
## the look missed.
func _round(round: int) -> bool:
	var tree := d.get_tree()
	var mentor := d.mentor
	var nen := d.nen
	var player := d.player
	var away := mentor.global_position * 2.0 - player.global_position
	mentor.face_point(away)
	mentor.gesture("behind")
	d.bark("Hide it." if round == 0 else ("Again. Less time." if round == 1 else "Last one."), 1.4)
	var hide: float = HIDE_TIMES[round]
	var t := 0.0
	while t < hide:
		await tree.process_frame
		t += d.get_process_delta_time()
		_read_in()
		d.ui.gauges.countdown = 1.0 - t / hide
		d.ui.prompt("" if nen.in_active else "{in} In  ·  or guard + {zetsu}")
	d.ui.gauges.countdown = 0.0
	# He turns and looks.
	mentor.face_point(player.global_position)
	mentor.gesture("talk")
	eyes.target = GLANCE_GYO[round]
	NenSfx.play(&"gyo_on", mentor.global_position + Vector3.UP * 1.6, -14.0, 1.1)
	last_seen = 0.0
	t = 0.0
	while t < LOOK_TIME:
		await tree.process_frame
		t += d.get_process_delta_time()
		_read_in()
		last_seen = maxf(last_seen, nen.visibility_to(GLANCE_GYO[round]))
	eyes.target = 0.0
	d.ui.prompt("")
	var hidden := last_seen < HIDDEN_BELOW
	if not hidden:
		d.bark("I see you." if last_seen > 0.9 else "I can still see the edge of it.", 1.8)
	elif last_seen > THIN_ABOVE:
		d.bark("Hidden. Barely — thin, like breath on glass.", 2.0)
		StorySounds.play(&"bell_small", -16.0)
	else:
		d.bark("Nothing. Good.", 1.6)
		StorySounds.play(&"bell_small", -12.0)
	return hidden


## Lets a passing remark run out before the next line: the director hides
## the box when a bark's time is up, which would swallow a line said over it.
func _after_bark() -> void:
	await d.until(func() -> bool: return float(d.get(&"_bark_left")) <= 0.0, 6.0)


## In, read by the trial until it is learned.
func _read_in() -> void:
	var nen := d.nen
	var guard := Input.is_action_pressed(&"guard")
	var in_tap := d.tapped(&"in")
	var zetsu_tap := d.tapped(&"zetsu")
	if in_tap or (zetsu_tap and guard):
		nen.set_in(not nen.veil.held)


## Oboro's eyes under Gyo: two small white points on the head that light
## and fade (`target` 0..1).
class MentorEyes:
	extends Node3D

	var target := 0.0
	var shown := 0.0
	var _materials: Array[StandardMaterial3D] = []

	func attach(mentor: StoryMentor) -> void:
		var skeleton := mentor.skeleton
		if skeleton == null:
			return
		var head := BoneAttachment3D.new()
		head.bone_name = "mixamorig_Head"
		skeleton.add_child(head)
		head.add_child(self)
		# The armature is in centimetres: offsets below are too.
		for side: float in [-1.0, 1.0]:
			for layer in 2:
				var mesh := MeshInstance3D.new()
				var sphere := SphereMesh.new()
				sphere.radius = 0.75 if layer == 0 else 2.2
				sphere.height = sphere.radius * 2.0
				sphere.radial_segments = 12
				sphere.rings = 6
				mesh.mesh = sphere
				var material := StandardMaterial3D.new()
				material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if layer == 1 else BaseMaterial3D.BLEND_MODE_MIX
				material.albedo_color = Color(1, 1, 1, 0)
				material.no_depth_test = layer == 1
				mesh.material_override = material
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mesh.position = Vector3(side * 3.2, 9.5, 9.0)
				add_child(mesh)
				_materials.append(material)

	func _process(delta: float) -> void:
		shown = lerpf(shown, target, 1.0 - exp(-8.0 * delta))
		var flicker := 0.9 + 0.1 * sin(Time.get_ticks_msec() * 0.02)
		for i in _materials.size():
			var core := i % 2 == 0
			_materials[i].albedo_color = Color(1, 1, 1, (shown if core else 0.25 * shown) * flicker)
		visible = shown > 0.01

	## Takes the eyes (and their bone attachment) away.
	func remove() -> void:
		var head := get_parent()
		if head is BoneAttachment3D:
			head.queue_free()
		else:
			queue_free()
