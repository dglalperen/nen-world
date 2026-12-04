extends RefCounted
## Rendering benchmark: a fixed set of camera views through the valley (the
## compound, the dojo, the falls, the forest edge, the open meadow, the
## mountains), at noon, dusk and night, clear and in rain, under three loads:
##   solo  - just the player, in Ten;
##   hatsu - the player in Ren with a composed Hatsu: a mist field laid and a
##           beam held;
##   fight - three Nen users at it in the dojo: Tsumugi and a wanderer
##           against the player (Ren, Hatsu), each using their Hatsu.
## For every shot it logs the frame time (median and 90th percentile, vsync
## off, no cap), the GPU time of the main viewport (RenderingServer's
## measured render time), draw calls, primitives and objects (scene and
## shadow passes). Run with
##   godot --path . -- --autotest=<dir> --suite=perf_gpu
## and narrow it with environment variables (comma lists):
##   PERF_LOADS=solo,hatsu,fight     PERF_VIEWS=compound,dojo,falls,forest,meadow,mountains
##   PERF_TIMES=noon,dusk,night      PERF_WEATHER=clear,rain
##   PERF_AB=<toggle,...>   each shot is measured with the toggle off and on,
##                          alternating (A B A B), so other programs' load on
##                          the machine falls on both sides alike. Toggles:
##                          shadows, ssao, ssr, glow, fog, volfog, grass,
##                          forest, undergrowth, rocks, vegetation, terrain,
##                          water, weatherfx, lights, aura, effects, life, msaa,
##                          scale75, sky, atlas4k (8192 vs 4096 shadow atlas),
##                          grass_bake (baked clear mask vs per-vertex loops),
##                          preset_low / preset_medium / preset_ultra (High
##                          vs that preset)
##   PERF_PRESETS=low,medium,high,ultra   repeat everything under each preset
##   PERF_REPEAT=n      measure each shot n times
##   PERF_FRAMES=n      frames per measurement (default 90)
##   PERF_SHOTS=1       save a screenshot of each view
## The log lines start with "perf " and are easy to grep and compare.

const VIEWS := {
	# at, look at, camera distance, pitch (degrees)
	"compound": [Vector3(0, 0, 33), Vector3(0, 1, 0), 5.0, -6.0],
	"dojo": [Vector3(-3.0, 0, 15.0), Vector3(13, 2.0, 9.0), 4.5, -8.0],
	"falls": [Vector3(-27.5, 0, -24.0), WorldSites.FALLS + Vector3.UP * 3.5, 6.0, -2.0],
	"forest": [Vector3(-36.0, 0, 26.0), Vector3(-70.0, 6.0, 52.0), 5.0, -4.0],
	"meadow": [Vector3(30.0, 0, 12.0), Vector3(60.0, 2.0, 2.0), 5.0, -6.0],
	"mountains": [Vector3(0, 0, -30), Vector3(0, 60, -320), 5.0, 6.0],
}
const HOURS := {"noon": 12.5, "dusk": 17.75, "night": 23.0}
const LOAD_VIEWS := {
	"solo": ["compound", "dojo", "falls", "forest", "meadow", "mountains"],
	"hatsu": ["compound", "meadow"],
	"fight": ["dojo"],
}

var t
var player: Player
var rig: CameraRig
var scene: Node
var env: Environment
var sun: DirectionalLight3D
var clock: WorldTime
var weather: WorldWeather
var vp_rid: RID
var frames := 90
var repeat := 1
var shots := false
var _results: Array[Dictionary] = []
var _load := "solo"
var _fighters: Array = []
var _hatsu_clock := 0.0
var _feeding := false


func run(test) -> void:
	t = test
	player = t.player
	rig = player.camera_rig
	scene = t.get_tree().current_scene
	env = (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	sun = scene.get_node("Sun") as DirectionalLight3D
	clock = WorldTime.current
	weather = WorldWeather.current
	vp_rid = t.get_viewport().get_viewport_rid()
	frames = int(_env("PERF_FRAMES", "90"))
	repeat = maxi(1, int(_env("PERF_REPEAT", "1")))
	shots = _env("PERF_SHOTS", "") != ""
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var spawner := t.get_tree().get_first_node_in_group(&"wanderer_spawner") as WandererSpawner
	if spawner:
		spawner.auto = false
		spawner.clear_all(true)
	if clock:
		clock.drive(true)
		clock.running = false
	if weather:
		weather.drive(true)
		weather.changing = false
	t.log_line("perf window=%s viewport=%s scale=%.2f msaa=%d preset=%s gpu=%s" % [DisplayServer.window_get_size(),
		t.get_viewport().get_visible_rect().size, t.get_viewport().scaling_3d_scale, t.get_viewport().msaa_3d,
		_preset_name(), RenderingServer.get_video_adapter_name()])

	var loads := _list("PERF_LOADS", "solo,hatsu,fight")
	var views := _list("PERF_VIEWS", ",".join(VIEWS.keys()))
	var times := _list("PERF_TIMES", "noon,dusk,night")
	var weathers := _list("PERF_WEATHER", "clear,rain")
	var toggles := _list("PERF_AB", "")
	var presets := _list("PERF_PRESETS", "")
	if presets.is_empty():
		presets = [""]
	var feeder := func() -> void: _feed()
	t.get_tree().process_frame.connect(feeder)
	for preset: String in presets:
		if preset != "":
			Settings.call(&"apply_preset", preset)
			await t.wait(0.5)
			t.log_line("perf preset %s (scale %.2f msaa %d)" % [preset, t.get_viewport().scaling_3d_scale, t.get_viewport().msaa_3d])
		for load_name: String in loads:
			_load = load_name
			await _begin_load()
			for view: String in views:
				if not view in LOAD_VIEWS.get(load_name, []):
					continue
				for hour: String in times:
					for sky: String in weathers:
						await _shot(preset, view, hour, sky, toggles)
			await _end_load()
	t.get_tree().process_frame.disconnect(feeder)
	_summary()
	if clock:
		clock.drive(false)
	if weather:
		weather.set_state(WorldWeather.State.CLEAR, true)
		weather.drive(false)
	RenderingServer.viewport_set_measure_render_time(vp_rid, false)


func _env(key: String, fallback: String) -> String:
	var v := OS.get_environment(key)
	return fallback if v.is_empty() else v


func _list(key: String, fallback: String) -> Array:
	var out := []
	for part in _env(key, fallback).split(",", false):
		out.append(part.strip_edges().to_lower())
	return out


func _preset_name() -> String:
	return String(Settings.get(&"graphics_preset_name")) if Settings.has_method(&"apply_preset") else "-"


# --- One shot ----------------------------------------------------------------------

func _shot(preset: String, view: String, hour: String, sky: String, toggles: Array) -> void:
	if clock:
		clock.set_hour(HOURS[hour])
	if weather:
		weather.set_state(WorldWeather.State.RAIN if sky == "rain" else WorldWeather.State.CLEAR, true)
	_place(view)
	# Lanterns and the weather ease in; grass chunks follow the camera.
	await t.wait(1.8)
	var tag := "%s%s/%s/%s/%s" % [(preset + ":") if preset != "" else "", _load, view, hour, sky]
	if shots:
		await t.shot("perf_%s" % tag.replace("/", "_").replace(":", "_"))
	for r in repeat:
		if toggles.is_empty():
			_record(tag, "", await _measure())
		for toggle: String in toggles:
			# A B A B: base, toggle off, base, toggle off.
			var a1 := await _measure()
			_set_toggle(toggle, false)
			if shots and r == 0:
				await t.wait(0.3)
				await t.shot("perf_%s_no_%s" % [tag.replace("/", "_").replace(":", "_"), toggle])
			var b1 := await _measure()
			_set_toggle(toggle, true)
			var a2 := await _measure()
			_set_toggle(toggle, false)
			var b2 := await _measure()
			_set_toggle(toggle, true)
			var a := _mean(a1, a2)
			var b := _mean(b1, b2)
			_record(tag, "base", a)
			_record(tag, "no_" + toggle, b)
			t.log_line("perf ab %s %s: frame %.2f -> %.2f ms (%+.2f), draws %d -> %d, prims %dk -> %dk, shadow draws %d -> %d, shadow prims %dk -> %dk" % [tag, toggle,
				a.frame, b.frame, b.frame - a.frame, a.draws, b.draws, a.prims / 1000, b.prims / 1000, a.sdraws, b.sdraws, a.sprims / 1000, b.sprims / 1000])


func _place(view: String) -> void:
	var v: Array = VIEWS[view]
	var at: Vector3 = v[0]
	var look: Vector3 = v[1]
	var ground := maxf(WorldLayout.height_at(at.x, at.z), 0.0)
	var foot := Vector3(at.x, ground, at.z)
	var d := look - foot
	var yaw := atan2(-d.x, -d.z)
	if _load == "fight":
		# The bout is on the dojo mat; the camera stands back to see all three.
		foot = Vector3(12.0, 0.02, 13.2)
		yaw = atan2(-(16.0 - 12.0), -(13.2 - 18.5))
		player.teleport(foot, yaw + PI)
		rig.set_view(yaw + deg_to_rad(35.0), deg_to_rad(-12.0))
		rig.distance = 6.5
		rig.snap_to_target()
		return
	player.teleport(foot, yaw + PI)
	rig.set_view(yaw + (deg_to_rad(25.0) if _load == "hatsu" else 0.0), deg_to_rad(float(v[3])))
	rig.distance = float(v[2])
	rig.snap_to_target()


## Frame time (median, 90th percentile), GPU time (median) and the render
## counters of the last frame, over `frames` frames.
func _measure() -> Dictionary:
	await t.wait(0.25)
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var render_cpu: Array[float] = []
	var scripts_ms: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in frames:
		await t.get_tree().process_frame
		var now := Time.get_ticks_usec()
		cpu.append((now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp_rid))
		render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu())
		scripts_ms.append(1000.0 * Performance.get_monitor(Performance.TIME_PROCESS))
	cpu.sort()
	gpu.sort()
	render_cpu.sort()
	scripts_ms.sort()
	var info := func(kind: int, what: int) -> int:
		return RenderingServer.viewport_get_render_info(vp_rid, kind, what)
	return {
		"frame": cpu[cpu.size() / 2],
		"p90": cpu[int(cpu.size() * 0.9)],
		"gpu": gpu[gpu.size() / 2],
		"rcpu": render_cpu[render_cpu.size() / 2],
		"script": scripts_ms[scripts_ms.size() / 2],
		"draws": info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"prims": info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"objs": info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
		"sdraws": info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"sprims": info.call(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
	}


func _mean(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for k: String in a:
		out[k] = (a[k] + b[k]) / 2.0
	return out


func _record(tag: String, variant: String, m: Dictionary) -> void:
	m["tag"] = tag
	m["variant"] = variant
	_results.append(m)
	t.log_line("perf %s%s frame=%.2f p90=%.2f fps=%.0f gpu=%.2f render_cpu=%.2f process=%.2f draws=%d prims=%dk objs=%d shadow_draws=%d shadow_prims=%dk" % [
		tag, (" [" + variant + "]") if variant != "" else "", m.frame, m.p90, 1000.0 / maxf(m.frame, 0.01), m.gpu, m.rcpu, m.script,
		m.draws, m.prims / 1000, m.objs, m.sdraws, m.sprims / 1000])


func _summary() -> void:
	var groups := {}
	for m: Dictionary in _results:
		if m.variant != "" and m.variant != "base":
			continue
		var parts: PackedStringArray = String(m.tag).split("/")
		var key := parts[0]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(m)
	for key: String in groups:
		var list: Array = groups[key]
		var f := 0.0
		var g := 0.0
		var worst := 0.0
		var worst_tag := ""
		for m: Dictionary in list:
			f += m.frame
			g += m.gpu
			if m.frame > worst:
				worst = m.frame
				worst_tag = m.tag
		t.log_line("perf summary %s: %d shots, mean frame %.2f ms (%.0f fps), mean gpu %.2f ms, worst %.2f ms (%s)" % [key, list.size(),
			f / list.size(), 1000.0 * list.size() / f, g / list.size(), worst, worst_tag])


# --- Loads -------------------------------------------------------------------------

func _begin_load() -> void:
	var nen := player.nen
	nen.aura.reserve = nen.aura.stats.reserve_max
	match _load:
		"hatsu":
			_apply_emitter_design()
			Input.action_press("ren")
			await t.wait(0.6)
		"fight":
			await _start_fight()


func _end_load() -> void:
	var nen := player.nen
	nen.hatsu_release()
	Input.action_release("ren")
	for f: Node in _fighters:
		if is_instance_valid(f):
			if f is Wanderer:
				f.queue_free()
			else:
				f.autonomous = true
				f.reset_to(f.home, f.home_yaw)
	_fighters.clear()
	var fx := NenEffects.find(player)
	if fx:
		fx.clear_all()
	if nen.design and nen.design.is_composed():
		nen.apply_design(null)
	await t.wait(0.6)


func _apply_emitter_design() -> void:
	var nen := player.nen
	nen.set_nen_type(NenType.Type.EMITTER)
	var moves := [
		HatsuParts.make_move("Fog Bank", &"field", [&"slow", &"mark"], &"mist", &"press", {&"carrier": {&"duration": 1.0}}),
		HatsuParts.make_move("Pressing Ray", &"beam", [&"knockback"]),
	]
	var d := HatsuDesign.composed("Bench Lantern", moves)
	d.sealed_at = int(Time.get_unix_time_from_system())
	nen.apply_design(d)
	_hatsu_clock = 0.0


func _start_fight() -> void:
	var partner := t.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	var spawner := t.get_tree().get_first_node_in_group(&"wanderer_spawner") as WandererSpawner
	_apply_emitter_design()
	player.teleport(Vector3(12.0, 0.02, 13.2), -PI / 2.0)
	if partner:
		partner.set_level(OpponentTier.Level.ADEPT)
		partner.reset_to(partner.arena + Vector3.UP * 0.02, partner.home_yaw)
		partner.start_bout(player)
		_fighters.append(partner)
	if spawner:
		var w := spawner.spawn(_wanderer_seed(), WandererIdentity.Archetype.RIVAL, Vector3(13.5, 0.02, 9.5), false)
		if w:
			w.greeted = true
			w.begin_life(Wanderer.Life.PAUSE, 1e9)
			w.start_bout(player)
			_fighters.append(w)
	await t.wait(3.0)
	Input.action_press("ren")
	await t.wait(0.4)


## A wanderer with a ranged Hatsu, Adept or better.
func _wanderer_seed() -> int:
	for s in 2000:
		var seed_ := 3000 + s * 7 + 11
		var id := WandererIdentity.generate(seed_, WandererIdentity.Archetype.RIVAL)
		if id.level >= OpponentTier.Level.ADEPT and id.design and HatsuParts.carrier_of(id.design.moves[0]) in [&"shot", &"beam", &"field", &"seeker"]:
			return seed_
	return 11


## Every frame of a Hatsu load: keeps everyone's aura topped up, the field
## laid, the beam held, and the fighters using their Hatsu now and then.
func _feed() -> void:
	if _load == "solo" or _feeding:
		return
	_feeding = true
	var nen := player.nen
	nen.aura.reserve = nen.aura.stats.reserve_max
	player.combat.health = player.combat.max_health
	_hatsu_clock -= t.get_process_delta_time()
	if nen.hatsu and nen.hatsu.has_method(&"select_move") and _hatsu_clock <= 0.0:
		_hatsu_clock = 7.0
		_cast_field_then_beam()
	for f: Node in _fighters:
		if is_instance_valid(f):
			f.aura.reserve = f.stats.reserve_max
			f.health = f.profile.max_health
			if f.phase == SparringPartner.Phase.FIGHTING and f._since_hatsu > 2.5 and f.act == SparringPartner.Act.NONE:
				f.use_hatsu(OpponentHatsu.LINE)
	_feeding = false


func _cast_field_then_beam() -> void:
	var nen := player.nen
	nen.hatsu_release()
	nen.hatsu.call(&"select_move", 0)
	await t.get_tree().process_frame
	nen.hatsu_press()
	await t.wait(0.1)
	nen.hatsu_release()
	await t.wait(0.9)
	if nen.hatsu == null:
		return
	nen.hatsu.call(&"select_move", 1)
	await t.get_tree().process_frame
	nen.hatsu_press()


# --- A/B toggles -------------------------------------------------------------------

func _set_toggle(toggle: String, on: bool) -> void:
	match toggle:
		"shadows":
			# DayLighting re-applies the sun's shadow a few times a second.
			if clock and clock.lighting:
				clock.lighting.set_process(on)
			sun.shadow_enabled = on
		"ssao": env.ssao_enabled = on and Settings.ssao
		"ssr": env.ssr_enabled = on
		"glow": env.glow_enabled = on and Settings.glow
		"fog": env.fog_enabled = on
		"volfog": env.volumetric_fog_enabled = on
		"sky":
			env.background_mode = Environment.BG_SKY if on else Environment.BG_COLOR
		"msaa":
			t.get_viewport().msaa_3d = (Settings.MSAA_LEVELS[Settings.msaa] if on else Viewport.MSAA_DISABLED) as Viewport.MSAA
		"scale75":
			t.get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if on else Viewport.SCALING_3D_MODE_FSR
			t.get_viewport().scaling_3d_scale = 1.0 if on else 0.75
		"vegetation": _show(scene.get_node_or_null("Vegetation"), on)
		"grass":
			for c in _children_named(scene.get_node_or_null("Vegetation"), "Grass"):
				_show(c, on)
		"forest": _show(scene.get_node_or_null("Vegetation/Forest"), on)
		"undergrowth": _show(scene.get_node_or_null("Vegetation/Undergrowth"), on)
		"rocks": _show(scene.get_node_or_null("Vegetation/Rocks"), on)
		"terrain": _show(scene.get_node_or_null("Ground"), on)
		"water": _show(scene.get_node_or_null("World/Water"), on)
		"life": _show(scene.get_node_or_null("World/Life"), on)
		"weatherfx": _show(scene.get_node_or_null("World/Weather/WeatherFx"), on)
		"lights":
			var lights := scene.get_node_or_null("World/NightLights")
			if lights:
				lights.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
				for l: Node in lights.get_children():
					if not on:
						(l as Light3D).visible = false
		"aura":
			for n: Node in t.get_tree().root.find_children("*", "AuraVisual", true, false):
				_show(n, on)
			for n: Node in t.get_tree().root.find_children("*", "OpponentAura", true, false):
				_show(n, on)
		"effects":
			for n: Node in t.get_tree().root.find_children("*", "", true, false):
				if n is Node3D and n.get_script() and String(n.get_script().resource_path).contains("/hatsu/compose/"):
					_show(n, on)
		"flame":
			for n: Node in t.get_tree().root.find_children("*", "AuraFlame", true, false):
				_show(n, on)
		"shells":
			for n: Node in t.get_tree().root.find_children("*Aura?", "MeshInstance3D", true, false):
				_show(n, on)
		"wisps":
			for v: Node in t.get_tree().root.find_children("*", "AuraVisual", true, false):
				for n: Node in v.get_children():
					if n is GPUParticles3D:
						_show(n, on)
		"auralight":
			for v: Node in t.get_tree().root.find_children("*", "AuraVisual", true, false):
				for n: Node in v.get_children():
					if n is OmniLight3D:
						_show(n, on)
		"grass_masks":
			for c in _children_named(scene.get_node_or_null("Vegetation"), "Grass"):
				var m: ShaderMaterial = c.get(&"_material")
				if not m.has_meta(&"fp"):
					m.set_meta(&"fp", m.get_shader_parameter("footprint_count"))
					m.set_meta(&"pc", m.get_shader_parameter("path_count"))
				m.set_shader_parameter("footprint_count", m.get_meta(&"fp") if on else 0)
				m.set_shader_parameter("path_count", m.get_meta(&"pc") if on else 0)
		"terrain_wear":
			var m: ShaderMaterial = scene.get_node("Ground").get(&"material")
			if not m.has_meta(&"fp"):
				m.set_meta(&"fp", m.get_shader_parameter("footprint_count"))
				m.set_meta(&"pc", m.get_shader_parameter("path_count"))
			m.set_shader_parameter("footprint_count", m.get_meta(&"fp") if on else 0)
			m.set_shader_parameter("path_count", m.get_meta(&"pc") if on else 0)
		"prepass": ProjectSettings.set_setting("rendering/driver/depth_prepass/enable", on)
		"ssao_prepass":
			env.ssao_enabled = on and Settings.ssao
			ProjectSettings.set_setting("rendering/driver/depth_prepass/enable", on)
		"atlas4k": RenderingServer.directional_shadow_atlas_set_size(8192 if on else 4096, true)
		"grass_bake":
			# Off: the grass works out footprints and paths per vertex again.
			for c in _children_named(scene.get_node_or_null("Vegetation"), "Grass"):
				var m: ShaderMaterial = c.get(&"_material")
				if not m.has_meta(&"clear_rect"):
					m.set_meta(&"clear_rect", m.get_shader_parameter("clear_rect"))
				m.set_shader_parameter("clear_rect", m.get_meta(&"clear_rect") if on else Vector4.ZERO)
		"preset_low", "preset_medium", "preset_ultra":
			# On: High; off: the named preset (so A is High, B the preset).
			Settings.call(&"apply_preset", "high" if on else toggle.trim_prefix("preset_"))
		"blend_splits": sun.directional_shadow_blend_splits = on
		"terrain_shadows":
			for c: Node in scene.get_node("Ground/Chunks").get_children():
				var g := c as GeometryInstance3D
				if not g.has_meta(&"cast"):
					g.set_meta(&"cast", g.cast_shadow)
				g.cast_shadow = g.get_meta(&"cast") if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"divination": _show(scene.get_node_or_null("DivinationStation"), on)
		"architecture": _show(scene.get_node_or_null("Level"), on)
		"opponents":
			for n: Node in t.get_tree().get_nodes_in_group("sparring_partner"):
				_show(n, on)
		_:
			push_error("[perf_gpu] unknown toggle " + toggle)


func _show(node: Node, on: bool) -> void:
	if node is Node3D:
		(node as Node3D).visible = on


func _children_named(node: Node, prefix: String) -> Array:
	var out := []
	if node:
		for c in node.get_children():
			if c.name.begins_with(prefix):
				out.append(c)
	return out
