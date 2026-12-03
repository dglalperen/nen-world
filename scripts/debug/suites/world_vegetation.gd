extends RefCounted
## Visual and performance check of the valley's vegetation: grass at the
## feet, bending around the player, the Ren burst wave, the forest edge, the
## valley and the tree line. Run with
##   godot --path . -- --autotest=<dir> --suite=world_vegetation
## (add --no-vegetation after the `--` to measure the bare valley).


func run(t) -> void:
	var rig = t.player.camera_rig
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var veg = t.get_tree().current_scene.get_node("Vegetation")
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--veg-shots="):
			only = arg.get_slice("=", 1)

	if only == "" or "grass" in only:
		t.player.teleport(Vector3(12, 0, 28), PI)
		rig.set_view(deg_to_rad(160), deg_to_rad(-12))
		rig.distance = 3.0
		await t.wait(1.5)
		await t.shot("v01_feet")
		await _fps(t, "feet", true)
		rig.set_view(deg_to_rad(180), deg_to_rad(-4))
		rig.distance = 4.5
		await t.wait(0.6)
		await t.shot("v02_across")
		await _fps(t, "across")

	if only == "" or "ren" in only:
		# Grass bending around the feet, from low and close.
		t.player.teleport(Vector3(-15, 0, 27), PI * 0.5)
		rig.set_view(deg_to_rad(200), deg_to_rad(-22))
		rig.distance = 2.0
		await t.wait(1.0)
		await t.shot("v10_bend_feet")
		# Walk through the grass.
		Input.action_press("move_forward")
		await t.wait(0.8)
		await t.shot("v11_walking")
		Input.action_release("move_forward")
		await t.wait(0.6)
		# The Ren burst: a pressure wave flattens the grass outward.
		t.player.teleport(Vector3(-15, 0, 27), PI)
		rig.set_view(deg_to_rad(180), deg_to_rad(-32))
		rig.distance = 6.5
		await t.wait(1.2)
		await t.shot("v12_ren_before")
		Input.action_press("ren")
		var start := Time.get_ticks_msec()
		for stamp: float in [0.08, 0.2, 0.35, 0.6, 1.0, 1.6, 2.6]:
			while Time.get_ticks_msec() - start < stamp * 1000.0:
				await t.get_tree().process_frame
			await t.shot("v13_ren_burst_%03d" % int(stamp * 100))
		await t.wait(0.8)
		t.log_line("steady ren intensity=%.2f" % t.player.nen.aura.intensity)
		await t.shot("v14_ren_steady")
		Input.action_release("ren")
		await t.wait(1.5)

	if only == "" or "forest" in only:
		# The forest edge, from the valley floor looking out.
		t.player.teleport(Vector3(-4, 0, -42), 0.0)
		rig.set_view(deg_to_rad(0), deg_to_rad(-2))
		rig.distance = 4.5
		await t.wait(1.0)
		await t.shot("v03_forest_edge")
		await _fps(t, "forest edge")
		# Inside a dense patch of forest.
		var spot := _dense_spot(veg.forest, veg.get_world_3d().direct_space_state)
		# The player stands just behind the camera, out of its view.
		var dir := _open_direction(veg.forest, spot, veg.get_world_3d().direct_space_state)
		var back := spot - dir * 2.5
		t.player.teleport(Vector3(back.x, WorldLayout.height_at(back.x, back.z) + 0.2, back.z), 0.0)
		await t.wait(1.0)
		# A free camera at eye height, looking down the most open aisle.
		var eye := Camera3D.new()
		eye.fov = 70.0
		eye.far = 1500.0
		t.get_tree().current_scene.add_child(eye)
		eye.make_current()
		var target := spot + dir * 20.0
		target.y = WorldLayout.height_at(target.x, target.z) + 3.0
		await _view(t, eye, spot + Vector3.UP * 1.7, target, "v04_in_forest")
		await _fps(t, "in forest", true)
		eye.queue_free()
		t.log_line("trees=%d colliders=%d in-forest spot=%s" % [veg.forest.tree_count, veg.forest.collider_count, spot])

	if only == "" or "wide" in only:
		t.player.teleport(Vector3(0, 0, 6), PI)
		var cam := Camera3D.new()
		cam.fov = 70.0
		cam.far = 1500.0
		t.get_tree().current_scene.add_child(cam)
		cam.make_current()
		await _view(t, cam, Vector3(10, 22, 48), Vector3(0, 8, -60), "v05_valley_wide")
		await _fps(t, "valley wide", true)
		await _view(t, cam, Vector3(-30, 30, 20), Vector3(-160, 40, -150), "v06_tree_line")
		await _view(t, cam, Vector3(40, 8, -10), Vector3(140, 20, -40), "v07_foothills")
		await _view(t, cam, Vector3(0, 70, 120), Vector3(0, 0, 0), "v08_overview")
		# Close looks at a lone tree and a boulder at the valley edge.
		var tree := _edge_tree(veg.forest, ["fir_a", "fir_b"])
		var away := Vector3(tree.x, 0, tree.z).normalized() * -13.0
		await _view(t, cam, tree + away + Vector3(0, 2.5, 0), tree + Vector3(0, 6, 0), "v09_tree_close")
		var pine := _edge_tree(veg.forest, ["pine_a", "pine_b"])
		away = Vector3(pine.x, 0, pine.z).normalized() * -13.0
		await _view(t, cam, pine + away + Vector3(0, 2.5, 0), pine + Vector3(0, 6, 0), "v09b_pine_close")
		var leafy := _edge_tree(veg.forest, ["alder", "aspen"])
		away = Vector3(leafy.x, 0, leafy.z).normalized() * -12.0
		await _view(t, cam, leafy + away + Vector3(0, 2.5, 0), leafy + Vector3(0, 5, 0), "v09d_broadleaf")
		var bush := _edge_tree(veg.forest, ["bush"])
		away = Vector3(bush.x, 0, bush.z).normalized() * -5.0
		await _view(t, cam, bush + away + Vector3(0, 1.8, 0), bush + Vector3(0, 0.7, 0), "v09e_bush")
		var rock: Vector3 = veg.rocks.hero_positions[0]
		away = Vector3(rock.x, 0, rock.z).normalized() * -7.0
		await _view(t, cam, rock + away + Vector3(0, 2.2, 0), rock + Vector3(0, 0.6, 0), "v09c_boulder")
		cam.queue_free()
		rig.camera.make_current()


func _view(t, cam: Camera3D, from: Vector3, at: Vector3, label: String) -> void:
	cam.global_position = from
	cam.look_at(at)
	await t.wait(0.8)
	await t.shot(label)


## The horizontal direction from `spot` with the most trees ahead and
## none right in front of the camera.
func _open_direction(forest, spot: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	var best := Vector3.FORWARD
	var best_score := -1
	for k in 32:
		var a := TAU * k / 32.0
		var dir := Vector3(cos(a), 0, sin(a))
		var score := 0
		# Nothing solid close ahead, and the ground must not rise into the view.
		var eye := spot + Vector3.UP * 1.7
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + dir * 15.0 + Vector3.UP * 1.5)):
			continue
		for step in range(2, 22, 2):
			var p := spot + dir * step
			if WorldLayout.height_at(p.x, p.z) > spot.y + 1.0 + step * 0.12:
				score = -1000
		for entry: Array in forest.trees:
			var to: Vector3 = entry[1].origin - spot
			to.y = 0.0
			var d := to.length()
			if d < 0.1 or d > 40.0:
				continue
			var c := to.dot(dir) / d
			if score < 0 or (d < 6.0 and c > 0.6):
				score = -1000
				break
			if c > 0.85 and d > 6.0:
				score += 1
		if score > best_score:
			best_score = score
			best = dir
	return best


## The nearest tree of one of `kinds` to the valley's centre (past 36 m).
func _edge_tree(forest, kinds: Array) -> Vector3:
	var best := Vector3(0, 0, -40)
	var best_r := INF
	for entry: Array in forest.trees:
		var o: Vector3 = entry[1].origin
		var r := Vector2(o.x, o.z).length()
		if entry[0] in kinds and r > 36.0 and r < best_r:
			best_r = r
			best = o
	return best


## A point with many trees around it, inside the walkable radius.
func _dense_spot(forest, space: PhysicsDirectSpaceState3D) -> Vector3:
	# A small gap among many trees, 70-120 m out on gentle ground.
	var best := Vector3(0, 0, -70)
	var best_count := -1
	var near := []
	for entry: Array in forest.trees:
		var o: Vector3 = entry[1].origin
		var r := Vector2(o.x, o.z).length()
		if r > 55.0 and r < 135.0:
			near.append(Vector2(o.x, o.z))
	for k in 900:
		var a := TAU * k / 900.0 * 7.0
		var p := Vector2(cos(a), sin(a)) * lerpf(70.0, 120.0, fmod(k * 0.618, 1.0))
		if WorldLayout.normal_at(p.x, p.y, 2.0).y < 0.85:
			continue
		# Nothing solid (rock, cliff) standing on the spot.
		var h := WorldLayout.height_at(p.x, p.y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 30.0, p.y), Vector3(p.x, h - 1.0, p.y)))
		if hit and hit.position.y > h + 0.5:
			continue
		var count := 0
		var nearest := INF
		for q: Vector2 in near:
			var d := q.distance_to(p)
			nearest = minf(nearest, d)
			if d < 16.0:
				count += 1
		if nearest > 4.0 and count > best_count:
			best_count = count
			best = Vector3(p.x, 0, p.y)
	best.y = WorldLayout.height_at(best.x, best.z)
	return best


## Logs the frame rate with the vegetation shown and hidden, alternating
## (other processes on the machine make single measurements noisy): the
## median frame time of each, and the difference. With `parts`, also the
## cost of each child of the Vegetation node.
func _fps(t, label: String, parts := false) -> void:
	var veg: Node3D = t.get_tree().current_scene.get_node_or_null("Vegetation")
	if veg == null:
		return
	var result := await _ab(t, [veg])
	t.log_line("fps %s = %.1f (%.2f ms), bare %.1f (%.2f ms): vegetation costs %.2f ms, %d primitives" % [label, 1000.0 / result[0], result[0], 1000.0 / result[1], result[1], result[0] - result[1], result[2]])
	if parts:
		for child in veg.get_children():
			if child is Node3D:
				var r := await _ab(t, [child])
				t.log_line("   %s: %.2f ms, %d primitives" % [child.name, r[0] - r[1], r[2]])
		# The forest by level of detail, and its shadow casters.
		var groups := {"tree shadows": [], "trees near": [], "trees mid": [], "trees far": []}
		for node in veg.forest.get_children():
			if node is MultiMeshInstance3D:
				if node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
					groups["tree shadows"].append(node)
				elif node.visibility_range_begin == 0.0:
					groups["trees near"].append(node)
				elif node.visibility_range_end > 0.0:
					groups["trees mid"].append(node)
				else:
					groups["trees far"].append(node)
		for group: String in groups:
			var r := await _ab(t, groups[group])
			t.log_line("   %s: %.2f ms, %d primitives" % [group, r[0] - r[1], r[2]])


## [median ms shown, median ms hidden, primitives drawn by the nodes].
func _ab(t, nodes: Array) -> Array:
	var shown := []
	var hidden := []
	var prims := [0, 0]
	for round_ in 4:
		for visible in [true, false]:
			for node: Node3D in nodes:
				node.visible = visible
			for i in 4:
				await t.get_tree().process_frame
			var times: Array = shown if visible else hidden
			for i in 20:
				var start := Time.get_ticks_usec()
				await t.get_tree().process_frame
				times.append((Time.get_ticks_usec() - start) / 1000.0)
			prims[0 if visible else 1] = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	for node: Node3D in nodes:
		node.visible = true
	shown.sort()
	hidden.sort()
	return [shown[shown.size() / 2], hidden[hidden.size() / 2], prims[0] - prims[1]]
