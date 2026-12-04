extends RefCounted
## Four players fighting with Hatsu, for the bandwidth budget. Run one host
## and three clients (the clients can be headless):
##   godot --path . -- --autotest=<dirH> --suite=net_quad --quad=host
##   godot --headless --path . -- --autotest=<dirN> --suite=net_quad --quad=client   (x3)
## Optional: --quad-seconds=20, --quad-far (two pairs 60 m apart, so the
## distance-based send rates show).
## Everyone stands in a ring a few metres across, runs about, jabs, flares
## Ren and uses a composed Hatsu (shot, beam, tether) on the next player. The
## last `seconds` are measured: ENet bytes up and down per second on each
## machine ("quad <role> ..." lines), and the host logs the per-peer table.

const Common := preload("res://scripts/debug/suites/net_common.gd")
const PORT := 24713

var t
var c
var player: Player
var seconds := 20.0
var far := false
var _up: Array[int] = []
var _down: Array[int] = []


func run(t_) -> void:
	t = t_
	c = Common.new(t)
	player = t.player
	var role := "host"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quad="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--quad-seconds="):
			seconds = float(arg.get_slice("=", 1))
		elif arg == "--quad-far":
			far = true
	Net.place_on_join = false
	if role == "host":
		if Net.host(PORT, "Host") != OK:
			push_error("[net_quad] could not host")
			return
		if not await c.wait_for_peers(4, 120.0):
			push_error("[net_quad] only %d joined" % Net.roster.size())
			Net.leave()
			return
		await t.wait(1.0)
		Net.send_marker("go")
	else:
		var joined := false
		for attempt in 20:
			Net.join("127.0.0.1", PORT, "Quad")
			var waited := 0.0
			while Net.state == Net.State.CONNECTING and waited < 6.0:
				await t.wait(0.1)
				waited += 0.1
			if Net.state == Net.State.CONNECTED:
				joined = true
				break
			await t.wait(1.0)
		if not joined:
			push_error("[net_quad] could not join")
			return
		if await c.wait_for("go", 120.0) == "":
			push_error("[net_quad] no go")
			return
	var ids: Array = Net.roster.keys()
	ids.sort()
	var index := ids.find(Net.my_id())
	t.log_line("quad %s index=%d id=%d roster=%s" % [role, index, Net.my_id(), str(Net.roster)])
	await _fight(index, ids)
	if role == "host":
		await t.wait(1.0)
		Net.send_marker("bye")
		await t.wait(1.5)
	else:
		await c.wait_for("bye", 30.0)
	Net.leave()
	await t.wait(0.5)


func _ring_spot(index: int) -> Vector3:
	var centre := Vector3(0, 0, 8)
	if far and index >= 2:
		centre = Vector3(0, 0, -52) # A second pair, 60 m off.
	var angle := TAU * index / 4.0
	return centre + Vector3(cos(angle), 0.0, sin(angle)) * 3.0


func _fight(index: int, ids: Array) -> void:
	var home := _ring_spot(index)
	player.teleport(home, 0.0)
	player.nen.apply_design(Common.test_design("host" if index % 2 == 0 else "client"))
	await t.wait(1.5)
	var target_id: int = ids[(index + 1) % ids.size()]
	var clock := 0.0
	var measure_from := 2.0
	var total := seconds + measure_from
	var next_strike := 0.3 + 0.1 * index
	var next_hatsu := 1.0 + 0.4 * index
	var next_ren := 3.0 + 0.5 * index
	var move := 0
	var second := 0.0
	while clock < total:
		var avatar: RemotePlayer = Net.avatars.get(target_id)
		var target := avatar.player.global_position if avatar and avatar.player else home
		# Run about the ring: toward the target, then back home.
		var phase := fmod(clock + index * 0.7, 3.0)
		var goal := target if phase < 1.2 else home
		var to := goal - player.global_position
		to.y = 0.0
		var cam_yaw := atan2(-to.x, -to.z) if to.length() > 0.5 else player.camera_rig.yaw
		player.camera_rig.set_view(cam_yaw, deg_to_rad(-8))
		if to.length() > 1.2:
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
		if clock >= next_strike:
			next_strike = clock + 0.55
			Input.action_press("attack")
		elif clock >= next_strike - 0.45:
			Input.action_release("attack")
		if clock >= next_ren:
			next_ren = clock + 4.0
			Input.action_press("ren")
		elif clock >= next_ren - 2.5:
			Input.action_release("ren")
		if clock >= next_hatsu:
			next_hatsu = clock + 2.2
			var composed := player.nen.hatsu
			if composed and composed.has_method(&"select_move"):
				composed.call(&"select_move", move % int(composed.call(&"move_count")))
				move += 1
			Input.action_press("hatsu")
		elif clock >= next_hatsu - 1.4:
			Input.action_release("hatsu")
		await t.get_tree().physics_frame
		var dt := 1.0 / Engine.physics_ticks_per_second
		clock += dt
		second += dt
		if clock > measure_from and second >= 1.0:
			second = 0.0
			_up.append(Net.bytes_up)
			_down.append(Net.bytes_down)
	for action in ["move_forward", "attack", "ren", "hatsu"]:
		Input.action_release(action)
	_report(index)


func _report(index: int) -> void:
	var up := 0.0
	var down := 0.0
	var peak_up := 0
	var peak_down := 0
	for v in _up:
		up += v
		peak_up = maxi(peak_up, v)
	for v in _down:
		down += v
		peak_down = maxi(peak_down, v)
	up /= maxf(_up.size(), 1)
	down /= maxf(_down.size(), 1)
	t.log_line("quad %s index=%d samples=%d up=%.0f B/s (peak %d) down=%.0f B/s (peak %d) snapshot=%d B%s" % [
		"host" if Net.is_host else "client", index, _up.size(), up, peak_up, down, peak_down, Net.snapshot_size,
		" far" if far else ""])
	if Net.has_method(&"bandwidth_report"):
		t.log_line(str(Net.call(&"bandwidth_report")))
	var h: NetHatsu = Net.hatsu_link
	if h:
		t.log_line("quad hatsu events=%d effects sent=%d applied=%d fx sent=%d recv=%d | pvp hits sent=%d taken=%d" % [
			h.events_sent, h.effects_sent, h.effects_applied, h.fx_sent, h.fx_received,
			Net.pvp_link.hits_sent, Net.pvp_link.hits_taken])
