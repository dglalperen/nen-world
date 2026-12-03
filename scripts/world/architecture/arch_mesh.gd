class_name ArchMesh
## Mesh building for the compound's architecture: chamfered boxes with UVs in
## metres (so textures keep their scale on any size), lathed solids, and a
## helper that merges many parts into one mesh, one surface per material.
##
## UV convention: U and V are in metres. On a box, V runs along the `grain`
## axis (wood grain, planks) wherever the face contains it. Tangents point
## along +U and binormals along -V, which suits OpenGL-style normal maps.

const AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]

static var _cache: Dictionary = {}


## A box of `size` centred on the origin, its edges cut by `chamfer`. Faces
## in `skip` (as normals, e.g. Vector3.DOWN) are left out. With `split_top`
## the +Y face is its own surface (index 1), e.g. for a paving material.
static func box(size: Vector3, chamfer := 0.0, grain := 1, skip: Array = [], split_top := false) -> ArrayMesh:
	var key := "box%s|%.4f|%d|%s|%s" % [size, chamfer, grain, skip, split_top]
	if _cache.has(key):
		return _cache[key]
	var sides := _new_tool()
	var top := _new_tool() if split_top else sides
	_add_box(sides, top, size, Transform3D.IDENTITY, chamfer, grain, skip)
	var mesh := sides.commit()
	if split_top:
		top.commit(mesh)
	_cache[key] = mesh
	return mesh


## Adds a chamfered box to the surface tools under `xform`.
static func _add_box(st: SurfaceTool, top_st: SurfaceTool, size: Vector3, xform: Transform3D, chamfer: float, grain: int, skip: Array) -> void:
	var h := size * 0.5
	var c := minf(chamfer, minf(h.x, minf(h.y, h.z)) * 0.9)
	# Main faces.
	for axis in 3:
		for sgn: float in [-1.0, 1.0]:
			var n: Vector3 = AXES[axis] * sgn
			if n in skip:
				continue
			var a: int = (axis + 1) % 3
			var b: int = (axis + 2) % 3
			var corners: Array[Vector3] = []
			for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := Vector3.ZERO
				p[axis] = h[axis] * sgn
				p[a] = (h[a] - c) * q.x
				p[b] = (h[b] - c) * q.y
				corners.append(p)
			var target := top_st if (axis == 1 and sgn > 0.0) else st
			_quad(target, corners, n, xform, grain, axis)
	if c <= 0.0001:
		return
	# Edge chamfers: between faces of axes a and b, running along the third.
	for run in 3:
		var a: int = (run + 1) % 3
		var b: int = (run + 2) % 3
		for sa: float in [-1.0, 1.0]:
			for sb: float in [-1.0, 1.0]:
				var n: Vector3 = (AXES[a] * sa + AXES[b] * sb).normalized()
				var corners: Array[Vector3] = []
				for t: float in [-1.0, 1.0]:
					var p1 := Vector3.ZERO
					p1[run] = (h[run] - c) * t
					p1[a] = h[a] * sa
					p1[b] = (h[b] - c) * sb
					var p2 := p1
					p2[a] = (h[a] - c) * sa
					p2[b] = h[b] * sb
					corners.append(p1)
					corners.append(p2)
				# Order: p1(t-), p2(t-), p2(t+), p1(t+)
				_quad(st, [corners[0], corners[1], corners[3], corners[2]], n, xform, grain, a)
	# Corner triangles.
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var n := Vector3(sx, sy, sz).normalized()
				var p0 := Vector3(h.x * sx, (h.y - c) * sy, (h.z - c) * sz)
				var p1 := Vector3((h.x - c) * sx, h.y * sy, (h.z - c) * sz)
				var p2 := Vector3((h.x - c) * sx, (h.y - c) * sy, h.z * sz)
				_tri(st, [p0, p1, p2], n, xform, grain, 1)


## Emits a planar polygon (3 or 4 points), wound to face `n`.
static func _quad(st: SurfaceTool, pts: Array, n: Vector3, xform: Transform3D, grain: int, uv_axis_hint: int) -> void:
	if pts.size() == 4:
		_tri(st, [pts[0], pts[1], pts[2]], n, xform, grain, uv_axis_hint)
		_tri(st, [pts[0], pts[2], pts[3]], n, xform, grain, uv_axis_hint)
	else:
		_tri(st, pts, n, xform, grain, uv_axis_hint)


static func _tri(st: SurfaceTool, pts: Array, n: Vector3, xform: Transform3D, grain: int, _hint: int) -> void:
	var p0: Vector3 = pts[0]
	var p1: Vector3 = pts[1]
	var p2: Vector3 = pts[2]
	# Godot's front faces wind clockwise seen from the front.
	if (p1 - p0).cross(p2 - p0).dot(n) > 0.0:
		var tmp := p1
		p1 = p2
		p2 = tmp
	var frame := _uv_frame(n, grain)
	var u_dir: Vector3 = frame[0]
	var v_dir: Vector3 = frame[1]
	var basis := xform.basis
	var wn := (basis * n).normalized()
	var wt := (basis * u_dir).normalized()
	var wb := (basis * -v_dir).normalized()
	var w := 1.0 if wn.cross(wt).dot(wb) >= 0.0 else -1.0
	for p: Vector3 in [p0, p1, p2]:
		st.set_normal(wn)
		st.set_tangent(Plane(wt, w))
		st.set_uv(Vector2(p.dot(u_dir), p.dot(v_dir)))
		st.add_vertex(xform * p)


## U and V directions on a face with normal `n` (V along the grain axis when
## the face contains it).
static func _uv_frame(n: Vector3, grain: int) -> Array:
	var axis := 0
	var best := -1.0
	for i in 3:
		if absf(n[i]) > best:
			best = absf(n[i])
			axis = i
	var g: Vector3 = AXES[grain]
	var v_dir: Vector3
	var u_dir: Vector3
	if grain != axis:
		v_dir = g
		u_dir = n.cross(v_dir).normalized()
		if u_dir.length_squared() < 0.5:
			u_dir = AXES[3 - axis - grain]
	else:
		# End grain: any in-plane frame.
		v_dir = AXES[(axis + 1) % 3]
		u_dir = AXES[(axis + 2) % 3]
	# Keep the frame in the face plane even for chamfers.
	v_dir = (v_dir - n * n.dot(v_dir)).normalized()
	u_dir = n.cross(v_dir).normalized()
	return [u_dir, v_dir]


## A solid of revolution around +Y from (radius, height) pairs, bottom to top.
## UV: U around (metres at the mean radius), V up the profile (metres).
static func lathe(profile: PackedVector2Array, segments := 16, smooth := true) -> ArrayMesh:
	var key := "lathe%s|%d|%s" % [profile, segments, smooth]
	if _cache.has(key):
		return _cache[key]
	var st := _new_tool()
	_add_lathe(st, profile, segments, smooth, Transform3D.IDENTITY)
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


static func _add_lathe(st: SurfaceTool, profile: PackedVector2Array, segments: int, smooth: bool, xform: Transform3D) -> void:
	var mean_r := 0.0
	for p in profile:
		mean_r += p.x
	mean_r = maxf(mean_r / profile.size(), 0.01)
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, profile.size()):
		lengths.append(lengths[i - 1] + profile[i].distance_to(profile[i - 1]))
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		var d := b - a
		var slope_n := Vector2(d.y, -d.x).normalized()  # outward in (r, y)
		for s in segments:
			var t0 := TAU * s / segments
			var t1 := TAU * (s + 1) / segments
			var quad := []
			for corner in [[a, t0, lengths[i]], [b, t0, lengths[i + 1]], [b, t1, lengths[i + 1]], [a, t1, lengths[i]]]:
				var pr: Vector2 = corner[0]
				var th: float = corner[1]
				var dir := Vector3(cos(th), 0, sin(th))
				var pos := dir * pr.x + Vector3.UP * pr.y
				var tm := th if smooth else (t0 + t1) * 0.5
				var ndir := Vector3(cos(tm), 0, sin(tm))
				var nrm := (ndir * slope_n.x + Vector3.UP * slope_n.y).normalized()
				var tan := Vector3(-sin(th), 0, cos(th))
				quad.append([pos, nrm, tan, Vector2(th * mean_r, -corner[2])])
			for tri in [[0, 2, 1], [0, 3, 2]]:
				for k in tri:
					var v: Array = quad[k]
					var wn: Vector3 = (xform.basis * v[1]).normalized()
					var wt: Vector3 = (xform.basis * v[2]).normalized()
					st.set_normal(wn)
					st.set_tangent(Plane(wt, 1.0))
					st.set_uv(v[3])
					st.add_vertex(xform * (v[0] as Vector3))
	# Caps where the profile starts or ends off the axis.
	for end: float in [0, profile.size() - 1]:
		var p := profile[end]
		if p.x < 0.001:
			continue
		var up := 1.0 if end != 0 else -1.0
		var n := Vector3.UP * up
		for s in segments:
			var t0 := TAU * s / segments
			var t1 := TAU * (s + 1) / segments
			var pts := [Vector3(0, p.y, 0), Vector3(cos(t0) * p.x, p.y, sin(t0) * p.x), Vector3(cos(t1) * p.x, p.y, sin(t1) * p.x)]
			if up < 0.0:
				pts = [pts[0], pts[2], pts[1]]
			for q: Vector3 in pts:
				st.set_normal((xform.basis * n).normalized())
				st.set_tangent(Plane((xform.basis * Vector3.RIGHT).normalized(), 1.0))
				st.set_uv(Vector2(q.x, q.z))
				st.add_vertex(xform * q)


static func _new_tool() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Collects parts by material and builds one mesh with a surface per
## material. Usage: var m := ArchMesh.Merger.new(); m.add(mesh, xform, mat);
## ... ; m.commit().
class Merger:
	var _tools: Dictionary = {}  # Material -> SurfaceTool
	var _order: Array = []

	func tool(material: Material) -> SurfaceTool:
		if not _tools.has(material):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_tools[material] = st
			_order.append(material)
		return _tools[material]

	## Adds every surface of `mesh` (or only `surface`) under `xform`.
	func add(mesh: Mesh, xform: Transform3D, material: Material, surface := -1) -> void:
		var st := tool(material)
		var surfaces := [surface] if surface >= 0 else range(mesh.get_surface_count())
		for i: int in surfaces:
			# Unrolled vertex by vertex so indexed and plain parts can mix.
			var tmp := SurfaceTool.new()
			tmp.create_from(mesh, i)
			tmp.deindex()
			if not (tmp.commit_to_arrays()[Mesh.ARRAY_TANGENT] is PackedFloat32Array):
				tmp.generate_tangents()
			var arrays := tmp.commit_to_arrays()
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var tangents = arrays[Mesh.ARRAY_TANGENT]
			var uvs = arrays[Mesh.ARRAY_TEX_UV]
			for v in verts.size():
				st.set_normal((xform.basis * normals[v]).normalized())
				if tangents is PackedFloat32Array and tangents.size() >= (v + 1) * 4:
					var t := Vector3(tangents[v * 4], tangents[v * 4 + 1], tangents[v * 4 + 2])
					st.set_tangent(Plane((xform.basis * t).normalized(), tangents[v * 4 + 3]))
				if uvs is PackedVector2Array and uvs.size() > v:
					st.set_uv(uvs[v])
				st.add_vertex(xform * verts[v])

	## A chamfered box straight into the merge (no caching of the part).
	func box(size: Vector3, xform: Transform3D, material: Material, chamfer := 0.0, grain := 1, skip: Array = []) -> void:
		var st := tool(material)
		ArchMesh._add_box(st, st, size, xform, chamfer, grain, skip)

	func lathe(profile: PackedVector2Array, xform: Transform3D, material: Material, segments := 16, smooth := true) -> void:
		ArchMesh._add_lathe(tool(material), profile, segments, smooth, xform)

	## Raw triangles: arrays of positions, normals, uvs (and optional tangents).
	func tris(material: Material, positions: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, xform := Transform3D.IDENTITY) -> void:
		var st := tool(material)
		for i in positions.size():
			var n := (xform.basis * normals[i]).normalized()
			st.set_normal(n)
			var t := n.cross(Vector3.UP)
			if t.length_squared() < 0.01:
				t = n.cross(Vector3.BACK)
			st.set_tangent(Plane(t.normalized(), 1.0))
			st.set_uv(uvs[i])
			st.add_vertex(xform * positions[i])

	## A tube of `radius` along `points` (open ends). UV: U around, V along (m).
	func tube(points: PackedVector3Array, radius: float, xform: Transform3D, material: Material, sides := 8) -> void:
		var st := tool(material)
		var along := 0.0
		var rings: Array = []
		for i in points.size():
			var a := points[maxi(i - 1, 0)]
			var b := points[mini(i + 1, points.size() - 1)]
			var t := (b - a).normalized()
			var ref := Vector3.UP if absf(t.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
			var x := t.cross(ref).normalized()
			var y := x.cross(t).normalized()
			if i > 0:
				along += points[i].distance_to(points[i - 1])
			var ring: Array = []
			for s in sides + 1:
				var ang := TAU * s / sides
				var n := x * cos(ang) + y * sin(ang)
				ring.append([points[i] + n * radius, n, Vector2(ang * radius, along), t])
			rings.append(ring)
		for i in points.size() - 1:
			for s in sides:
				var q := [rings[i][s], rings[i][s + 1], rings[i + 1][s + 1], rings[i + 1][s]]
				for tri in [[0, 1, 2], [0, 2, 3]]:
					var p0: Vector3 = q[tri[0]][0]
					var p1: Vector3 = q[tri[1]][0]
					var p2: Vector3 = q[tri[2]][0]
					var fn: Vector3 = q[tri[0]][1]
					var order: Array = tri if (p1 - p0).cross(p2 - p0).dot(fn) < 0.0 else [tri[0], tri[2], tri[1]]
					for k: int in order:
						var v: Array = q[k]
						st.set_normal((xform.basis * (v[1] as Vector3)).normalized())
						st.set_tangent(Plane((xform.basis * (v[3] as Vector3).cross(v[1])).normalized(), 1.0))
						st.set_uv(v[2])
						st.add_vertex(xform * (v[0] as Vector3))

	func is_empty() -> bool:
		return _order.is_empty()

	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for material: Material in _order:
			var st: SurfaceTool = _tools[material]
			st.index()
			st.commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, material)
		return mesh
