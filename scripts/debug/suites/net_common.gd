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
