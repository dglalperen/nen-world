class_name StoryLessonRen
extends RefCounted
## Ren against the mentor. They stand a few metres off and lean on you with
## their aura; you push back with yours. Where the two meet there is a seam
## (a wall of bent air and boiling light) that slides toward whoever is
## weaker. The mentor breathes in waves: easy stretches, then a surge, which
## they telegraph by sinking into their stance. Full Ren all the time drains
## you dry; meeting the surges and easing off between them wins.

const DISTANCE := 4.2
## Seconds between surges, and how long one lasts.
const SURGE_EVERY := 5.0
const SURGE_LENGTH := 1.8
const TELEGRAPH := 1.3
const EASE := 0.3
const SURGE := 0.78
## Seconds Ren holds after the button lets go (taps and re-grips don't count).
const RELEASE_GRACE := 0.3
## After this long the mentor tires on purpose: nobody is stuck here forever.
const MERCY_AFTER := 50.0

var d: StoryDirector
var front := 0.0
var you := 0.0
var them := EASE
var surging := false
var _seam: MeshInstance3D
var _seam_material: ShaderMaterial


func run(director: StoryDirector) -> void:
	d = director
	d.set_meta("lesson", self)
	var player := d.player
	var mentor := d.mentor
	var nen := d.nen
	mentor.aura.sight = 1.0
	d.show_aura_hud(true)
	if d.resumed() or StoryDirector._flat_distance(mentor.global_position, StoryDirector.MEADOW_MENTOR) > 0.5:
		mentor.walk_to(d._route(mentor.global_position, StoryDirector.MEADOW_MENTOR))
		if d.resumed():
			mentor.place(StoryDirector.MEADOW_MENTOR, 0.0)
	var spot := StoryDirector.MEADOW_MENTOR + Vector3(0, 0, DISTANCE)
	mentor.gesture("talk")
	await d.say("Last of the basics. Ren: push out more aura than Ten holds. I'll lean on you. You lean back.")
	d.ui.objective = "Stand on the mark facing Oboro"
	d.ui.marker = spot + Vector3.UP * 0.3
	await d.until(func() -> bool: return not mentor.is_walking(), 30.0)
	mentor.face_point(spot)
	await d.until(func() -> bool: return StoryDirector._flat_distance(player.global_position, spot) < 1.6, 300.0)
	d.ui.objective = ""
	d.ui.marker = null
	d.lock_player()
	d.lesson_input = true
	d.face_player_toward(mentor.global_position)
	d.frame_between(player.global_position, mentor.global_position, 38.0, -8.0, 4.4, 1.45)
	await d.say("Hold {ren} to push. When I sink into my stance, I'm about to surge — meet me. When I ease off, so can you. Ren burns through you fast.")
	_build_seam()
	mentor.gesture("")
	mentor.ren = 0.6
	d.ui.gauges.mode = StoryGauges.Mode.CLASH
	d.ui.gauges.caption = "hold %s to push back" % Settings.hint(&"ren")
	var tree := d.get_tree()
	var t := 0.0
	var surge_clock := SURGE_EVERY - 2.0
	var full_time := 0.0
	var surges := 0
	var surges_met := 0
	var surge_score := 0.0
	var let_go := 0
	var was_pushing := false
	var released_for := 1.0
	var overwhelmed := 0
	var mercy := false
	var aura := nen.aura
	while front < 1.0:
		await tree.process_frame
		var delta := d.get_process_delta_time()
		t += delta
		# Your Ren, read by the lesson until it's learned.
		# A short grace after letting go, so a re-grip or a tap doesn't drop
		# Ren and flicker the duel; only a real release counts as letting go.
		var drive := Input.get_action_strength("ren")
		if drive > 0.05:
			released_for = 0.0
		else:
			released_for += delta
		if drive > 0.05 and not aura.is_exhausted:
			if aura.mode != AuraState.Mode.REN:
				aura.set_mode(AuraState.Mode.REN)
			aura.ren_drive = drive
		elif aura.mode == AuraState.Mode.REN and (released_for > RELEASE_GRACE or aura.is_exhausted):
			aura.set_mode(AuraState.Mode.TEN)
		var pushing := aura.mode == AuraState.Mode.REN
		if was_pushing and not pushing and front < 0.0:
			let_go += 1
		was_pushing = pushing
		# Your push, eased so the seam glides instead of twitching.
		var raw := clampf((aura.intensity - 1.0) / maxf(aura.stats.ren_ceiling - 1.0, 0.01), 0.0, 1.0)
		you = lerpf(you, raw, 1.0 - exp(-5.0 * delta))
		if drive > 0.95:
			full_time += delta
		# The mentor's waves.
		mercy = mercy or t > MERCY_AFTER
		surge_clock += delta
		var target := EASE
		var telegraph := 0.0
		if surge_clock > SURGE_EVERY - TELEGRAPH and surge_clock < SURGE_EVERY:
			telegraph = (surge_clock - (SURGE_EVERY - TELEGRAPH)) / TELEGRAPH
			if not surging and telegraph < 0.05:
				StorySounds.play_at(&"rumble", mentor.global_position, -8.0, 1.3)
		if surge_clock >= SURGE_EVERY:
			if not surging:
				surging = true
				surges += 1
				surge_score = 0.0
				mentor.aura.burst(0.55)
				d.grass_burst(mentor.global_position, 0.6)
				StorySounds.play(&"boom", -6.0, 1.2)
				player.camera_rig.add_trauma(0.3)
			target = SURGE
			surge_score += (1.0 if you >= SURGE * 0.85 else 0.0) * delta
			if surge_clock >= SURGE_EVERY + SURGE_LENGTH:
				surging = false
				surge_clock = 0.0
				if surge_score > SURGE_LENGTH * 0.5:
					surges_met += 1
		if mercy:
			target *= 0.4
		them = lerpf(them, target, 1.0 - exp(-(6.0 if target > them else 2.5) * delta))
		mentor.ren = 0.5 + 0.5 * maxf(telegraph, them)
		mentor.aura.intensity = 1.0 + them * 2.6
		# The seam slides toward the weaker side.
		front = clampf(front + (you - them) * 0.42 * delta, -1.0, 1.0)
		if front <= -1.0:
			overwhelmed += 1
			front = -0.45
			d.push_player((player.global_position - mentor.global_position).normalized() * 3.0, 4.0)
			d.set_body("brace", 0.8)
			player.camera_rig.add_trauma(0.45)
			d.bark("Don't just stand there and take it!" if overwhelmed == 1 else "Meet me when I surge!")
		elif front > -0.6:
			d.set_body("brace", 0.0)
		# Keep the player on the mark after a shove.
		if StoryDirector._flat_distance(player.global_position, spot) > 0.05 and d._push.length() < 0.2:
			player.global_position = player.global_position.lerp(Vector3(spot.x, player.global_position.y, spot.z), 1.0 - exp(-2.0 * delta))
		if aura.is_exhausted and t > 1.0 and overwhelmed < 99:
			d.bark("Pace yourself! Ren isn't a tap you leave running.")
		_update_seam(player.global_position, mentor.global_position)
		d.ui.gauges.you = you
		d.ui.gauges.them = them
		d.ui.gauges.front = front
		d.ui.gauges.surge = surging or telegraph > 0.0
		d.ui.gauges.reserve = aura.reserve_ratio
		if not d.ui.dialogue.showing:
			d.ui.gauges.caption = "Surge — meet it!" if (surging or telegraph > 0.0) else "hold %s to push back" % Settings.hint(&"ren")
	# Won: the seam reaches the mentor.
	d.ui.gauges.mode = StoryGauges.Mode.NONE
	d.temperament.pushing(full_time / maxf(t, 0.1), float(surges_met) / maxf(surges, 1.0), let_go)
	print("[story] ren: %.1f s, full %.2f, surges %d/%d, let go %d, overwhelmed %d" % [t, full_time / maxf(t, 0.1), surges_met, surges, let_go, overwhelmed])
	mentor.ren = 0.0
	mentor.aura.intensity = 1.0
	mentor.aura.burst(0.4)
	d.push_player(Vector3.ZERO, 1.0)
	d.set_body("brace", 0.0)
	_seam.queue_free()
	if aura.mode == AuraState.Mode.REN:
		aura.set_mode(AuraState.Mode.TEN)
	Progress.data.unlock(NenProgress.Technique.REN)
	Progress.data.train(NenProgress.Technique.REN, NenProgress.Quality.OUTPUT, 0.9, 20.0)
	d.lesson_input = false
	await d.await_unlock_moment()
	mentor.gesture("talk")
	mentor.nod("agree")
	await d.say("Ha! You pushed back a mountain. A small one. Mine." if not mercy else "Enough. I'm tired, and you're still standing. That counts.")
	d.release_camera()
	d.free_player()
	d.remove_meta("lesson")


func _build_seam() -> void:
	var noise := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.03
	noise.noise = fn
	noise.seamless = true
	_seam_material = ShaderMaterial.new()
	_seam_material.shader = preload("res://assets/story/shaders/clash_seam.gdshader")
	_seam_material.set_shader_parameter("noise_tex", noise)
	var quad := QuadMesh.new()
	quad.size = Vector2(3.4, 3.2)
	_seam = MeshInstance3D.new()
	_seam.name = "ClashSeam"
	_seam.mesh = quad
	_seam.material_override = _seam_material
	_seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d.get_tree().current_scene.add_child(_seam)


func _update_seam(a: Vector3, b: Vector3) -> void:
	var k := lerpf(0.22, 0.82, (front + 1.0) * 0.5)
	var at := a.lerp(b, k)
	var along := b - a
	along.y = 0.0
	_seam.global_position = Vector3(at.x, 1.6, at.z)
	_seam.global_basis = Basis.looking_at(along.normalized(), Vector3.UP)
	_seam_material.set_shader_parameter("strength", clampf((you + them) * 0.8, 0.15, 1.0))
	_seam_material.set_shader_parameter("sight", 1.0)
