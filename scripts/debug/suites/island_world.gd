extends RefCounted
## Fudajima playtest, the world: the crossing both ways and the island seen
## at every place, by day, at dusk and at night.
##
##  1. The start screen: "Fudajima · the Isle of Slips" fades to black and
##     the island opens out of it (a black-screen bug here was just fixed:
##     the frame brightness is measured all the way through).
##  2. The arrival: on the pier facing the town, places registered with
##     Island, the pier visited, arrival grace on, the ferryman's greeting.
##  3. Home by the island ferryman (ask, then cast off, by real interact
##     events): the valley's landing stage, the "left" greeting.
##  4. The valley ferryman takes you back (real interact), no black screen.
##  5. A tour: pier and town, square, market, inn, meadows, forest edge by
##     day and at dusk, the shrine, the watchtower (and inside it), the
##     marsh and the fishing hut, the beach and the open sea, the east
##     cliffs; the town's lanterns at dusk and night, the aura seam on the
##     horizon at night, the player's aura at night. Frame times per view.
##
## Run (windowed; island saves go to the out dir):
##   godot --path . -- --autotest=$(mktemp -d) --suite=island_world

var C = load("res://scripts/debug/suites/island_common.gd")
var t
var _visited: Array[StringName] = []


func run(t_) -> void:
	t = t_
	C.use_test_saves(t)
	Island.place_visited.connect(func(v: String, p: StringName) -> void:
		if v == Island.local_id:
			_visited.append(p))
	if Island.active:
		# Run after another island suite: go home first so the crossing is real.
		await C.ensure_valley(t)
	await _start_screen_crossing()
	await _arrival()
	await _ferry_home()
	await _valley_ferry()
	await _tour()
	C.set_hour(12.5)


# --- 1. The start screen ------------------------------------------------------------------

func _start_screen_crossing() -> void:
	C.check(t, "starts in the valley", C.scene_name(t) == "Sandbox", C.scene_name(t))
	var d: StoryDirector = C.director(t)
	if d == null:
		C.check(t, "valley has a story director", false)
		return
	var start := StartScreen.new()
	start.name = "StartScreenIsland"
	start.director = d
	d.add_child(start)
	await t.wait(1.4)
	await C.snap(t, "w01_title")
	start._choose("island")
	await t.wait(0.45)
	var mid: float = await C.snap(t, "w02_title_fading_out")
	await _cross_watch("start screen", "w03")
	C.check(t, "free training started for the crossing", bool(Progress.data.sandbox))
	t.log_line("  fading mid-way luma=%.3f" % mid)


## Watches a crossing: brightness every few frames until the island (or
## valley) scene is up, then through its fade-in. Fails on a screen still
## black 3 s after the new scene is ready.
func _cross_watch(label: String, prefix: String, to_root := "Island") -> void:
	var start := Time.get_ticks_msec()
	var samples: PackedStringArray = []
	var darkest := 1.0
	var ready_at := -1.0
	var shots_done := 0
	while (Time.get_ticks_msec() - start) < 60000:
		await t.get_tree().process_frame
		var s: Node = t.get_tree().current_scene
		if C.scene_name(t) == to_root and s and s.is_node_ready() and s.get_node_or_null(^"Player"):
			ready_at = (Time.get_ticks_msec() - start) / 1000.0
			break
		if Engine.get_process_frames() % 6 == 0:
			var l: float = await C.luma(t)
			darkest = minf(darkest, l)
			samples.append("%.1fs:%.2f" % [(Time.get_ticks_msec() - start) / 1000.0, l])
	C.check(t, "%s: the new scene loads" % label, ready_at >= 0.0, "%.1f s" % ready_at)
	if ready_at < 0.0:
		return
	t.player = t.get_tree().current_scene.get_node(^"Player")
	t.log_line("  %s fade-out samples: %s" % [label, " ".join(samples.slice(maxi(0, samples.size() - 12)))])
	# Through the fade-in.
	var after: PackedStringArray = []
	var t0 := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - t0) < 3200:
		var l: float = await C.luma(t)
		after.append("%.1fs:%.2f" % [(Time.get_ticks_msec() - t0) / 1000.0, l])
		if shots_done == 0 and Time.get_ticks_msec() - t0 > 300:
			await t.shot("%s_fade_in_early" % prefix)
			shots_done = 1
		elif shots_done == 1 and Time.get_ticks_msec() - t0 > 900:
			await t.shot("%s_fade_in_mid" % prefix)
			shots_done = 2
		await t.wait(0.15)
	t.log_line("  %s fade-in samples: %s" % [label, " ".join(after)])
	var final: float = await C.snap(t, "%s_after_fade" % prefix)
	C.check(t, "%s: no black screen after the crossing" % label, final > 0.05, "luma %.3f, darkest during fade %.3f" % [final, darkest])
	var fades: Array = _all_nodes(t.get_tree().root).filter(func(n: Node) -> bool: return n is IslandFade)
	var lingering := 0
	for f: IslandFade in fades:
		if f._rect and f._rect.color.a > 0.02:
			lingering += 1
	C.check(t, "%s: no fade left covering the screen" % label, lingering == 0, "%d fades in tree, %d opaque" % [fades.size(), lingering])


# --- 2. Arrival -------------------------------------------------------------------------------

func _arrival() -> void:
	if C.scene_name(t) != "Island":
		return
	var st: IslandState = C.state()
	C.check(t, "the island is active", Island.active and st != null, Island.current_island_id())
	C.check(t, "every place is registered", Island.places.size() == IslandLayout.PLACES.size(),
		"%d of %d" % [Island.places.size(), IslandLayout.PLACES.size()])
	C.check(t, "the player arrived (present, body registered)", st.is_present("you") and Island.bodies.get("you") == t.player)
	C.check(t, "the pier counts as visited", st.has_visited("you", &"pier"))
	C.check(t, "arrival grace is on", st.in_grace("you"), "clock %.1f" % st.clock)
	var p: Vector3 = t.player.global_position
	C.check(t, "the player stands on the pier", Vector2(p.x, p.z).distance_to(Vector2(IslandLayout.ARRIVAL.x, IslandLayout.ARRIVAL.z)) < 3.0
		and absf(p.y - IslandLayout.PIER_Y) < 0.6, "at %s" % p)
	var ferry := t.get_tree().get_first_node_in_group(&"island_ferryman") as IslandFerryman
	await t.wait(0.6)
	C.check(t, "the ferryman greets the arrival", ferry != null and ferry.is_speaking(), ferry._voice.text if ferry else "")
	await C.snap(t, "w04_arrival_pier")
	# The ferryman up close, speaking.
	if ferry:
		await C.look_at(t, Vector3(-0.6, 0, 163.0), ferry.global_position + Vector3.UP * 1.5, -6.0, 3.0)
		await t.wait(0.5)
		await C.snap(t, "w05_ferryman_close")
	await C.log_frames(t, "arrival pier")
	# Walking off the pier toward the town reaches a place by foot.
	await C.stand(t, Vector3(0, 0, 147), 0.0)
	Input.action_press("move_forward")
	await t.wait(3.2)
	Input.action_release("move_forward")
	await t.wait(0.6)
	await C.snap(t, "w06_walked_into_town")
	t.log_line("  walked to %s, visited=%s" % [t.player.global_position, st.visitors["you"].visited])


# --- 3. Home by the island ferry ---------------------------------------------------------------

func _ferry_home() -> void:
	if C.scene_name(t) != "Island":
		return
	var ferry := t.get_tree().get_first_node_in_group(&"island_ferryman") as IslandFerryman
	if ferry == null:
		C.check(t, "the island ferryman exists", false)
		return
	await C.look_at(t, Vector3(-0.3, 0, 165.6), ferry.global_position + Vector3.UP * 1.3, -8.0, 3.2)
	await t.wait(0.5)
	C.check(t, "island ferryman offers the crossing", ferry._prompt_label.visible, ferry._prompt_label.text)
	await C.snap(t, "w07_island_ferry_prompt")
	await C.tap(t, &"interact")
	await t.wait(0.6)
	C.check(t, "first ask: he checks you mean it", ferry.prompt == "cast off" and Island.active, ferry._voice.text)
	await C.snap(t, "w08_island_ferry_ask")
	await C.tap(t, &"interact")
	await t.wait(0.3)
	await C.snap(t, "w09_island_ferry_cast_off")
	await _cross_watch("island ferry", "w10", "Sandbox")
	if C.scene_name(t) != "Sandbox":
		return
	await t.wait(1.2)
	C.check(t, "back in the valley with outcome LEFT", not Island.active and Island.last_outcome == IslandRules.Outcome.LEFT, Island.last_reason)
	var at: Vector3 = ValleyPier.arrival().origin
	var p: Vector3 = t.player.global_position
	C.check(t, "standing on the valley landing stage", Vector2(p.x - at.x, p.z - at.z).length() < 2.0, "at %s, stage %s" % [p, at])
	var vp := t.get_tree().get_first_node_in_group(&"valley_pier") as ValleyPier
	C.check(t, "valley ferryman greets the return", vp != null and vp.ferryman.is_speaking(), vp.ferryman._voice.text if vp else "")
	await C.snap(t, "w11_valley_return")


# --- 4. The valley ferryman --------------------------------------------------------------------

func _valley_ferry() -> void:
	var vp := t.get_tree().get_first_node_in_group(&"valley_pier") as ValleyPier
	if vp == null:
		C.check(t, "the valley has a landing stage", false)
		return
	await C.ensure_free_training(t)
	var at: Vector3 = ValleyPier.arrival().origin
	t.player.teleport(at + Vector3.UP * 0.05, ValleyPier.arrival().basis.get_euler().y)
	var to_ferry := vp.ferryman.global_position - at
	t.player.camera_rig.set_view(atan2(-to_ferry.x, -to_ferry.z) + 0.5, deg_to_rad(-10))
	t.player.camera_rig.distance = 4.0
	await t.wait(1.0)
	C.check(t, "valley ferryman offers Fudajima", vp.ferryman._prompt_label.visible and vp.ferryman.prompt == "cross to Fudajima",
		vp.ferryman._prompt_label.text)
	await C.snap(t, "w12_valley_ferry_prompt")
	await C.tap(t, &"interact")
	await t.wait(0.4)
	await C.snap(t, "w13_valley_ferry_casting_off")
	await _cross_watch("valley ferry", "w14")
	if C.scene_name(t) == "Island":
		await C.wait_spawned(t)
		C.check(t, "back on the same island (resumed)", Island.active, Island.current_island_id())


# --- 5. The tour ---------------------------------------------------------------------------------

func _view(label: String, from: Vector3, target: Vector3, pitch := -10.0, distance := 5.0, settle := 1.2) -> void:
	await C.look_at(t, from, target, pitch, distance)
	await t.wait(settle)
	await C.snap(t, label)
	await C.log_frames(t, label, 1.0)


func _tour() -> void:
	if C.scene_name(t) != "Island":
		return
	C.set_hour(12.5)
	if WorldWeather.current:
		WorldWeather.current.set_state(WorldWeather.State.CLEAR, true)
	await _view("w20_pier_to_town", Vector3(0, 0, 162), Vector3(0, 6, 112), -6.0, 5.0)
	await _view("w21_pier_from_quay", Vector3(-14, 0, 140), Vector3(2, 1, 162), -12.0, 6.0)
	await _view("w22_town_square", Vector3(0, 0, 124), Vector3(0, 1, 104), -10.0, 6.0)
	await _view("w23_notice_board", Vector3(-4.5, 0, 104.5), IslandLayout.NOTICE_BOARD + Vector3(0, 3.0, 0), -6.0, 3.6)
	await _view("w24_market", Vector3(-12, 0, 108), Vector3(-30, 1, 108), -10.0, 5.0)
	await _view("w25_inn", Vector3(22, 0, 100), Vector3(23, 3, 118), -6.0, 5.0)
	await _view("w26_meadows", Vector3(0, 0, 74), Vector3(0, 3, 30), -8.0, 6.0)
	await _view("w27_forest_edge_day", Vector3(1, 0, -4), Vector3(0, 3, -40), -6.0, 5.0)
	await _view("w28_shrine_day", Vector3(-14, 0, -80), Vector3(-15, 2, -99), -6.0, 5.0)
	await _view("w29_watchtower", Vector3(98, 0, -4), Vector3(118, 5, -11.5), -4.0, 6.0)
	await _view("w30_watchtower_inside", Vector3(117.6, 0, -11.2), Vector3(117.6, 8, -16), 25.0, 2.5)
	await _view("w31_marsh", Vector3(-88, 0, 27), Vector3(-114, 1, 20), -10.0, 6.0)
	await _view("w32_fishing_hut", Vector3(-116, 0, 42), Vector3(-129, 2, 39.5), -8.0, 5.0)
	# The beach and the open sea, south-west; the east cliffs.
	var a := 3.0 * PI / 4.0
	var r := IslandLayout.shore_radius(a)
	var beach := Vector3(cos(a), 0, sin(a)) * (r - 10.0)
	await _view("w33_beach_out_to_sea", beach, Vector3(cos(a), 0, sin(a)) * (r + 60.0), -6.0, 5.0)
	var along := Vector3(cos(a + 0.12), 0, sin(a + 0.12)) * (r - 2.0)
	await _view("w34_beach_shoreline", beach, along + Vector3.UP, -14.0, 6.0)
	# The east cliffs, seen along the coast from the plateau's south end.
	var ca := 0.35
	var cliff := Vector3(cos(ca), 0, sin(ca)) * (IslandLayout.shore_radius(ca) - 8.0)
	var north := Vector3(cos(-0.35), 0, sin(-0.35)) * (IslandLayout.shore_radius(-0.35) + 4.0)
	await _view("w35_east_cliffs", cliff, north + Vector3(0, -6, 0), -10.0, 6.0)
	# Dusk: the forest edge and the town's lanterns.
	C.set_hour(WorldTime.sunset_hour() + 0.25)
	await t.wait(0.4)
	await _view("w36_forest_edge_dusk", Vector3(1, 0, -4), Vector3(0, 3, -40), -6.0, 5.0, 2.5)
	await _view("w37_forest_path_dusk", Vector3(-6, 0, -50), Vector3(-13, 2, -72), -6.0, 4.5)
	await _view("w38_town_dusk", Vector3(0, 0, 128), Vector3(0, 3, 100), -8.0, 6.0, 2.5)
	var lights: Array = _all_nodes(t.get_tree().current_scene).filter(func(n: Node) -> bool: return n is IslandLights)
	var il: IslandLights = lights[0] if not lights.is_empty() else null
	var lit := 0
	if il:
		for l in il.lights:
			if l.visible:
				lit += 1
	C.check(t, "lanterns light at dusk", il != null and lit > 0 and il.lit_amount() > 0.2,
		"%d of %d lit, amount %.2f" % [lit, il.lights.size() if il else 0, il.lit_amount() if il else 0.0])
	await _view("w39_shrine_dusk", Vector3(-14, 0, -80), Vector3(-15, 2, -99), -6.0, 5.0, 2.0)
	# Night: town, the seam on the horizon, the aura.
	C.set_hour(23.0)
	await t.wait(0.4)
	await _view("w40_town_night", Vector3(0, 0, 128), Vector3(0, 3, 100), -8.0, 6.0, 2.5)
	await _view("w41_seam_night_pier", Vector3(0, 0, 168), Vector3(0, 30, 600), 4.0, 4.0, 2.0)
	await _view("w42_seam_night_east", Vector3(0, 0, 10), Vector3(900, 60, 10), 2.0, 4.0, 1.5)
	var sea := t.get_tree().current_scene.get_node_or_null(^"Sea") as IslandSea
	if sea:
		t.log_line("  seam strength at night=%.3f" % float(sea.seam_material.get_shader_parameter("strength")))
	await C.look_at(t, Vector3(-1.0, 0, 150), Vector3(0, 1.4, 160), -6.0, 3.0)
	t.player.global_position = Vector3(0, IslandLayout.PIER_Y + 0.05, 156)
	t.player.camera_rig.set_view(PI - 0.4, deg_to_rad(-8))
	await t.wait(1.0)
	await C.snap(t, "w43_aura_night_ten")
	Input.action_press("ren")
	await t.wait(1.4)
	await C.snap(t, "w44_aura_night_ren")
	Input.action_release("ren")
	await t.wait(0.8)
	C.set_hour(12.5)
	await t.wait(0.5)
	# Standing inside a place's radius registers it (the world checks every 0.4 s).
	for id: StringName in [&"market", &"forest_shrine", &"marsh", &"fishing_hut", &"forest_edge"]:
		var at := IslandLayout.place_point(id)
		await C.stand(t, C.walkable_near(at, at + Vector3(0, 0, 3), 2.0), 0.0)
		await t.wait(0.6)
	var st: IslandState = C.state()
	t.log_line("  visited: %s (place_visited signals: %s)" % [st.visitors["you"].visited, _visited])
	var all_in := true
	for id: StringName in [&"market", &"forest_shrine", &"watchtower", &"marsh", &"fishing_hut", &"forest_edge", &"meadow", &"inn"]:
		all_in = all_in and st.has_visited("you", id) and id in _visited
	C.check(t, "standing in a place registers the visit (state and signal)", all_in, str(st.visitors["you"].visited))


func _all_nodes(root: Node) -> Array:
	var out: Array = [root]
	for child in root.get_children():
		out.append_array(_all_nodes(child))
	return out
