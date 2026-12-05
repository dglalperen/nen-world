extends Node
## Scripted playtest for development: drives input through a fixed route,
## logs player state and saves screenshots, then quits. Inactive unless run as
##   godot --path . -- --autotest=/absolute/output/dir [--suite=movement,ledge,aura]
##
## Extra suites live in res://scripts/debug/suites/<name>.gd: a RefCounted with
## `func run(t) -> void` (may await) that drives the game through this node's
## public helpers: t.player, wait, wait_until, press_once, route, shot, log_line.
## They run only when named in --suite.

const ALL_SUITES := ["movement", "ledge", "aura"]

var _out_dir := ""
## When this autoload was made (before the main scene loads): perf_cpu's startup.
var _init_usec := Time.get_ticks_usec()
var _suites: Array = ALL_SUITES
var player: Player


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--autotest="):
			_out_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--suite="):
			_suites = arg.get_slice("=", 1).split(",")
	if _out_dir.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(_out_dir)
	if "perf_cpu" in _suites:
		load("res://scripts/debug/suites/perf_cpu.gd").boot_watch(self, _init_usec)
	_run.call_deferred()


func _run() -> void:
	await wait(0.5)
	player = get_tree().get_first_node_in_group("player")
	if "movement" in _suites:
		await _suite_movement()
	if "ledge" in _suites:
		await _suite_ledge()
	if "aura" in _suites:
		await _suite_aura()
	for suite_name: String in _suites:
		if suite_name in ALL_SUITES:
			continue
		var path := "res://scripts/debug/suites/%s.gd" % suite_name
		if not ResourceLoader.exists(path):
			push_error("[autotest] unknown suite: " + suite_name)
			continue
		print("[autotest] suite ", suite_name)
		var suite: RefCounted = load(path).new()
		await suite.run(self)
	await quit_quietly()


## Quits once every stream is stopped and the mixer has let go of it:
## streams still playing at quit are reported as leaked resources (Sfx.hush_all
## says why). The old hush here matched "AudioStreamPlayer*" as a type, which
## find_children never matches, so it stopped nothing and runs ending on a
## sounding loop (the net host suites) leaked. The timer lets a few frames
## run, so the mixer and the audio server's own cleanup both catch up.
func quit_quietly() -> void:
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx:
		sfx.call(&"hush_all")
	await get_tree().create_timer(0.3, true, false, true).timeout
	get_tree().quit()


func _suite_movement() -> void:
	var rig := player.camera_rig

	# Idle, seen from the front-left so the model and its scale are visible.
	rig.set_view(deg_to_rad(150), deg_to_rad(-10))
	rig.distance = 3.5
	await wait(1.0)
	await shot("01_idle_front")

	# Camera stays behind the character on every route (movement is camera-relative).
	rig.distance = 4.2

	# Stairs with 0.18 m risers up to the deck.
	await route(Vector3(0, 0, 0), 0.0, ["move_forward"], [[0.25, "02_accelerating"], [1.0, "03_running"], [0.7, "04_on_stairs"], [0.9, "05_on_deck"]])
	# Stairs with 0.36 m risers.
	await route(Vector3(3.5, 0, -6), 0.0, ["move_forward"], [[0.9, "06_tall_steps"], [0.9, "07_tall_steps_top"]])

	# Sprint, jump (held), land, stop.
	player.teleport(Vector3(0, 0, 10), PI)
	rig.set_view(0.0, deg_to_rad(-12))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await wait(1.0)
	await shot("08_sprint")
	Input.action_press("jump")
	await wait(0.2)
	await shot("09_jump_rise")
	await wait(0.25)
	await shot("10_jump_apex")
	Input.action_release("jump")
	await wait(0.45)
	await shot("11_after_land")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await wait(0.4)
	await shot("12_stopped")

	# Ramps: 30° must be walkable, 55° must not.
	await route(Vector3(12.5, 0, -1), 0.0, ["move_forward"], [[2.5, "13_ramp_30"]])
	await route(Vector3(19.5, 0, -1), 0.0, ["move_forward"], [[2.5, "14_ramp_55"]])

	# Push crates: run west (-X) into the light-crate grid.
	await route(Vector3(-9, 0, -2.8), deg_to_rad(90), ["move_forward"], [[0.9, "15_push_start"], [1.2, "16_push_later"]])
	# Lean into a hard turn.
	await route(Vector3(0, 0, 14), 0.0, ["move_forward"], [[0.8, ""]])
	Input.action_press("move_right")
	await wait(0.12)
	await shot("17_turn_lean")
	Input.action_release("move_right")
	Input.action_release("move_forward")


func _suite_ledge() -> void:
	# Mantle: run at the 1.8 m deck's side and jump; too high to clear, low enough to mantle.
	player.teleport(Vector3(-6, 0, -13), PI / 2.0 + PI)
	player.camera_rig.set_view(-PI / 2.0, deg_to_rad(-15))
	Input.action_press("move_forward")
	await wait(0.45)
	Input.action_press("jump")
	await wait(0.3)
	await shot("18_mantle_mid")
	Input.action_release("jump")
	await wait(0.6)
	await shot("19_mantle_done")
	Input.action_release("move_forward")

	# Hang on the 3.0 m wall, then keep holding forward to climb.
	player.teleport(Vector3(0, 0, -19), PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-5))
	Input.action_press("move_forward")
	await wait(0.3)
	Input.action_press("jump")
	await wait(0.45)
	Input.action_release("jump")
	Input.action_release("move_forward")
	await wait(0.1)
	await shot("20_hang_3m")
	Input.action_press("move_forward")
	await wait(0.5)
	await shot("21_climbing")
	await wait(0.6)
	await shot("22_on_top_3m")
	Input.action_release("move_forward")

	# Hang on the 3.6 m wall, then drop by pulling back.
	player.teleport(Vector3(4.5, 0, -19), PI)
	Input.action_press("move_forward")
	await wait(0.3)
	Input.action_press("jump")
	await wait(0.5)
	Input.action_release("jump")
	Input.action_release("move_forward")
	await wait(0.3)
	await shot("23_hang_3_6m")
	Input.action_press("move_back")
	await wait(0.1)
	Input.action_release("move_back")
	await wait(0.6)
	await shot("24_dropped")


## Each aura state from a front three-quarter view, standing still.
func _suite_aura() -> void:
	var rig := player.camera_rig
	player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(160), deg_to_rad(-8))
	rig.distance = 3.0
	await wait(1.2)
	await shot("a01_ten")

	press_once("ten_toggle")
	await wait(1.0)
	await shot("a02_leaking")
	press_once("ten_toggle")
	await wait(0.6)

	press_once("zetsu")
	await wait(0.4)
	await shot("a03_zetsu_closing")
	await wait(1.6)
	await shot("a04_zetsu")
	press_once("zetsu")
	await wait(1.0)

	Input.action_press("ren")
	await wait(0.06)
	await shot("a05_ren_burst")
	await wait(0.18)
	await shot("a05b_ren_burst_later")
	await wait(0.18)
	await shot("a06_ren_charging")
	await wait(1.2)
	await shot("a07_ren_full")
	rig.set_view(deg_to_rad(120), deg_to_rad(-20))
	rig.distance = 5.0
	await wait(0.5)
	await shot("a08_ren_wide")
	rig.set_view(deg_to_rad(160), deg_to_rad(-8))
	rig.distance = 3.0
	await wait_until(func() -> bool: return player.nen.aura.is_exhausted, 20.0)
	await wait(0.6)
	await shot("a09_exhausted")
	Input.action_release("ren")

	# Running in Ren, from behind.
	await wait_until(func() -> bool: return not player.nen.aura.is_exhausted, 10.0)
	player.nen.aura.reserve = player.nen.aura.stats.reserve_max
	player.teleport(Vector3(-2, 0, 14), PI)
	rig.set_view(deg_to_rad(20), deg_to_rad(-10))
	rig.distance = 4.2
	Input.action_press("ren")
	Input.action_press("move_forward")
	await wait(1.2)
	await shot("a10_ren_running")
	Input.action_release("move_forward")
	Input.action_release("ren")
	await wait(0.5)


## Prints a line into the autotest log.
func log_line(text: String) -> void:
	print("[autotest] ", text)


func press_once(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)


func wait_until(condition: Callable, timeout: float) -> void:
	var waited := 0.0
	while not condition.call() and waited < timeout:
		await get_tree().process_frame
		waited += get_process_delta_time()


## Teleports, faces the camera along `yaw`, holds `actions`, and takes a
## screenshot after each [delay, label] step. Releases the actions afterwards.
func route(start: Vector3, yaw: float, actions: Array, steps: Array) -> void:
	player.teleport(start, yaw + PI)
	player.camera_rig.set_view(yaw, deg_to_rad(-15))
	for action: String in actions:
		Input.action_press(action)
	for step: Array in steps:
		await wait(step[0])
		if step[1] != "":
			await shot(step[1])
	for action: String in actions:
		Input.action_release(action)


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(_out_dir.path_join(label + ".png"))
	var p := player.global_position
	var aura := player.nen.aura
	print("[autotest] %s pos=(%.2f, %.2f, %.2f) planar=%.2f vy=%.2f floor=%s ledge=%s aura=%s I=%.2f AP=%.0f" % [
		label, p.x, p.y, p.z, player.planar_velocity.length(), player.velocity.y, player.is_on_floor(),
		LedgeClimber.State.keys()[player.ledge.state], AuraState.MODE_NAMES[aura.mode], aura.intensity, aura.reserve])
