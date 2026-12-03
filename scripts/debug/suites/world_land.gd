extends RefCounted
## The land, sky and light: views of the valley, the mountains, the ground
## near the feet, the paths and the valley edge; the sky at several yaws;
## the white aura against those backgrounds; terrain collision on the
## foothills and the boundary ring; and the frame rate.
## Yaw 0 looks north (-Z); the sun is low in the west-south-west (yaw ~120).

var t


func run(test) -> void:
	t = test
	var rig = t.player.camera_rig
	var sun_yaw := deg_to_rad(120.0)
	var ground: Node = t.get_tree().current_scene.get_node("Ground")
	t.log_line("land built in %d ms (%s)" % [ground.build_msec, ground.build_report])

	# Wide valley from the spawn, then up at the mountains, around the compass.
	await _view(Vector3(0, 0, 4), 0.0, -8.0, 6.0, "l01_valley_north")
	await _fps("valley_north")
	await _cost_breakdown()
	await _view(Vector3(0, 0, 4), 0.0, 16.0, 5.0, "l02_up_north")
	await _view(Vector3(0, 0, 4), deg_to_rad(-90.0), 4.0, 5.0, "l03_east")
	await _view(Vector3(0, 0, 4), PI, 4.0, 5.0, "l04_south")
	await _view(Vector3(0, 0, 4), sun_yaw, 6.0, 5.0, "l05_into_sun")
	await _view(Vector3(0, 0, 4), sun_yaw + PI, 6.0, 5.0, "l06_sun_behind")
	await _view(Vector3(0, 0, 4), deg_to_rad(60.0), 32.0, 4.0, "l07_sky_high")
	await _fps("sky_high")

	# Ground: near the feet, the paths around the spawn, the valley edge.
	await _view(Vector3(2.5, 0, 1.5), deg_to_rad(30.0), -62.0, 2.4, "l08_feet")
	await _view(Vector3(0, 0, 5), deg_to_rad(10.0), -48.0, 9.0, "l09_paths")
	await _view(Vector3(-20, 0, 30), deg_to_rad(200.0), -10.0, 6.0, "l10_valley_edge_sw")
	await _view(Vector3(10, 0, -40), deg_to_rad(-20.0), -6.0, 6.0, "l11_valley_edge_north")

	# Foothills: the player lands on the terrain collider.
	var foot := Vector3(-30, 0, -70)
	foot.y = WorldLayout.height_at(foot.x, foot.z)
	t.player.teleport(foot + Vector3.UP * 1.0, 0.0)
	await t.wait(1.2)
	var p: Vector3 = t.player.global_position
	t.log_line("foothill landing: y=%.2f ground=%.2f on_floor=%s" % [p.y, WorldLayout.height_at(p.x, p.z), t.player.is_on_floor()])
	await _fps("foothill")
	# The bare land (vegetation hidden): the foothills and valley edge from
	# above, and the mountains from the slope in the pass to the west-south-west.
	var vegetation := t.get_tree().current_scene.get_node_or_null("Vegetation") as Node3D
	if vegetation:
		vegetation.visible = false
	rig.set_view(deg_to_rad(160.0), deg_to_rad(-38.0))
	rig.distance = 9.0
	await t.wait(0.8)
	await t.shot("l12_bare_foothills_from_above")
	var slope := Vector3(-72, 0, 40)
	slope.y = WorldLayout.height_at(slope.x, slope.z) + 0.5
	t.player.teleport(slope, 0.0)
	rig.set_view(deg_to_rad(-60.0), deg_to_rad(8.0))
	rig.distance = 4.0
	await t.wait(1.0)
	await t.shot("l13_bare_pass_to_valley")
	rig.set_view(deg_to_rad(120.0), deg_to_rad(10.0))
	await t.wait(0.6)
	await t.shot("l13b_bare_pass_into_sun")
	rig.set_view(deg_to_rad(-150.0), deg_to_rad(4.0))
	await t.wait(0.6)
	await t.shot("l13c_bare_pass_east")
	if vegetation:
		vegetation.visible = true

	# The boundary: run outward from the foothills; the ring must stop us.
	var start := Vector3(0, 0, -92)
	start.y = WorldLayout.height_at(start.x, start.z) + 0.3
	t.player.teleport(start, PI)
	rig.set_view(0.0, deg_to_rad(-10.0))
	await t.wait(0.4)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await t.wait(5.0)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	p = t.player.global_position
	t.log_line("boundary: r=%.1f y=%.1f ground=%.1f" % [Vector2(p.x, p.z).length(), p.y, WorldLayout.height_at(p.x, p.z)])
	await t.shot("l14_boundary")

	# The white aura (Ren) against the mountains, the sky and the ground.
	t.player.teleport(Vector3(0, 0, 6), PI)
	t.player.nen.aura.reserve = t.player.nen.aura.stats.reserve_max
	await t.wait(0.6)
	Input.action_press("ren")
	await t.wait(1.0)
	rig.set_view(0.0, deg_to_rad(-6.0))
	rig.distance = 3.4
	await t.wait(0.5)
	await t.shot("l15_aura_mountains")
	rig.set_view(sun_yaw, deg_to_rad(4.0))
	await t.wait(0.5)
	await t.shot("l16_aura_into_sun")
	rig.set_view(deg_to_rad(-90.0), deg_to_rad(18.0))
	await t.wait(0.5)
	await t.shot("l17_aura_sky")
	rig.set_view(deg_to_rad(200.0), deg_to_rad(-35.0))
	await t.wait(0.5)
	await t.shot("l18_aura_ground")
	Input.action_release("ren")
	await t.wait(0.5)


func _view(at: Vector3, yaw: float, pitch_deg: float, distance: float, label: String) -> void:
	t.player.teleport(at, yaw + PI)
	var rig = t.player.camera_rig
	rig.set_view(yaw, deg_to_rad(pitch_deg))
	rig.distance = distance
	await t.wait(0.9)
	await t.shot(label)


## 0: as built; 1: chunks cast no shadows; 2: plain material; 3: no wear.
func _terrain_experiment(chunks: Node, ground: Node, plain: Material, which: int) -> void:
	for c: GeometryInstance3D in chunks.get_children():
		if not c.has_meta("cast"):
			c.set_meta("cast", c.cast_shadow)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if which == 1 else c.get_meta("cast")
		c.material_override = plain if which == 2 else ground.material
	ground.material.set_shader_parameter("path_count", 0 if which == 3 else WorldLayout.PATH_ENDS.size())
	ground.material.set_shader_parameter("footprint_count", 0 if which == 3 else WorldLayout.FOOTPRINTS.size())


## Uncapped frame time with parts of the scene switched off in turn, to see
## what the land, sky and light cost.
func _cost_breakdown() -> void:
	var scene: Node = t.get_tree().current_scene
	var env: Environment = (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sun := scene.get_node("Sun") as DirectionalLight3D
	var chunks := scene.get_node("Ground/Chunks") as Node3D
	var vegetation := scene.get_node_or_null("Vegetation") as Node3D
	var ground := scene.get_node("Ground")
	var plain := StandardMaterial3D.new()
	plain.albedo_color = Color(0.3, 0.35, 0.2)
	var steps := [
		["all", func(): pass],
		["no_vegetation", func(): if vegetation: vegetation.visible = false],
		["no_vegetation_no_terrain", func(): chunks.visible = false],
		["no_vegetation", func(): chunks.visible = true],
		["all", func(): if vegetation: vegetation.visible = true],
		["no_shadows", func(): sun.shadow_enabled = false],
		["no_ssao", func(): sun.shadow_enabled = true; env.ssao_enabled = false],
		["no_glow", func(): env.ssao_enabled = true; env.glow_enabled = false],
		["no_fog", func(): env.glow_enabled = true; env.fog_enabled = false],
		["all", func(): env.fog_enabled = true],
		["terrain_no_shadow_cast", func(): _terrain_experiment(chunks, ground, plain, 1)],
		["terrain_plain_material", func(): _terrain_experiment(chunks, ground, plain, 2)],
		["terrain_no_wear", func(): _terrain_experiment(chunks, ground, plain, 3)],
		["all", func(): _terrain_experiment(chunks, ground, plain, 0)],
	]
	for step: Array in steps:
		(step[1] as Callable).call()
		var ms := await _frame_ms()
		t.log_line("cost %s: %.2f ms (%.0f fps)" % [step[0], ms, 1000.0 / ms])
	if vegetation:
		vegetation.visible = true
	chunks.visible = true
	sun.shadow_enabled = true
	env.ssao_enabled = Settings.ssao
	env.glow_enabled = Settings.glow
	env.fog_enabled = true


## Frame time with vsync off, in milliseconds: the 25th percentile over
## 90 frames, which shrugs off stalls from other programs on the machine.
func _frame_ms() -> float:
	var mode := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await t.wait(0.4)
	var samples: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in 90:
		await t.get_tree().process_frame
		var now := Time.get_ticks_usec()
		samples.append((now - last) / 1000.0)
		last = now
	DisplayServer.window_set_vsync_mode(mode)
	samples.sort()
	return samples[samples.size() / 4]


## Frame rate (as capped by vsync) and uncapped frame time where we stand.
func _fps(label: String) -> void:
	await t.wait(1.0)
	var fps := Engine.get_frames_per_second()
	var ms := await _frame_ms()
	t.log_line("fps %s: %.0f (vsync %d); uncapped %.2f ms = %.0f fps" % [label, fps, DisplayServer.window_get_vsync_mode(), ms, 1000.0 / ms])
