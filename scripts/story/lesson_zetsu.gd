class_name StoryLessonZetsu
extends RefCounted
## Zetsu: sparrows at the forest edge flee from aura. Close the nodes and
## creep up until you're within reach of one that keeps pecking. Running
## startles them even in Zetsu; so does walking right on top of them. The
## mentor's own aura sends them off at the end.

const REACH_TIME := 1.6

var d: StoryDirector
var birds: StoryBirds


func run(director: StoryDirector) -> void:
	d = director
	var player := d.player
	var nen := d.nen
	var mentor := d.mentor
	if d.resumed():
		player.teleport(StoryDirector.MEADOW_PLAYER, PI)
		mentor.place(StoryDirector.MEADOW_MENTOR, 0.0)
	mentor.aura.sight = 1.0
	d.show_aura_hud(true)
	birds = StoryBirds.new()
	birds.name = "Sparrows"
	birds.position = StoryDirector.BIRDS_AT
	d.get_tree().current_scene.add_child(birds)
	birds.setup(player)
	d.set_meta("birds", birds)

	mentor.gesture("point")
	mentor.point_target = StoryDirector.BIRDS_AT + Vector3.UP * 0.3
	await d.say("Animals feel aura better than people do. Those sparrows by the trees, for one — they can't stand mine.")
	await d.say("Go and get close to one. Close enough to touch. Close your nodes first: {zetsu}. Open them again the same way.")
	mentor.gesture("behind")
	d.lesson_input = true
	d.ui.objective = "Creep up on the sparrows"
	d.ui.marker = StoryDirector.BIRDS_AT + Vector3.UP * 1.0
	d.ui.prompt("{zetsu} Zetsu — close your nodes")
	var started := Time.get_ticks_msec()
	var path_angle := 0.0
	var last_bearing := NAN
	var barks := 0
	var tree := d.get_tree()
	var startled_seen := 0
	while birds.close_time < REACH_TIME:
		await tree.process_frame
		# The lesson reads Zetsu itself until it's learned.
		if d.tapped(&"zetsu"):
			var aura := nen.aura
			if aura.mode == AuraState.Mode.ZETSU:
				aura.set_mode(AuraState.Mode.TEN)
			else:
				aura.set_mode(AuraState.Mode.ZETSU)
		var in_zetsu := nen.aura.mode == AuraState.Mode.ZETSU
		d.ui.prompt("" if in_zetsu else "{zetsu} Zetsu — close your nodes")
		if in_zetsu and birds.wary:
			d.ui.prompt("they've noticed you — freeze")
		elif in_zetsu and player.planar_velocity.length() > 3.0 and birds.nearest_landed() < 6.0:
			d.ui.prompt("hold {walk} or ease off — running is loud")
		# How much the approach wound around the flock (arcs vs a line).
		var to := StoryDirector.BIRDS_AT - player.global_position
		var bearing := atan2(to.x, to.z)
		if not is_nan(last_bearing) and to.length() < 9.0:
			path_angle += absf(angle_difference(last_bearing, bearing))
		last_bearing = bearing
		if birds.startle_count > startled_seen:
			startled_seen = birds.startle_count
			if barks < 3:
				barks += 1
				var lines := [
					"Ha! They felt you coming from the dojo.",
					"You're shining like a lantern. Close your nodes.",
					"Quieter. In Zetsu you're just a big, clumsy animal — act like it.",
				]
				d.bark(lines[mini(barks - 1, lines.size() - 1)] if nen.aura.mode != AuraState.Mode.ZETSU else "Slower. Running is loud, nodes or no nodes.")
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	d.ui.prompt("")
	d.ui.objective = ""
	d.ui.marker = null
	d.temperament.stalking(path_angle > PI * 0.9, birds.startle_count, seconds)
	print("[story] zetsu: %.1f s, startled %d, arc %.2f rad" % [seconds, birds.startle_count, path_angle])
	StorySounds.play(&"bell_small", -10.0)
	d.lock_player()
	Progress.data.unlock(NenProgress.Technique.ZETSU)
	Progress.data.train(NenProgress.Technique.ZETSU, NenProgress.Quality.CONTROL, 0.7, 15.0)
	d.frame_between(player.global_position, birds.global_position, 50.0, -18.0, 2.6, 1.0)
	await d.wait(1.6)
	d.lesson_input = false
	await d.await_unlock_moment()
	# The mentor wanders over, and the flock goes.
	var near := player.global_position + (StoryDirector.MEADOW_MENTOR - player.global_position).normalized() * 2.2
	mentor.walk_to(d._route(mentor.global_position, Vector3(near.x, 0, near.z)))
	await d.until(func() -> bool: return StoryDirector._flat_distance(mentor.global_position, birds.global_position) < 8.0 or not mentor.is_walking(), 30.0)
	birds.scare_all(mentor.global_position)
	birds.startle_count += 1
	StorySounds.play_at(&"flutter", birds.global_position, 0.0)
	await d.until(func() -> bool: return not mentor.is_walking(), 20.0)
	mentor.face_point(player.global_position)
	if nen.aura.mode == AuraState.Mode.ZETSU:
		nen.aura.set_mode(AuraState.Mode.TEN)
	d.release_camera()
	mentor.gesture("talk")
	await d.say("It didn't even look up. That's Zetsu.")
	mentor.nod("agree")
	await d.say("...And there they go. They never stay for me.")
	d.free_player()
	await d.wait(1.0)
	birds.queue_free()
	d.remove_meta("birds")
