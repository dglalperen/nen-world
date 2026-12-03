class_name ArchRoof
## Tiled roof slopes in the old style: rows of round cover tiles over concave
## pan tiles, laid on a slope that sweeps out flatter toward the eave. Each
## slope comes with its eave (round tile ends, a lip, a fascia), its planked
## underside, exposed rafters and bargeboards at the gable ends.
##
## A slope is built in a local frame: X across, the ridge along X at z = 0,
## falling toward +Z. `curve` holds (d, y): horizontal distance from the ridge
## and the height of the tile bed there, ridge first.


## Options: pitch (cover tile spacing), tile_scale (tile relief), soffit_depth
## (tile bed to ceiling boards), rafter_spacing (0 = none), bargeboards,
## eave_caps, gable_sides, and the materials tiles, trim, soffit, fascia,
## rafter, barge.
static func slope(m: ArchMesh.Merger, frame: Transform3D, width: float, curve: PackedVector2Array, opts := {}) -> void:
	var pitch: float = opts.get("pitch", 0.28)
	var scale: float = opts.get("tile_scale", 1.0)
	var soffit_depth: float = opts.get("soffit_depth", 0.22)
	var rafter_spacing: float = opts.get("rafter_spacing", 0.0)
	var tiles: Material = opts.get("tiles", ArchMaterials.get_material("roof_tiles"))
	var trim: Material = opts.get("trim", ArchMaterials.get_material("roof_tiles_plain"))
	var soffit: Material = opts.get("soffit", ArchMaterials.get_material("timber_planks"))
	var fascia: Material = opts.get("fascia", ArchMaterials.get_material("timber_dark"))
	var rafter_mat: Material = opts.get("rafter", ArchMaterials.get_material("timber_dark"))
	var half := width * 0.5

	# Rows down the slope: position, tangent (down-slope) and normal (up).
	var rows := curve.size()
	var pos: Array[Vector3] = []
	var tan: Array[Vector3] = []
	var nrm: Array[Vector3] = []
	var arc := PackedFloat32Array()
	for i in rows:
		pos.append(Vector3(0, curve[i].y, curve[i].x))
	for i in rows:
		var a := pos[maxi(i - 1, 0)]
		var b := pos[mini(i + 1, rows - 1)]
		var t := (b - a).normalized()
		tan.append(t)
		nrm.append(t.cross(Vector3.RIGHT).normalized())
		arc.append(0.0 if i == 0 else arc[i - 1] + pos[i].distance_to(pos[i - 1]))

	# Columns across: a profile sample set per pitch, clipped to the width.
	var offsets := [-0.14, -0.105, -0.085, -0.07, -0.055, -0.035, 0.0, 0.035, 0.055, 0.07, 0.085, 0.105]
	var cols := PackedFloat32Array([-half])
	var k0 := floori(-half / pitch) - 1
	var k1 := ceili(half / pitch) + 1
	for k in range(k0, k1 + 1):
		for o: float in offsets:
			var u := k * pitch + o * pitch / 0.28
			if u > -half + 0.004 and u < half - 0.004:
				cols.append(u)
	cols.append(half)

	var grid: Array = []  # rows of PackedVector3Array (local)
	for i in rows:
		var line := PackedVector3Array()
		for u in cols:
			line.append(Vector3(u, 0, 0) + pos[i] + nrm[i] * _relief(u, pitch) * scale)
		grid.append(line)
	var st := m.tool(tiles)
	for i in rows - 1:
		for j in cols.size() - 1:
			var quad := [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]
			var verts: Array = []
			for q in quad:
				var qi: int = q[0]
				var qj: int = q[1]
				verts.append([grid[qi][qj], _grid_normal(grid, qi, qj, nrm[qi]), Vector2(cols[qj], arc[qi])])
			_emit_quad(st, frame, verts, nrm[i])

	var last := rows - 1
	# Eave: a lip along the pans and round ends on the cover tiles.
	var drop := 0.06 * scale
	var lip: Array = []
	for j in cols.size():
		lip.append(grid[last][j])
	var trim_st := m.tool(trim)
	for j in cols.size() - 1:
		var a: Vector3 = lip[j]
		var b: Vector3 = lip[j + 1]
		var a2: Vector3 = Vector3(a.x, 0, 0) + pos[last] - nrm[last] * drop
		var b2: Vector3 = Vector3(b.x, 0, 0) + pos[last] - nrm[last] * drop
		_emit_quad(trim_st, frame, [[a, tan[last], Vector2(a.x, 0)], [b, tan[last], Vector2(b.x, 0)],
			[b2, tan[last], Vector2(b.x, drop)], [a2, tan[last], Vector2(a.x, drop)]], tan[last])
	if opts.get("eave_caps", true):
		var r := 0.072 * scale
		var kk0 := ceili((-half + r + 0.02) / pitch)
		var kk1 := floori((half - r - 0.02) / pitch)
		for k in range(kk0, kk1 + 1):
			var centre := Vector3(k * pitch, 0, 0) + pos[last] + nrm[last] * 0.03 * scale + tan[last] * 0.012
			var ring: Array = []
			for s in 14:
				var ang := TAU * s / 14.0
				ring.append(centre + Vector3.RIGHT * cos(ang) * r + nrm[last] * sin(ang) * r)
			for s in 14:
				var p1: Vector3 = ring[s]
				var p2: Vector3 = ring[(s + 1) % 14]
				_emit_tri(trim_st, frame, [[centre, tan[last], Vector2.ZERO], [p1, tan[last], Vector2(0.1, 0)], [p2, tan[last], Vector2(0, 0.1)]], tan[last])
				# Short barrel back from the face.
				var q1 := p1 - tan[last] * 0.05
				var q2 := p2 - tan[last] * 0.05
				var side_n := (p1 + p2) * 0.5 - centre
				_emit_quad(trim_st, frame, [[p1, side_n, Vector2.ZERO], [p2, side_n, Vector2(0.1, 0)], [q2, side_n, Vector2(0.1, 0.05)], [q1, side_n, Vector2(0, 0.05)]], side_n.normalized())

	# Ceiling boards under the tiles, facing down.
	var soff_st := m.tool(soffit)
	for i in rows - 1:
		var p0 := pos[i] - nrm[i] * soffit_depth
		var p1 := pos[i + 1] - nrm[i + 1] * soffit_depth
		_emit_quad(soff_st, frame, [
			[p0 + Vector3(-half, 0, 0), -nrm[i], Vector2(-half, arc[i])],
			[p0 + Vector3(half, 0, 0), -nrm[i], Vector2(half, arc[i])],
			[p1 + Vector3(half, 0, 0), -nrm[i + 1], Vector2(half, arc[i + 1])],
			[p1 + Vector3(-half, 0, 0), -nrm[i + 1], Vector2(-half, arc[i + 1])]], -nrm[i])
	# Fascia closing the eave between the lip and the ceiling.
	var fa := pos[last] - nrm[last] * drop
	var fb := pos[last] - nrm[last] * soffit_depth
	_emit_quad(m.tool(fascia), frame, [
		[fa + Vector3(-half, 0, 0), tan[last], Vector2(-half, 0)], [fa + Vector3(half, 0, 0), tan[last], Vector2(half, 0)],
		[fb + Vector3(half, 0, 0), tan[last], Vector2(half, soffit_depth)], [fb + Vector3(-half, 0, 0), tan[last], Vector2(-half, soffit_depth)]], tan[last])
	# Gable sides: close the tile bed edge.
	if opts.get("gable_sides", true):
		for side: float in [-1, 1]:
			var j := 0 if side < 0 else cols.size() - 1
			var n := Vector3.RIGHT * side
			for i in rows - 1:
				var top0: Vector3 = grid[i][j]
				var top1: Vector3 = grid[i + 1][j]
				var bot0 := Vector3(cols[j], 0, 0) + pos[i] - nrm[i] * soffit_depth
				var bot1 := Vector3(cols[j], 0, 0) + pos[i + 1] - nrm[i + 1] * soffit_depth
				_emit_quad(trim_st, frame, [[top0, n, Vector2(arc[i], 0)], [top1, n, Vector2(arc[i + 1], 0)],
					[bot1, n, Vector2(arc[i + 1], 0.2)], [bot0, n, Vector2(arc[i], 0.2)]], n)
	# Rafters under the ceiling.
	if rafter_spacing > 0.0:
		var count := int(floor((width - 0.4) / rafter_spacing))
		var start := -(count * rafter_spacing) * 0.5
		for c in count + 1:
			var u := start + c * rafter_spacing
			for i in rows - 1:
				var a := Vector3(u, 0, 0) + pos[i] - nrm[i] * (soffit_depth + 0.05)
				var b := Vector3(u, 0, 0) + pos[i + 1] - nrm[i + 1] * (soffit_depth + 0.05)
				var dir := b - a
				var t := dir.normalized()
				var up := t.cross(Vector3.RIGHT).normalized()
				var xf := frame * Transform3D(Basis(Vector3.RIGHT, up, t), (a + b) * 0.5)
				m.box(Vector3(0.075, 0.1, dir.length() + 0.004), xf, rafter_mat, 0.0, 2)
	# Bargeboards along the gable edges.
	if opts.get("bargeboards", true):
		var barge: Material = opts.get("barge", fascia)
		for side: float in [-1, 1]:
			for i in rows - 1:
				var a := Vector3((half + 0.04) * side, 0, 0) + pos[i] - nrm[i] * (soffit_depth * 0.5 - 0.03)
				var b := Vector3((half + 0.04) * side, 0, 0) + pos[i + 1] - nrm[i + 1] * (soffit_depth * 0.5 - 0.03)
				var dir := b - a
				var t := dir.normalized()
				var up := t.cross(Vector3.RIGHT).normalized()
				var xf := frame * Transform3D(Basis(Vector3.RIGHT, up, t), (a + b) * 0.5)
				m.box(Vector3(0.08, soffit_depth + 0.16, dir.length() + 0.01), xf, barge, 0.0, 2)


## Height of the tiles above the bed at `u` across: a round cover tile every
## `pitch`, concave pans between.
static func _relief(u: float, pitch: float) -> float:
	var o := (u - roundf(u / pitch) * pitch) * 0.28 / pitch
	var rc := 0.07
	if absf(o) <= rc:
		return 0.022 + sqrt(maxf(0.0, rc * rc - o * o)) * 0.78
	var t := (absf(o) - 0.105) / 0.035
	return 0.018 * t * t


static func _grid_normal(grid: Array, i: int, j: int, fallback: Vector3) -> Vector3:
	var rows := grid.size()
	var line: PackedVector3Array = grid[i]
	var du: Vector3 = line[mini(j + 1, line.size() - 1)] - line[maxi(j - 1, 0)]
	var ds: Vector3 = (grid[mini(i + 1, rows - 1)] as PackedVector3Array)[j] - (grid[maxi(i - 1, 0)] as PackedVector3Array)[j]
	var n := ds.cross(du)
	if n.length_squared() < 1e-10:
		return fallback
	n = n.normalized()
	return n if n.dot(fallback) > 0.0 else -n


static func _emit_quad(st: SurfaceTool, frame: Transform3D, v: Array, face_n: Vector3) -> void:
	_emit_tri(st, frame, [v[0], v[1], v[2]], face_n)
	_emit_tri(st, frame, [v[0], v[2], v[3]], face_n)


## Emits a triangle of [position, normal, uv] (local), wound to face `face_n`.
static func _emit_tri(st: SurfaceTool, frame: Transform3D, v: Array, face_n: Vector3) -> void:
	var p0: Vector3 = v[0][0]
	var p1: Vector3 = v[1][0]
	var p2: Vector3 = v[2][0]
	var order := [0, 1, 2]
	if (p1 - p0).cross(p2 - p0).dot(face_n) > 0.0:
		order = [0, 2, 1]
	for k: int in order:
		var n: Vector3 = (frame.basis * (v[k][1] as Vector3)).normalized()
		var t := n.cross(frame.basis * Vector3.FORWARD)
		if t.length_squared() < 0.01:
			t = n.cross(frame.basis * Vector3.RIGHT)
		st.set_normal(n)
		st.set_tangent(Plane(t.normalized(), 1.0))
		st.set_uv(v[k][2])
		st.add_vertex(frame * (v[k][0] as Vector3))


## A sweeping roof curve from the ridge (d = 0, y = ridge_y) to the eave:
## steeper at the top, flatter at the eave. Returns `samples` (d, y) points.
static func sweep(ridge_y: float, eave_d: float, slope_top: float, slope_eave: float, samples := 16) -> PackedVector2Array:
	var b := (slope_top - slope_eave) / (2.0 * eave_d)
	var out := PackedVector2Array()
	for i in samples + 1:
		var d := eave_d * i / samples
		out.append(Vector2(d, ridge_y - slope_top * d + b * d * d))
	return out


## Height of a sweep() curve at horizontal distance `d` from the ridge.
static func sweep_y(ridge_y: float, eave_d: float, slope_top: float, slope_eave: float, d: float) -> float:
	var b := (slope_top - slope_eave) / (2.0 * eave_d)
	return ridge_y - slope_top * d + b * d * d
