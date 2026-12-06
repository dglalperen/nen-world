extends RefCounted
## Shared helpers for the Fudajima playtest suites (island_world,
## island_slips, island_ui, island_rivals). Not a playtest of its own: run
## as a suite it only makes sure the game is on the island (handy for a
## scratch look). Loaded by the island suites with load(), so it compiles
## after the autoloads exist.
##
## What it gives them: the crossing (free training in the valley, then
## Island.go_to_island and the wait for the new scene, re-pointing AutoTest's
## `player` at the island's own Player), real input events (the island's
## HUD, case panel, slip sources and ferrymen read InputEvents, which
## Input.action_press never sends), standing the player and framing the
## camera on the island's ground, the mean brightness of a frame (the
## black-screen check), frame-time sampling, and the PASS / FAIL line.

## Scenes are told apart by file: the island's root node is called
## "Island" in its file, but the Island autoload already holds that name
## under /root, so the live node is renamed.
const ISLAND_ROOT := "res://scenes/island.tscn"
const VALLEY_ROOT := "res://scenes/sandbox.tscn"


func run(t) -> void:
	await ensure_island(t)
	t.log_line("island_common: on the island (%s)" % Island.current_island_id())


# --- Checks and logging ---------------------------------------------------------------------

static func check(t, label: String, ok: bool, detail := "") -> bool:
	t.log_line("%s %s  %s" % ["PASS" if ok else "FAIL", label, detail])
	if not ok:
		push_error("[island] check failed: " + label)
	return ok


## Mean luminance (0..1) of the frame on screen, on a coarse grid: a black
## screen reads about 0.01, a lit island scene well above 0.1.
static func luma(t) -> float:
	await RenderingServer.frame_post_draw
	var img: Image = t.get_viewport().get_texture().get_image()
	var sum := 0.0
	var n := 0
	var w := img.get_width()
	var h := img.get_height()
	for gy in 18:
		for gx in 32:
			var c := img.get_pixel(int((gx + 0.5) * w / 32.0), int((gy + 0.5) * h / 18.0))
			sum += c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			n += 1
	return sum / maxf(n, 1)


## Screenshot plus its brightness in the log.
static func snap(t, label: String) -> float:
	await t.shot(label)
	var l: float = await luma(t)
	t.log_line("  %s luma=%.3f" % [label, l])
	return l


## Samples frame times for `seconds`: {"fps", "avg_ms", "worst_ms", "over_50"}.
static func frames(t, seconds: float) -> Dictionary:
	var tree: SceneTree = t.get_tree()
	var start := Time.get_ticks_usec()
	var last := start
	var worst := 0.0
	var count := 0
	var over := 0
	while Time.get_ticks_usec() - start < int(seconds * 1e6):
		await tree.process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		count += 1
		worst = maxf(worst, ms)
		if ms > 50.0:
			over += 1
	var total_ms := (last - start) / 1000.0
	return {"fps": count / maxf(total_ms / 1000.0, 0.001), "avg_ms": total_ms / maxf(count, 1), "worst_ms": worst, "over_50": over}


static func log_frames(t, label: String, seconds := 2.0) -> Dictionary:
	var f: Dictionary = await frames(t, seconds)
	t.log_line("perf %s: fps=%.0f avg=%.1f ms worst=%.1f ms frames>50ms=%d" % [label, f.fps, f.avg_ms, f.worst_ms, f.over_50])
	return f


# --- Input events ---------------------------------------------------------------------------

static func action_event(action: StringName, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	e.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(e)


## A tap of `action` as a real event (press, two physics frames, release).
static func tap(t, action: StringName) -> void:
	action_event(action, true)
	await t.get_tree().physics_frame
	await t.get_tree().physics_frame
	action_event(action, false)
	await t.get_tree().process_frame


## Holds `action` (as events) for `seconds`.
static func hold(t, action: StringName, seconds: float) -> void:
	action_event(action, true)
	await t.wait(seconds)
	action_event(action, false)
	await t.get_tree().process_frame


## A physical key press and release (the case panel reads Q / E / X by key).
static func key(t, code: Key) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		await t.get_tree().process_frame


# --- Scenes and the crossing -----------------------------------------------------------------

## "Island", "Sandbox" (the valley) or "" while changing.
static func scene_name(t) -> String:
	var s: Node = t.get_tree().current_scene
	if s == null:
		return ""
	if s.scene_file_path == ISLAND_ROOT:
		return "Island"
	if s.scene_file_path == VALLEY_ROOT:
		return "Sandbox"
	return String(s.name)


## Waits until the current scene is `root_name` ("Island" / "Sandbox") with
## its Player ready, then points AutoTest at that Player. Returns the
## seconds it took (-1 on timeout).
static func wait_scene(t, root_name: String, timeout := 60.0) -> float:
	var start := Time.get_ticks_msec()
	var tree: SceneTree = t.get_tree()
	while (Time.get_ticks_msec() - start) / 1000.0 < timeout:
		await tree.process_frame
		var s := tree.current_scene
		if s == null or scene_name(t) != root_name or not s.is_node_ready():
			continue
		var p := s.get_node_or_null(^"Player") as Player
		if p == null or not p.is_inside_tree():
			continue
		t.player = p
		return (Time.get_ticks_msec() - start) / 1000.0
	return -1.0


## The story director in the valley (null on the island).
static func director(t) -> StoryDirector:
	var s: Node = t.get_tree().current_scene
	return s.get_node_or_null(^"Story") as StoryDirector if s else null


## Island saves go to the run's own folder: the ban and the index are then
## real (the ferryman's barred line reads them) and the player's islands are
## never touched.
static func use_test_saves(t) -> void:
	if Island.save_dir == Island.DEFAULT_SAVE_DIR or Island.save_dir == "":
		Island.save_dir = String(t._out_dir).path_join("islands") + "/"


## Free training in the valley (the crossing's precondition).
static func ensure_free_training(t) -> void:
	var d := director(t)
	if d and not bool(Progress.data.sandbox):
		d.start_free_training()
		await t.wait(0.3)


## On the island, whatever the state: crosses from the valley if needed.
static func ensure_island(t) -> void:
	use_test_saves(t)
	if Island.active and scene_name(t) == "Island":
		if t.player == null or not is_instance_valid(t.player):
			await wait_scene(t, "Island")
		return
	if scene_name(t) != "Sandbox" and not Island.active:
		push_error("[island] unexpected scene " + scene_name(t))
	await ensure_free_training(t)
	Island.go_to_island()
	var took: float = await wait_scene(t, "Island")
	t.log_line("crossed to the island in %.1f s" % took)
	await wait_spawned(t)


## Back to the valley without the ferry (setup for a fresh crossing).
static func ensure_valley(t) -> void:
	if not Island.active and scene_name(t) == "Sandbox":
		return
	Island.return_to_valley(IslandRules.Outcome.LEFT)
	await wait_scene(t, "Sandbox")
	await t.wait(1.0)


## A fresh island with a known id (new rivals on the pier).
static func fresh_island(t, id: String) -> void:
	use_test_saves(t)
	await ensure_valley(t)
	await ensure_free_training(t)
	Island.go_to_island(id)
	var took: float = await wait_scene(t, "Island")
	t.log_line("crossed to fresh island %s in %.1f s" % [id, took])
	await wait_spawned(t)


## Waits for the slip spawner to fill the island.
static func wait_spawned(t) -> void:
	await t.wait_until(func() -> bool: return spawner(t) != null and not spawner(t).sources.is_empty(), 10.0)
	await t.wait(0.3)


# --- The island's parts ----------------------------------------------------------------------

static func spawner(t) -> SlipSpawner:
	var s: Node = t.get_tree().current_scene
	return s.get_node_or_null(^"SlipSpawner") as SlipSpawner if s else null


static func rival_spawner(t) -> RivalSpawner:
	var s: Node = t.get_tree().current_scene
	return s.get_node_or_null(^"RivalSpawner") as RivalSpawner if s else null


static func hud(t) -> IslandHud:
	return t.get_tree().get_first_node_in_group(&"island_hud") as IslandHud


static func state() -> IslandState:
	return Island.state


static func local_case() -> SlipCase:
	return Island.local_case()


## Available sources of `kind`, nearest to `near` first.
static func sources(t, kind: StringName, near := Vector3(0, 0, 120), only_available := true) -> Array[SlipSource]:
	var out: Array[SlipSource] = []
	for n in t.get_tree().get_nodes_in_group(&"slip_source"):
		var s := n as SlipSource
		if s and s.source == kind and (s.available() or not only_available):
			out.append(s)
	out.sort_custom(func(a: SlipSource, b: SlipSource) -> bool:
		return a.global_position.distance_to(near) < b.global_position.distance_to(near))
	return out


## Ends `visitor`'s arrival grace (beasts and lethal blows ignore anyone in it).
static func end_grace(visitor := "you") -> void:
	var st := state()
	if st and st.visitors.has(visitor):
		st.visitors[visitor].arrived = st.clock - IslandRules.ARRIVAL_GRACE - 1.0


## Gives the local player a slip (loose) through the island's door.
static func grant(id: StringName, visitor := "you") -> bool:
	return Island.request_grant(visitor, id, &"autotest")


## Grants and pockets `id` for `visitor` (index of the pocket, -1 if refused).
static func grant_pocketed(id: StringName, visitor := "you") -> bool:
	if not grant(id, visitor):
		return false
	var c := Island.state.case_of(visitor)
	for i in range(c.loose.size() - 1, -1, -1):
		if c.loose[i].id == id:
			return Island.request_pocket(visitor, i)
	return false


static func pocket_index(id: StringName, visitor := "you") -> int:
	var c := Island.state.case_of(visitor)
	return c.pockets.find(id) if c else -1


# --- Time of day ------------------------------------------------------------------------------

static func set_hour(h: float) -> void:
	var clock := WorldTime.current
	if clock == null:
		return
	clock.drive(true)
	clock.running = false
	clock.set_hour(h)


# --- Standing and framing ----------------------------------------------------------------------

static func ground(x: float, z: float) -> float:
	return IslandLayout.height_at(x, z)


## Stands the player at (x, z) on the ground, the camera looking along
## `yaw` (0 = north, -Z) from behind them.
static func stand(t, at: Vector3, yaw: float, pitch := -12.0, distance := 4.2) -> void:
	var p := Vector3(at.x, ground(at.x, at.z) + 0.05, at.z)
	t.player.velocity = Vector3.ZERO
	t.player.teleport(p, yaw + PI)
	t.player.camera_rig.set_view(yaw, deg_to_rad(pitch))
	t.player.camera_rig.distance = distance


static func yaw_to(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


## Stands at `from`, facing and looking at `target`.
static func look_at(t, from: Vector3, target: Vector3, pitch := -12.0, distance := 4.2) -> void:
	await stand(t, from, yaw_to(from, target), pitch, distance)


## A point `dist` metres from `target` back toward `from_dir` (flat).
static func near_point(target: Vector3, toward: Vector3, dist: float) -> Vector3:
	var d := Vector3(toward.x - target.x, 0, toward.z - target.z)
	if d.length() < 0.01:
		d = Vector3(0, 0, 1)
	return target + d.normalized() * dist


## A walkable spot `dist` m from `target`, preferring the side toward `toward`.
static func walkable_near(target: Vector3, toward: Vector3, dist: float) -> Vector3:
	var base := Vector3(toward.x - target.x, 0, toward.z - target.z)
	if base.length() < 0.01:
		base = Vector3(0, 0, 1)
	base = base.normalized()
	for i in 16:
		var a := (i / 2) * 0.4 * (1.0 if i % 2 == 0 else -1.0)
		var p := target + base.rotated(Vector3.UP, a) * dist
		if IslandLayout.is_walkable(p.x, p.z) and not IslandLayout.in_building(p.x, p.z, 0.4):
			return p
	return target + base * dist


## Brings rival `h` to stand at `at` (setup): placed and held there a while.
static func summon_rival(h: RivalHunter, at: Vector3, face_to: Vector3, hold_s := 30.0) -> void:
	var p := Vector3(at.x, ground(at.x, at.z) + 0.05, at.z)
	h.sim_pos = p
	h.path.clear()
	if h.body:
		var yaw := atan2(face_to.x - p.x, face_to.z - p.z)
		if h.near:
			h.body.halt()
			h.body.place(p, yaw)
		else:
			h.body.global_position = p
			h.body.facing = yaw
	h.hold_for(hold_s)
