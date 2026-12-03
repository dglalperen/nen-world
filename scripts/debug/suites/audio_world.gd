extends RefCounted
## The world's sound, checked without listening: logs every sound played
## (name, surface, level), checks footsteps land on the animated foot plants,
## resolves the surface tags around the valley, drives jumps, landings, ledge
## grabs, scuffs and props, samples the ambience mix in different places, and
## opens the pause menu for the UI sounds.

var t
var foley: Node
var _samples: Array = []  # [time, h_left, h_right, speed_left, speed_right, gait]
var _steps: Array = []  # [time, foot, surface, intensity]
var _sampling := false


func run(tester) -> void:
	t = tester
	WorldAudioLog.enabled = true
	WorldAudioLog.clear()
	foley = t.player.get_node("Foley")
	foley.stepped.connect(func(foot: int, surface: String, intensity: String) -> void:
		_steps.append([_now(), foot, surface, intensity]))
	t.get_tree().process_frame.connect(_sample)
	await t.wait(1.0)
	_log_buses()
	await _surfaces()
	await _gait("walk_grass", Vector3(20, 0, 25), deg_to_rad(-90), ["move_forward", "walk"], 4.0)
	await _gait("run_path", Vector3(0, 0, 19), 0.0, ["move_forward"], 3.0)
	await _gait("sprint_grass", Vector3(-25, 0, 20), deg_to_rad(-90), ["move_forward", "sprint"], 3.0)
	await _gait("walk_tatami", Vector3(10.5, 0.02, 13.0), deg_to_rad(-90), ["move_forward", "walk"], 3.0)
	await _gait("run_wood_ramp", Vector3(9, 0, -2.5), 0.0, ["move_forward"], 2.0)
	await _gait("walk_stone_deck", Vector3(-1.5, 1.8, -13.0), deg_to_rad(-90), ["move_forward", "walk"], 3.0)
	await _gait("run_stairs", Vector3(0, 0, -6), 0.0, ["move_forward"], 2.0)
	await _gait("walk_gravel", Vector3(-4.6, 0, 5.0), deg_to_rad(-90), ["move_forward", "walk"], 1.4)
	_timing_report()
	await _body_moves()
	await _props()
	await _ambience()
	await _ui()
	_summary()
	t.get_tree().process_frame.disconnect(_sample)
	WorldAudioLog.enabled = false


func _now() -> float:
	return Time.get_ticks_msec() * 0.001


func _sample() -> void:
	if not _sampling:
		return
	_samples.append([_now(), foley.foot_heights[0], foley.foot_heights[1], foley.foot_speeds[0], foley.foot_speeds[1], t.player.planar_velocity.length()])


func _log_buses() -> void:
	for i in AudioServer.bus_count:
		var effects := PackedStringArray()
		for e in AudioServer.get_bus_effect_count(i):
			effects.append(AudioServer.get_bus_effect(i, e).get_class())
		t.log_line("bus %s -> %s  vol %.1f dB  effects [%s]" % [AudioServer.get_bus_name(i), AudioServer.get_bus_send(i), AudioServer.get_bus_volume_db(i), ", ".join(effects)])


## The surface tag found by a ray straight down at points with a known ground.
func _surfaces() -> void:
	var expect := [
		["spawn path", Vector3(0, 0, 6), "earth"], ["meadow", Vector3(20, 0, 25), "grass"], ["meadow 2", Vector3(-25, 0, 20), "grass"],
		["path to wall", Vector3(0, 0, 15), "earth"], ["gravel bed", Vector3(-2.4, 0, 4.4), "gravel"],
		["tatami", Vector3(13, 0, 13), "tatami"], ["dojo paving", Vector3(13, 0, 15.6), "stone"], ["drip line", Vector3(13, 0, 17.6), "gravel"],
		["granite step", Vector3(0, 0, -8.2), "stone"], ["terrace", Vector3(1.6, 0, -13.2), "stone"], ["ramp 15", Vector3(9, 0, -6), "wood"],
		["rock slab 55", Vector3(19.5, 0, -6), "rock"], ["jump post", Vector3(-7, 0, -6.2), "wood"], ["wall top", Vector3(4.5, 0, -23), "stone"],
		["courtyard wall", Vector3(0, 0, 22), "plaster"], ["foothill", Vector3(0, 0, -75), "grass"],
	]
	var space: PhysicsDirectSpaceState3D = t.player.get_world_3d().direct_space_state
	var ok := 0
	for e: Array in expect:
		var p: Vector3 = e[1]
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30.0, p + Vector3.DOWN * 40.0)
		q.exclude = [t.player.get_rid()]
		var hit := space.intersect_ray(q)
		var tag := "none" if hit.is_empty() else FootSurface.of(hit.collider, hit.position, hit.normal)
		ok += 1 if tag == e[2] else 0
		t.log_line("surface %-14s at (%.1f, %.1f) -> %-8s expected %-8s %s" % [e[0], p.x, p.z, tag, e[2], "ok" if tag == e[2] else "MISMATCH"])
	t.log_line("surfaces: %d/%d as expected" % [ok, expect.size()])
	await t.wait(0.1)


func _gait(label: String, start: Vector3, yaw: float, actions: Array, seconds: float) -> void:
	_samples.clear()
	var first := _steps.size()
	_sampling = true
	await t.route(start, yaw, actions, [[seconds, ""]])
	_sampling = false
	await t.wait(0.5)
	var steps := _steps.slice(first)
	var counts := {}
	for s: Array in steps:
		var key := "%s/%s" % [s[2], s[3]]
		counts[key] = counts.get(key, 0) + 1
	var gaps := PackedFloat32Array()
	for i in range(1, steps.size()):
		gaps.append(steps[i][0] - steps[i - 1][0])
	var alternating := 0
	for i in range(1, steps.size()):
		alternating += 1 if steps[i][1] != steps[i - 1][1] else 0
	var offsets := _plant_offsets(steps)
	_write_trace(label, steps)
	t.log_line("gait %-16s steps=%d %s  interval mean %.3f s (min %.3f max %.3f)  alternating %d/%d  plant offset mean %.0f ms max %.0f ms" % [
		label, steps.size(), counts, _mean(gaps), _min(gaps), _max(gaps), alternating, maxi(0, steps.size() - 1), _mean(offsets) * 1000.0, _max_abs(offsets) * 1000.0])
	_all_offsets.append_array(offsets)


var _all_offsets := PackedFloat32Array()


## For each step: time from the foot's contact to the sound. Contact is read
## from the trace on its own terms: after the fastest point of the foot's
## descent, the moment the descent has slowed to a quarter of that speed
## (interpolated between frames).
func _plant_offsets(steps: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s: Array in steps:
		var ts: float = s[0]
		var foot: int = s[1]
		var idx: Array[int] = []
		for k in _samples.size():
			if _samples[k][0] >= ts - 0.35 and _samples[k][0] <= ts + 0.12:
				idx.append(k)
		if idx.size() < 4:
			continue
		var fall := {}
		for k in idx:
			if k == 0:
				continue
			var dt: float = _samples[k][0] - _samples[k - 1][0]
			if dt > 0.0:
				fall[k] = (_samples[k - 1][1 + foot] - _samples[k][1 + foot]) / dt
		var peak_k := -1
		var peak := 0.0
		for k: int in fall:
			if _samples[k][0] <= ts and fall[k] > peak:
				peak = fall[k]
				peak_k = k
		if peak_k < 0 or peak < 0.3:
			continue
		for k: int in fall:
			if k > peak_k and fall.has(k - 1) and fall[k] < 0.25 * peak:
				var a: float = fall[k - 1]
				var b: float = fall[k]
				var frac := clampf((a - 0.25 * peak) / maxf(a - b, 1e-6), 0.0, 1.0)
				var contact: float = lerpf(_samples[k - 1][0], _samples[k][0], frac)
				out.append(ts - contact)
				break
	return out


## The ankle trace and the steps of one gait, as CSV in the output folder.
func _write_trace(label: String, steps: Array) -> void:
	var file := FileAccess.open(str(t._out_dir).path_join("trace_%s.csv" % label), FileAccess.WRITE)
	if file == null:
		return
	file.store_line("t,h_left,h_right,v_left,v_right,gait")
	for sm: Array in _samples:
		file.store_line("%.4f,%.4f,%.4f,%.3f,%.3f,%.3f" % sm)
	for st: Array in steps:
		file.store_line("step,%.4f,%d,%s,%s" % st)


func _timing_report() -> void:
	t.log_line("footstep timing over all gaits: %d steps, offset to foot contact mean %.0f ms, max |%.0f| ms, within 35 ms (about a frame): %d" % [
		_all_offsets.size(), _mean(_all_offsets) * 1000.0, _max_abs(_all_offsets) * 1000.0, _count_within(_all_offsets, 0.035)])
	# A trace of one walk, for eyeballing: heights every ~50 ms.
	var line := PackedStringArray()
	for i in range(0, mini(_samples.size(), 60), 3):
		line.append("%.3f/%.3f" % [_samples[i][1], _samples[i][2]])
	t.log_line("ankle trace (L/R m above lowest): " + " ".join(line))


func _body_moves() -> void:
	# Run, jump, land; then stop dead; then a hard turn.
	var mark := WorldAudioLog.entries.size()
	t.player.teleport(Vector3(20, 0, 25), PI * 0.5)
	t.player.camera_rig.set_view(deg_to_rad(-90), deg_to_rad(-12))
	Input.action_press("move_forward")
	await t.wait(0.9)
	t.press_once("jump")
	await t.wait(1.1)
	Input.action_release("move_forward")
	await t.wait(0.6)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await t.wait(1.2)
	Input.action_release("move_forward")
	Input.action_press("move_back")
	await t.wait(0.5)
	Input.action_release("move_back")
	Input.action_release("sprint")
	await t.wait(0.5)
	# Ledge: hang on the 3.0 m wall, then climb.
	t.player.teleport(Vector3(0, 0, -19), PI)
	t.player.camera_rig.set_view(0.0, deg_to_rad(-5))
	Input.action_press("move_forward")
	await t.wait(0.3)
	Input.action_press("jump")
	await t.wait(0.45)
	Input.action_release("jump")
	Input.action_release("move_forward")
	await t.wait(0.3)
	Input.action_press("move_forward")
	await t.wait(1.3)
	Input.action_release("move_forward")
	# Mantle the 1.8 m deck.
	t.player.teleport(Vector3(-6, 0, -13), PI / 2.0 + PI)
	t.player.camera_rig.set_view(-PI / 2.0, deg_to_rad(-15))
	Input.action_press("move_forward")
	await t.wait(0.45)
	Input.action_press("jump")
	await t.wait(0.9)
	Input.action_release("jump")
	Input.action_release("move_forward")
	# A long drop: off the 3 m wall's top.
	t.player.teleport(Vector3(0, 6.0, -17), PI)
	await t.wait(1.2)
	_dump(mark, ["jump", "land", "scuff", "grab", "climb", "cloth"])


func _props() -> void:
	var mark := WorldAudioLog.entries.size()
	var impacts: PropImpacts = _find(PropImpacts)
	t.log_line("props tracked: %d" % (impacts._bodies.size() if impacts else -1))
	# Run into the light crates, then the pyramid.
	await t.route(Vector3(-9, 0, -2.8), deg_to_rad(90), ["move_forward", "sprint"], [[1.8, ""]])
	await t.route(Vector3(-11, 0, -10), deg_to_rad(90), ["move_forward", "sprint"], [[1.6, ""]])
	# Drop each ball from 3 m, and the block from 1 m.
	for body: RigidBody3D in impacts._bodies:
		var tag := str(body.get_meta("surface"))
		if tag in ["rattan", "leather"] or (tag == "stone" and body.mass < 100.0):
			body.global_position += Vector3.UP * 3.0
			body.linear_velocity = Vector3(1.5, 0, 0)
			body.sleeping = false
		elif tag == "stone":
			body.global_position += Vector3.UP * 1.0
			body.sleeping = false
	await t.wait(3.0)
	# Push the heavy block (slides).
	await t.route(Vector3(-11.5 - 2.0, 0, -7.0), deg_to_rad(90), ["move_forward"], [[0.1, ""]])
	_dump(mark, ["prop"])
	var per_second := 0
	var entries := WorldAudioLog.entries.slice(mark)
	for i in entries.size():
		var n := 0
		for j in range(i, entries.size()):
			if entries[j].kind == "prop" and entries[j].t - entries[i].t < 1.0:
				n += 1
		per_second = maxi(per_second, n)
	t.log_line("props: %d impacts, at most %d in any second; voices now %d" % [WorldAudioLog.count("prop"), per_second, _voices()])


func _ambience() -> void:
	var amb: WorldAmbience = _find(WorldAmbience)
	if amb == null:
		t.log_line("ambience: MISSING")
		return
	amb._next_raptor = amb._time + 1.0
	var places := [["spawn", Vector3(0, 0, 3)], ["dojo inside", Vector3(13, 0.02, 12.5)], ["basin", Vector3(5.8, 0, 8.2)],
		["forest edge", Vector3(-38, 0, 30)], ["in forest", Vector3(55, 0, 45)], ["foothills high", Vector3(0, 0, -95)]]
	for place: Array in places:
		var p: Vector3 = place[1]
		p.y = maxf(p.y, WorldLayout.height_at(p.x, p.z) + 0.1)
		t.player.teleport(p, 0.0)
		await t.wait(3.5)
		var beds := PackedStringArray()
		for bed: String in amb._beds:
			var player: AudioStreamPlayer = amb._beds[bed]
			beds.append("%s %s" % [bed, "off" if player.stream_paused else "%.1f" % player.volume_db])
		var near_water: float = t.player.global_position.distance_to(amb._water.global_position)
		t.log_line("ambience %-14s open %.2f forest %.2f dojo %.2f gust %.2f | %s | water %.1f m, banners %s | voices %d" % [
			place[0], amb.openness, amb.forest_near, amb.dojo, amb.gust, ", ".join(beds), near_water,
			", ".join(amb._banners.map(func(b: AudioStreamPlayer3D) -> String: return "%.0f" % b.volume_db)), _voices()])
	t.log_line("ambience events: birds %d, creaks %d, trees indexed %d cells" % [WorldAudioLog.count("bird"), WorldAudioLog.count("creak"), amb._trees.size()])
	var species := {}
	for e in WorldAudioLog.entries:
		if e.kind == "bird":
			species[e.name] = species.get(e.name, 0) + 1
	t.log_line("bird calls by species: %s" % species)


func _ui() -> void:
	var mark := WorldAudioLog.entries.size()
	t.player.teleport(Vector3(0, 0, 3), 0.0)
	await t.wait(0.3)
	SettingsMenu.open()
	await t.wait(0.6)
	var buttons: Array = SettingsMenu._root.find_children("*", "Button", true, false)
	var pressed := 0
	for b: Button in buttons:
		if b.is_visible_in_tree() and not (b is CheckButton) and not (b is OptionButton) and b.text in ["Camera", "Audio", "Display", "Interface"]:
			b.pressed.emit()
			pressed += 1
			await t.wait(0.15)
	for b: Button in buttons:
		if b is CheckButton and b.is_visible_in_tree():
			b.button_pressed = not b.button_pressed
			b.pressed.emit()
			await t.wait(0.15)
			b.button_pressed = not b.button_pressed
			b.pressed.emit()
			break
	var sliders: Array = SettingsMenu._root.find_children("*", "HSlider", true, false)
	for s: HSlider in sliders:
		if s.is_visible_in_tree():
			s.grab_focus()
			var v := s.value
			for k in 5:
				s.value = lerpf(s.min_value, s.max_value, 0.2 * k)
				await t.wait(0.06)
			s.value = v
			break
	t.log_line("ui: muffled ambience cutoff while paused %.0f Hz" % WorldAudioBuses.ambience_filter.cutoff_hz)
	SettingsMenu.close()
	await t.wait(0.8)
	t.log_line("ui: cutoff after closing %.0f Hz" % WorldAudioBuses.ambience_filter.cutoff_hz)
	_dump(mark, ["ui"])


func _summary() -> void:
	var kinds := {}
	for e in WorldAudioLog.entries:
		kinds[e.kind] = kinds.get(e.kind, 0) + 1
	t.log_line("audio_world summary: %s" % kinds)
	var surfaces := {}
	for e in WorldAudioLog.entries:
		if e.kind == "step":
			surfaces[e.surface] = surfaces.get(e.surface, 0) + 1
	t.log_line("steps by surface: %s" % surfaces)


func _dump(from: int, kinds: Array) -> void:
	for e in WorldAudioLog.entries.slice(from):
		if e.kind in kinds:
			t.log_line("  sound %-6s %-18s %-8s %6.1f dB" % [e.kind, e.name, e.surface, e.db])


func _find(type: Variant) -> Node:
	for node in t.get_tree().get_nodes_in_group(&"world_audio"):
		if is_instance_of(node, type):
			return node
	return null


func _voices() -> int:
	var n := 0
	for node in t.get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
		var p := node as AudioStreamPlayer3D
		if p.playing and not p.stream_paused and p.volume_db > -60.0:
			n += 1
	for node in t.get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		var p := node as AudioStreamPlayer
		if p.playing and not p.stream_paused and p.volume_db > -60.0:
			n += 1
	return n


func _mean(a: PackedFloat32Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += v
	return s / a.size()


func _min(a: PackedFloat32Array) -> float:
	return 0.0 if a.is_empty() else Array(a).min()


func _max(a: PackedFloat32Array) -> float:
	return 0.0 if a.is_empty() else Array(a).max()


func _max_abs(a: PackedFloat32Array) -> float:
	var m := 0.0
	for v in a:
		m = maxf(m, absf(v))
	return m


func _count_within(a: PackedFloat32Array, limit: float) -> int:
	var n := 0
	for v in a:
		n += 1 if absf(v) <= limit else 0
	return n
