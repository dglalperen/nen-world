extends RefCounted
## Two-process multiplayer test, host side. Run together with net_client:
##   godot --path . -- --autotest=<dirA> --suite=net_host
##   godot --path . -- --autotest=<dirB> --suite=net_client
## Hosts on 127.0.0.1:24711, waits for the client, then plays a script of
## movement, aura states, strikes and a ledge climb. At each moment it sends
## a marker and photographs its own body (h_*); the client photographs the
## host's puppet a beat later (c_*), framed the same way. Then the roles swap
## for a few moments (client acts, host photographs the client's puppet).

const Common := preload("res://scripts/debug/suites/net_common.gd")

var t
var c


func run(t_) -> void:
	t = t_
	c = Common.new(t)
	var player: Player = t.player
	if Net.host(Common.PORT, "Host") != OK:
		push_error("[net_host] could not host")
		return
	t.log_line("hosting on %d" % Common.PORT)
	if not await c.wait_for_peers(2, 90.0):
		push_error("[net_host] no client joined")
		Net.leave()
		return
	t.log_line("client joined: %s" % str(Net.roster))
	player.teleport(Vector3(0, 0, 6), PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-15))
	await t.wait(1.5)

	await _moment("01_idle_ten")

	# Running, then a turn: the client records the path and a frame sequence.
	Net.send_marker("seq_run")
	player.camera_rig.set_view(0.0, deg_to_rad(-15))
	Input.action_press("move_forward")
	await t.wait(0.95)
	Input.action_press("move_right")
	await t.wait(0.35)
	Input.action_release("move_right")
	await t.wait(0.5)
	Input.action_release("move_forward")
	await t.wait(1.2)

	player.teleport(Vector3(0, 0, 6), PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-15))
	await t.wait(0.5)
	Input.action_press("move_forward")
	await t.wait(0.7)
	await _moment("02_running")
	Input.action_release("move_forward")
	await t.wait(0.8)

	# Sprint and jump.
	player.teleport(Vector3(0, 0, 10), PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-12))
	await t.wait(0.4)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await t.wait(0.8)
	Input.action_press("jump")
	await t.wait(0.3)
	await _moment("03_jump_apex")
	Input.action_release("jump")
	await t.wait(0.5)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await t.wait(0.6)

	player.teleport(Vector3(0, 0, 6), PI)
	await t.wait(0.8)
	# Ren: the burst, then full output.
	Input.action_press("ren")
	await t.wait(0.08)
	await _moment("04_ren_burst")
	await t.wait(1.3)
	await _moment("05_ren_full")
	Input.action_release("ren")
	await t.wait(1.2)

	t.press_once("zetsu")
	await t.wait(2.0)
	await _moment("06_zetsu")
	t.press_once("zetsu")
	await t.wait(1.2)

	# Strikes: a jab at its extension, a cross, then the guard.
	Input.action_press("attack")
	await t.wait(0.04)
	Input.action_release("attack")
	await t.wait(0.06)
	await _moment("07_jab")
	await t.wait(0.12)
	Input.action_press("attack")
	await t.wait(0.04)
	Input.action_release("attack")
	await t.wait(0.08)
	await _moment("08_cross")
	await t.wait(0.8)
	Input.action_press("guard")
	await t.wait(0.5)
	await _moment("09_guard")
	Input.action_release("guard")
	await t.wait(0.8)

	t.press_once("gyo")
	await t.wait(1.2)
	await _moment("10_gyo", Vector3(0.5, 1.7, 1.6))
	t.press_once("gyo")
	await t.wait(0.6)

	Input.action_press("en")
	await t.wait(1.6)
	await _moment("11_en", Vector3(3.0, 3.0, 7.0))
	Input.action_release("en")
	await t.wait(1.2)

	Input.action_press("ko")
	await t.wait(1.0)
	await _moment("12_ko_charge")
	Input.action_press("attack")
	await t.wait(0.04)
	Input.action_release("attack")
	await t.wait(0.2)
	await _moment("13_ko_strike")
	Input.action_release("ko")
	await t.wait(1.4)

	t.press_once("ken")
	await t.wait(1.0)
	await _moment("14_ken")
	t.press_once("ken")
	await t.wait(1.0)

	t.press_once("in")
	await t.wait(1.5)
	await _moment("15_in")
	t.press_once("in")
	await t.wait(1.0)

	# Ledge: hang on the 3 m wall, then climb; first as a sequence for the
	# client's frames, then again with moments.
	for pass_index in 2:
		player.teleport(Vector3(0, 0, -19), PI)
		player.camera_rig.set_view(0.0, deg_to_rad(-5))
		await t.wait(0.6)
		if pass_index == 0:
			Net.send_marker("seq_ledge")
		Input.action_press("move_forward")
		await t.wait(0.3)
		Input.action_press("jump")
		await t.wait(0.45)
		Input.action_release("jump")
		Input.action_release("move_forward")
		await t.wait(0.15)
		if pass_index == 1:
			await _moment("16_hang", Vector3(-2.2, 1.6, 2.6), PI)
		else:
			await t.wait(0.3)
		Input.action_press("move_forward")
		await t.wait(0.45)
		if pass_index == 1:
			await _moment("17_climbing", Vector3(-2.2, 1.6, 2.6), PI)
		await t.wait(0.7)
		if pass_index == 1:
			await _moment("18_on_top", Vector3(-2.2, 1.6, 3.0), PI)
		Input.action_release("move_forward")
		await t.wait(1.2 if pass_index == 0 else 0.8)

	# Swap: the client acts, we photograph its puppet.
	player.teleport(Vector3(-5, 0, 16), PI)
	c.release_camera()
	Net.send_marker("your_turn")
	while true:
		var label: String = await c.next_marker(40.0)
		if label == "" or label == "done":
			break
		var avatar: RemotePlayer = c.remote_avatar()
		if avatar:
			var parts := label.split("@")
			if parts.size() == 2:
				await c.wait_shown(avatar, float(parts[1]))
			c.spectate(avatar.player, avatar.player.visual.rotation.y)
			await t.shot("h_sees_" + parts[0])
	c.release_camera()
	t.log_line("avatars=%d snapshot=%d B" % [Net.avatars.size(), Net.snapshot_size])
	Net.send_marker("bye")
	await t.wait(1.0)
	Net.leave()
	await t.wait(0.3)


## Sends `label` to the client and photographs our own body, framed as the
## client will frame our puppet.
func _moment(label: String, offset := Common.OFFSET, extra_yaw := 0.0) -> void:
	Net.send_marker(label + "|%.3f,%.3f,%.3f|%.3f|%.1f" % [offset.x, offset.y, offset.z, extra_yaw, Net.clock_ms()])
	var player: Player = t.player
	c.spectate(player, player.visual.rotation.y + extra_yaw, offset)
	await t.shot("h_" + label)
