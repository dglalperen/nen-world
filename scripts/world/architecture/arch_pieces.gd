class_name ArchPieces
## Visual skins for the gameplay structures. Each function returns nodes to
## add as children of the existing body, in its local space, matching its
## collision box (within a centimetre or two where anyone stands, climbs or
## grabs). Nothing here adds collision.

const NUMERALS := ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]

static var _meshes: Dictionary = {}


static func mat(name: String) -> Material:
	return ArchMaterials.get_material(name)


static func instance(mesh: Mesh, material: Material = null, box_half := Vector3.ZERO, seed := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if material:
		mi.material_override = material
	if box_half != Vector3.ZERO:
		mi.set_instance_shader_parameter(&"box_half", box_half)
	if seed != 0.0:
		mi.set_instance_shader_parameter(&"seed", seed)
	return mi


## One granite step: a dressed block for the tread and riser, and the
## coursed fill beneath it.
static func step(size: Vector3, rise: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var tread_size := Vector3(size.x, rise, size.z + 0.02)
	var tread := instance(ArchMesh.box(tread_size, 0.012, 0, [Vector3.DOWN]), mat("granite"), tread_size * 0.5)
	tread.position = Vector3(0, size.y * 0.5 - rise * 0.5, 0.01)
	out.append(tread)
	var fill_h := size.y - rise
	if fill_h > 0.01:
		var fill := instance(ArchMesh.box(Vector3(size.x, fill_h, size.z), 0.0, 1, [Vector3.UP, Vector3.DOWN]), mat("granite"))
		fill.position = Vector3(0, -size.y * 0.5 + fill_h * 0.5, 0)
		out.append(fill)
	return out


## A terrace: dry-stone retaining walls under a granite coping, paved on top.
static func terrace(size: Vector3) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var cap := minf(0.26, size.y * 0.4)
	var body_h := size.y - cap
	var body := instance(ArchMesh.box(Vector3(size.x, body_h, size.z), 0.0, 1, [Vector3.UP, Vector3.DOWN]), mat("drystone"))
	body.position.y = -size.y * 0.5 + body_h * 0.5
	out.append(body)
	var cap_size := Vector3(size.x, cap, size.z)
	var coping := instance(ArchMesh.box(cap_size, 0.015, 0, [Vector3.DOWN], true), null, cap_size * 0.5)
	coping.set_surface_override_material(0, mat("granite"))
	coping.set_surface_override_material(1, mat("granite_paving"))
	coping.position.y = size.y * 0.5 - cap * 0.5
	out.append(coping)
	return out


## A timber ramp (planks across, stringers along the sides, trestles under
## the raised part) or, when `steep`, a rough slab of rock. `xform` is the
## body's transform, to stand the trestles plumb on the ground.
static func ramp(size: Vector3, xform: Transform3D, steep: bool) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if steep:
		var slab := instance(ArchMesh.box(size, 0.05, 2), mat("rock_slab"), size * 0.5, 3.7)
		out.append(slab)
		return out
	var m := ArchMesh.Merger.new()
	m.box(size, Transform3D.IDENTITY, mat("timber"), 0.0, 2, [Vector3.UP])
	m.box(size, Transform3D.IDENTITY, mat("timber_planks"), 0.0, 0,
		[Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK])
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.1, 0.48, size.z), Transform3D(Basis.IDENTITY, Vector3(side * (size.x * 0.5 + 0.05), -0.04, 0)),
			mat("timber"), 0.012, 2)
	# Trestles: plumb posts under the stringers, tied across.
	var inv := xform.affine_inverse()
	var z := -size.z * 0.5 + 0.6
	while z < size.z * 0.5:
		var under := xform * Vector3(0, -0.28, z)
		if under.y > 0.35:
			for side: float in [-1.0, 1.0]:
				var foot := xform * Vector3(side * (size.x * 0.5 + 0.05), -0.28, z)
				var post := Transform3D(Basis.IDENTITY, Vector3(foot.x, foot.y * 0.5, foot.z))
				m.box(Vector3(0.14, foot.y, 0.14), inv * post, mat("timber"), 0.012, 1)
			var tie := Transform3D(Basis.IDENTITY, Vector3(under.x, under.y * 0.45, under.z))
			m.box(Vector3(size.x + 0.2, 0.12, 0.08), inv * tie, mat("timber"), 0.01, 0)
		z += 1.6
	out.append(instance(m.commit()))
	return out


## A training post of graded height: dry-stone body, timber cap, and a
## small board with its number carved in.
static func platform(size: Vector3, index: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var cap := 0.16
	var body_h := size.y - cap
	var body := instance(ArchMesh.box(Vector3(size.x, body_h, size.z), 0.0, 1, [Vector3.UP, Vector3.DOWN]), mat("drystone"))
	body.position.y = -size.y * 0.5 + body_h * 0.5
	out.append(body)
	var cap_size := Vector3(size.x, cap, size.z)
	var top := instance(ArchMesh.box(cap_size, 0.012, 0), mat("timber"), cap_size * 0.5, 1.3 + index)
	top.position.y = size.y * 0.5 - cap * 0.5
	out.append(top)
	var board_h := minf(0.42, size.y - 0.26)
	var board_size := Vector3(0.025, board_h, 0.34)
	var board := instance(ArchMesh.box(board_size, 0.006, 1), mat("timber_light"), board_size * 0.5, 2.1 + index)
	board.position = Vector3(size.x * 0.5 + 0.0125, size.y * 0.5 - cap - 0.05 - board_h * 0.5, 0)
	out.append(board)
	var label := ArchMaterials.carving(NUMERALS[index], board_h * 0.6 / 96.0)
	label.position = board.position + Vector3(0.014, 0, 0)
	label.rotation.y = PI * 0.5
	out.append(label)
	return out


## A wooden crate: recessed plank panels in a frame of battens with
## diagonal braces on the sides. One mesh per size, shared.
static func crate(size: float, seed: float) -> MeshInstance3D:
	var key := "crate%.3f" % size
	if not _meshes.has(key):
		var m := ArchMesh.Merger.new()
		var w := size * 0.12
		var d := size * 0.025
		var h := size * 0.5
		m.box(Vector3.ONE * (size - 2.0 * d), Transform3D.IDENTITY, mat("crate_planks"), 0.0, 1)
		for run in 3:
			var a: int = (run + 1) % 3
			var b: int = (run + 2) % 3
			for sa: float in [-1.0, 1.0]:
				for sb: float in [-1.0, 1.0]:
					var c := Vector3.ZERO
					c[a] = (h - w * 0.5) * sa
					c[b] = (h - w * 0.5) * sb
					var s := Vector3.ONE * w
					s[run] = size
					m.box(s, Transform3D(Basis.IDENTITY, c), mat("crate_frame"), w * 0.1, run)
		# Diagonal braces on the four sides.
		var inner := size - 2.0 * w
		var brace_len := inner * sqrt(2.0) + w
		for i in 4:
			var yaw := i * PI * 0.5
			var face := Basis(Vector3.UP, yaw)
			var tilt := Basis(Vector3.BACK, PI * 0.25 * (1.0 if i % 2 == 0 else -1.0))
			var xf := Transform3D(face * tilt, face * Vector3(0, 0, h - d * 0.5 - 0.002))
			m.box(Vector3(w * 0.8, brace_len, d), xf, mat("crate_frame"), w * 0.08, 1)
		_meshes[key] = m.commit()
	return instance(_meshes[key], null, Vector3.ONE * size * 0.5, seed)


## The 400 kg block: a dressed granite block with its weight carved in.
static func heavy_block(size: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var block := instance(ArchMesh.box(Vector3.ONE * size, 0.035, 1), mat("granite_object"), Vector3.ONE * size * 0.5, 5.3)
	out.append(block)
	for side: float in [1.0, -1.0]:
		var label := ArchMaterials.carving("重", size * 0.42 / 96.0, Color(0.1, 0.09, 0.08, 0.85))
		label.position = Vector3(side * (size * 0.5 + 0.003), 0.05, 0)
		label.rotation.y = PI * 0.5 * side
		out.append(label)
	return out


## Balls by weight: woven rattan, stitched leather, a carved strength stone.
static func ball(radius: float, kind: int) -> MeshInstance3D:
	var key := "ball%.3f" % radius
	if not _meshes.has(key):
		var sphere := SphereMesh.new()
		sphere.radius = radius
		sphere.height = radius * 2.0
		sphere.radial_segments = 40
		sphere.rings = 20
		_meshes[key] = sphere
	var material: Material = [mat("rattan"), mat("leather"), mat("granite_object")][kind]
	return instance(_meshes[key], material, Vector3.ZERO, 2.9 + kind)


## A training wall to grab and climb: dry stone under a crisp granite coping.
static func ledge_wall(size: Vector3) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var cap := 0.22
	var body_h := size.y - cap
	var body := instance(ArchMesh.box(Vector3(size.x, body_h, size.z), 0.0, 1, [Vector3.UP, Vector3.DOWN]), mat("drystone"))
	body.position.y = -size.y * 0.5 + body_h * 0.5
	out.append(body)
	var cap_size := Vector3(size.x, cap, size.z)
	var coping := instance(ArchMesh.box(cap_size, 0.008, 0, [Vector3.DOWN]), mat("granite"), cap_size * 0.5)
	coping.position.y = size.y * 0.5 - cap * 0.5
	out.append(coping)
	return out


## A landmark: a stone lantern tower of stacked drums, a lantern chamber
## with lattice windows near the top, and one character carved on the face
## that looks toward the centre.
static func pillar(size: Vector3, world_pos: Vector3, glyph: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var key := "pillar%s" % size
	if not _meshes.has(key):
		var m := ArchMesh.Merger.new()
		var h := size.y * 0.5
		var cuts := [0.0, 0.55, 2.1, 3.7, 5.3, 6.3, 7.35, size.y]
		for i in cuts.size() - 1:
			var y0: float = cuts[i]
			var y1: float = cuts[i + 1]
			var chamfer := 0.045 if i == 0 or i == cuts.size() - 2 else 0.028
			m.box(Vector3(size.x, y1 - y0, size.z), Transform3D(Basis.IDENTITY, Vector3(0, (y0 + y1) * 0.5 - h, 0)), mat("granite"), chamfer)
		# Lantern windows on the chamber (6.3 .. 7.35).
		var wy := (6.3 + 7.35) * 0.5 - h
		for i in 4:
			var face := Basis(Vector3.UP, i * PI * 0.5)
			var out_d := size.z * 0.5
			var paper := Transform3D(face, face * Vector3(0, wy, out_d + 0.003))
			m.box(Vector3(0.62, 0.6, 0.004), paper, mat("paper_glow"), 0.0, 1)
			for bx: float in [-0.2, 0.0, 0.2]:
				m.box(Vector3(0.035, 0.64, 0.02), Transform3D(face, face * Vector3(bx, wy, out_d + 0.012)), mat("timber_dark"), 0.0, 1)
			for by: float in [-0.1, 0.12]:
				m.box(Vector3(0.66, 0.03, 0.018), Transform3D(face, face * Vector3(0, wy + by, out_d + 0.013)), mat("timber_dark"), 0.0, 0)
			for fx: float in [-0.33, 0.33]:
				m.box(Vector3(0.045, 0.7, 0.024), Transform3D(face, face * Vector3(fx, wy, out_d + 0.012)), mat("timber_dark"), 0.0, 1)
			for fy: float in [-0.33, 0.33]:
				m.box(Vector3(0.7, 0.045, 0.024), Transform3D(face, face * Vector3(0, wy + fy, out_d + 0.012)), mat("timber_dark"), 0.0, 0)
		_meshes[key] = m.commit()
	var mi := instance(_meshes[key])
	mi.visibility_range_end = 140.0
	out.append(mi)
	# The face that looks most toward the origin.
	var to_centre := -Vector3(world_pos.x, 0, world_pos.z).normalized()
	var yaw := 0.0
	if absf(to_centre.x) > absf(to_centre.z):
		yaw = PI * 0.5 * signf(to_centre.x)
	else:
		yaw = 0.0 if to_centre.z > 0.0 else PI
	var face := Basis(Vector3.UP, yaw)
	var label := ArchMaterials.carving(glyph, 0.85 / 96.0, Color(0.08, 0.07, 0.07, 0.8))
	label.position = face * Vector3(0, 0.9, size.z * 0.5 + 0.004)
	label.rotation.y = yaw
	label.visibility_range_end = 120.0
	out.append(label)
	return out


## The long courtyard wall: clay plaster over a dry-stone footing, a dark
## timber band and a low tiled cap. Its north face (local z = -0.5) stays a
## flat plane for the writing on it.
static func courtyard_wall(size: Vector3) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var h := size.y * 0.5
	var m := ArchMesh.Merger.new()
	var base_h := 0.5
	var band_top := 1.9  # local: 3.9 m
	var band_h := 0.22
	m.box(Vector3(size.x, base_h, size.z), Transform3D(Basis.IDENTITY, Vector3(0, -h + base_h * 0.5, 0)), mat("drystone"), 0.0, 1, [Vector3.UP, Vector3.DOWN])
	var plaster_h := band_top - band_h - (-h + base_h)
	m.box(Vector3(size.x, plaster_h, size.z), Transform3D(Basis.IDENTITY, Vector3(0, -h + base_h + plaster_h * 0.5, 0)), mat("plaster"), 0.0, 1, [Vector3.UP, Vector3.DOWN])
	m.box(Vector3(size.x, band_h, size.z), Transform3D(Basis.IDENTITY, Vector3(0, band_top - band_h * 0.5, 0)), mat("timber_dark"), 0.0, 0, [Vector3.DOWN])
	# The cap: a long gentle slope to the south, barely any to the north, so
	# its top stays within a few centimetres of the wall's top (local 2.0).
	var cap_opts := {"pitch": 0.2, "tile_scale": 0.55, "soffit_depth": 0.07, "bargeboards": false}
	var south := PackedVector2Array([Vector2(0, 1.965), Vector2(0.25, 1.958), Vector2(0.5, 1.945), Vector2(0.6, 1.925),
		Vector2(0.7, 1.885), Vector2(0.78, 1.85), Vector2(0.86, 1.80)])
	var north := PackedVector2Array([Vector2(0, 1.965), Vector2(0.25, 1.96), Vector2(0.5, 1.955)])
	ArchRoof.slope(m, Transform3D.IDENTITY, size.x, south, cap_opts)
	ArchRoof.slope(m, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), size.x, north, cap_opts)
	# Ridge roll along the top.
	var ridge := PackedVector2Array([Vector2(0, -size.x * 0.5), Vector2(0.042, -size.x * 0.5), Vector2(0.042, size.x * 0.5), Vector2(0, size.x * 0.5)])
	m.lathe(ridge, Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(0, 1.972, 0)), mat("roof_tiles_plain"), 10)
	out.append(instance(m.commit()))
	return out


## The sparring mat as a dojo floor: tatami field in a timber border.
static func dojo_floor(size: Vector3) -> Array[Node3D]:
	var m := ArchMesh.Merger.new()
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var y := size.y * 0.5
	var p := PackedVector3Array([Vector3(-hx, y, -hz), Vector3(hx, y, -hz), Vector3(hx, y, hz),
		Vector3(-hx, y, -hz), Vector3(hx, y, hz), Vector3(-hx, y, hz)])
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	for v in p:
		n.append(Vector3.UP)
		uv.append(Vector2(v.x + hx, v.z + hz))
	m.tris(mat("tatami"), p, n, uv)
	m.box(size, Transform3D.IDENTITY, mat("timber_light"), 0.0, 0, [Vector3.UP, Vector3.DOWN])
	return [instance(m.commit())]
