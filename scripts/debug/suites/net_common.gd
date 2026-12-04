extends RefCounted
## Shared helpers for the two-process multiplayer suites (net_host, net_client):
## a spectator camera that frames one body the same way on both machines, a
## queue of markers from the other side, and a smoothness probe.

const PORT := 24711
const OFFSET := Vector3(1.5, 1.5, 3.1)

var t
var camera: Camera3D
var markers: Array[String] = []


func _init(t_) -> void:
	t = t_
	Net.marker_received.connect(func(_id: int, label: String) -> void: markers.append(label))


## Frames `target` from its front three-quarters (by its facing), on a camera
## of our own so both machines see the body from the same spot.
func spectate(target: Node3D, facing: float, offset := OFFSET) -> void:
	if camera == null or not is_instance_valid(camera):
		camera = Camera3D.new()
		camera.fov = 60.0
		t.get_tree().current_scene.add_child(camera)
	var origin := target.get_global_transform_interpolated().origin
	var basis := Basis(Vector3.UP, facing)
	camera.global_position = origin + basis * offset
	camera.look_at(origin + Vector3.UP * 1.0, Vector3.UP)
	camera.reset_physics_interpolation() # Placed now, not eased from the last spot.
	camera.make_current()


func release_camera() -> void:
	if camera and is_instance_valid(camera):
		camera.queue_free()
	camera = null
	if t.player:
		t.player.camera_rig.camera.make_current()


## Waits until `avatar` shows its owner's clock `at` (ms), at most 3 s.
## Returns the seconds waited.
func wait_shown(avatar: RemotePlayer, at: float) -> float:
	var waited := 0.0
	while avatar.shown_ms < at and waited < 3.0:
		await t.get_tree().physics_frame
		waited += 1.0 / Engine.physics_ticks_per_second
	return waited


## Sends `label` stamped with our clock ("label@ms").
static func mark(label: String) -> void:
	Net.send_marker("%s@%.1f" % [label, Net.clock_ms()])


## Waits for the next marker (or "" after `timeout` seconds).
func next_marker(timeout := 60.0) -> String:
	var waited := 0.0
	while markers.is_empty() and waited < timeout and Net.online:
		await t.get_tree().process_frame
		waited += t.get_process_delta_time()
	return "" if markers.is_empty() else markers.pop_front()


func wait_for_peers(count: int, timeout: float) -> bool:
	var waited := 0.0
	while Net.roster.size() < count and waited < timeout:
		await t.get_tree().process_frame
		waited += t.get_process_delta_time()
	return Net.roster.size() >= count


## The other player's puppet (first one).
func remote_avatar() -> RemotePlayer:
	for id: int in Net.avatars:
		return Net.avatars[id]
	return null


## Records the drawn (interpolated) position of `target` every rendered
## frame for `seconds`, then logs speed mean / spread and the largest jump.
func probe_smoothness(target: Node3D, seconds: float, label: String) -> void:
	var points: Array[Vector3] = []
	var times: Array[float] = []
	var start := Time.get_ticks_usec()
	while (Time.get_ticks_usec() - start) / 1e6 < seconds:
		await t.get_tree().process_frame
		points.append(target.get_global_transform_interpolated().origin)
		times.append((Time.get_ticks_usec() - start) / 1e6)
	var speeds := PackedFloat32Array()
	var biggest := 0.0
	for i in range(1, points.size()):
		var dt := times[i] - times[i - 1]
		if dt <= 0.0:
			continue
		var step := Vector2(points[i].x - points[i - 1].x, points[i].z - points[i - 1].z).length()
		speeds.append(step / dt)
		biggest = maxf(biggest, step)
	var mean := 0.0
	for s in speeds:
		mean += s
	mean /= maxf(speeds.size(), 1)
	var spread := 0.0
	for s in speeds:
		spread += (s - mean) * (s - mean)
	spread = sqrt(spread / maxf(speeds.size(), 1))
	t.log_line("smooth %s frames=%d speed mean=%.2f m/s sd=%.2f max_step=%.3f m" % [
		label, points.size(), mean, spread, biggest])


## Per physics tick: how evenly the puppet's body steps (the snapshot
## playback itself, before render interpolation).
func probe_ticks(target: Node3D, seconds: float, label: String) -> void:
	var steps := PackedFloat32Array()
	var last := target.global_position
	var ticks := roundi(seconds * Engine.physics_ticks_per_second)
	for i in ticks:
		await t.get_tree().physics_frame
		var now := target.global_position
		steps.append(Vector2(now.x - last.x, now.z - last.z).length())
		last = now
		var driver := target.get_node_or_null(^"Net") as RemotePlayer
		if driver and OS.get_environment("NET_TRACE") != "":
			t.log_line("tick %d step=%.3f extrap=%.0f buf=%d newest=%.0f render=%.0f" % [i, steps[-1],
				driver.buffer.last_extrapolated_ms, driver.buffer.size(), driver.buffer.newest().time_ms,
				driver.buffer.render_time(Net.clock_ms())])
	var mean := 0.0
	for s in steps:
		mean += s
	mean /= maxf(steps.size(), 1)
	var spread := 0.0
	var biggest := 0.0
	for s in steps:
		spread += (s - mean) * (s - mean)
		biggest = maxf(biggest, s)
	spread = sqrt(spread / maxf(steps.size(), 1))
	t.log_line("ticks %s n=%d step mean=%.4f m sd=%.4f max=%.4f (speed %.2f m/s)" % [
		label, steps.size(), mean, spread, biggest, mean * Engine.physics_ticks_per_second])


# --- Matched moments (net_spar_host / net_spar_client) ---------------------------------

## Role prefix of this side's screenshots ("h_" or "c_").
var prefix := ""


## The actor's side of a matched moment: tells the other side, then
## photographs its own live view. The other side shoots the same view (same
## camera transform and fov) once the actor's puppet shows this moment.
func snap(label: String) -> void:
	var camera: Camera3D = t.get_viewport().get_camera_3d()
	var xf := camera.global_transform if camera else Transform3D.IDENTITY
	Net.send_marker("snap|%s|%s|%.2f|%.1f" % [label, var_to_str(xf).replace("|", "/"), camera.fov if camera else 65.0, Net.clock_ms()])
	await t.shot(prefix + label)


## A matched moment from a photo camera at `xf` (both sides), not the
## player's own: the gameplay camera keeps aiming meanwhile.
func snap_from(label: String, xf: Transform3D, fov := 60.0) -> void:
	Net.send_marker("snap|%s|%s|%.2f|%.1f" % [label, var_to_str(xf).replace("|", "/"), fov, Net.clock_ms()])
	var own: Camera3D = t.get_viewport().get_camera_3d()
	var photo := Camera3D.new()
	t.get_tree().current_scene.add_child(photo)
	photo.global_transform = xf
	photo.fov = fov
	photo.make_current()
	await t.shot(prefix + label)
	if own and is_instance_valid(own):
		own.make_current()
	photo.queue_free()


## A camera beside the line from `a` to `b`, framing both.
static func side_xf(a: Vector3, b: Vector3, side := 1.0) -> Transform3D:
	var mid := (a + b) * 0.5
	var along := b - a
	along.y = 0.0
	var across := along.normalized().cross(Vector3.UP) * side
	var eye := mid + across * maxf(4.5, along.length() * 0.95) + Vector3.UP * 2.0
	return Transform3D.IDENTITY.translated(eye).looking_at(mid + Vector3.UP * 1.0, Vector3.UP)


## The observer's side of a matched moment (a "snap|..." marker).
func handle_snap(marker: String) -> void:
	var parts := marker.split("|")
	if parts.size() < 5:
		return
	var avatar: RemotePlayer = remote_avatar()
	if avatar:
		await wait_shown(avatar, float(parts[4]))
	if camera == null or not is_instance_valid(camera):
		camera = Camera3D.new()
		t.get_tree().current_scene.add_child(camera)
	var xf: Variant = str_to_var(parts[2].replace("/", "|"))
	if xf is Transform3D:
		camera.global_transform = xf
	camera.fov = float(parts[3])
	camera.reset_physics_interpolation()
	camera.make_current()
	await t.shot(prefix + parts[1])
	release_camera()


## Waits for a marker starting with `head`, handling matched moments from
## the other side meanwhile. Returns it ("" after `timeout` s).
func wait_for(head: String, timeout := 60.0) -> String:
	var waited := 0.0
	while waited < timeout and Net.online:
		while not markers.is_empty():
			var m: String = markers.pop_front()
			if m.begins_with("snap|"):
				await handle_snap(m)
			elif m.begins_with(head):
				return m
			else:
				t.log_line("(skipped marker %s while waiting for %s)" % [m, head])
		await t.get_tree().process_frame
		waited += t.get_process_delta_time()
	return ""


## Turns the player's camera so its centre ray meets `point` (a few passes:
## the camera sits off the pivot).
func aim_camera_at(player: Player, point: Vector3) -> void:
	for i in 4:
		await t.get_tree().physics_frame
		await t.get_tree().physics_frame
		var cam := player.camera_rig.camera
		var d := (point - cam.global_position).normalized()
		player.camera_rig.set_view(atan2(-d.x, -d.z), asin(clampf(d.y, -1.0, 1.0)))
		player.camera_rig.snap_to_target()


## Presses and releases an action for one tick pair.
func tap(action: String) -> void:
	Input.action_press(action)
	await t.get_tree().physics_frame
	await t.get_tree().physics_frame
	Input.action_release(action)


## Where the pyramid's third-layer crates start (chest high: a jab reaches).
const PYRAMID_CRATES := [Vector3(-15.38, 1.5, -10), Vector3(-14.76, 1.5, -10)]


## The shared world's prop nearest `point`.
static func prop_near(point: Vector3) -> RigidBody3D:
	var best: RigidBody3D = null
	for rigid in Net.world.props:
		if is_instance_valid(rigid) and (best == null or rigid.global_position.distance_to(point) < best.global_position.distance_to(point)):
			best = rigid
	return best


## The n-th medium crate (1 m, 40 kg) of the shared world: chest-high
## enough for a jab, light enough to slide.
static func medium_crate(n: int) -> RigidBody3D:
	var found := 0
	for rigid in Net.world.props:
		if is_instance_valid(rigid) and is_equal_approx(rigid.mass, 40.0):
			if found == n:
				return rigid
			found += 1
	return null


## A composed design for the multiplayer tests.
static func test_design(which: String) -> HatsuDesign:
	var P := HatsuParts
	match which:
		"host":
			return HatsuDesign.composed("Net Trial", [
				P.make_move("Bolt", &"shot", [&"impact"]),
				P.make_move("Ray", &"beam", [&"knockback"]),
				P.make_move("Chain", &"tether", [&"bind", &"drain"]),
			])
		"client":
			return HatsuDesign.composed("Net Mire", [
				P.make_move("Mire", &"field", [&"slow", &"drain"]),
				P.make_move("Brand", &"shot", [&"mark", &"seal"]),
			])
	return null
