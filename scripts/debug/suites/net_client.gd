extends RefCounted
## Two-process multiplayer test, client side (see net_host). Joins
## 127.0.0.1:24711, then photographs the host's puppet at each marker
## (c_*), records frame sequences 0.05 s apart while the host runs and climbs,
## logs how smoothly the puppet moves, and finally acts itself for the host.

const Common := preload("res://scripts/debug/suites/net_common.gd")

var t
var c


func run(t_) -> void:
	t = t_
	c = Common.new(t)
	var player: Player = t.player
	Net.place_on_join = false
	var joined := false
	for attempt in 8:
		Net.join("127.0.0.1", Common.PORT, "Client")
		var waited := 0.0
		while Net.state == Net.State.CONNECTING and waited < 6.0:
			await t.wait(0.1)
			waited += 0.1
		if Net.state == Net.State.CONNECTED:
			joined = true
			break
		t.log_line("join attempt %d failed" % attempt)
		await t.wait(1.5)
	if not joined:
		push_error("[net_client] could not join")
		return
	t.log_line("joined as %d: %s" % [Net.my_id(), str(Net.roster)])
	player.teleport(Vector3(-6, 0, 18), PI)
	await t.wait(0.5)
	await t.shot("c_00_joined_hud")

	while true:
		var label: String = await c.next_marker(60.0)
		if label == "":
			t.log_line("no marker: stopping")
			break
		if label == "your_turn":
			await _my_turn()
			continue
		if label == "bye":
			break
		var avatar: RemotePlayer = c.remote_avatar()
		if avatar == null:
			continue
		if label == "seq_run" or label == "seq_ledge":
			await _sequence(avatar, label)
			continue
		var parts := label.split("|")
		var offset := Common.OFFSET
		var extra_yaw := 0.0
		if parts.size() >= 3:
			var o := parts[1].split(",")
			offset = Vector3(float(o[0]), float(o[1]), float(o[2]))
			extra_yaw = float(parts[2])
		# The puppet plays ~100 ms behind: wait until it shows the host's
		# clock at the moment the marker was sent, so both shots match.
		if parts.size() >= 4:
			var at := float(parts[3])
			var waited: float = await c.wait_shown(avatar, at)
			t.log_line("%s shown at %.0f (marker %.0f, waited %.2f s)" % [parts[0], avatar.shown_ms, at, waited])
		else:
			await t.wait(0.16)
		c.spectate(avatar.player, avatar.player.visual.rotation.y + extra_yaw, offset)
		await t.shot("c_" + parts[0])
		_log_state(avatar, parts[0])
	c.release_camera()
	Net.leave()
	await t.wait(0.3)


## Running: the drawn path first (smoothness probe), then frames 0.05 s
## apart from a fixed camera through the turn. Ledge: frames every 0.1 s.
func _sequence(avatar: RemotePlayer, label: String) -> void:
	await t.wait(0.12)
	var body := avatar.player
	var cam := Camera3D.new()
	cam.fov = 60.0
	t.get_tree().current_scene.add_child(cam)
	var at := body.global_position
	if label == "seq_run":
		cam.global_position = at + Vector3(6.5, 2.2, -4.0)
		cam.look_at(at + Vector3(0, 1.0, -4.5), Vector3.UP)
	else:
		cam.global_position = at + Vector3(-4.0, 2.4, 4.5)
		cam.look_at(at + Vector3(0, 1.6, -0.6), Vector3.UP)
	cam.reset_physics_interpolation()
	cam.make_current()
	if label == "seq_run":
		c.probe_ticks(body, 0.75, label)
		await c.probe_smoothness(body, 0.75, label)
		for i in 8:
			await t.shot("c_%s_%02d" % [label, i])
			await t.wait(0.05)
	else:
		for i in 18:
			await t.shot("c_%s_%02d" % [label, i])
			await t.wait(0.1)
	cam.queue_free()


func _my_turn() -> void:
	var player: Player = t.player
	c.release_camera()
	player.teleport(Vector3(4, 0, 6), PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-15))
	await t.wait(1.0)
	Common.mark("client_ten")
	await t.wait(0.5)
	Input.action_press("ren")
	await t.wait(0.08)
	Common.mark("client_ren_burst")
	await t.wait(1.2)
	Common.mark("client_ren")
	await t.wait(0.4)
	Input.action_release("ren")
	await t.wait(1.0)
	Input.action_press("guard")
	await t.wait(0.5)
	Common.mark("client_guard")
	await t.wait(0.4)
	Input.action_release("guard")
	Input.action_press("move_forward")
	await t.wait(0.6)
	Common.mark("client_running")
	await t.wait(0.4)
	Input.action_release("move_forward")
	await t.wait(0.6)
	Net.send_marker("done")


func _log_state(avatar: RemotePlayer, label: String) -> void:
	var s := avatar.shown
	if s == null:
		return
	var aura := avatar.player.nen.aura
	t.log_line("%s puppet pos=(%.2f, %.2f, %.2f) floor=%s ledge=%d mode=%s I=%.2f ren=%.2f strike=%d@%.2f buffer=%d extrap=%.0fms offset=%.0f" % [
		label, s.position.x, s.position.y, s.position.z, s.on_floor, s.ledge,
		AuraState.MODE_NAMES[aura.mode], aura.intensity, aura.ren_power, s.strike_kind, s.strike_time,
		avatar.buffer.size(), avatar.buffer.last_extrapolated_ms, avatar.buffer.offset_ms])
