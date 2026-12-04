extends RefCounted
## How the aura looks, frame by frame: Ten from the front and side, walking,
## sprinting, a Ren burst into a full Ren, Ken, Ryu into a fist, Ko, Gyo, a
## novice's flickering Ten, In, close-ups of the face and hands, and Oboro
## (the mentor) next to Tsumugi (the sparring partner). Most states are shot
## as a short run of frames 0.05 s apart (`_seq`) so popping and grain show
## up when flipping through them. Logs the uncapped frame time with the
## three Nen users on screen. Run with
##   godot --path . -- --autotest=<dir> --suite=aura_look
## AURA_LOOK_ONLY=<parts> (comma list) limits it: player, novice, pair, perf,
## flame (the silhouette from many angles, in motion and against the dark).
## Two-process In check (a remote player's In is read with the viewer's
## Gyo): AURA_LOOK_ONLY=net_in_host in one process and net_in_client in
## another (port 24719).

const R := AuraFlow.Region

var t
var player: Player
var nen: NenController
var rig


func run(t_) -> void:
	t = t_
	player = t.player
	nen = player.nen
	rig = player.camera_rig
	var only := OS.get_environment("AURA_LOOK_ONLY").to_lower()
	if only == "" or "player" in only:
		await _player_states()
	if only == "net_in_host":
		await _net_in_host()
		return
	if only == "net_in_client":
		await _net_in_client()
		return
	if only == "" or "flame" in only:
		await _flame_angles()
	if only == "" or "novice" in only:
		await _novice()
	if only == "" or "pair" in only or "perf" in only:
		await _pair(only == "" or "pair" in only, only == "" or "perf" in only)


func _frame(yaw_deg: float, pitch_deg: float, distance: float) -> void:
	rig.set_view(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	rig.distance = distance


## `count` frames 0.05 s apart.
func _seq(label: String, count := 4) -> void:
	for i in count:
		await t.shot("%s_%d" % [label, i])
		await t.wait(0.05)


func _refill() -> void:
	nen.aura.reserve = nen.aura.stats.reserve_max


# --- The player -----------------------------------------------------------------

func _player_states() -> void:
	player.teleport(Vector3(0, 0, 6), PI)
	_frame(160, -8, 3.0)
	await t.wait(1.5)
	await _seq("al01_ten_front")
	_frame(95, -6, 3.0)
	await t.wait(0.4)
	await _seq("al02_ten_side")

	# Close-ups: face, then the hands.
	var height: float = rig.height_offset
	_frame(170, -4, 1.1)
	rig.height_offset = height + 0.15
	await t.wait(0.5)
	await _seq("al03_face_close", 3)
	_frame(130, -25, 1.3)
	rig.height_offset = height - 0.45
	await t.wait(0.5)
	await _seq("al04_hands_close", 3)
	rig.height_offset = height

	# Walking and sprinting, seen from the side as they go.
	player.teleport(Vector3(-4, 0, 2), PI * 0.5)
	_frame(-60, -8, 3.6)
	Input.action_press("walk")
	Input.action_press("move_forward")
	await t.wait(1.2)
	await _seq("al05_walk")
	Input.action_release("walk")
	Input.action_press("sprint")
	await t.wait(1.0)
	await _seq("al06_sprint")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await t.wait(0.6)

	# Ren: the burst, charging, full.
	player.teleport(Vector3(0, 0, 6), PI)
	_frame(160, -8, 3.2)
	_refill()
	await t.wait(1.0)
	Input.action_press("ren")
	await t.wait(0.04)
	await _seq("al07_ren_burst", 5)
	await t.wait(0.2)
	await _seq("al08_ren_charging", 3)
	await t.wait(1.2)
	await _seq("al09_ren_full", 6)
	_frame(95, -6, 3.4)
	await t.wait(0.2)
	await _seq("al10_ren_full_side", 3)
	_frame(130, -16, 5.0)
	await t.wait(0.2)
	await t.shot("al11_ren_wide")
	Input.action_release("ren")
	await t.wait(1.2)

	# Ken.
	_refill()
	_frame(160, -8, 3.0)
	t.press_once("ken")
	await t.wait(0.2)
	await t.shot("al12_ken_settling")
	await t.wait(1.2)
	await _seq("al13_ken_held")
	if nen.ken_active:
		t.press_once("ken")
	await t.wait(1.0)

	# Ryu into the right fist, then Ko.
	_refill()
	_frame(130, -10, 2.6)
	nen.flow.set_ryu(R.RIGHT_ARM, 0.55)
	await t.wait(1.2)
	await _seq("al14_ryu_fist")
	nen.flow.clear_ryu()
	await t.wait(0.8)
	Input.action_press("ko")
	await t.wait(1.6)
	await _seq("al15_ko")
	Input.action_release("ko")
	nen.flow.consume_ko()
	await t.wait(1.2)

	# Gyo, close on the face.
	_refill()
	_frame(170, -4, 1.4)
	rig.height_offset = height + 0.15
	t.press_once("gyo")
	await t.wait(1.0)
	await _seq("al16_gyo", 3)
	t.press_once("gyo")
	rig.height_offset = height
	await t.wait(0.8)

	# In.
	_frame(160, -8, 3.0)
	t.press_once("in")
	await t.wait(1.4)
	await _seq("al17_in", 2)
	t.press_once("in")
	await t.wait(1.0)


# --- The silhouette flame from every side, in motion, against the dark ----------

func _flame_angles() -> void:
	player.teleport(Vector3(0, 0, 6), PI)
	_refill()
	Input.action_press("ren")
	await t.wait(1.6)
	# [label, yaw, pitch, distance, height offset]
	var views := [
		["fl01_front", 160.0, -8.0, 3.2, 0.0], ["fl02_side", 95.0, -6.0, 3.2, 0.0],
		["fl03_back", -20.0, -10.0, 3.2, 0.0], ["fl04_high", 150.0, -62.0, 3.6, 0.0],
		["fl05_close", 170.0, -4.0, 1.2, 0.2], ["fl06_far", 150.0, -6.0, 9.0, 0.0],
	]
	var height: float = rig.height_offset
	for v: Array in views:
		_frame(v[1], v[2], v[3])
		rig.height_offset = height + float(v[4])
		_refill()
		await t.wait(0.35)
		await _seq(v[0], 4)
	rig.height_offset = height

	# In motion, still in Ren: sprint, a jump, a punch.
	player.teleport(Vector3(-4, 0, 2), PI * 0.5)
	_frame(-60, -8, 3.6)
	_refill()
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await t.wait(0.9)
	await _seq("fl07_sprint", 4)
	Input.action_press("jump")
	await t.wait(0.12)
	await _seq("fl08_jump", 5)
	Input.action_release("jump")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await t.wait(0.8)
	_frame(130, -8, 3.0)
	_refill()
	Input.action_press("attack")
	await t.wait(0.05)
	Input.action_release("attack")
	await _seq("fl09_strike", 5)
	await t.wait(0.6)

	# Ledge climb (the 3 m wall), from the side.
	player.teleport(Vector3(0, 0, -19), PI)
	_frame(60, -8, 3.6)
	_refill()
	Input.action_press("move_forward")
	await t.wait(0.3)
	Input.action_press("jump")
	await t.wait(0.45)
	Input.action_release("jump")
	await _seq("fl10_ledge", 3)
	await t.wait(0.3)
	await _seq("fl11_climb", 4)
	Input.action_release("move_forward")
	Input.action_release("ren")
	await t.wait(0.6)

	# Against the dark: the sun and sky turned down. Ten, then Ren.
	player.teleport(Vector3(0, 0, 6), PI)
	_frame(160, -8, 3.2)
	var dimmed := _dim_world(true, {})
	await t.wait(1.0)
	await _seq("fl12_dark_ten", 2)
	_refill()
	Input.action_press("ren")
	await t.wait(1.4)
	await _seq("fl13_dark_ren", 3)
	_frame(160, 18, 3.2)
	await t.wait(0.3)
	await _seq("fl14_sky_ren", 2)
	Input.action_release("ren")
	_dim_world(false, dimmed)
	await t.wait(0.8)


## Turns the sun and the sky down (on) or restores what was saved (off).
func _dim_world(on: bool, saved: Dictionary) -> Dictionary:
	var scene: Node = t.get_tree().current_scene
	if on:
		for light: DirectionalLight3D in scene.find_children("*", "DirectionalLight3D", true, false):
			saved[light] = light.light_energy
			light.light_energy *= 0.04
		for env_node: WorldEnvironment in scene.find_children("*", "WorldEnvironment", true, false):
			if env_node.environment:
				saved[env_node] = env_node.environment.background_energy_multiplier
				env_node.environment.background_energy_multiplier *= 0.05
				saved["ambient"] = env_node.environment.ambient_light_energy
				env_node.environment.ambient_light_energy *= 0.08
		return saved
	for key in saved:
		if key is DirectionalLight3D:
			(key as DirectionalLight3D).light_energy = saved[key]
		elif key is WorldEnvironment:
			(key as WorldEnvironment).environment.background_energy_multiplier = saved[key]
			(key as WorldEnvironment).environment.ambient_light_energy = saved["ambient"]
	return saved


# --- A remote player's In, read with the local viewer's Gyo -----------------

const NetCommon := preload("res://scripts/debug/suites/net_common.gd")
const NET_IN_PORT := 24719


## Host: hides its aura with In, then also turns its own Gyo on (which must
## not reveal it to the client), and waits for the client after each step.
func _net_in_host() -> void:
	var c = NetCommon.new(t)
	if Net.host(NET_IN_PORT, "Host") != OK:
		push_error("[aura_look] could not host")
		return
	if not await c.wait_for_peers(2, 90.0):
		push_error("[aura_look] no client joined")
		Net.leave()
		return
	player.teleport(Vector3(0, 0, 6), PI)
	await t.wait(1.5)
	Net.send_marker("ten|%.1f" % Net.clock_ms())
	await c.next_marker(30.0)
	t.press_once("in")
	await t.wait(2.0)
	var own := player.get_node(^"AuraVisual") as AuraVisual
	t.log_line("net_in host: In on (%.2f), own in_visibility=%.2f" % [nen.in_strength, own.in_visibility])
	Net.send_marker("in|%.1f" % Net.clock_ms())
	await c.next_marker(30.0)
	t.press_once("gyo")
	await t.wait(1.5)
	Net.send_marker("in_host_gyo|%.1f" % Net.clock_ms())
	await c.next_marker(30.0)
	t.press_once("gyo")
	t.press_once("in")
	await t.wait(0.5)
	Net.send_marker("bye")
	await t.wait(1.0)
	Net.leave()
	await t.wait(0.3)


## Client: photographs the host's puppet at each step, with its own Gyo off
## and on, and logs how much of the shroud it draws (in_visibility).
func _net_in_client() -> void:
	var c = NetCommon.new(t)
	Net.place_on_join = false
	var joined := false
	for attempt in 8:
		Net.join("127.0.0.1", NET_IN_PORT, "Client")
		var waited := 0.0
		while Net.state == Net.State.CONNECTING and waited < 6.0:
			await t.wait(0.1)
			waited += 0.1
		if Net.state == Net.State.CONNECTED:
			joined = true
			break
		await t.wait(1.5)
	if not joined:
		push_error("[aura_look] could not join")
		return
	player.teleport(Vector3(-2, 0, 9), PI)
	while true:
		var label: String = await c.next_marker(60.0)
		if label == "" or label == "bye":
			break
		var avatar: RemotePlayer = c.remote_avatar()
		if avatar == null:
			continue
		var parts := label.split("|")
		if parts.size() >= 2:
			await c.wait_shown(avatar, float(parts[1]))
		await t.wait(0.6)
		var visual := avatar.player.get_node(^"AuraVisual") as AuraVisual
		c.spectate(avatar.player, avatar.player.visual.rotation.y)
		await t.wait(0.3)
		t.log_line("net_in client: %s, own Gyo off: puppet in_visibility=%.2f (In %.2f)" % [
			parts[0], visual.in_visibility, avatar.player.nen.in_strength])
		await t.shot("ni_%s_nogyo" % parts[0])
		if parts[0] != "ten":
			t.press_once("gyo")
			await t.wait(1.6)
			t.log_line("net_in client: %s, own Gyo on: puppet in_visibility=%.2f (viewer gyo %.2f)" % [
				parts[0], visual.in_visibility, visual.viewer_gyo()])
			await t.shot("ni_%s_gyo" % parts[0])
			t.press_once("gyo")
			await t.wait(1.2)
		c.release_camera()
		Net.send_marker("next")
	c.release_camera()
	Net.leave()
	await t.wait(0.3)


# --- A novice's Ten ---------------------------------------------------------------

func _novice() -> void:
	player.teleport(Vector3(0, 0, 6), PI)
	_frame(160, -8, 3.0)
	nen.aura.stats.ten_stability = 0.3
	_refill()
	await t.wait(1.5)
	await _seq("al18_novice_ten", 8)
	Input.action_press("ren")
	await t.wait(1.2)
	await _seq("al19_novice_ren", 6)
	Input.action_release("ren")
	nen._recompute_stats()
	await t.wait(0.8)


# --- Oboro and Tsumugi ----------------------------------------------------------------

func _pair(shots: bool, perf: bool) -> void:
	var partner := t.get_tree().get_first_node_in_group("sparring_partner") as SparringPartner
	var mentor := StoryMentor.new()
	mentor.name = "AuraLookMentor"
	t.get_tree().current_scene.add_child(mentor)
	var base := Vector3(16.6, 0, 13.2)
	if partner:
		base = partner.global_position
	# Mentor a step to the partner's side, both facing the camera side.
	var yaw := partner.home_yaw if partner else -PI * 0.5
	var forward := Vector3(sin(yaw), 0, cos(yaw))
	var side := forward.cross(Vector3.UP).normalized()
	mentor.place(base + side * 1.6, yaw)
	mentor.gesture("behind")
	mentor.aura.sight = 1.0
	mentor.aura.intensity = 1.0
	# The camera sits where the player stands, a few steps out in front of
	# the pair; the player stays out of the picture.
	player.teleport(base + side * 0.8 + forward * 3.2, yaw + PI)
	player.visible = false
	var view := base + side * 0.8 - player.global_position
	rig.set_view(atan2(-view.x, -view.z), deg_to_rad(-4))
	rig.distance = 0.6
	await t.wait(2.5)
	if shots:
		await _seq("al20_pair_ten", 4)
		mentor.ren = 1.0
		mentor.aura.intensity = 3.5
		mentor.aura.burst(1.0)
		_partner_ren(partner, true)
		await t.wait(0.12)
		await t.shot("al21_pair_ren_burst")
		await t.wait(1.4)
		await _seq("al22_pair_ren", 4)
		_partner_ren(partner, false)
		mentor.ren = 0.0
		mentor.aura.intensity = 1.0
		await t.wait(1.0)
	if perf:
		# Everyone in Ren on screen: the heavy case.
		player.visible = true
		rig.distance = 3.4
		Input.action_press("ren")
		mentor.aura.intensity = 3.5
		_partner_ren(partner, true)
		await t.wait(1.0)
		var ms_ren := await _frame_ms()
		Input.action_release("ren")
		mentor.aura.intensity = 1.0
		_partner_ren(partner, false)
		await t.wait(1.0)
		var ms_ten := await _frame_ms()
		t.log_line("aura_look perf: three Nen users, Ten %.2f ms (%.0f fps), Ren %.2f ms (%.0f fps)" % [
			ms_ten, 1000.0 / ms_ten, ms_ren, 1000.0 / ms_ren])
		# The aura's own cost, alternating it off and on (the machine's load
		# drifts; alternating cancels most of it). In Ren, all three.
		Input.action_press("ren")
		mentor.aura.intensity = 3.5
		_partner_ren(partner, true)
		await t.wait(1.0)
		var on_ms := 0.0
		var off_ms := 0.0
		for i in 3:
			_show_auras(false)
			off_ms += await _frame_ms() / 3.0
			_show_auras(true)
			on_ms += await _frame_ms() / 3.0
		Input.action_release("ren")
		_partner_ren(partner, false)
		mentor.aura.intensity = 1.0
		t.log_line("aura_look perf: Ren auras off %.2f ms, on %.2f ms: aura cost %.2f ms" % [off_ms, on_ms, on_ms - off_ms])
	mentor.queue_free()
	player.visible = true
	await t.wait(0.2)


func _partner_ren(partner: SparringPartner, on: bool) -> void:
	if partner == null:
		return
	partner.aura.reserve = partner.aura.stats.reserve_max
	partner.aura.set_mode(AuraState.Mode.REN if on else AuraState.Mode.TEN)
	if on:
		partner.aura.ren_drive = 1.0


## Hides or shows every aura drawn on screen: shell layers, silhouette
## flames and the particles of the aura nodes.
func _show_auras(on: bool) -> void:
	var shell_shader := load("res://shaders/aura_shell.gdshader")
	for node in t.get_tree().current_scene.find_children("*", "GeometryInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi and mi.material_override is ShaderMaterial and (mi.material_override as ShaderMaterial).shader == shell_shader:
			mi.set_layer_mask_value(1, on)
		elif node is AuraFlame or (node is GPUParticles3D and (node.get_parent() is AuraVisual or node.get_parent() is MentorAura)):
			(node as GeometryInstance3D).set_layer_mask_value(1, on)


## Uncapped frame time (vsync off): the median over 120 frames.
func _frame_ms() -> float:
	var mode := DisplayServer.window_get_vsync_mode()
	var cap := Engine.max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await t.wait(0.4)
	var samples: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in 120:
		await t.get_tree().process_frame
		var now := Time.get_ticks_usec()
		samples.append((now - last) / 1000.0)
		last = now
	DisplayServer.window_set_vsync_mode(mode)
	Engine.max_fps = cap
	samples.sort()
	return samples[samples.size() / 2]
