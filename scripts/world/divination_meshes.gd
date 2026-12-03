class_name DivinationMeshes
extends RefCounted
## Procedural meshes for the water divination station: surfaces of revolution
## (the glass, the water), the floating leaf and the crystal grains.
##
## Godot treats a triangle as front-facing when (b - a) x (c - a) points away
## from its normal, so every triangle goes through `_tri`, which orders the
## corners against the normal it is meant to face.


## A surface of revolution around +Y from a profile of (radius, height) points.
## Normals are smoothed along the profile except at indices listed in `creases`
## (the profile point is duplicated there so each side keeps its own normal).
## UV.x runs around the axis, UV.y along the profile (0..1 by arc length).
static func lathe(profile: PackedVector2Array, segments: int, creases: PackedInt32Array = PackedInt32Array()) -> ArrayMesh:
	# Split the profile into runs between creases so normals don't smear over hard edges.
	var runs: Array[PackedVector2Array] = []
	var run := PackedVector2Array()
	for i in profile.size():
		run.append(profile[i])
		if i in creases and i > 0 and i < profile.size() - 1:
			runs.append(run)
			run = PackedVector2Array([profile[i]])
	runs.append(run)

	var total := 0.0
	for i in range(1, profile.size()):
		total += profile[i].distance_to(profile[i - 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var travelled := 0.0
	for points in runs:
		var normals := _profile_normals(points)
		var v := PackedFloat32Array()
		for i in points.size():
			if i > 0:
				travelled += points[i].distance_to(points[i - 1])
			v.append(travelled / maxf(total, 1e-6))
		for i in points.size() - 1:
			for s in segments:
				var a0 := TAU * s / segments
				var a1 := TAU * (s + 1) / segments
				var p00 := _ring(points[i], a0)
				var p01 := _ring(points[i], a1)
				var p10 := _ring(points[i + 1], a0)
				var p11 := _ring(points[i + 1], a1)
				var n00 := _ring_normal(normals[i], a0)
				var n01 := _ring_normal(normals[i], a1)
				var n10 := _ring_normal(normals[i + 1], a0)
				var n11 := _ring_normal(normals[i + 1], a1)
				var u0 := float(s) / segments
				var u1 := float(s + 1) / segments
				var face := (n00 + n01 + n10 + n11).normalized()
				_tri_full(st, [p00, p10, p11], [n00, n10, n11], [Vector2(u0, v[i]), Vector2(u0, v[i + 1]), Vector2(u1, v[i + 1])], face)
				_tri_full(st, [p00, p11, p01], [n00, n11, n01], [Vector2(u0, v[i]), Vector2(u1, v[i + 1]), Vector2(u1, v[i])], face)
	return st.commit()


## The water body as rings the shader reshapes: every vertex carries its
## direction around the axis in VERTEX.xz (unit length), how far out it sits in
## UV.x (0 axis .. 1 wall) and in UV2.x whether it follows the surface (1) or
## stays on the glass floor (0). The shader turns that into the real shape for
## the current level, taper, meniscus and ripples.
static func water_body(segments: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Ring fractions packed toward the wall, where the meniscus curves.
	var fractions := PackedFloat32Array()
	for r in rings + 1:
		var k := float(r) / rings
		fractions.append(1.0 - pow(1.0 - k, 2.2))
	for s in segments:
		var a0 := TAU * s / segments
		var a1 := TAU * (s + 1) / segments
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		# Side wall: bottom (role 0) to surface (role 1), facing outward.
		_water_quad(st, d0, d1, 1.0, 1.0, 0.0, 1.0, (d0 + d1).normalized())
		# Surface cap and floor cap, ring by ring from the axis out.
		for r in rings:
			var f0 := fractions[r]
			var f1 := fractions[r + 1]
			_water_cap(st, d0, d1, f0, f1, 1.0, Vector3.UP)
			_water_cap(st, d0, d1, f0, f1, 0.0, Vector3.DOWN)
	return st.commit()


## A leaf about `length` long: pointed oval outline, a raised midrib, edges
## curling up a little like a real leaf floating on water. UV.x runs base to
## tip, UV.y across (0.5 on the midrib). Double sided via the shader.
static func leaf(length: float, width: float, columns: int = 14, rows: int = 6) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array[PackedVector3Array] = []
	var uvs: Array[PackedVector2Array] = []
	for c in columns + 1:
		var t := float(c) / columns
		# Outline: rounded base, widest at ~40%, drawn out to a fine tip.
		var half := width * 0.5 * pow(sin(PI * pow(t, 0.8)), 0.85) * (1.0 - 0.15 * t)
		var line := PackedVector3Array()
		var uv_line := PackedVector2Array()
		for r in rows * 2 + 1:
			var across := float(r) / (rows * 2) * 2.0 - 1.0
			var x := (t - 0.5) * length
			var z := across * half
			# Edges curl up; the tip droops slightly; the midrib is a shallow ridge.
			var y := 0.18 * width * across * across + 0.002 * sin(PI * t) - 0.06 * width * t * t
			y += 0.0006 * (1.0 - absf(across)) * (1.0 - t)
			line.append(Vector3(x, y, z))
			uv_line.append(Vector2(t, across * 0.5 + 0.5))
		grid.append(line)
		uvs.append(uv_line)
	for c in columns:
		for r in rows * 2:
			var a := grid[c][r]
			var b := grid[c + 1][r]
			var cc := grid[c + 1][r + 1]
			var d := grid[c][r + 1]
			var n := (b - a).cross(d - a).normalized()
			if n.y < 0.0:
				n = -n
			_tri_full(st, [a, b, cc], [n, n, n], [uvs[c][r], uvs[c + 1][r], uvs[c + 1][r + 1]], n)
			_tri_full(st, [a, cc, d], [n, n, n], [uvs[c][r], uvs[c + 1][r + 1], uvs[c][r + 1]], n)
	st.generate_normals()
	return st.commit()


## A small elongated octahedron: a crystal grain.
static func crystal(radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0, height * 0.5, 0)
	var bottom := Vector3(0, -height * 0.5, 0)
	var ring: Array[Vector3] = []
	for i in 5:
		var a := TAU * i / 5.0
		ring.append(Vector3(cos(a) * radius, height * 0.08 * (1 if i % 2 == 0 else -1), sin(a) * radius))
	for i in 5:
		var p := ring[i]
		var q := ring[(i + 1) % 5]
		var n_top := (p - top).cross(q - top).normalized()
		if n_top.dot((p + q + top) / 3.0) < 0.0:
			n_top = -n_top
		_tri_full(st, [top, p, q], [n_top, n_top, n_top], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], n_top)
		var n_bot := (q - bottom).cross(p - bottom).normalized()
		if n_bot.dot((p + q + bottom) / 3.0) < 0.0:
			n_bot = -n_bot
		_tri_full(st, [bottom, q, p], [n_bot, n_bot, n_bot], [Vector2.ONE, Vector2.ONE, Vector2.ONE], n_bot)
	return st.commit()


## A flat disc (for the spilled-water pool and the coaster). UV centred on 0.5.
static func disc(radius: float, segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in segments:
		var a0 := TAU * s / segments
		var a1 := TAU * (s + 1) / segments
		var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
		_tri_full(st, [Vector3.ZERO, p0, p1], [Vector3.UP, Vector3.UP, Vector3.UP],
			[Vector2(0.5, 0.5), Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5), Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5)], Vector3.UP)
	return st.commit()


# --- Helpers ---------------------------------------------------------------------

static func _ring(p: Vector2, angle: float) -> Vector3:
	return Vector3(cos(angle) * p.x, p.y, sin(angle) * p.x)


static func _ring_normal(n: Vector2, angle: float) -> Vector3:
	return Vector3(cos(angle) * n.x, n.y, sin(angle) * n.x).normalized()


## Per-point profile normals: the tangent turned to the outside of the profile's
## travel direction, averaged over the two neighbouring segments.
static func _profile_normals(points: PackedVector2Array) -> PackedVector2Array:
	var normals := PackedVector2Array()
	for i in points.size():
		var before := points[i] - points[maxi(i - 1, 0)]
		var after := points[mini(i + 1, points.size() - 1)] - points[i]
		var tangent := (before.normalized() + after.normalized())
		if tangent.length_squared() < 1e-8:
			tangent = after if after.length_squared() > 0.0 else before
		tangent = tangent.normalized()
		normals.append(Vector2(tangent.y, -tangent.x))
	return normals


static func _water_quad(st: SurfaceTool, d0: Vector3, d1: Vector3, f0: float, f1: float, role0: float, role1: float, face: Vector3) -> void:
	# Two corners on the floor (role0), two on the surface (role1), all at the wall.
	var a := [d0, d0 + Vector3.UP * 0.001, d1 + Vector3.UP * 0.001, d1]
	var roles := [role0, role1, role1, role0]
	var fs := [f0, f0, f1, f1]
	var corners: Array = []
	for i in 4:
		corners.append([Vector3(a[i].x, a[i].y, a[i].z), Vector2(fs[i], 0.0), Vector2(roles[i], 0.0)])
	_water_tri(st, corners[0], corners[1], corners[2], face, Vector3(0, 0.5, 0))
	_water_tri(st, corners[0], corners[2], corners[3], face, Vector3(0, 0.5, 0))


static func _water_cap(st: SurfaceTool, d0: Vector3, d1: Vector3, f0: float, f1: float, role: float, face: Vector3) -> void:
	# Winding is judged on a stand-in shape (unit directions scaled by the ring
	# fraction, at the role's height); the shader moves the real vertices.
	var y := role
	var c00 := [d0, Vector2(f0, 0.0), Vector2(role, 0.0), d0 * f0 + Vector3.UP * y]
	var c01 := [d1, Vector2(f0, 0.0), Vector2(role, 0.0), d1 * f0 + Vector3.UP * y]
	var c10 := [d0, Vector2(f1, 0.0), Vector2(role, 0.0), d0 * f1 + Vector3.UP * y]
	var c11 := [d1, Vector2(f1, 0.0), Vector2(role, 0.0), d1 * f1 + Vector3.UP * y]
	_cap_tri(st, c00, c10, c11, face)
	if f0 > 0.0001:
		_cap_tri(st, c00, c11, c01, face)


static func _cap_tri(st: SurfaceTool, a: Array, b: Array, c: Array, face: Vector3) -> void:
	var pa: Vector3 = a[3]
	var pb: Vector3 = b[3]
	var pc: Vector3 = c[3]
	var corners := [a, b, c]
	if (pb - pa).cross(pc - pa).dot(face) > 0.0:
		corners = [a, c, b]
	for corner: Array in corners:
		st.set_normal(face)
		st.set_uv(corner[1])
		st.set_uv2(corner[2])
		st.add_vertex(corner[0])


static func _water_tri(st: SurfaceTool, a: Array, b: Array, c: Array, face: Vector3, _centre: Vector3) -> void:
	# Stand-in positions: role lifts the vertex so the side wall has height.
	var pa: Vector3 = a[0] + Vector3.UP * (a[2] as Vector2).x
	var pb: Vector3 = b[0] + Vector3.UP * (b[2] as Vector2).x
	var pc: Vector3 = c[0] + Vector3.UP * (c[2] as Vector2).x
	var corners := [a, b, c]
	if (pb - pa).cross(pc - pa).dot(face) > 0.0:
		corners = [a, c, b]
	for corner: Array in corners:
		st.set_normal(face)
		st.set_uv(corner[1])
		st.set_uv2(corner[2])
		var p: Vector3 = corner[0]
		st.add_vertex(Vector3(p.x, 0.0, p.z))


## Adds a triangle facing `face`, swapping two corners if needed.
static func _tri_full(st: SurfaceTool, p: Array, n: Array, uv: Array, face: Vector3) -> void:
	var order := [0, 1, 2]
	if ((p[1] as Vector3) - (p[0] as Vector3)).cross((p[2] as Vector3) - (p[0] as Vector3)).dot(face) > 0.0:
		order = [0, 2, 1]
	for i: int in order:
		st.set_normal(n[i])
		st.set_uv(uv[i])
		st.add_vertex(p[i])
