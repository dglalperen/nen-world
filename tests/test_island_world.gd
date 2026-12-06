extends SceneTree
## Headless tests for Fudajima's world (scripts/island/world/): the land's
## height and walkability (the pier and every place stand on dry, walkable
## ground, the sea does not), the slip-site and beast-zone markers (counts
## per source, valid "source"/"place"/"radius" metas), and the island scene
## registering every IslandLayout place with Island and the player arriving.
## Run headless:
##   godot --headless --path . -s tests/test_island_world.gd
## Exits with code 1 if any check fails. Never touches the player's islands:
## Settings.autotest is on and the session stays on its default folder, which
## autotest mode never writes to.

var _failures := 0
var _checks := 0


func _initialize() -> void:
	root.get_node("Settings").autotest = true # never touch the player's files
	IslandLayout.ensure()
	_test_land()
	await _test_sites()
	await _test_scene()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)


# --- The land --------------------------------------------------------------------------------

func _test_land() -> void:
	var a := IslandLayout.ARRIVAL
	_check(IslandLayout.is_walkable(a.x, a.z), "the arrival point on the pier is walkable")
	_check(absf(IslandLayout.height_at(a.x, a.z) - IslandLayout.PIER_Y) < 0.05, "the arrival point stands on the pier deck")
	var deck := IslandLayout.PIER_RECT
	for t: float in [0.1, 0.5, 0.9]:
		var z := deck.position.y + deck.size.y * t
		_check(IslandLayout.is_walkable(0.0, z), "the pier deck is walkable at z %.1f" % z)
	for id: StringName in IslandLayout.PLACES:
		var p := IslandLayout.place_point(id)
		_check(IslandLayout.height_at(p.x, p.z) > 0.0, "place %s is above the sea" % id)
		_check(IslandLayout.is_walkable(p.x, p.z), "place %s is walkable" % id)
		_check(absf(p.y - IslandLayout.height_at(p.x, p.z)) < 0.05, "place %s's point sits on the ground" % id)
	for s: Vector2 in [Vector2(0, 200), Vector2(180, 0), Vector2(-180, 0), Vector2(0, -185), Vector2(130, 130)]:
		_check(not IslandLayout.is_walkable(s.x, s.y), "the sea at (%.0f, %.0f) is not walkable" % [s.x, s.y])
		_check(IslandLayout.height_at(s.x, s.y) < 0.0, "the sea at (%.0f, %.0f) is below the waterline" % [s.x, s.y])
	_check(not IslandLayout.is_walkable(-10.0, 160.0), "the water beside the pier is not walkable")
	# Inside a solid house is not walkable; the open watchtower is.
	var house: Rect2 = IslandLayout.BUILDINGS["house_w1"]
	var hc := house.get_center()
	_check(not IslandLayout.is_walkable(hc.x, hc.y), "inside a house is not walkable")
	var tower: Rect2 = IslandLayout.BUILDINGS["watchtower"]
	var tc := tower.get_center()
	_check(IslandLayout.is_walkable(tc.x, tc.y), "inside the open watchtower is walkable")
	# The town sits on its terrace, the forest is dense, the marsh is wet.
	_check(absf(IslandLayout.height_at(0.0, 110.0) - IslandLayout.TOWN_Y) < 0.3, "the square is on the town terrace")
	_check(IslandLayout.forest_amount(-30.0, -80.0) > 0.6, "the north is forest")
	_check(IslandLayout.marsh_amount(IslandLayout.MARSH_CENTRE.x, IslandLayout.MARSH_CENTRE.y) > 0.6, "the marsh is in the west")
	_check(IslandLayout.cliff_amount(150.0, -20.0) > 0.3, "the east coast is cliffs")
	# random_walkable finds dry ground near any place.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var bad := 0
	for id: StringName in IslandLayout.PLACES:
		var r := IslandLayout.random_walkable(rng, IslandLayout.place_point(id), IslandLayout.place(id).radius)
		if not IslandLayout.is_walkable(r.x, r.z):
			bad += 1
	_check(bad == 0, "random_walkable returns walkable points at every place (%d bad)" % bad)


# --- Markers ---------------------------------------------------------------------------------

func _test_sites() -> void:
	var sites := IslandSites.new()
	root.add_child(sites)
	await process_frame
	var by_source := {}
	var total := 0
	var bad_meta := 0
	var bad_ground := 0
	for n in get_nodes_in_group(&"slip_site"):
		var m := n as Marker3D
		total += 1
		var source: StringName = m.get_meta("source", &"")
		var place: StringName = m.get_meta("place", &"")
		by_source[source] = int(by_source.get(source, 0)) + 1
		if not SlipCatalog.SOURCES.has(source) or not IslandLayout.PLACES.has(place):
			bad_meta += 1
		# Raised sites (counters, the board) sit above the ground, never under.
		if m.global_position.y < IslandLayout.height_at(m.global_position.x, m.global_position.z) - 0.05 \
				or m.global_position.y < 0.0:
			bad_ground += 1
	_check(total == 50, "50 slip sites (%d)" % total)
	for source: StringName in IslandSites.COUNTS:
		_check(int(by_source.get(source, 0)) == int(IslandSites.COUNTS[source]),
			"%d %s sites (%d)" % [IslandSites.COUNTS[source], source, by_source.get(source, 0)])
	# Every source but "beast" has sites ("beast" slips ride the beasts of
	# the beast zones).
	for source in SlipCatalog.SOURCES:
		if source != &"beast":
			_check(by_source.has(source), "the catalog's source %s has sites" % source)
	_check(bad_meta == 0, "every slip site has a valid source and place (%d bad)" % bad_meta)
	_check(bad_ground == 0, "no slip site is under the ground or the sea (%d bad)" % bad_ground)
	var zones := get_nodes_in_group(&"beast_zone")
	_check(zones.size() == 6, "6 beast zones (%d)" % zones.size())
	for z in zones:
		_check(IslandLayout.PLACES.has(z.get_meta("place", &"")) and float(z.get_meta("radius", 0.0)) > 5.0,
			"%s has a place and a radius" % z.name)
	sites.queue_free()
	await process_frame


# --- The scene -------------------------------------------------------------------------------

func _test_scene() -> void:
	var island: Node = root.get_node("Island")
	island.change_scenes = false
	var scene: Node = (load("res://scenes/island.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	for i in 10:
		await process_frame
	_check(island.active, "loading the scene starts an island")
	for id: StringName in IslandLayout.PLACES:
		_check(island.places.has(id), "place %s is registered" % id)
	_check(island.places.size() == IslandLayout.PLACES.size(), "only the layout's places are registered")
	var pier: Transform3D = island.places.get(&"pier", {}).get("at", Transform3D())
	_check(pier.origin.distance_to(IslandLayout.place_point(&"pier")) < 0.1, "the pier is registered at its point")
	var player := scene.get_node("Player") as Node3D
	_check(island.bodies.get(island.local_id) == player, "the player's body is registered")
	_check(island.state.is_present(island.local_id), "the player has arrived")
	_check(Vector2(player.global_position.x - IslandLayout.ARRIVAL.x, player.global_position.z - IslandLayout.ARRIVAL.z).length() < 1.0,
		"the player stands on the pier")
	for name: String in ["SlipSpawner", "RivalSpawner", "IslandHud"]:
		_check(scene.has_node(name), "%s is added" % name)
	var order := [scene.get_node("SlipSpawner").get_index(), scene.get_node("RivalSpawner").get_index(), scene.get_node("IslandHud").get_index()]
	_check(order[0] < order[1] and order[1] < order[2], "spawners and HUD are added in order")
	_check(get_nodes_in_group(&"slip_site").size() == 50, "the scene holds 50 slip sites")
	_check(get_nodes_in_group(&"island_ferryman").size() == 1, "one ferryman waits at the island pier")
	island.return_to_valley(IslandRules.Outcome.LEFT)
	island.arriving_from_island = false
	scene.queue_free()
	for i in 4:
		await process_frame
