class_name IslandArch
## Mesh builders for the island's buildings and props, made from the
## valley's architecture (ArchMesh boxes and lathes merged per material,
## ArchRoof tiled slopes, ArchMaterials' timber, plaster, granite, rope and
## paper). Every function returns a merged ArrayMesh in local space (origin
## on the ground at the footprint's centre, front toward +Z); the callers add
## collision. Meshes are cached per shape, so repeated houses cost one mesh.

static var _cache := {}


static func mat(name: String) -> Material:
	return ArchMaterials.get_material(name)


static func at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


## A cloth material (stall awnings, the inn's curtain, nets).
static func cloth(color: Color, roughness := 0.95) -> StandardMaterial3D:
	var key := "cloth:%s" % color
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache[key] = m
	return m


## A red paper lantern's skin, glowing a little by day.
static func red_paper() -> StandardMaterial3D:
	if _cache.has("red_paper"):
		return _cache["red_paper"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.12, 0.08)
	m.roughness = 0.8
	m.emission_enabled = true
	m.emission = Color(1.0, 0.36, 0.18)
	m.emission_energy_multiplier = 0.25
	_cache["red_paper"] = m
	return m


# --- Houses --------------------------------------------------------------------------------

## A town house: a stone footing, white plaster walls in a dark timber frame,
## a plank door and paper windows on the front (+Z), a sweeping tiled gable
## roof (ridge along X) with plastered gables. `size` = (width, wall height,
## depth). `storeys` 2 adds a timber band and a second row of windows.
static func house(size: Vector3, storeys := 1, variant := 0) -> ArrayMesh:
	var key := "house:%s:%d:%d" % [size, storeys, variant]
	if _cache.has(key):
		return _cache[key]
	var m := ArchMesh.Merger.new()
	var w := size.x
	var hgt := size.y
	var d := size.z
	var hx := w * 0.5
	var hz := d * 0.5
	var timber := mat("timber_dark")
	var plaster := mat("plaster_white")
	# Footing and walls.
	m.box(Vector3(w + 0.2, 0.45, d + 0.2), at(0, 0.1, 0), mat("drystone"), 0.02, 1, [Vector3.DOWN])
	m.box(Vector3(w, hgt - 0.32, d), at(0, 0.32 + (hgt - 0.32) * 0.5, 0), plaster, 0.0, 1, [Vector3.DOWN, Vector3.UP])
	# Frame: corner and middle posts, sill, top plate.
	var posts_x := [-hx, hx]
	var mids := maxi(1, int(w / 2.6))
	for k in range(1, mids):
		posts_x.append(-hx + w * k / mids)
	for px: float in posts_x:
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(0.2, hgt - 0.3, 0.2), at(px, 0.3 + (hgt - 0.3) * 0.5, s * (hz + 0.02)), timber, 0.012, 1)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.2, hgt - 0.3, 0.2), at(s * (hx + 0.02), 0.3 + (hgt - 0.3) * 0.5, 0), timber, 0.012, 1)
	for y: float in [0.38, hgt - 0.1]:
		m.box(Vector3(w + 0.12, 0.18, 0.14), at(0, y, hz + 0.03), timber, 0.01, 0)
		m.box(Vector3(w + 0.12, 0.18, 0.14), at(0, y, -hz - 0.03), timber, 0.01, 0)
		m.box(Vector3(0.14, 0.18, d + 0.12), at(hx + 0.03, y, 0), timber, 0.01, 2)
		m.box(Vector3(0.14, 0.18, d + 0.12), at(-hx - 0.03, y, 0), timber, 0.01, 2)
	if storeys > 1:
		var band := hgt * 0.52
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(w + 0.16, 0.22, 0.16), at(0, band, s * (hz + 0.04)), timber, 0.01, 0)
			m.box(Vector3(0.16, 0.22, d + 0.16), at(s * (hx + 0.04), band, 0), timber, 0.01, 2)
	# Door: off-centre on the front, planks in a dark frame.
	var door_x := -w * 0.18 if variant % 2 == 0 else w * 0.18
	m.box(Vector3(1.2, 2.1, 0.1), at(door_x, 0.32 + 1.05, hz + 0.03), mat("timber_planks"), 0.008, 1)
	m.box(Vector3(1.4, 0.14, 0.16), at(door_x, 0.32 + 2.15, hz + 0.05), timber, 0.01, 0)
	# Paper windows with a lattice, front and back.
	var rows: Array[float] = [1.55]
	if storeys > 1:
		rows.append(hgt * 0.52 + 1.25)
	for y: float in rows:
		for k in 2:
			var wx := door_x + (1.9 if k == 0 else -1.9) * (1.0 if door_x < 0.0 else -1.0)
			if absf(wx) > hx - 0.7:
				wx = signf(wx) * (hx - 0.9)
			for face: float in [1.0, -1.0]:
				_window(m, Transform3D(Basis(Vector3.UP, 0.0 if face > 0.0 else PI), Vector3(wx, y, face * (hz + 0.02))))
	# Roof.
	var overhang := 0.8
	var eave_d := hz + overhang
	var rise := d * 0.42
	var ridge_y := hgt + rise
	var slope_top := 0.85
	var slope_eave := 0.42
	var roof_w := w + overhang * 2.0
	var curve := ArchRoof.sweep(ridge_y, eave_d, slope_top, slope_eave, 14)
	var opts := {"soffit_depth": 0.18, "rafter_spacing": 0.45}
	ArchRoof.slope(m, Transform3D.IDENTITY, roof_w, curve, opts)
	ArchRoof.slope(m, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), roof_w, curve, opts)
	var plain := mat("roof_tiles_plain")
	m.box(Vector3(roof_w + 0.06, 0.26, 0.38), at(0, ridge_y + 0.06, 0), plain, 0.015, 0)
	m.lathe(PackedVector2Array([Vector2(0, -roof_w * 0.5 - 0.04), Vector2(0.12, -roof_w * 0.5 - 0.04),
		Vector2(0.12, roof_w * 0.5 + 0.04), Vector2(0, roof_w * 0.5 + 0.04)]),
		Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(0, ridge_y + 0.22, 0)), plain, 12)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.18, 0.5, 0.5), at(s * (roof_w * 0.5 + 0.06), ridge_y + 0.24, 0), plain, 0.03, 1)
		_gable(m, s * hx, hgt, ridge_y, eave_d, slope_top, slope_eave, hz)
	var mesh := m.commit()
	_cache[key] = mesh
	return mesh


## A paper window in a timber frame with a lattice, facing +Z in `xf`.
static func _window(m: ArchMesh.Merger, xf: Transform3D) -> void:
	var timber := mat("timber_dark")
	m.box(Vector3(0.9, 0.7, 0.03), xf * at(0, 0, 0.0), mat("paper_glow"), 0.0, 1)
	m.box(Vector3(1.04, 0.08, 0.08), xf * at(0, 0.39, 0.03), timber, 0.006, 0)
	m.box(Vector3(1.04, 0.08, 0.08), xf * at(0, -0.39, 0.03), timber, 0.006, 0)
	for x: float in [-0.48, 0.48]:
		m.box(Vector3(0.08, 0.86, 0.08), xf * at(x, 0, 0.03), timber, 0.006, 1)
	for x: float in [-0.16, 0.16]:
		m.box(Vector3(0.03, 0.7, 0.03), xf * at(x, 0, 0.03), timber, 0.0, 1)
	m.box(Vector3(0.9, 0.03, 0.03), xf * at(0, 0, 0.03), timber, 0.0, 0)


## Plastered gable infill at x, from the wall top to under the roof.
static func _gable(m: ArchMesh.Merger, x: float, wall_top: float, ridge_y: float, eave_d: float, st: float, se: float, hz: float) -> void:
	var samples := 16
	var face := signf(x)
	var n := Vector3.RIGHT * face
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in samples:
		var z0 := -hz + 2.0 * hz * i / samples
		var z1 := -hz + 2.0 * hz * (i + 1) / samples
		var t0 := maxf(ArchRoof.sweep_y(ridge_y, eave_d, st, se, absf(z0)) - 0.3, wall_top)
		var t1 := maxf(ArchRoof.sweep_y(ridge_y, eave_d, st, se, absf(z1)) - 0.3, wall_top)
		var fx := x + face * 0.01
		var quad := [Vector3(fx, wall_top, z0), Vector3(fx, wall_top, z1), Vector3(fx, t1, z1), Vector3(fx, t0, z0)]
		for tri in [[0, 1, 2], [0, 2, 3]]:
			var a: Vector3 = quad[tri[0]]
			var b: Vector3 = quad[tri[1]]
			var c: Vector3 = quad[tri[2]]
			var order: Array = tri if (b - a).cross(c - a).dot(n) < 0.0 else [tri[0], tri[2], tri[1]]
			for k: int in order:
				var v: Vector3 = quad[k]
				pos.append(v)
				nrm.append(n)
				uvs.append(Vector2(v.z, -v.y))
	m.tris(mat("plaster_white"), pos, nrm, uvs)


## A pent roof (one tiled slope) over a door, `width` wide, `depth` out from
## the wall, its top at `top`. Front is +Z.
static func porch_roof(m: ArchMesh.Merger, xf: Transform3D, width: float, depth: float, top: float) -> void:
	var curve := ArchRoof.sweep(top, depth, 0.55, 0.32, 8)
	ArchRoof.slope(m, xf, width, curve, {"soffit_depth": 0.12, "rafter_spacing": 0.4, "bargeboards": false})
	for s: float in [-1.0, 1.0]:
		var post_h := ArchRoof.sweep_y(top, depth, 0.55, 0.32, depth - 0.25) - 0.15
		m.box(Vector3(0.16, post_h, 0.16), xf * at(s * (width * 0.5 - 0.3), post_h * 0.5, depth - 0.25), mat("timber"), 0.01, 1)


# --- Market, square, props --------------------------------------------------------------------

## A market stall: four posts, a plank counter at the front (+Z), a sloping
## cloth awning in `color`, shelves of goods behind.
static func stall(color: Color, goods: int) -> ArrayMesh:
	var key := "stall:%s:%d" % [color, goods]
	if _cache.has(key):
		return _cache[key]
	var m := ArchMesh.Merger.new()
	var wood := mat("timber")
	var dark := mat("timber_dark")
	for sx: float in [-1.7, 1.7]:
		m.box(Vector3(0.14, 2.5, 0.14), at(sx, 1.25, 1.0), wood, 0.01, 1)
		m.box(Vector3(0.14, 2.9, 0.14), at(sx, 1.45, -1.1), wood, 0.01, 1)
	m.box(Vector3(3.6, 0.9, 0.7), at(0, 0.45, 0.95), mat("timber_planks"), 0.01, 0)
	m.box(Vector3(3.8, 0.08, 0.85), at(0, 0.94, 0.95), dark, 0.01, 0)
	m.box(Vector3(3.4, 0.06, 0.5), at(0, 1.1, -0.9), wood, 0.005, 0)
	m.box(Vector3(3.4, 0.06, 0.5), at(0, 1.7, -0.9), wood, 0.005, 0)
	# Awning: a cloth sheet sloping down to the front, a scalloped valance.
	var awn := cloth(color)
	var slope := Transform3D(Basis(Vector3.RIGHT, 0.32), Vector3(0, 2.72, -0.05))
	m.box(Vector3(4.0, 0.02, 2.75), slope, awn, 0.0, 0)
	for k in 8:
		var x := -1.75 + k * 0.5
		m.box(Vector3(0.46, 0.22, 0.015), at(x, 2.18 - (0.03 if k % 2 == 0 else 0.0), 1.36), awn, 0.0, 0)
	# Goods on the counter and the shelves.
	var rng := RandomNumberGenerator.new()
	rng.seed = goods * 31 + 7
	var basket := PackedVector2Array([Vector2(0, 0), Vector2(0.18, 0), Vector2(0.22, 0.14), Vector2(0.2, 0.16), Vector2(0, 0.06)])
	var jar := PackedVector2Array([Vector2(0, 0), Vector2(0.08, 0), Vector2(0.11, 0.08), Vector2(0.1, 0.18), Vector2(0.05, 0.24), Vector2(0.06, 0.28), Vector2(0, 0.28)])
	for k in 5:
		var x := -1.4 + k * 0.7
		match (goods + k) % 3:
			0:
				m.lathe(basket, at(x, 0.98, 0.95), mat("rattan"), 10)
				m.box(Vector3(0.24, 0.08, 0.24), at(x, 1.06, 0.95), cloth(Color(0.55, 0.3, 0.12).lerp(Color(0.3, 0.42, 0.14), rng.randf())), 0.03, 0)
			1:
				m.lathe(jar, at(x, 0.98, 0.95), cloth(Color(0.42, 0.3, 0.22)), 10)
			_:
				m.box(Vector3(0.4, 0.06, 0.28), at(x, 1.01, 0.95), cloth(Color(0.86, 0.83, 0.74)), 0.0, 0)
				m.box(Vector3(0.36, 0.06, 0.26), at(x, 1.07, 0.95), cloth(Color(0.2, 0.25, 0.4)), 0.0, 0)
	for y: float in [1.15, 1.75]:
		for k in 6:
			var x := -1.45 + k * 0.58
			m.lathe(jar, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.7, 1.1)), Vector3(x, y, -0.9)), cloth(Color(0.5, 0.36, 0.25).darkened(rng.randf() * 0.4)), 8)
	var mesh := m.commit()
	_cache[key] = mesh
	return mesh


## The notice board: two posts, a small tiled roof, a plank board facing +Z.
static func notice_board() -> ArrayMesh:
	if _cache.has("notice"):
		return _cache["notice"]
	var m := ArchMesh.Merger.new()
	var wood := mat("timber")
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.18, 2.6, 0.18), at(s * 1.05, 1.3, 0), wood, 0.012, 1)
	m.box(Vector3(2.0, 1.2, 0.08), at(0, 1.55, 0.02), mat("timber_planks"), 0.008, 0)
	m.box(Vector3(2.2, 0.1, 0.14), at(0, 2.18, 0.03), mat("timber_dark"), 0.008, 0)
	m.box(Vector3(2.2, 0.1, 0.14), at(0, 0.92, 0.03), mat("timber_dark"), 0.008, 0)
	var curve := ArchRoof.sweep(2.95, 0.55, 0.7, 0.45, 6)
	var opts := {"soffit_depth": 0.08, "rafter_spacing": 0.0, "pitch": 0.2, "tile_scale": 0.6}
	ArchRoof.slope(m, Transform3D.IDENTITY, 2.6, curve, opts)
	ArchRoof.slope(m, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), 2.6, curve, opts)
	# Notices pinned up (washi slips), a few askew.
	var paper := cloth(Color(0.93, 0.9, 0.82), 0.9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for k in 7:
		var x := -0.75 + (k % 4) * 0.5 + rng.randf_range(-0.05, 0.05)
		var y := 1.75 - (k / 4) * 0.5 + rng.randf_range(-0.05, 0.05)
		m.box(Vector3(0.3, 0.38, 0.004), Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.12, 0.12)), Vector3(x, y, 0.07)), paper, 0.0, 0)
	var mesh := m.commit()
	_cache["notice"] = mesh
	return mesh


## The well in the square: a drystone drum, a timber frame with a small roof
## and a pulley, a bucket on the rim.
static func well() -> ArrayMesh:
	if _cache.has("well"):
		return _cache["well"]
	var m := ArchMesh.Merger.new()
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.95, 0), Vector2(0.95, 0.8), Vector2(1.02, 0.84), Vector2(1.02, 0.92),
		Vector2(0.78, 0.92), Vector2(0.78, 0.1), Vector2(0, 0.1)]), Transform3D.IDENTITY, mat("drystone"), 20, false)
	m.lathe(PackedVector2Array([Vector2(0, 0.55), Vector2(0.78, 0.55), Vector2(0.78, 0.56), Vector2(0, 0.56)]), Transform3D.IDENTITY, mat("water"), 16)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.16, 2.4, 0.16), at(s * 0.9, 1.2, 0), mat("timber"), 0.01, 1)
	m.box(Vector3(2.1, 0.14, 0.14), at(0, 2.2, 0), mat("timber_dark"), 0.01, 0)
	m.lathe(PackedVector2Array([Vector2(0, -0.06), Vector2(0.12, -0.06), Vector2(0.12, 0.06), Vector2(0, 0.06)]),
		Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 2.05, 0)), mat("timber_dark"), 12)
	m.tube(PackedVector3Array([Vector3(0, 2.0, 0.1), Vector3(0, 1.3, 0.12), Vector3(0, 0.95, 0.1)]), 0.012, Transform3D.IDENTITY, mat("rope"), 5)
	var curve := ArchRoof.sweep(2.85, 0.75, 0.7, 0.4, 6)
	var opts := {"soffit_depth": 0.08, "rafter_spacing": 0.0, "pitch": 0.2, "tile_scale": 0.6}
	ArchRoof.slope(m, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), 1.2, curve, opts)
	ArchRoof.slope(m, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO), 1.2, curve, opts)
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.15, 0), Vector2(0.18, 0.26), Vector2(0, 0.26)]), at(0.65, 0.92, 0.55), mat("timber_planks"), 10)
	var mesh := m.commit()
	_cache["well"] = mesh
	return mesh


## A hanging paper lantern (red, or white paper glow) on a short bracket,
## hanging from y = 0 down.
static func hanging_lantern(red: bool) -> ArrayMesh:
	var key := "lantern:%s" % red
	if _cache.has(key):
		return _cache[key]
	var m := ArchMesh.Merger.new()
	var skin: Material = red_paper() if red else mat("paper_glow")
	m.lathe(PackedVector2Array([Vector2(0, -0.62), Vector2(0.1, -0.62), Vector2(0.17, -0.55), Vector2(0.2, -0.42),
		Vector2(0.17, -0.29), Vector2(0.1, -0.22), Vector2(0, -0.22)]), Transform3D.IDENTITY, skin, 14)
	for y: float in [-0.64, -0.21]:
		m.lathe(PackedVector2Array([Vector2(0, y - 0.025), Vector2(0.11, y - 0.025), Vector2(0.11, y + 0.025), Vector2(0, y + 0.025)]),
			Transform3D.IDENTITY, mat("timber_dark"), 10)
	m.box(Vector3(0.012, 0.2, 0.012), at(0, -0.1, 0), mat("iron"), 0.0, 1)
	var mesh := m.commit()
	_cache[key] = mesh
	return mesh


# --- Gates --------------------------------------------------------------------------------

## A torii-like gate: two posts, a tie beam and a curved top lintel. `span`
## between the posts, `height` to the lintel; stone or timber.
static func gate(span: float, height: float, stone: bool) -> ArrayMesh:
	var key := "gate:%s:%s:%s" % [span, height, stone]
	if _cache.has(key):
		return _cache[key]
	var m := ArchMesh.Merger.new()
	var body: Material = mat("granite") if stone else mat("timber_dark")
	var post_r := 0.2 if stone else 0.15
	for s: float in [-1.0, 1.0]:
		m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(post_r * 1.15, 0), Vector2(post_r, 0.3), Vector2(post_r * 0.9, height),
			Vector2(0, height)]), at(s * span * 0.5, 0, 0), body, 14)
		m.lathe(PackedVector2Array([Vector2(0, -0.05), Vector2(post_r * 1.6, -0.05), Vector2(post_r * 1.5, 0.22), Vector2(0, 0.22)]),
			at(s * span * 0.5, 0, 0), mat("granite"), 10, false)
	m.box(Vector3(span + post_r * 2.6, 0.26, 0.24), at(0, height * 0.8, 0), body, 0.02, 0)
	m.box(Vector3(0.22, height * 0.2 - 0.05, 0.16), at(0, height * 0.9, 0), body, 0.01, 1)
	# The top lintel, lifting at the ends.
	var top_w := span + 1.6
	var segs := 10
	for k in segs:
		var u0 := -0.5 + float(k) / segs
		var u1 := -0.5 + float(k + 1) / segs
		var y0 := height + 0.18 + 0.32 * pow(absf(u0) * 2.0, 2.4)
		var y1 := height + 0.18 + 0.32 * pow(absf(u1) * 2.0, 2.4)
		var mid := Vector3((u0 + u1) * 0.5 * top_w, (y0 + y1) * 0.5, 0)
		var len := Vector2((u1 - u0) * top_w, y1 - y0).length()
		var basis := Basis(Vector3.BACK, atan2(y1 - y0, (u1 - u0) * top_w))
		m.box(Vector3(len + 0.02, 0.34, 0.34), Transform3D(basis, mid), body, 0.02, 0)
	var mesh := m.commit()
	_cache[key] = mesh
	return mesh


## A twisted straw rope sagging between two points, with paper streamers
## (or sealing slips when `seal`) hanging from it.
static func rope_with_papers(m: ArchMesh.Merger, a: Vector3, b: Vector3, sag: float, papers: int, seal: bool) -> void:
	var pts := PackedVector3Array()
	for i in 17:
		var t := i / 16.0
		pts.append(a.lerp(b, t) + Vector3.DOWN * sin(t * PI) * sag)
	m.tube(pts, 0.06 if seal else 0.045, Transform3D.IDENTITY, mat("rope"), 9)
	var paper := cloth(Color(0.95, 0.94, 0.89), 0.85)
	for k in papers:
		var t := (k + 0.5) / papers
		var p := a.lerp(b, t) + Vector3.DOWN * sin(t * PI) * sag
		if seal:
			m.box(Vector3(0.12, 0.42, 0.006), at(p.x, p.y - 0.26, p.z + 0.04), paper, 0.0, 0)
		else:
			for z in 4:
				var off := 0.03 if z % 2 == 0 else -0.03
				m.box(Vector3(0.06, 0.09, 0.004), at(p.x + off, p.y - 0.09 - z * 0.085, p.z), paper, 0.0, 0)


# --- Boats ---------------------------------------------------------------------------------

## A small wooden ferry boat (bow toward -Z), its gunwale at y = 0.5 over a
## waterline at 0: a planked hull, thwarts, a gunwale rail and, if `pole`, a
## stern pole carrying a paper lantern (its glow point returned in meta
## "lantern" on the mesh).
static func boat(length: float, beam: float, pole: bool) -> ArrayMesh:
	var key := "boat:%s:%s:%s" % [length, beam, pole]
	if _cache.has(key):
		return _cache[key]
	var m := ArchMesh.Merger.new()
	var planks := mat("timber_planks")
	var dark := mat("timber_dark")
	var stations := 18
	var ring := 7
	var section := func(u: float) -> Array:
		# u 0 (bow) .. 1 (stern): half beam, keel depth, sheer height.
		var bow := pow(sin(clampf(u, 0.0, 1.0) * PI * 0.5 + 0.02), 0.7)
		var stern := pow(sin((1.0 - clampf(u, 0.0, 1.0)) * PI * 0.5 + 0.35), 0.4)
		var half := beam * 0.5 * minf(bow, stern)
		var sheer := 0.5 + 0.22 * pow(1.0 - u, 3.0) + 0.06 * pow(u, 3.0)
		return [half, -0.22 * minf(bow * 1.3, 1.0), sheer]
	var grid: Array = []
	for i in stations + 1:
		var u := float(i) / stations
		var s: Array = section.call(u)
		var z := (u - 0.5) * length
		var row: Array = []
		for k in ring + 1:
			var v := float(k) / ring  # 0 port gunwale .. 1 starboard gunwale
			var ang := (v - 0.5) * PI
			var x: float = sin(ang) * s[0]
			var y: float = lerpf(s[1], s[2], pow(absf(sin(ang)), 1.6))
			row.append(Vector3(x, y, z))
		grid.append(row)
	for side: float in [1.0, -1.0]:
		var pos := PackedVector3Array()
		var nrm := PackedVector3Array()
		var uvs := PackedVector2Array()
		for i in stations:
			for k in ring:
				var q := [grid[i][k], grid[i + 1][k], grid[i + 1][k + 1], grid[i][k + 1]]
				var n := ((q[1] as Vector3) - (q[0] as Vector3)).cross((q[3] as Vector3) - (q[0] as Vector3)).normalized()
				var centre := ((q[0] as Vector3) + (q[2] as Vector3)) * 0.5
				var outward := Vector3(centre.x, centre.y - 0.25, 0.0).normalized()
				# Outside skin faces out, the inside skin faces in.
				if n.dot(outward) * side < 0.0:
					n = -n
				for tri in [[0, 1, 2], [0, 2, 3]]:
					var a: Vector3 = q[tri[0]]
					var b: Vector3 = q[tri[1]]
					var c: Vector3 = q[tri[2]]
					var order: Array = tri if (b - a).cross(c - a).dot(n) < 0.0 else [tri[0], tri[2], tri[1]]
					for t: int in order:
						var p: Vector3 = q[t]
						pos.append(p)
						nrm.append(n)
						uvs.append(Vector2(p.y * 3.0 + p.x, p.z))
		m.tris(planks if side > 0.0 else mat("timber"), pos, nrm, uvs)
	# Gunwale rails along the sheer, a stem at the bow.
	for k: int in [0, ring]:
		var rail := PackedVector3Array()
		for i in stations + 1:
			rail.append(grid[i][k] + Vector3.UP * 0.02)
		m.tube(rail, 0.045, Transform3D.IDENTITY, dark, 6)
	m.box(Vector3(0.1, 0.9, 0.12), Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, 0.38, -length * 0.5 + 0.05)), dark, 0.01, 1)
	# Thwarts and floorboards.
	for u: float in [0.32, 0.55, 0.8]:
		var s: Array = section.call(u)
		m.box(Vector3(float(s[0]) * 1.8, 0.05, 0.26), at(0, float(s[2]) - 0.14, (u - 0.5) * length), planks, 0.005, 0)
	m.box(Vector3(beam * 0.5, 0.03, length * 0.6), at(0, -0.12, 0.05), planks, 0.0, 2)
	if pole:
		var stern_z := length * 0.5 - 0.35
		m.box(Vector3(0.07, 2.3, 0.07), at(0, 0.3 + 1.15, stern_z), dark, 0.0, 1)
		m.box(Vector3(0.6, 0.05, 0.05), at(0, 2.35, stern_z), dark, 0.0, 0)
		var lantern := hanging_lantern(false)
		m.add(lantern, at(0.25, 2.33, stern_z), mat("paper_glow"), 0)
		m.add(lantern, at(0.25, 2.33, stern_z), mat("timber_dark"), 1)
		m.add(lantern, at(0.25, 2.33, stern_z), mat("iron"), 2)
	var mesh := m.commit()
	mesh.set_meta(&"lantern", Vector3(0.25, 1.9, length * 0.5 - 0.35))
	_cache[key] = mesh
	return mesh
