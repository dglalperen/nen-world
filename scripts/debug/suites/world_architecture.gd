extends RefCounted
## The training compound's architecture: every area up close and wide, the
## dojo from inside (the player's own camera under the roof) and outside, the
## long wall, the gateway, frame rate at a few typical views, and a check
## that nothing solid that was added stands inside a gameplay footprint.
##   godot --path . -- --autotest=<dir> --suite=world_architecture
## Optional: --only=<substring> to take only the matching shots.

var t
var player: Player
var rig: CameraRig
var cam: Camera3D
var only := ""


func run(t_) -> void:
	t = t_
	player = t.player
	rig = player.camera_rig
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.get_slice("=", 1)
	var scene := player.get_tree().current_scene
	var hud := scene.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = false
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 900.0
	scene.add_child(cam)
	_check_solids()
	await t.wait(1.0)
	await _fps("spawn_north", Vector3(0, 0, 2), 0.0, -12.0, 4.2)

	# Wide views with a free camera.
	await _view("w01_overview_north", Vector3(6, 26, 30), Vector3(2, 0, -6), Vector3(0, 0, 4))
	await _view("w02_overview_dojo", Vector3(-8, 14, -4), Vector3(13, 2, 10), Vector3(2, 0, 2))
	await _view("w03_spawn_eye", Vector3(0, 1.7, 3.5), Vector3(0, 1.2, -10), Vector3(0, 0, 1.5))
	await _view("w04_south_from_spawn", Vector3(0, 1.7, -1), Vector3(0, 2.5, 22), Vector3(0, 0, 1))

	# Stairs and terrace.
	await _view("a01_stairs", Vector3(-3.5, 1.7, -4.5), Vector3(1.5, 0.8, -11), Vector3(-1.5, 0, -5))
	await _view("a02_stairs_close", Vector3(0.6, 1.2, -6.2), Vector3(0.6, 0.7, -9.5), Vector3(-2.5, 0, -6))
	await _view("a03_terrace_top", Vector3(-1.8, 3.6, -11.0), Vector3(3, 1.8, -14.5), Vector3(-6, 0, -6))
	# Ramps.
	await _view("a04_ramps", Vector3(6.5, 2.2, 0.5), Vector3(14, 2.0, -9), Vector3(5, 0, 1))
	await _view("a05_ramps_side", Vector3(23.5, 2.5, -5), Vector3(14, 2.0, -9), Vector3(5, 0, 1))
	await _view("a06_ramp_trestle", Vector3(7.0, 1.0, -9.5), Vector3(12, 1.6, -8), Vector3(5, 0, 1))
	await _view("a07_rock_slab", Vector3(21.5, 1.8, -1.5), Vector3(19.5, 2.5, -6.5), Vector3(5, 0, 1))
	# Jump posts and the props yard.
	await _view("a08_posts", Vector3(-2.5, 2.2, -2.0), Vector3(-7, 1.0, -9), Vector3(-1, 0, 1))
	await _view("a09_props", Vector3(-9.5, 2.6, 0.5), Vector3(-15, 0.6, -6), Vector3(-1, 0, 1))
	await _view("a10_crates_close", Vector3(-12.2, 1.3, -1.0), Vector3(-15, 0.3, -3.6), Vector3(-1, 0, 1))
	await _view("a11_heavy_balls", Vector3(-13.5, 1.5, -8.0), Vector3(-11.5, 0.6, -6.5), Vector3(-1, 0, 1))
	await _view("a12_balls", Vector3(-16.5, 1.4, 1.5), Vector3(-19, 0.5, -2), Vector3(-1, 0, 1))
	# Ledge walls.
	await _view("a13_ledges", Vector3(-1, 2.2, -15.5), Vector3(0, 1.6, -23), Vector3(-1, 0, 1))
	await _view("a14_ledges_north", Vector3(3, 2.5, -29.5), Vector3(0, 1.6, -23), Vector3(-1, 0, 1))
	# Landmark tower.
	await _view("a15_pillar", Vector3(-38, 2.0, 4.5), Vector3(-45, 4.5, 0), Vector3(-1, 0, 1))
	await _view("a16_pillar_top", Vector3(-41.5, 7.2, 2.5), Vector3(-45, 6.8, 0), Vector3(-1, 0, 1))
	# The long wall and the gateway behind it.
	await _view("a17_wall_north", Vector3(-1, 1.8, 13), Vector3(0, 2.0, 22), Vector3(-1, 0, 1))
	await _view("a18_wall_cap", Vector3(-5.5, 3.3, 19.6), Vector3(-2, 3.9, 21.8), Vector3(-1, 0, 1))
	await _view("a19_wall_south", Vector3(5, 2.2, 31), Vector3(0, 2.6, 22), Vector3(-1, 0, 1))
	await _view("a20_gate", Vector3(1.5, 1.8, 36), Vector3(0, 2.6, 28), Vector3(-1, 0, 1))
	await _view("a21_gate_north", Vector3(-1.5, 1.9, 23.6), Vector3(0, 2.8, 28.5), Vector3(-1, 0, 1))
	# Dojo outside and dressing.
	await _view("d01_dojo_approach", Vector3(1.5, 1.7, -0.5), Vector3(12, 3, 9), Vector3(0, 0, -1))
	await _view("d02_dojo_wide", Vector3(26, 4, 25), Vector3(13, 4, 10), Vector3(-1, 0, 1))
	await _view("d03_dojo_west", Vector3(-1, 3, 10), Vector3(13, 5, 10), Vector3(-1, 0, 1))
	await _view("d04_basin", Vector3(3.2, 1.4, 8.5), Vector3(5, 0.5, 7), Vector3(-1, 0, 1))
	await _view("d05_racks", Vector3(17.5, 1.6, 6.5), Vector3(20.5, 0.9, 10), Vector3(-1, 0, 1))
	await _view("d06_makiwara", Vector3(11, 1.5, 21), Vector3(11, 0.9, 18.4), Vector3(-1, 0, 1))
	await _view("d07_divination", Vector3(-1.2, 1.9, 6.5), Vector3(-3.5, 0.3, 4), Vector3(1, 0, -1))
	await _view("d08_lanterns", Vector3(2.0, 1.2, 1.0), Vector3(4.5, 1.2, 2.7), Vector3(-1, 0, 1))
	await _view("d09_banners", Vector3(1.5, 1.8, 10), Vector3(5.5, 2.6, 10), Vector3(-1, 0, 1))

	# The dojo from inside, the player's own camera behind them under the roof.
	cam.current = false
	rig.camera.make_current()
	await _player_view("d10_inside_north", Vector3(12, 0, 13.5), 0.0, -12.0, 4.2)
	await _player_view("d11_inside_west", Vector3(15.5, 0, 9.5), deg_to_rad(90), -8.0, 4.2)
	await _player_view("d12_inside_up", Vector3(13, 0, 12), deg_to_rad(200), 20.0, 3.5)
	await _player_view("d13_under_eave", Vector3(13, 0, 15.6), PI, -10.0, 4.2)
	await _fps("dojo_inside", Vector3(12, 0, 13.5), 0.0, -12.0, 4.2)
	await _fps("overview_from_ramp", Vector3(19.5, 5.73, -13.5), deg_to_rad(200), -15.0, 6.0)
	await _fps("south_wall", Vector3(0, 0, 14), PI, -8.0, 4.2)
	if hud:
		hud.visible = true
	cam.queue_free()


func _wanted(label: String) -> bool:
	return only == "" or label.contains(only)


## A still from the free camera; the player stands at `player_at` for scale.
func _view(label: String, eye: Vector3, target: Vector3, player_at: Vector3) -> void:
	if not _wanted(label):
		return
	player.teleport(player_at, 0.0)
	cam.make_current()
	cam.global_position = eye
	cam.look_at(target, Vector3.UP)
	await t.wait(0.35)
	await t.shot(label)


func _player_view(label: String, at: Vector3, yaw: float, pitch_deg: float, dist: float) -> void:
	if not _wanted(label):
		return
	player.teleport(at, yaw + PI)
	rig.set_view(yaw, deg_to_rad(pitch_deg))
	rig.distance = dist
	await t.wait(0.8)
	await t.shot(label)
	t.log_line("%s camera=%s" % [label, rig.camera.global_position])


func _fps(label: String, at: Vector3, yaw: float, pitch_deg: float, dist: float) -> void:
	# Uncapped while measuring, so differences show.
	var vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _measure(label, at, yaw, pitch_deg, dist)
	DisplayServer.window_set_vsync_mode(vsync)


func _measure(label: String, at: Vector3, yaw: float, pitch_deg: float, dist: float) -> void:
	rig.camera.make_current()
	player.teleport(at, yaw + PI)
	rig.set_view(yaw, deg_to_rad(pitch_deg))
	rig.distance = dist
	await t.wait(2.2)
	var samples := PackedFloat32Array()
	for i in 3:
		await t.wait(1.0)
		samples.append(Engine.get_frames_per_second())
	var with := _report(label + " (with architecture)", samples)
	# The same view with the architecture's visuals hidden: its share.
	_set_architecture_visible(false)
	await t.wait(1.5)
	samples = PackedFloat32Array()
	for i in 3:
		await t.wait(1.0)
		samples.append(Engine.get_frames_per_second())
	var without := _report(label + " (architecture hidden)", samples)
	_set_architecture_visible(true)
	t.log_line("fps %s: architecture costs %.1f fps (%.2f ms/frame)" % [label, without - with, 1000.0 / with - 1000.0 / without])
	await t.wait(0.5)


func _report(label: String, samples: PackedFloat32Array) -> float:
	var total := 0.0
	for s in samples:
		total += s
	t.log_line("fps %s: %.0f (samples %s) draw_calls=%d objects=%d prims=%d" % [label, total / samples.size(), samples,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	return total / samples.size()


## Hides or shows everything the architecture draws (not the collision).
func _set_architecture_visible(on: bool) -> void:
	var level := player.get_tree().current_scene.get_node_or_null("Level")
	if level == null:
		return
	for child in level.get_children():
		if child is TrainingDummy:
			continue
		if child.name == &"Dojo" or child.name == &"Dressing":
			(child as Node3D).visible = on
			continue
		for part in child.get_children():
			if part is VisualInstance3D:
				(part as VisualInstance3D).visible = on


## New solid bodies must stand clear of every footprint (0.5 m margin).
func _check_solids() -> void:
	var bad := 0
	var count := 0
	for node in player.get_tree().get_nodes_in_group(&"arch_solid"):
		var body := node as CollisionObject3D
		count += 1
		for child in body.get_children():
			var col := child as CollisionShape3D
			if col == null:
				continue
			var centre := col.global_position
			var extent := Vector3.ZERO
			if col.shape is BoxShape3D:
				extent = (col.shape as BoxShape3D).size * 0.5
			elif col.shape is CylinderShape3D:
				var r := (col.shape as CylinderShape3D).radius
				extent = Vector3(r, 0, r)
			# Corners and centre of the footprint on the ground (axis-aligned enough).
			var xf := col.global_basis
			for corner in [Vector3.ZERO, Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
				var p: Vector3 = centre + xf * (extent * corner)
				if WorldLayout.blocked(p.x, p.z, 0.5):
					bad += 1
					t.log_line("SOLID IN FOOTPRINT: %s at %s" % [body.get_path(), p])
	t.log_line("arch solids: %d bodies, %d footprint violations" % [count, bad])
