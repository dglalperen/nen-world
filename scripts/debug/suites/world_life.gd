extends RefCounted
## The valley through a day and its weather: dawn, noon, dusk and night over
## the compound (the lanterns coming alight), the sun setting in the pass,
## clear / overcast / rain / mist, the falls and the stream, butterflies,
## fireflies, fish and birds, the white aura at night. Logs the frame rate of
## each (vsync off). Run with
##   godot --path . -- --autotest=<dir> --suite=world_life
## (--life-shots=time,weather,water,life to run only some).

var _t


func run(t) -> void:
	_t = t
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--life-shots="):
			only = arg.get_slice("=", 1)
	var clock := WorldTime.current
	var weather := WorldWeather.current
	if clock == null or weather == null:
		t.log_line("world_life: no WorldTime / WorldWeather in the scene")
		return
	clock.drive(true)
	clock.running = false
	weather.drive(true)
	weather.changing = false
	weather.set_state(WorldWeather.State.CLEAR, true)
	var rig = t.player.camera_rig

	if only == "" or "perf" in only:
		# What the world costs: the same views with it undriven and hidden
		# (the scene as it was), undriven but present, and driven at each time.
		var world: Node3D = t.get_tree().current_scene.get_node_or_null("World")
		for view: Array in [[Vector3(0, 0, 33), Vector3(0, 1, 0), "compound"], [Vector3(-27.5, 0, -24.0), WorldSites.FALLS + Vector3.UP * 3.5, "falls"]]:
			_view(view[0], view[1], 5.0, -6.0)
			clock.drive(false)
			weather.drive(false)
			if world:
				for child in world.get_children():
					if child is Node3D:
						child.visible = false
			await _fps("%s world hidden, authored light" % view[2])
			if world:
				for child in world.get_children():
					if child is Node3D:
						child.visible = true
			await _fps("%s world shown, authored light" % view[2])
			clock.drive(true)
			weather.drive(true)
			weather.changing = false
			for h: float in [6.6, 12.5, 17.75, 23.0]:
				clock.set_hour(h)
				await _fps("%s driven %.2f h" % [view[2], h])
			clock.set_hour(12.5)
			for st: int in [WorldWeather.State.OVERCAST, WorldWeather.State.RAIN, WorldWeather.State.MIST]:
				weather.set_state(st, true)
				await _fps("%s driven noon %s" % [view[2], WorldWeather.State.keys()[st]])
			weather.set_state(WorldWeather.State.CLEAR, true)

	if only == "" or "time" in only:
		# The compound from the south lawn, at four times of day.
		for entry: Array in [[6.6, "dawn"], [12.5, "noon"], [17.75, "dusk"], [19.3, "evening"], [23.0, "night"]]:
			clock.set_hour(entry[0])
			_view(Vector3(0, 0, 33), Vector3(0, 1, 0), 5.0, -8.0)
			await t.wait(1.6)
			t.log_line("%s: hour=%.2f period=%s daylight=%.2f night=%.2f lanterns=%.2f" % [entry[1], clock.hour,
				WorldTime.PERIOD_NAMES[WorldTime.period_at(clock.hour)], WorldTime.daylight(clock.hour),
				WorldTime.night_amount(clock.hour), _lanterns()])
			await t.shot("l01_compound_%s" % entry[1])
			await _fps("compound %s" % entry[1])
		# Toward the pass as the sun goes down, and the sky overhead at night.
		clock.set_hour(WorldTime.sunset_hour() - 0.35)
		_view(Vector3(8, 0, -4), Vector3(8, 0, -4) + Vector3(cos(WorldTime.PASS_ANGLE), 0.0, sin(WorldTime.PASS_ANGLE)) * 50.0 + Vector3.UP * 6.0, 4.0, -3.0)
		await t.wait(1.6)
		await t.shot("l02_sunset_pass")
		clock.set_hour(WorldTime.sunset_hour() + 0.5)
		await t.wait(1.2)
		await t.shot("l03_twilight_pass")
		clock.set_hour(0.5)
		_view(Vector3(0, 0, 10), Vector3(0, 30, -40), 4.0, 35.0)
		await t.wait(1.4)
		await t.shot("l04_night_sky")
		# The white aura at night: Ten, then Ren, lit by a lantern.
		clock.set_hour(23.0)
		t.player.teleport(Vector3(-4.5, 0, 9.0), PI * 0.2)
		rig.set_view(deg_to_rad(200), deg_to_rad(-8))
		rig.distance = 3.4
		await t.wait(1.4)
		await t.shot("l05_aura_night_ten")
		Input.action_press("ren")
		await t.wait(1.4)
		await t.shot("l06_aura_night_ren")
		Input.action_release("ren")
		await t.wait(1.0)
		clock.set_hour(12.5)
		await t.wait(0.6)
		await t.shot("l07_aura_noon_same_spot")

	if only == "" or "weather" in only:
		clock.set_hour(10.0)
		for entry: Array in [[WorldWeather.State.CLEAR, "clear"], [WorldWeather.State.OVERCAST, "overcast"],
				[WorldWeather.State.RAIN, "rain"], [WorldWeather.State.MIST, "mist"]]:
			weather.set_state(entry[0], true)
			_view(Vector3(-6, 0, 30), Vector3(4, 2, 4), 5.0, -6.0)
			await t.wait(2.2)
			var s := WorldWeather.sky_state()
			t.log_line("weather %s: cloud=%.2f rain=%.2f mist=%.2f wind=%.2f wet=%.2f" % [entry[1], s.x, s.y, s.z, s.w, weather.wetness])
			await t.shot("l10_weather_%s" % entry[1])
			await _fps("weather %s" % entry[1])
		# Rain close to the ground (splashes, wet stone), and from under the dojo's roof.
		weather.set_state(WorldWeather.State.RAIN, true)
		weather.wetness = 1.0
		_view(Vector3(2, 0, 20), Vector3(2, 0, 14), 3.0, -20.0)
		await t.wait(1.5)
		await t.shot("l11_rain_ground")
		_view(Vector3(13, 0.3, 10), Vector3(13, 1.5, 30), 3.0, -4.0)
		await t.wait(1.5)
		await t.shot("l12_rain_from_dojo")
		# Dawn mist over the stream; rain at night.
		weather.set_state(WorldWeather.State.MIST, true)
		clock.set_hour(6.4)
		_view(Vector3(-22, 0, 10), Vector3(-30, 0, -14), 4.5, -6.0)
		await t.wait(2.0)
		await t.shot("l13_dawn_mist")
		await _fps("dawn mist")
		weather.set_state(WorldWeather.State.RAIN, true)
		clock.set_hour(23.0)
		_view(Vector3(0, 0, 30), Vector3(0, 1, 0), 5.0, -8.0)
		await t.wait(2.0)
		await t.shot("l14_rain_night")
		await _fps("rain night")
		weather.set_state(WorldWeather.State.CLEAR, true)
		weather.wetness = 0.0

	if only == "" or "water" in only:
		clock.set_hour(11.0)
		# The falls and their pool, from the stream's bank and from close by.
		_view(Vector3(-27.5, 0, -24.0), WorldSites.FALLS + Vector3.UP * 3.5, 6.0, -2.0)
		await t.wait(1.6)
		await t.shot("l20_falls")
		await _fps("falls")
		_view(Vector3(-31.0, 0, -31.0), WorldSites.FALLS + Vector3.UP * 4.0, 3.5, 8.0)
		await t.wait(1.0)
		await t.shot("l21_falls_close")
		# Down the stream to the pond.
		_view(Vector3(-25.0, 0, -12.0), Vector3(-28.5, 0, 0.0), 5.0, -14.0)
		await t.wait(1.0)
		await t.shot("l22_stream")
		_view(Vector3(-23.0, 0, 6.5), Vector3(WorldSites.POND.x, 0, WorldSites.POND.y), 3.5, -32.0)
		await t.wait(1.0)
		await t.shot("l23_pond_fish")
		# The falls at dusk and at night.
		clock.set_hour(18.2)
		_view(Vector3(-27.5, 0, -24.0), WorldSites.FALLS + Vector3.UP * 3.5, 6.0, -2.0)
		await t.wait(1.4)
		await t.shot("l24_falls_dusk")
		clock.set_hour(23.0)
		await t.wait(1.4)
		await t.shot("l25_falls_night")
		await _fps("falls night")

	if only == "" or "life" in only:
		var life: WorldLife = _find(t.get_tree().current_scene, "WorldLife")
		clock.set_hour(11.0)
		# Butterflies over the meadow; birds on the ground nearby.
		var flock: Vector3 = WorldLife.FLOCKS[0]
		_view(flock + Vector3(6, 0, 6), flock, 6.0, -10.0)
		await t.wait(2.0)
		await t.shot("l30_birds_day")
		if life:
			var near := 0
			for f: Dictionary in life._flies:
				if (f.pos as Vector3).distance_to(t.player.global_position) < 25.0:
					near += 1
			t.log_line("butterflies within 25 m: %d of %d" % [near, life._flies.size()])
			if not life._flies.is_empty():
				var b: Vector3 = life._flies[0].pos
				_view(b + Vector3(2.5, -b.y, 2.5), b, 2.5, -6.0)
				await t.wait(0.4)
				await t.shot("l31_butterfly")
		# Walk at the birds: they take off.
		_view(flock + Vector3(6, 0, 6), flock, 6.0, -10.0)
		await t.wait(0.5)
		t.player.teleport(flock + Vector3(1.5, 0, 1.5), 0.0)
		await t.wait(0.4)
		await t.shot("l32_birds_flee")
		# Fireflies at night by the pond.
		clock.set_hour(22.5)
		_view(Vector3(-22.5, 0, 8.0), Vector3(WorldSites.POND.x, 0.8, WorldSites.POND.y), 4.0, -4.0)
		await t.wait(2.5)
		if life:
			t.log_line("fireflies: emitting=%s amount=%d" % [life.fireflies.emitting, life.fireflies.amount])
		await t.shot("l33_fireflies")
		await _fps("fireflies")

	weather.set_state(WorldWeather.State.CLEAR, true)
	clock.drive(false)
	weather.drive(false)
	await t.wait(0.5)


## Puts the player at `at` and the camera behind them looking toward `look`.
func _view(at: Vector3, look: Vector3, distance: float, pitch_deg: float) -> void:
	var ground := maxf(WorldLayout.height_at(at.x, at.z), 0.0)
	var foot := Vector3(at.x, maxf(at.y, ground), at.z)
	var d := look - foot
	var yaw := atan2(-d.x, -d.z)
	_t.player.teleport(foot, yaw + PI)
	_t.player.camera_rig.set_view(yaw, deg_to_rad(pitch_deg))
	_t.player.camera_rig.distance = distance


func _lanterns() -> float:
	var lights: NightLights = _find(_t.get_tree().current_scene, "NightLights")
	return lights.lit_amount() if lights else -1.0


func _find(node: Node, type_name: String) -> Node:
	for child in node.get_children():
		var s: Script = child.get_script()
		if s and s.get_global_name() == type_name:
			return child
		var found := _find(child, type_name)
		if found:
			return found
	return null


## Average frame rate over two seconds (vsync off).
func _fps(label: String) -> void:
	await _t.wait(0.4)
	var frames := 0
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < 2000000:
		await _t.get_tree().process_frame
		frames += 1
	var ms := (Time.get_ticks_usec() - start) / 1000.0 / frames
	_t.log_line("fps %s = %.1f (%.2f ms), %d primitives, %d draw calls" % [label, 1000.0 / ms, ms,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
