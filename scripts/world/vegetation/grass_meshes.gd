class_name GrassMeshes
## Procedural grass and wildflower meshes for the GPU grass. Each mesh is a
## square patch of tufts on a grid (GPUs draw a few big instances far faster
## than many tiny ones); UV2 holds each tuft's grid point in the patch, which
## the shader uses as the tuft's identity. Heights are normalised (0..1, the
## shader scales them); widths are in metres. UV.y is the height along the
## blade, COLOR.a marks petals.


## A patch `size` metres wide of tufts every `spacing` metres, each with
## `blades` tapered blades of `segments` sections.
static func patch(size: float, spacing: float, blades: int, segments: int, radius: float, width: float, seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var per_side := int(round(size / spacing))
	for j in per_side:
		for i in per_side:
			var cell := Vector2((i + 0.5) * spacing, (j + 0.5) * spacing)
			_tuft(st, rng, cell, blades + rng.randi_range(-1, 1), segments, radius, width)
	st.index()
	return st.commit()


## A patch of wildflower clumps (see patch()).
static func flower_patch(size: float, spacing: float, seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var per_side := int(round(size / spacing))
	for j in per_side:
		for i in per_side:
			_flower(st, rng, Vector2((i + 0.5) * spacing, (j + 0.5) * spacing))
	st.index()
	return st.commit()


static func _tuft(st: SurfaceTool, rng: RandomNumberGenerator, cell: Vector2, blades: int, segments: int, radius: float, width: float) -> void:
	st.set_uv2(cell)
	for b in blades:
		var root := Vector2.from_angle(rng.randf() * TAU) * radius * sqrt(rng.randf())
		var facing := rng.randf() * TAU
		var across := Vector3(cos(facing), 0.0, sin(facing))
		# Each blade leans its own way (outward from the tuft, mostly); the
		# shader bends it along an arc, so COLOR.gb carries the lean.
		var out := root.normalized() if root.length() > 0.001 else Vector2.from_angle(facing)
		var lean := (out + Vector2.from_angle(rng.randf() * TAU) * 0.5).normalized() * rng.randf_range(0.08, 0.6)
		var tall := rng.randf_range(0.55, 1.0)
		var w := width * rng.randf_range(0.75, 1.25)
		var normal := across.cross(Vector3.UP).normalized()
		var colour := Color(rng.randf(), lean.x * 0.5 + 0.5, lean.y * 0.5 + 0.5, 0.0)
		var base := Vector3(root.x + cell.x, 0.0, root.y + cell.y)
		var rows := []
		for s in segments + 1:
			var t := float(s) / segments
			var centre := base + Vector3.UP * tall * t
			var half := w * 0.5 * (1.0 - pow(t, 1.15)) * (1.0 - 0.25 * t)
			rows.append([centre - across * half, centre + across * half, t * tall])
		for s in segments:
			var a: Array = rows[s]
			var b2: Array = rows[s + 1]
			var tip := s == segments - 1
			_vert(st, a[0], normal, Vector2(0.0, a[2]), colour)
			_vert(st, a[1], normal, Vector2(1.0, a[2]), colour)
			_vert(st, b2[0] if not tip else (b2[0] + b2[1]) * 0.5, normal, Vector2(0.5 if tip else 0.0, b2[2]), colour)
			if not tip:
				_vert(st, a[1], normal, Vector2(1.0, a[2]), colour)
				_vert(st, b2[1], normal, Vector2(1.0, b2[2]), colour)
				_vert(st, b2[0], normal, Vector2(0.0, b2[2]), colour)


## A small clump of wildflowers: thin stems with a flat ring of petals.
static func _flower(st: SurfaceTool, rng: RandomNumberGenerator, cell: Vector2) -> void:
	st.set_uv2(cell)
	for f in 3:
		var root := cell + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 0.08)
		var top_h := rng.randf_range(0.7, 1.0)
		var top := Vector3(root.x, top_h, root.y)
		var bottom := Vector3(root.x, 0.0, root.y)
		var n := Vector3(0, 0, 1)
		# Stem (two crossed strips).
		for axis in [Vector3(0.004, 0, 0), Vector3(0, 0, 0.004)]:
			var stem := Color(0, 0.5, 0.5, 0)
			_vert(st, bottom - axis, n, Vector2(0, 0), stem)
			_vert(st, bottom + axis, n, Vector2(1, 0), stem)
			_vert(st, top + axis, n, Vector2(1, top_h), stem)
			_vert(st, bottom - axis, n, Vector2(0, 0), stem)
			_vert(st, top + axis, n, Vector2(1, top_h), stem)
			_vert(st, top - axis, n, Vector2(0, top_h), stem)
		# Petals: a fan of triangles around the head, slightly cupped.
		var petals := 6
		var size := rng.randf_range(0.018, 0.03)
		var spin := rng.randf() * TAU
		for p in petals:
			var a0 := spin + TAU * p / petals
			var a1 := spin + TAU * (p + 0.5) / petals
			var a2 := spin + TAU * (p + 1) / petals
			var c := top + Vector3(0, 0.004, 0)
			var p0 := top + Vector3(cos(a0), 0.25, sin(a0)) * size * 0.55
			var p1 := top + Vector3(cos(a1), 0.35, sin(a1)) * size
			var p2 := top + Vector3(cos(a2), 0.25, sin(a2)) * size * 0.55
			for v in [c, p0, p1, c, p1, p2]:
				st.set_color(Color(1, 0.5, 0.5, 1))
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(0.5, top_h))
				st.add_vertex(v)


static func _vert(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, colour: Color) -> void:
	st.set_color(colour)
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)
