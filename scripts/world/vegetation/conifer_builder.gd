class_name ConiferBuilder
## Builds conifer meshes in code: a tapered bark trunk and whorls of branch
## cards textured with Poly Haven's fir / pine twig atlases (the full
## Poly Haven tree models are hundreds of MB and millions of triangles, far
## too heavy for a forest). Surface 0 is bark, surface 1 is foliage.
##
## Foliage vertex data the shaders read: COLOR.r branch phase, COLOR.g how
## far out on the branch (flutter weight), COLOR.b ambient occlusion.
## Normals are blown out from the crown's axis for soft, volumetric light.

## Twig sprites in the fir atlas (UV rects, stem at the bottom centre).
const FIR_SPRITES := [
	Rect2(0.305, 0.402, 0.34, 0.375),   # big spray
	Rect2(0.637, 0.453, 0.29, 0.37),    # big spray (trimmed off a stick)
	Rect2(0.656, 0.039, 0.285, 0.332),  # forked spray
	Rect2(0.1875, 0.047, 0.242, 0.266), # cross spray
]
const FIR_TIPS := [
	Rect2(0.496, 0.262, 0.137, 0.141),
	Rect2(0.539, 0.098, 0.051, 0.133),
]
## Pine atlas: an upright needle tuft and a sideways one (base at left).
const PINE_UPRIGHT := Rect2(0.035, 0.047, 0.184, 0.398)
const PINE_SIDEWAYS := Rect2(0.652, 0.344, 0.285, 0.176)


## A fir or spruce. `lod` 0 is full detail, 1 mid distance, 2 far.
## spec: height, crown_base (0..1), radius (crown radius / height),
## whorl (spacing, m), branches (per whorl), droop, seed.
static func fir(spec: Dictionary, lod: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.seed
	var height: float = spec.height
	var crown_base: float = spec.crown_base * height
	var radius: float = spec.radius * height
	var spacing: float = spec.whorl * [1.0, 1.6, 4.4][lod]
	var branches: int = maxi(3, spec.branches - [0, 0, 3][lod])
	var widen: float = [1.0, 1.25, 1.8][lod]
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)

	var trunk_top := height * 0.93
	var trunk_base_r := height * 0.017 + 0.06
	_trunk(bark, trunk_top, trunk_base_r, [8, 5, 3][lod], [1.7, 4.0, 40.0][lod])

	var crown_centre := crown_base + (height - crown_base) * 0.35
	var y := height - 0.25 * spacing
	var whorl_index := 0
	while y > crown_base:
		var u := (y - crown_base) / (height - crown_base)  # 0 bottom .. 1 top
		var profile := pow(1.0 - u, 0.92)
		var base_len := radius * profile * rng.randf_range(0.85, 1.1) + 0.25
		var offset := rng.randf() * TAU
		var n := branches if u < 0.85 else maxi(3, branches - 2)
		for b in n:
			var yaw := offset + TAU * b / n + rng.randf_range(-0.3, 0.3)
			var length := base_len * rng.randf_range(0.8, 1.08)
			var pitch := lerpf(-0.32, 0.28, u) + rng.randf_range(-0.12, 0.12)
			var dir := Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch))
			var start := Vector3(cos(yaw), 0.0, sin(yaw)) * _trunk_radius(y, trunk_top, trunk_base_r) * 0.6 + Vector3.UP * y
			var droop := lerpf(0.32, 0.08, u) + rng.randf_range(0.0, 0.1)
			var sprite: Rect2 = FIR_SPRITES[rng.randi() % FIR_SPRITES.size()]
			var width := length * 0.95 * widen * rng.randf_range(0.85, 1.1)
			var phase := rng.randf()
			var segs: int = [2, 1, 1][lod]
			_card(leaves, start, dir, length, width, rng.randf_range(-0.35, 0.35), droop, sprite, segs, phase, crown_centre, radius)
			if lod < 1:
				# A second, steeper card makes the spray read from the side.
				var roll := rng.randf_range(1.05, 1.35) * (1.0 if rng.randf() < 0.5 else -1.0)
				_card(leaves, start + dir * length * 0.12, dir, length * 0.85, width * 0.7, roll, droop * 0.8, FIR_SPRITES[rng.randi() % FIR_SPRITES.size()], segs, phase, crown_centre, radius)
		whorl_index += 1
		y -= spacing * rng.randf_range(0.85, 1.15)
	# Leader and top tuft.
	var tip_len := height * 0.08 + 0.4
	for k in [0, 1, 2] if lod == 0 else [0, 1]:
		var yaw: float = k * PI / (3.0 if lod == 0 else 2.0)
		var side := Vector3(cos(yaw), 0, sin(yaw))
		# A slim shoot (a wide spray up here reads as a knob from afar).
		_upright(leaves, Vector3.UP * (height - tip_len * 1.1), tip_len * 1.15, tip_len * 0.42 * sqrt(widen), side, FIR_TIPS[1], rng.randf(), crown_centre, radius)
	return _commit(bark, leaves)


## A Scots-pine-like tree: tall bare trunk, rounded crown of needle tufts.
static func pine(spec: Dictionary, lod: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.seed
	var height: float = spec.height
	var crown_base: float = spec.crown_base * height
	var radius: float = spec.radius * height
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_top := height * 0.9
	var trunk_base_r := height * 0.019 + 0.05
	_trunk(bark, trunk_top, trunk_base_r, [8, 5, 3][lod], [1.7, 4.0, 40.0][lod])
	var crown_centre := lerpf(crown_base, height, 0.5)
	var clusters: int = [58, 26, 11][lod]
	var tufts: int = [8, 5, 3][lod]
	var size_scale: float = [1.0, 1.3, 1.8][lod]
	for c in clusters:
		var u := rng.randf()
		var y := lerpf(crown_base, height * 0.97, pow(u, 0.8))
		var v := (y - crown_base) / (height - crown_base)
		var reach := radius * sin(PI * clampf(v * 0.85 + 0.12, 0.0, 1.0)) * rng.randf_range(0.35, 1.0)
		var yaw := rng.randf() * TAU
		var tip := Vector3(cos(yaw) * reach, y + reach * 0.25, sin(yaw) * reach)
		var start := Vector3(0, y - reach * 0.15, 0)
		if lod < 2 and c % 2 == 0:
			_limb(bark, start, tip, 0.035 + 0.03 * (1.0 - v), [4, 3, 3][lod])
		# A rosette of needle tufts around the limb's end.
		var cluster_r := (1.0 + 0.45 * rng.randf()) * height / 15.0 * size_scale
		for k in tufts:
			var a := yaw + TAU * k / tufts + rng.randf_range(-0.4, 0.4)
			var out := Vector3(cos(a), rng.randf_range(0.35, 0.9), sin(a)).normalized()
			var sprite := PINE_UPRIGHT if k % 2 == 0 else PINE_SIDEWAYS
			_card(leaves, tip - out * cluster_r * 0.25, out, cluster_r, cluster_r * 0.75, rng.randf_range(-0.6, 0.6), 0.05, sprite, 1, rng.randf(), crown_centre, radius, sprite == PINE_SIDEWAYS)
		# Fill the inside of the rosette with a flat upward tuft.
		_card(leaves, tip - Vector3(0, cluster_r * 0.1, 0), Vector3(cos(yaw), 0.15, sin(yaw)).normalized(), cluster_r * 0.9, cluster_r * 1.1, 1.5, 0.0, PINE_UPRIGHT, 1, rng.randf(), crown_centre, radius)
	return _commit(bark, leaves)


## A solid, untextured stand-in that only casts the tree's shadow: stacked
## cones for a fir, a trunk and a rounded crown for a pine. Opaque, so the
## shadow pass skips the alpha test that makes card foliage expensive there.
static func shadow_proxy(spec: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var height: float = spec.height
	var crown_base: float = spec.crown_base * height
	var radius: float = spec.radius * height
	_trunk(st, height * 0.9, height * 0.017 + 0.06, 5, height)
	if spec.kind == "fir":
		var tiers := 4
		for k in tiers:
			var y0 := lerpf(crown_base, height * 0.9, float(k) / tiers)
			var y1 := minf(y0 + (height - crown_base) * 0.42, height)
			var u := (y0 - crown_base) / (height - crown_base)
			_cone(st, y0, y1, radius * pow(1.0 - u, 0.92) * 0.85, 7)
	else:
		var mid := lerpf(crown_base, height, 0.55)
		_cone(st, crown_base + 0.5, mid + 0.3, radius * 0.8, 7, true)
		_cone(st, mid - 0.3, height, radius * 0.8, 7)
	st.index()
	return st.commit()


static func _cone(st: SurfaceTool, y0: float, y1: float, r: float, sides: int, inverted := false) -> void:
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		var p0 := Vector3(cos(a0) * r, y1 if inverted else y0, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, y1 if inverted else y0, sin(a1) * r)
		var apex := Vector3(0, y0 if inverted else y1, 0)
		var base_c := Vector3(0, y1 if inverted else y0, 0)
		for v in [p0, apex, p1, p0, p1, base_c]:
			st.set_color(Color(0, 0, 1, 1))
			st.set_normal((v - Vector3(0, (y0 + y1) * 0.5, 0)).normalized())
			st.set_uv(Vector2.ZERO)
			st.add_vertex(v)


## Crossed vertical quads for the far impostor: `quads` planes through the
## axis, `width` wide and `height` tall, UV over the whole baked texture.
static func impostor(width: float, height: float, quads: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in quads:
		var a := PI * q / quads
		var side := Vector3(cos(a), 0, sin(a))
		var corners := [[-1.0, 0.0], [1.0, 0.0], [1.0, 1.0], [-1.0, 1.0]]
		for idx in [0, 1, 2, 0, 2, 3]:
			var c: Array = corners[idx]
			var p: Vector3 = side * c[0] * width * 0.5 + Vector3.UP * c[1] * height
			# Cylinder-ish normals, tilted up: soft light like the real crown.
			var n: Vector3 = (side * c[0] * 0.8 + Vector3.UP * 0.45).normalized()
			st.set_color(Color(0, c[1], 1, 1))
			st.set_normal(n)
			st.set_uv(Vector2((c[0] + 1.0) * 0.5, 1.0 - c[1]))
			st.add_vertex(p)
	st.index()
	return st.commit()


static func _trunk_radius(y: float, top: float, base_r: float) -> float:
	var t := clampf(y / top, 0.0, 1.0)
	var flare := 1.0 + 0.45 * exp(-y * 2.2)
	return maxf(base_r * pow(1.0 - t, 0.75) * flare, 0.015)


static func _trunk(st: SurfaceTool, top: float, base_r: float, sides: int, ring_step: float) -> void:
	var rings := maxi(2, int(ceil(top / ring_step)) + 1)
	var heights := [-0.4]
	for i in range(1, rings):
		heights.append(top * float(i) / (rings - 1))
	for i in heights.size() - 1:
		var y0: float = heights[i]
		var y1: float = heights[i + 1]
		var r0 := _trunk_radius(maxf(y0, 0.0), top, base_r)
		var r1 := _trunk_radius(y1, top, base_r)
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var u0 := 2.0 * s / sides
			var u1 := 2.0 * (s + 1) / sides
			var quad := [
				[Vector3(cos(a0) * r0, y0, sin(a0) * r0), Vector2(u0, -y0 / 1.6), a0],
				[Vector3(cos(a1) * r0, y0, sin(a1) * r0), Vector2(u1, -y0 / 1.6), a1],
				[Vector3(cos(a1) * r1, y1, sin(a1) * r1), Vector2(u1, -y1 / 1.6), a1],
				[Vector3(cos(a0) * r1, y1, sin(a0) * r1), Vector2(u0, -y1 / 1.6), a0],
			]
			for idx in [0, 2, 1, 0, 3, 2]:
				var q: Array = quad[idx]
				st.set_color(Color(0, 0, 1, 1))
				st.set_normal(Vector3(cos(q[2]), 0.0, sin(q[2])))
				st.set_uv(q[1])
				st.add_vertex(q[0])


## A thin bark cylinder from a to b (pine limbs).
static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, r: float, sides: int) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.UP).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	var other := axis.cross(side)
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		var n0 := side * cos(a0) + other * sin(a0)
		var n1 := side * cos(a1) + other * sin(a1)
		var len_ := a.distance_to(b)
		var verts := [[a + n0 * r, n0, Vector2(0, 0)], [a + n1 * r, n1, Vector2(0.3, 0)], [b + n1 * r * 0.4, n1, Vector2(0.3, len_ / 1.6)], [b + n0 * r * 0.4, n0, Vector2(0, len_ / 1.6)]]
		for idx in [0, 1, 2, 0, 2, 3]:
			var v: Array = verts[idx]
			st.set_color(Color(0, 0, 0.8, 1))
			st.set_normal(v[1])
			st.set_uv(v[2])
			st.add_vertex(v[0])


## A branch card: from `start` along `dir`, drooping, rolled about its axis.
static func _card(st: SurfaceTool, start: Vector3, dir: Vector3, length: float, width: float, roll: float, droop: float, sprite: Rect2, segs: int, phase: float, crown_centre: float, crown_radius: float, sideways := false) -> void:
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.05:
		side = Vector3.RIGHT
	side = side.normalized().rotated(dir, roll)
	var rows := []
	for s in segs + 1:
		var t := float(s) / segs
		var p := start + dir * length * t + Vector3.DOWN * droop * length * t * t
		var half := width * 0.5 * lerpf(0.75, 1.0, t)
		rows.append([p - side * half, p + side * half, t])
	for s in segs:
		var r0: Array = rows[s]
		var r1: Array = rows[s + 1]
		var corners := [[r0[0], 0.0, r0[2]], [r0[1], 1.0, r0[2]], [r1[1], 1.0, r1[2]], [r1[0], 0.0, r1[2]]]
		for idx in [0, 1, 2, 0, 2, 3]:
			var c: Array = corners[idx]
			var p: Vector3 = c[0]
			var uv: Vector2
			if sideways:
				# Base at the left edge of the sprite, tip at the right.
				uv = Vector2(sprite.position.x + sprite.size.x * c[2], sprite.end.y - sprite.size.y * c[1])
			else:
				uv = Vector2(sprite.position.x + sprite.size.x * c[1], sprite.end.y - sprite.size.y * c[2])
			_leaf_vertex(st, p, uv, phase, c[2], crown_centre, crown_radius)


## An upright card (leader / top tuft).
static func _upright(st: SurfaceTool, base: Vector3, length: float, width: float, side: Vector3, sprite: Rect2, phase: float, crown_centre: float, crown_radius: float) -> void:
	var corners := [[base - side * width * 0.5, 0.0, 0.0], [base + side * width * 0.5, 1.0, 0.0], [base + side * width * 0.5 + Vector3.UP * length, 1.0, 1.0], [base - side * width * 0.5 + Vector3.UP * length, 0.0, 1.0]]
	for idx in [0, 1, 2, 0, 2, 3]:
		var c: Array = corners[idx]
		var uv := Vector2(sprite.position.x + sprite.size.x * c[1], sprite.end.y - sprite.size.y * c[2])
		_leaf_vertex(st, c[0], uv, phase, c[2], crown_centre, crown_radius)


static func _leaf_vertex(st: SurfaceTool, p: Vector3, uv: Vector2, phase: float, along: float, crown_centre: float, crown_radius: float) -> void:
	var out := Vector3(p.x, (p.y - crown_centre) * 0.45 + crown_radius * 0.35, p.z)
	var n := out.normalized() if out.length() > 0.001 else Vector3.UP
	# Darker deep inside and low in the crown.
	var radial := Vector2(p.x, p.z).length() / maxf(crown_radius, 0.1)
	var ao := clampf(0.4 + 0.45 * radial + 0.25 * along, 0.35, 1.0)
	st.set_color(Color(phase, along, ao, 1.0))
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)


static func _commit(bark: SurfaceTool, leaves: SurfaceTool) -> ArrayMesh:
	bark.index()
	bark.generate_tangents()
	var mesh := bark.commit()
	leaves.index()
	leaves.generate_tangents()
	return leaves.commit(mesh)
