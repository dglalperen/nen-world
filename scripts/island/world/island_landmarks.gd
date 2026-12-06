class_name IslandLandmarks
extends IslandBuilder
## The island's places outside the town:
##   - the forest shrine in its clearing: a small hall on a stone platform
##     with steps, a dark timber gate before it, a rope of streamers, two
##     stone lanterns and an offering box;
##   - the old watchtower on the east cliffs: a square dry-stone tower,
##     broken to different heights, a doorway on the landward side and its
##     fallen blocks in the grass;
##   - the fishing hut at the marsh's shore: a plank hut on stilts with a
##     short jetty, a drying rack of nets and a boat pulled up on the mud;
##   - waystones where the roads part.
## Footprints from IslandLayout.BUILDINGS; the shrine and the tower stand on
## levelled ground (IslandLayout.FLATS).


func _ready() -> void:
	_build_shrine()
	_build_watchtower()
	_build_fishing_hut()
	_build_waystones()


# --- The shrine ---------------------------------------------------------------------------

func _build_shrine() -> void:
	var rect: Rect2 = IslandLayout.BUILDINGS["shrine"]
	var c := rect.get_center()
	var y := ground(c.x, c.y)
	var root := Node3D.new()
	root.name = "Shrine"
	root.position = Vector3(c.x, y, c.y)
	add_child(root)
	var m := ArchMesh.Merger.new()
	var plat_h := 0.8
	# The platform and its steps (front +Z, toward the clearing).
	m.box(Vector3(rect.size.x + 0.6, plat_h + 0.4, rect.size.y + 0.6), IslandArch.at(0, plat_h * 0.5 - 0.2, 0), IslandArch.mat("drystone"), 0.02, 1, [Vector3.DOWN])
	m.box(Vector3(rect.size.x + 0.8, 0.14, rect.size.y + 0.8), IslandArch.at(0, plat_h + 0.02, 0), IslandArch.mat("granite"), 0.02, 0)
	for k in 3:
		var sy := plat_h * (k + 1) / 4.0
		m.box(Vector3(1.6, sy, 0.36), IslandArch.at(0, sy * 0.5, rect.size.y * 0.5 + 0.48 + (2 - k) * 0.34), IslandArch.mat("granite"), 0.015, 0)
	# The hall: timber walls with lattice doors at the front, a deep roof.
	var hw := 2.6
	var hd := 2.2
	var wall_h := 2.3
	var base := plat_h + 0.1
	m.box(Vector3(hw, wall_h, hd), IslandArch.at(0, base + wall_h * 0.5, -0.2), IslandArch.mat("timber_planks"), 0.01, 1)
	for x: float in [-hw * 0.5, hw * 0.5]:
		for z: float in [-0.2 - hd * 0.5, -0.2 + hd * 0.5]:
			m.box(Vector3(0.18, wall_h + 0.1, 0.18), IslandArch.at(x, base + wall_h * 0.5, z), IslandArch.mat("timber_dark"), 0.01, 1)
	for k in 4:
		var x := -0.9 + k * 0.6
		m.box(Vector3(0.03, 1.6, 0.03), IslandArch.at(x, base + 1.0, -0.2 + hd * 0.5 + 0.02), IslandArch.mat("timber_dark"), 0.0, 1)
	for k in 5:
		m.box(Vector3(2.0, 0.03, 0.03), IslandArch.at(0, base + 0.3 + k * 0.35, -0.2 + hd * 0.5 + 0.02), IslandArch.mat("timber_dark"), 0.0, 0)
	var ridge_y := base + wall_h + 1.3
	var curve := ArchRoof.sweep(ridge_y, hd * 0.5 + 0.9, 0.85, 0.42, 10)
	var opts := {"soffit_depth": 0.14, "rafter_spacing": 0.32}
	ArchRoof.slope(m, IslandArch.at(0, 0, -0.2), hw + 1.4, curve, opts)
	ArchRoof.slope(m, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.2)), hw + 1.4, curve, opts)
	m.box(Vector3(hw + 1.5, 0.22, 0.32), IslandArch.at(0, ridge_y + 0.05, -0.2), IslandArch.mat("roof_tiles_plain"), 0.015, 0)
	# Offering box and a rope with streamers across the front.
	m.box(Vector3(0.9, 0.5, 0.5), IslandArch.at(0, base + 0.25, -0.2 + hd * 0.5 + 0.55), IslandArch.mat("timber_dark"), 0.015, 0)
	IslandArch.rope_with_papers(m, Vector3(-hw * 0.5, base + wall_h - 0.1, -0.2 + hd * 0.5 + 0.12),
		Vector3(hw * 0.5, base + wall_h - 0.1, -0.2 + hd * 0.5 + 0.12), 0.18, 3, false)
	mesh_at(m.commit(), Transform3D.IDENTITY, 200.0, root)
	solid_box(root.transform, Vector3(rect.size.x + 0.6, plat_h + 0.1, rect.size.y + 0.6), Vector3(0, plat_h * 0.5, 0), "stone")
	solid_box(root.transform, Vector3(hw, wall_h, hd), Vector3(0, base + wall_h * 0.5, -0.2), "wood")
	for k in 3:
		var sy := plat_h * (k + 1) / 4.0
		solid_box(root.transform, Vector3(1.6, sy, 0.36), Vector3(0, sy * 0.5, rect.size.y * 0.5 + 0.48 + (2 - k) * 0.34), "stone")
	# The gate on the approach, and the lanterns.
	var gate_at := Vector3(c.x, 0, c.y + 7.0)
	var gate_y := ground(gate_at.x, gate_at.z)
	mesh_at(IslandArch.gate(2.6, 3.4, false), IslandArch.at(gate_at.x, gate_y, gate_at.z), 160.0).name = "ShrineGate"
	var g := ArchMesh.Merger.new()
	IslandArch.rope_with_papers(g, Vector3(-1.3, 2.6, 0.14), Vector3(1.3, 2.6, 0.14), 0.22, 4, false)
	mesh_at(g.commit(), IslandArch.at(gate_at.x, gate_y, gate_at.z), 90.0)
	for s: float in [-1.0, 1.0]:
		solid_cylinder(Vector3(gate_at.x + s * 1.3, gate_y, gate_at.z), 0.18, 3.4, "wood")
		var lx := c.x + s * 2.6
		var lz := c.y + 4.0
		var ly := ground(lx, lz)
		mesh_at(CompoundDressing.lantern_mesh(), IslandArch.at(lx, ly, lz), 90.0)
		solid_cylinder(Vector3(lx, ly, lz), 0.3, 1.9)
		lantern_point(Vector3(lx, ly + 1.25, lz), 0.9, 7.0)


# --- The watchtower -----------------------------------------------------------------------

func _build_watchtower() -> void:
	var rect: Rect2 = IslandLayout.BUILDINGS["watchtower"]
	var c := rect.get_center()
	var y := ground(c.x, c.y) - 0.3
	var root := Node3D.new()
	root.name = "Watchtower"
	root.position = Vector3(c.x, y, c.y)
	add_child(root)
	var half := rect.size.x * 0.5
	var thick := 0.85
	# Each wall's broken top as a run of steps: [side, heights along it].
	var walls := {
		Vector2(0, -1): [8.6, 8.2, 7.4, 6.1, 5.8],
		Vector2(1, 0): [6.0, 5.1, 4.4, 4.9, 3.6],
		Vector2(0, 1): [7.8, 8.4, 8.9, 8.3, 7.2],
		Vector2(-1, 0): [3.6, 2.9, 0.0, 0.0, 3.1],  # The doorway faces west, inland.
	}
	var m := ArchMesh.Merger.new()
	var stone := IslandArch.mat("drystone")
	var body := StaticBody3D.new()
	body.name = "TowerWalls"
	body.set_meta("surface", "stone")
	root.add_child(body)
	for side: Vector2 in walls:
		var heights: Array = walls[side]
		var along := Vector2(-side.y, side.x)
		var n := heights.size()
		var seg := rect.size.x / n
		for k in n:
			var h: float = heights[k]
			var u := -half + seg * (k + 0.5)
			var centre := side * (half - thick * 0.5) + along * u
			var size := Vector3(seg + 0.02, maxf(h, 0.0), thick)
			if absf(side.x) > 0.5:
				size = Vector3(thick, maxf(h, 0.0), seg + 0.02)
			var doorway := h <= 0.0
			if doorway:
				# A lintel stone over the door, the wall above it.
				size.y = 1.6
				m.box(size, IslandArch.at(centre.x, 2.4 + 0.8, centre.y), stone, 0.02, 1)
				m.box(Vector3(size.x + 0.1, 0.3, size.z + 0.3), IslandArch.at(centre.x, 2.35, centre.y), IslandArch.mat("granite"), 0.02, 0)
				_shape(body, size, Vector3(centre.x, 3.2, centre.y))
				continue
			m.box(size, IslandArch.at(centre.x, size.y * 0.5, centre.y), stone, 0.03, 1)
			m.box(Vector3(size.x + 0.06, 0.18, size.z + 0.06), IslandArch.at(centre.x, size.y - 0.04, centre.y), IslandArch.mat("granite"), 0.03, 0)
			_shape(body, size, Vector3(centre.x, size.y * 0.5, centre.y))
	# A broken floor inside (old beams) and slit windows.
	for k in 3:
		m.box(Vector3(rect.size.x - thick * 2.0 - (0.0 if k != 1 else 1.4), 0.22, 0.28), IslandArch.at(-0.3 * k, 4.2, -1.2 + k * 1.1), IslandArch.mat("timber_dark"), 0.01, 0)
	mesh_at(m.commit(), Transform3D.IDENTITY, 300.0, root)
	# Fallen blocks around the foot, mostly on the seaward side.
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var block := ArchMesh.box(Vector3(0.9, 0.5, 0.6), 0.05, 1)
	for k in 14:
		var a := rng.randf_range(-1.3, 1.3)
		var r := rng.randf_range(half + 0.8, half + 5.0)
		var px := c.x + cos(a) * r
		var pz := c.y + sin(a) * r
		var py := ground(px, pz)
		var s := rng.randf_range(0.6, 1.2)
		var xf := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))).scaled(Vector3.ONE * s), Vector3(px, py + 0.15 * s, pz))
		var mi := mesh_at(block, xf, 160.0)
		mi.material_override = IslandArch.mat("drystone")
		if s > 0.9:
			solid_box(Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y), xf.origin), Vector3(0.9, 0.5, 0.6) * s, Vector3.ZERO)


func _shape(body: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = at
	body.add_child(col)


# --- The fishing hut ----------------------------------------------------------------------

func _build_fishing_hut() -> void:
	var rect: Rect2 = IslandLayout.BUILDINGS["fishing_hut"]
	var c := rect.get_center()
	var deck_y := maxf(ground(c.x, c.y), 0.0) + 1.1
	var root := Node3D.new()
	root.name = "FishingHut"
	root.position = Vector3(c.x, 0, c.y)
	# Faces east, toward the path and the marsh.
	root.rotation.y = PI * 0.5
	add_child(root)
	var m := ArchMesh.Merger.new()
	var planks := IslandArch.mat("timber_planks")
	var dark := IslandArch.mat("timber_dark")
	var w := rect.size.y
	var d := rect.size.x
	# Stilts down into the mud, a deck, the hut and its roof.
	for sx: float in [-w * 0.5, 0.0, w * 0.5]:
		for sz: float in [-d * 0.5, d * 0.5 + 1.4]:
			var gx := root.transform * Vector3(sx, 0, sz)
			var bed := ground(gx.x, gx.z) - 0.4
			m.box(Vector3(0.18, deck_y - bed, 0.18), IslandArch.at(sx, (deck_y + bed) * 0.5, sz), dark, 0.01, 1)
	m.box(Vector3(w + 0.4, 0.12, d + 1.8), IslandArch.at(0, deck_y - 0.06, 0.7), planks, 0.006, 0)
	var wall_h := 2.2
	m.box(Vector3(w, wall_h, d), IslandArch.at(0, deck_y + wall_h * 0.5, 0), IslandArch.mat("timber"), 0.01, 1)
	m.box(Vector3(0.9, 1.8, 0.06), IslandArch.at(-0.6, deck_y + 0.9, d * 0.5 + 0.02), dark, 0.01, 1)
	m.box(Vector3(0.7, 0.5, 0.04), IslandArch.at(1.1, deck_y + 1.4, d * 0.5 + 0.02), IslandArch.mat("paper_glow"), 0.0, 1)
	var ridge := deck_y + wall_h + 1.0
	var curve := ArchRoof.sweep(ridge, d * 0.5 + 0.6, 0.7, 0.45, 8)
	var opts := {"soffit_depth": 0.1, "rafter_spacing": 0.0}
	ArchRoof.slope(m, Transform3D.IDENTITY, w + 0.9, curve, opts.merged({"tiles": IslandArch.mat("rattan")}))
	ArchRoof.slope(m, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), w + 0.9, curve, opts.merged({"tiles": IslandArch.mat("rattan")}))
	# A ladder down to the mud.
	for s: float in [-0.25, 0.25]:
		m.box(Vector3(0.06, deck_y + 0.4, 0.06), Transform3D(Basis(Vector3.RIGHT, -0.3), Vector3(w * 0.5 - 0.6 + s, deck_y * 0.5, d * 0.5 + 1.9)), dark, 0.0, 1)
	for k in 4:
		m.box(Vector3(0.56, 0.05, 0.06), IslandArch.at(w * 0.5 - 0.6, 0.25 + k * deck_y / 4.0, d * 0.5 + 1.9 + 0.12 - k * 0.1), dark, 0.0, 0)
	# Net rack: two posts, a pole, nets hanging.
	var rack_x := -w * 0.5 - 2.4
	for s: float in [-1.4, 1.4]:
		m.box(Vector3(0.12, 2.0, 0.12), IslandArch.at(rack_x, 1.0 + maxf(ground(c.x, c.y), 0.0), s), dark, 0.01, 1)
	m.box(Vector3(0.08, 0.08, 3.1), IslandArch.at(rack_x, 1.95 + maxf(ground(c.x, c.y), 0.0), 0), dark, 0.0, 2)
	m.box(Vector3(0.02, 1.4, 2.7), IslandArch.at(rack_x, 1.25 + maxf(ground(c.x, c.y), 0.0), 0), IslandArch.cloth(Color(0.22, 0.2, 0.16)), 0.0, 1)
	mesh_at(m.commit(), Transform3D.IDENTITY, 220.0, root)
	solid_box(root.transform, Vector3(w + 0.4, deck_y + 0.1, d + 1.8), Vector3(0, deck_y * 0.5 - 0.0, 0.7), "wood")
	solid_box(root.transform, Vector3(w, wall_h, d), Vector3(0, deck_y + wall_h * 0.5, 0), "wood")
	lantern_point(root.transform * Vector3(1.1, deck_y + 1.4, d * 0.5 + 0.3), 0.6, 6.0)
	# The boat pulled up beside it.
	var boat_at := root.transform * Vector3(w * 0.5 + 3.2, 0, -0.5)
	var by := maxf(ground(boat_at.x, boat_at.z), 0.0) + 0.18
	mesh_at(IslandArch.boat(4.2, 1.2, false), Transform3D(Basis(Vector3.UP, 0.4).rotated(Vector3.BACK, 0.12), Vector3(boat_at.x, by, boat_at.z)), 140.0)
	solid_box(Transform3D(Basis(Vector3.UP, 0.4), Vector3(boat_at.x, by, boat_at.z)), Vector3(1.1, 0.6, 4.0), Vector3(0, 0.15, 0), "wood")


# --- Waystones ----------------------------------------------------------------------------

func _build_waystones() -> void:
	var stone := ArchMesh.box(Vector3(0.36, 1.3, 0.28), 0.04, 1)
	var spots := [[Vector2(5.0, 33.0), "東 · 塔", 0.4], [Vector2(-4.5, 47.5), "西 · 沼", -0.3], [Vector2(3.5, -21.0), "北 · 社", 0.1]]
	for spot: Array in spots:
		var p: Vector2 = spot[0]
		var y := ground(p.x, p.y)
		var xf := Transform3D(Basis(Vector3.UP, spot[2]), Vector3(p.x, y + 0.55, p.y))
		var mi := mesh_at(stone, xf, 90.0)
		mi.material_override = IslandArch.mat("granite")
		solid_box(Transform3D(Basis(Vector3.UP, spot[2]), Vector3(p.x, y, p.y)), Vector3(0.36, 1.3, 0.28), Vector3(0, 0.55, 0))
		var label := ArchMaterials.carving(spot[1], 0.16 / 96.0, Color(0.1, 0.09, 0.08, 0.85), true)
		label.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0.145))
		add_child(label)
