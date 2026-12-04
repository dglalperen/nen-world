extends RefCounted
## CPU cost of the game, frame by frame: process / physics time, frame time,
## objects, nodes, static memory and physics bodies / pairs, per scenario.
##   godot --path . -- --autotest=<dir> --suite=perf_cpu [--perf=<parts>]
## Parts (default idle,story,fight,rain):
## - idle: the valley at noon, time and weather driven as in play.
## - story: the Ryu trial running (Oboro, Tsumugi telegraphing blows).
## - fight: the player (field, beam, tether, then puppet, mine, shot) against
##   Tsumugi (Adept, Raw Silk) and a wanderer with a composed Hatsu at once.
## - rain: 30 s of rain at night with two wanderers living their lives.
## - ablate: during the fight, each script's nodes stopped in turn: what the
##   process + physics time drops by (a rough per-script cost).
## - census: nodes per script and whether they process.
## - hitches: the first and second use of every carrier (run it alone, in a
##   fresh process: it measures first-use loads and shader compiles).
## - net_host / net_client: a two-process LAN session (port 24719), both
##   running, flaring Ren and casting while each measures itself.
## Startup (always): engine boot to the autoloads, the main scene's load, each
## top-level node's _ready, and the first frames (boot_watch, from AutoTest).
## --perf-seconds=<s> sets the length of each scenario (default 10; rain 30).
## Results: <dir>/perf_cpu.json and a table in the log.

const PORT := 24719
const LV := OpponentTier.Level

var t
var player: Player
var nen: NenController
var rig: CameraRig
var _results := {}
var _seconds := 10.0
var _busy := false
var _ablate := false


## Called from AutoTest._ready when this suite is asked for. By then every
## autoload and the main scene have entered the tree (SceneTree.initialize
## readies them all after Main loaded the scene), and the scene's readies are
## still to come: each one under the root and the scene's top level is timed
## from the one before it. Also records the first frames' lengths.
static func boot_watch(at: Node, init_usec: int) -> void:
	var rec := {"init_usec": init_usec, "autotest_ready_usec": Time.get_ticks_usec(), "ready": [], "frames": [],
		"added": 0, "nodes_at_ready": at.get_tree().get_node_count()}
	at.set_meta(&"perf_boot", rec)
	var tree := at.get_tree()
	var watch := func(n: Node) -> void:
		var label := String(n.get_path())
		n.ready.connect(func() -> void: rec.ready.append([label, Time.get_ticks_usec()]), CONNECT_ONE_SHOT)
	for top: Node in tree.root.get_children():
		if top == at or top.is_node_ready():
			continue
		for child: Node in top.get_children():
			if not child.is_node_ready():
				watch.call(child)
		watch.call(top)
	tree.node_added.connect(func(_n: Node) -> void: rec.added += 1)
	var last := [Time.get_ticks_usec()]
	tree.process_frame.connect(func() -> void:
		var now := Time.get_ticks_usec()
		if rec.frames.size() < 600:
			rec.frames.append((now - last[0]) / 1000.0)
		last[0] = now)


## Times the scripts each frame: process from the process_frame signal to
## the last node's _process (this probe runs last), physics likewise per tick,
## and the engine's own physics step (from the last physics node of a frame's
## only tick to the next process_frame).
class Probe extends Node:
	var proc_us := 0
	var phys_us := 0
	var engine_us := 0
	var ticks := 0
	var _proc_start := 0
	var _phys_start := 0
	var _phys_end := 0

	func _init() -> void:
		name = "PerfProbe"
		process_priority = 1 << 30
		process_physics_priority = 1 << 30
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _ready() -> void:
		get_tree().process_frame.connect(func() -> void:
			_proc_start = Time.get_ticks_usec()
			if _phys_end > 0 and ticks == 1:
				engine_us = _proc_start - _phys_end)
		get_tree().physics_frame.connect(func() -> void: _phys_start = Time.get_ticks_usec())

	func _process(_delta: float) -> void:
		proc_us = Time.get_ticks_usec() - _proc_start

	func _physics_process(_delta: float) -> void:
		_phys_end = Time.get_ticks_usec()
		phys_us += _phys_end - _phys_start
		ticks += 1

	## Physics script time and ticks since the last call.
	func take() -> Vector3:
		var out := Vector3(phys_us / 1000.0, ticks, engine_us / 1000.0)
		phys_us = 0
		ticks = 0
		engine_us = 0
		return out


var probe: Probe


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	probe = Probe.new()
	t.get_tree().root.add_child(probe)
	var parts := "idle,story,fight,rain"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--perf="):
			parts = arg.get_slice("=", 1)
		elif arg.begins_with("--perf-seconds="):
			_seconds = float(arg.get_slice("=", 1))
	var list := parts.split(",")
	await _startup()
	if "census" in list:
		_census()
	for part in ["idle", "story", "fight", "rain", "hitches", "net_host", "net_client"]:
		if part in list:
			t.log_line("--- perf %s" % part)
			_ablate = "ablate" in list and part == "fight"
			await call("_" + part)
	if "census" in list:
		_census()
	_report()
	probe.queue_free()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)


# --- Sampling ----------------------------------------------------------------------

## Samples every process frame for `seconds` (wall clock): script process
## and physics ms (Probe), the physics step, the frame, and the engine's own
## monitors (TIME_PROCESS / TIME_PHYSICS_PROCESS are the worst of each second).
func _sample(label: String, seconds: float) -> Dictionary:
	var tree: SceneTree = t.get_tree()
	var proc := PackedFloat32Array()
	var phys := PackedFloat32Array()
	var step := PackedFloat32Array()
	var frame := PackedFloat32Array()
	var peak_proc := 0.0
	var peak_phys := 0.0
	var bodies := 0.0
	var pairs := 0.0
	var objects0 := Performance.get_monitor(Performance.OBJECT_COUNT)
	await tree.process_frame
	probe.take()
	var start := Time.get_ticks_usec()
	var last := start
	while (last - start) / 1e6 < seconds:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		frame.append((now - last) / 1000.0)
		last = now
		proc.append(probe.proc_us / 1000.0)
		var p := probe.take()
		phys.append(p.x)
		if p.y == 1.0:
			step.append(p.z)
		peak_proc = maxf(peak_proc, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		peak_phys = maxf(peak_phys, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		bodies += Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)
		pairs += Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)
	var n := maxf(1.0, frame.size())
	var r := {
		"frames": frame.size(),
		"process_ms": _stats(proc), "physics_ms": _stats(phys), "step_ms": _stats(step), "frame_ms": _stats(frame),
		"engine_peak_process_ms": peak_proc, "engine_peak_physics_ms": peak_phys,
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"objects_delta": Performance.get_monitor(Performance.OBJECT_COUNT) - objects0,
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"active_bodies": bodies / n, "pairs": pairs / n,
	}
	_results[label] = r
	t.log_line("perf %-11s proc %5.2f ms (p95 %5.2f max %6.2f) | phys scripts %5.2f ms (p95 %5.2f) | step %5.2f | frame %5.2f ms (p95 %5.2f max %6.1f) | peaks %.1f/%.1f | nodes %d objs %d (%+d) mem %.0f MB bodies %.0f pairs %.0f" % [
		label, r.process_ms.mean, r.process_ms.p95, r.process_ms.max, r.physics_ms.mean, r.physics_ms.p95, r.step_ms.mean,
		r.frame_ms.mean, r.frame_ms.p95, r.frame_ms.max, peak_proc, peak_phys, r.nodes, r.objects, r.objects_delta,
		r.static_mb, r.active_bodies, r.pairs])
	return r


static func _stats(values: PackedFloat32Array) -> Dictionary:
	if values.is_empty():
		return {"mean": 0.0, "p50": 0.0, "p95": 0.0, "max": 0.0}
	var sorted := values.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in values:
		sum += v
	return {"mean": sum / values.size(), "p50": sorted[int(sorted.size() * 0.5)],
		"p95": sorted[mini(sorted.size() - 1, int(sorted.size() * 0.95))], "max": sorted[sorted.size() - 1]}


func _refill() -> void:
	nen.aura.reserve = nen.aura.stats.reserve_max
	player.combat.health = player.combat.max_health


# --- Startup ----------------------------------------------------------------------

func _startup() -> void:
	var rec: Dictionary = t.get_meta(&"perf_boot", {})
	if rec.is_empty():
		return
	# Let the first frames play out (deferred building, first draws).
	var frames: Array = rec.frames
	var waited := 0.0
	while frames.size() < 240 and waited < 12.0:
		await t.wait(0.25)
		waited += 0.25
	var readies: Array = rec.ready
	var costs: Array = []
	var prev: float = rec.autotest_ready_usec
	for entry: Array in readies:
		costs.append([entry[0], (float(entry[1]) - prev) / 1000.0])
		prev = entry[1]
	var last_ready: float = prev
	costs.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	# Playable: the first run of 20 frames under 50 ms after the scene is ready.
	var run_ok := 0
	var acc := 0.0
	var settle_at := 0.0
	for f: float in frames:
		acc += f
		if f < 50.0:
			run_ok += 1
			if run_ok == 20 and settle_at == 0.0:
				settle_at = acc
		else:
			run_ok = 0
	var first_frames := []
	for i in mini(12, frames.size()):
		first_frames.append(snappedf(frames[i], 0.1))
	var hitch_frames := 0
	for i in range(1, frames.size()):
		if frames[i] > 50.0:
			hitch_frames += 1
	var r := {
		"engine_init_ms": rec.init_usec / 1000.0,
		"load_to_tree_ms": (rec.autotest_ready_usec - rec.init_usec) / 1000.0,
		"scene_ready_ms": (last_ready - rec.autotest_ready_usec) / 1000.0,
		"first_frames_ms": first_frames,
		"first_frame_ms": frames[0] if not frames.is_empty() else 0.0,
		"settle_ms": settle_at,
		"slow_frames_after_first": hitch_frames,
		"launch_to_playable_ms": rec.autotest_ready_usec / 1000.0 + settle_at,
		"nodes_at_ready": rec.nodes_at_ready,
		"ready_costs": costs.slice(0, 16),
	}
	_results["startup"] = r
	t.log_line("perf startup: engine init %.0f ms, autoloads+scene load %.0f ms, readies %.0f ms (in first frame %.0f ms), settled %.0f ms later (%d slow frames) -> playable at %.0f ms; %d nodes" % [
		r.engine_init_ms, r.load_to_tree_ms, r.scene_ready_ms, r.first_frame_ms, settle_at, hitch_frames,
		r.launch_to_playable_ms, rec.nodes_at_ready])
	t.log_line("perf startup first frames: %s" % str(first_frames))
	for c: Array in costs.slice(0, 16):
		t.log_line("perf ready %-44s %7.1f ms" % [c[0], c[1]])


func _census() -> void:
	var counts := {}
	for n: Node in t.get_tree().root.find_children("*", "", true, false):
		var s: Script = n.get_script()
		var key: String = s.resource_path.get_file() if s and s.resource_path != "" else n.get_class()
		var e: Array = counts.get(key, [0, 0, 0])
		e[0] += 1
		if n.is_processing():
			e[1] += 1
		if n.is_physics_processing():
			e[2] += 1
		counts[key] = e
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return counts[a][1] + counts[a][2] > counts[b][1] + counts[b][2] or (counts[a][1] + counts[a][2] == counts[b][1] + counts[b][2] and counts[a][0] > counts[b][0]))
	var lines: Array[String] = []
	for k: String in keys.slice(0, 40):
		lines.append("%s=%d(p%d,f%d)" % [k, counts[k][0], counts[k][1], counts[k][2]])
	t.log_line("perf census: " + ", ".join(lines))


# --- Scenarios ----------------------------------------------------------------------

func _drive_world(hour: float, state: int) -> void:
	var clock := WorldTime.current
	var weather := WorldWeather.current
	if clock:
		clock.drive(true)
		clock.running = true
		clock.set_hour(hour)
	if weather:
		weather.drive(true)
		weather.changing = false
		weather.set_state(state, true)


func _undrive_world() -> void:
	if WorldTime.current:
		WorldTime.current.set_hour(12.5)
		WorldTime.current.running = false
		WorldTime.current.drive(false)
	if WorldWeather.current:
		WorldWeather.current.set_state(WorldWeather.State.CLEAR, true)
		WorldWeather.current.wetness = 0.0
		WorldWeather.current.drive(false)


func _idle() -> void:
	_drive_world(12.5, WorldWeather.State.CLEAR)
	player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(0.0, deg_to_rad(-10))
	rig.distance = 4.2
	await t.wait(1.5)
	await _sample("idle", _seconds)
	_undrive_world()


func _story() -> void:
	const T := NenProgress.Technique
	var d := t.get_tree().current_scene.get_node(^"Story") as StoryDirector
	Progress.start_apprenticeship()
	var p := Progress.data
	p.awaken(NenProgress.Awakening.SLOW)
	for technique in [T.TEN, T.ZETSU, T.REN, T.KEN, T.GYO]:
		p.unlock(technique)
	d.temperament = Temperament.new()
	d._enter_story()
	d._story_type = NenType.Type.ENHANCER
	d._type_known = true
	nen.set_nen_type(NenType.Type.ENHANCER)
	nen.reveal_type()
	d.autoplay = 0.3
	d.ui.dialogue.type_speed = 4.0
	d.pace = 0.5
	d._resumed = true
	d.beat = StoryDirector.Beat.TRIALS
	player.teleport(StoryTrialRyu.PLAYER_SPOT, -PI * 0.5)
	_trial_done = false
	_run_story_trial(d)
	_answer_ryu(d)
	await t.wait(2.0)
	await _sample("story_ryu", _seconds)
	# Played to its end: a trial stopped half-way leaves its coroutines
	# parked (and reported as leaked at exit).
	await t.wait_until(func() -> bool: return _trial_done, 150.0)
	if not _trial_done:
		push_error("[perf_cpu] the Ryu trial did not finish")
	# Its unlock scroll plays out before the next suite.
	for node in t.get_tree().root.find_children("*", "ProgressUnlockReveal", true, false):
		if node.has_method(&"is_playing"):
			await t.wait_until(func() -> bool: return not is_instance_valid(node) or not node.is_playing(), 30.0)
	# And a last line or bark still in the box goes before the story stops
	# (nothing would hide it after; wanderers share the box).
	await t.wait_until(func() -> bool: return not d.ui.dialogue.showing, 10.0)
	d.start_free_training()
	# Again, now that nothing runs: the mentor (only hidden by the first call,
	# under the valley) goes, as before the story started. Left there he
	# would still remark on the next suite's wanderer bouts.
	d.start_free_training()
	if d.ui.dialogue.showing:
		d.ui.dialogue.hide_box()
	var partner := t.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	if partner and partner.in_bout:
		partner.end_bout("stopped")
	await t.wait(1.0)


var _trial_done := false


func _run_story_trial(d: StoryDirector) -> void:
	await d._run_trial(NenProgress.Technique.RYU)
	_trial_done = true


## Covers each blow of the Ryu trial (as an apprentice would) until it ends.
func _answer_ryu(d: StoryDirector) -> void:
	const R := AuraFlow.Region
	var keys := {R.HEAD: "move_forward", R.TORSO: "move_left", R.LEFT_LEG: "move_back"}
	while not _trial_done:
		var lesson: Variant = d.get_meta("lesson") if d.has_meta("lesson") else null
		if lesson is StoryTrialRyu and (lesson as StoryTrialRyu).incoming >= 0:
			var key: String = keys.get((lesson as StoryTrialRyu).incoming, "move_forward")
			await t.wait(0.4)
			Input.action_press(key)
			await t.wait_until(func() -> bool: return _trial_done or not is_instance_valid(lesson) or lesson.incoming < 0, 4.0)
			await t.wait(0.05)
			Input.action_release(key)
		else:
			await t.get_tree().process_frame


func _move(name: String, carrier: StringName, effects: Array, property := &"plain") -> Dictionary:
	return HatsuParts.make_move(name, carrier, effects, property)


func _fight() -> void:
	_drive_world(15.0, WorldWeather.State.CLEAR)
	var partner := t.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	var spawner := t.get_tree().get_first_node_in_group(&"wanderer_spawner") as WandererSpawner
	if partner == null:
		push_error("[perf_cpu] no sparring partner")
		return
	partner.set_level(LV.ADEPT)
	partner.reset_to(partner.arena + Vector3.UP * 0.02, partner.home_yaw)
	var toward := Vector3(sin(partner.facing), 0, cos(partner.facing))
	player.teleport(partner.global_position + toward * 4.0, atan2(-toward.x, -toward.z))
	partner.autonomous = true
	partner.start_bout(player)
	var w: Wanderer = null
	if spawner:
		spawner.auto = false
		var spot := _open_spot(partner.global_position + toward * 6.0 + Vector3(3, 0, 0))
		w = spawner.spawn(_wanderer_seed(), -1, spot, false)
		w.greeted = true
		w.challenge(player)
		w.autonomous = true
	rig.set_view(atan2(toward.x, toward.z) + deg_to_rad(60), deg_to_rad(-12))
	rig.distance = 6.0
	nen.read_input = false
	await t.wait_until(func() -> bool: return partner.phase == SparringPartner.Phase.FIGHTING, 6.0)
	for round_ in 2:
		var moves := [_move("Tar Pool", &"field", [&"slow", &"mark"], &"mist"), _move("Pressing Ray", &"beam", [&"knockback"]),
			_move("Snap Back", &"tether", [&"pull", &"bind"], &"elastic")] if round_ == 0 else \
			[_move("Crown", &"puppet", [&"seal"]), _move("Sleeping Spark", &"mine", [&"knockback"]),
			_move("Brand", &"shot", [&"mark", &"impact"])]
		var design := HatsuDesign.composed("Perf %d" % round_, moves)
		nen.apply_design(design, false)
		await t.wait(0.6)
		_busy = true
		_cast_loop(partner, w)
		await t.wait(1.0)
		await _sample("fight_" + ("a" if round_ == 0 else "b"), _seconds)
		if _ablate and round_ == 1:
			await _ablation()
		_busy = false
		await t.wait(0.5)
		nen.hatsu_release()
		if nen.hatsu:
			nen.hatsu.cancel()
	partner.end_bout("stopped")
	if w and is_instance_valid(w) and w.in_bout:
		w.end_bout("stopped")
	await t.wait(1.0)
	for body: Node3D in [player, partner, w]:
		var fx := NenEffects.find(body) if body and is_instance_valid(body) else null
		if fx:
			fx.clear_all()
	if spawner:
		spawner.clear_all(true)
	nen.apply_design(null, false)
	nen.read_input = true
	_undrive_world()
	await t.wait(1.0)


## Casts the design's moves in turn while `_busy`, keeping everyone fit.
func _cast_loop(partner: SparringPartner, w: Wanderer) -> void:
	var index := 0
	while _busy:
		_refill()
		partner.health = partner.max_health
		if w and is_instance_valid(w):
			w.health = w.max_health
		var h := nen.hatsu
		if h and h.has_method(&"select_move"):
			h.call(&"select_move", index % 3)
			nen.hatsu_press()
			for i in 20:
				await t.get_tree().physics_frame
				_refill()
			nen.hatsu_release()
		index += 1
		for i in 50:
			if not _busy:
				return
			await t.get_tree().physics_frame
			_refill()
			partner.health = partner.max_health
			# Stay in the thick of it.
			if player.global_position.distance_to(partner.global_position) > 7.0:
				var toward := (player.global_position - partner.global_position).normalized()
				player.teleport(partner.global_position + toward * 4.0, atan2(toward.x, toward.z))


func _wanderer_seed() -> int:
	for s in 600:
		var seed_ := 5011 + s * 13
		var id := WandererIdentity.generate(seed_, -1)
		if id.level < LV.STEADY or id.design == null:
			continue
		for m: Dictionary in id.design.moves:
			if HatsuParts.carrier_of(m) in [&"field", &"mine", &"puppet", &"tether"]:
				return seed_
	return 1


func _open_spot(near: Vector3) -> Vector3:
	var world := player.get_world_3d()
	for ring in range(0, 10):
		for k in 12:
			var a := TAU * k / 12.0
			var p := near + Vector3(cos(a), 0, sin(a)) * ring * 1.5
			if WandererGround.open(p.x, p.z, 3.0) and WandererGround.standing_clear(world, p, [player.get_rid()]):
				return p
	return near


func _rain() -> void:
	_drive_world(23.0, WorldWeather.State.RAIN)
	if WorldWeather.current:
		WorldWeather.current.wetness = 1.0
	var spawner := t.get_tree().get_first_node_in_group(&"wanderer_spawner") as WandererSpawner
	if spawner:
		spawner.auto = false
		spawner.spawn(-1, -1, Vector3.INF, true)
		spawner.spawn(-1, -1, Vector3.INF, true)
	player.teleport(Vector3(0, 0, 30), PI)
	rig.set_view(0.0, deg_to_rad(-8))
	rig.distance = 5.0
	await t.wait(1.5)
	await _sample("rain_night", maxf(_seconds, 30.0) if _seconds >= 10.0 else _seconds)
	if spawner:
		spawner.clear_all(true)
	_undrive_world()
	await t.wait(0.5)


# --- Ablation -----------------------------------------------------------------------

## Stops each script's processing nodes in turn and measures what that saves.
func _ablation() -> void:
	var groups := {}
	for n: Node in t.get_tree().root.find_children("*", "", true, false):
		if n == t or not (n.is_processing() or n.is_physics_processing()):
			continue
		var s: Script = n.get_script()
		if s == null or s.resource_path == "":
			continue
		var key := s.resource_path.get_file()
		if not groups.has(key):
			groups[key] = []
		groups[key].append(n)
	var keys := groups.keys()
	var costs := {}
	for key: String in keys:
		var nodes: Array = groups[key]
		var states := []
		for n in nodes:
			states.append([n.is_processing(), n.is_physics_processing()] if is_instance_valid(n) else [false, false])
		var on_sum := 0.0
		var off_sum := 0.0
		for cycle in 3:
			on_sum += await _block(30)
			for n in nodes:
				if is_instance_valid(n):
					n.set_process(false)
					n.set_physics_process(false)
			off_sum += await _block(30)
			for i in nodes.size():
				var n = nodes[i]
				if is_instance_valid(n):
					n.set_process(states[i][0])
					n.set_physics_process(states[i][1])
		costs[key] = [nodes.size(), (on_sum - off_sum) / 3.0]
	keys.sort_custom(func(a: String, b: String) -> bool: return costs[a][1] > costs[b][1])
	var out := []
	for key: String in keys:
		out.append([key, costs[key][0], snappedf(costs[key][1], 0.001)])
		t.log_line("perf ablate %-34s x%-3d saves %6.3f ms" % [key, costs[key][0], costs[key][1]])
	_results["ablation_fight"] = out


## Mean process + physics ms over `frames` frames (after 3 to settle).
func _block(frames: int) -> float:
	for i in 3:
		await t.get_tree().process_frame
	probe.take()
	var sum := 0.0
	for i in frames:
		await t.get_tree().process_frame
		sum += probe.proc_us / 1000.0 + probe.take().x
	return sum / frames


# --- First use of each carrier ---------------------------------------------------------

func _hitches() -> void:
	nen.read_input = false
	var dummies: Array = t.get_tree().get_nodes_in_group("training_dummy")
	var dummy: Node3D = dummies[0] if not dummies.is_empty() else null
	var out := {}
	for carrier: StringName in HatsuParts.CARRIERS.keys():
		var effects: Array = [&"heal"] if carrier in [&"body", &"rewind", &"foresight"] else [&"impact"]
		var d := HatsuDesign.composed("Hitch", [HatsuParts.make_move(String(carrier), carrier, effects)])
		nen.set_nen_type(HatsuParts.CARRIERS[carrier])
		var t0 := Time.get_ticks_usec()
		nen.apply_design(d, false)
		var apply_ms := (Time.get_ticks_usec() - t0) / 1000.0
		if dummy:
			var front := dummy.global_basis.z
			front.y = 0.0
			front = front.normalized()
			player.teleport(dummy.global_position + front * 5.0, atan2(-front.x, -front.z))
			rig.set_view(atan2(-front.x, -front.z) + PI, deg_to_rad(-4.0))
		await t.wait(0.4)
		var first := await _cast_max()
		await _settle()
		var second := await _cast_max()
		await _settle()
		out[String(carrier)] = {"apply_ms": apply_ms, "first_ms": first, "second_ms": second}
		t.log_line("perf hitch %-12s apply %6.1f ms  first-use max frame %6.1f ms  second %6.1f ms" % [carrier, apply_ms, first, second])
	_results["hitches"] = out
	nen.apply_design(null, false)
	nen.set_nen_type(NenType.Type.ENHANCER)
	nen.read_input = true


## Presses, holds 0.35 s, releases; the longest frame over 1.4 s.
func _cast_max() -> float:
	_refill()
	var worst := 0.0
	var last := Time.get_ticks_usec()
	var start := last
	nen.hatsu_press()
	var released := false
	while (Time.get_ticks_usec() - start) / 1e6 < 1.4:
		await t.get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		if not released and (now - start) / 1e6 > 0.35:
			nen.hatsu_release()
			released = true
		_refill()
	return worst


func _settle() -> void:
	nen.hatsu_release()
	await t.wait(0.2)
	if nen.hatsu:
		nen.hatsu.cancel()
	var fx := NenEffects.find(player)
	if fx:
		fx.clear_all()
	await t.wait(0.5)


# --- LAN session (two processes) -------------------------------------------------------

var _markers: Array[String] = []


func _net_host() -> void:
	Net.marker_received.connect(func(_id: int, label: String) -> void: _markers.append(label))
	if Net.host(PORT, "PerfHost") != OK:
		push_error("[perf_cpu] could not host")
		return
	var waited := 0.0
	while Net.roster.size() < 2 and waited < 90.0:
		await t.wait(0.2)
		waited += 0.2
	if Net.roster.size() < 2:
		push_error("[perf_cpu] no client joined")
		Net.leave()
		return
	await t.wait(2.0)
	Net.send_marker("perf_go")
	await _net_session("net_host", Vector3(0, 0, 6))
	await _wait_marker("perf_done", 30.0)
	Net.send_marker("bye")
	await t.wait(1.0)
	Net.leave()
	await t.wait(0.5)


func _net_client() -> void:
	Net.marker_received.connect(func(_id: int, label: String) -> void: _markers.append(label))
	Net.place_on_join = false
	for attempt in 10:
		Net.join("127.0.0.1", PORT, "PerfClient")
		var waited := 0.0
		while Net.state == Net.State.CONNECTING and waited < 6.0:
			await t.wait(0.1)
			waited += 0.1
		if Net.state == Net.State.CONNECTED:
			break
		await t.wait(1.5)
	if Net.state != Net.State.CONNECTED:
		push_error("[perf_cpu] could not join")
		return
	await _wait_marker("perf_go", 30.0)
	await _net_session("net_client", Vector3(-3, 0, 8))
	Net.send_marker("perf_done")
	await _wait_marker("bye", 30.0)
	Net.leave()
	await t.wait(0.5)


func _wait_marker(label: String, timeout: float) -> void:
	var waited := 0.0
	while not label in _markers and waited < timeout:
		await t.wait(0.1)
		waited += 0.1


func _net_session(label: String, at: Vector3) -> void:
	player.teleport(at, PI)
	var design := HatsuPresets.design(&"lantern_volley")
	if design:
		nen.apply_design(design, false)
	nen.read_input = false
	_busy = true
	_net_activity()
	await _sample(label, _seconds)
	_busy = false
	Input.action_release("move_forward")
	Input.action_release("ren")
	nen.hatsu_release()
	await t.wait(0.5)
	nen.apply_design(null, false)
	nen.read_input = true


## Runs in circles, flares Ren and casts while `_busy`.
func _net_activity() -> void:
	var step := 0
	Input.action_press("move_forward")
	while _busy:
		_refill()
		rig.set_view(step * 0.35, deg_to_rad(-10))
		if step % 6 == 0:
			Input.action_press("ren")
		elif step % 6 == 2:
			Input.action_release("ren")
		if step % 4 == 1 and nen.hatsu and nen.hatsu.has_method(&"select_move"):
			nen.hatsu.call(&"select_move", step % 3)
			nen.hatsu_press()
			await t.wait(0.3)
			nen.hatsu_release()
		await t.wait(0.5)
		step += 1
	Input.action_release("move_forward")
	Input.action_release("ren")


# --- Report ------------------------------------------------------------------------

func _report() -> void:
	var path: String = t._out_dir.path_join("perf_cpu.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_results, "  "))
	t.log_line("perf results written to %s" % path)
