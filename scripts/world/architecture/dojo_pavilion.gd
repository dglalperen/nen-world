class_name DojoPavilion
extends Node3D
## The open dojo pavilion over the sparring mat: eight timber posts on stone
## footings outside the mat, tie beams, a sweeping tiled gable roof with
## exposed rafters, plastered gables with timber framing, a name board on the
## west gable, and a paved band with a gravel drip line around it.
##
## Only the posts are solid (layer 1). The roof and beams have no collision,
## so the camera's spring arm never snaps in under the eaves. Local origin:
## the centre of the mat, on the ground.

## Posts stand this far from the centre on both axes (x and z).
const SPAN := 6.3
const POST_TOP := 5.0
const POST := 0.28
## Roof: horizontal distance from the ridge to the eave, the ridge height and
## the slope at the ridge and at the eave (rise per metre).
const EAVE_D := 7.6
const RIDGE_Y := 9.07
const SLOPE_TOP := 0.68
const SLOPE_EAVE := 0.36
const ROOF_WIDTH := 15.2
const SOFFIT := 0.24
const NAME := "錬心館"


static func post_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for px: float in [-SPAN, 0.0, SPAN]:
		for pz: float in [-SPAN, 0.0, SPAN]:
			if px == 0.0 and pz == 0.0:
				continue
			out.append(Vector2(px, pz))
	return out


func _ready() -> void:
	_build_posts()
	_build_frame()
	_build_roof()
	_build_ground()


func _mat(name: String) -> Material:
	return ArchMaterials.get_material(name)


func _build_posts() -> void:
	var footing := ArchMesh.lathe(PackedVector2Array([Vector2(0, -0.04), Vector2(0.34, -0.04), Vector2(0.35, 0.04),
		Vector2(0.31, 0.12), Vector2(0.2, 0.15), Vector2(0, 0.15)]), 9, false)
	var post_size := Vector3(POST, POST_TOP - 0.15, POST)
	var post_mesh := ArchMesh.box(post_size, 0.025, 1, [Vector3.DOWN])
	var i := 0
	for p: Vector2 in post_positions():
		i += 1
		var body := StaticBody3D.new()
		body.name = "Post%d" % i
		body.position = Vector3(p.x, 0, p.y)
		body.add_to_group(&"arch_solid")
		body.set_meta("surface", "wood")
		add_child(body)
		var stone := ArchPieces.instance(footing, _mat("granite"))
		stone.rotation.y = i * 0.7
		body.add_child(stone)
		var post := ArchPieces.instance(post_mesh, _mat("timber"), post_size * 0.5, 0.31 * i)
		post.position.y = 0.15 + post_size.y * 0.5
		body.add_child(post)
		var shape := BoxShape3D.new()
		shape.size = Vector3(POST, POST_TOP, POST)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position.y = POST_TOP * 0.5
		body.add_child(collision)


func _build_frame() -> void:
	var m := ArchMesh.Merger.new()
	var wood := _mat("timber")
	var dark := _mat("timber_dark")
	var span2 := SPAN * 2.0
	# Through-ties (nuki) at 3.3 m on all four sides, ends wedged past the posts.
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(span2 + 0.6, 0.2, 0.1), _at(0, 3.3, s * SPAN), wood, 0.012, 0)
		m.box(Vector3(0.1, 0.2, span2 + 0.6), _at(s * SPAN, 3.3, 0), wood, 0.012, 2)
		for e: float in [-1.0, 1.0]:
			m.box(Vector3(0.05, 0.26, 0.14), _at(e * (SPAN + 0.27), 3.3, s * SPAN), dark, 0.008, 1)
			m.box(Vector3(0.14, 0.26, 0.05), _at(s * SPAN, 3.3, e * (SPAN + 0.27)), dark, 0.008, 1)
	# Cross beams (N-S) at each post row, under the eave beams.
	for x: float in [-SPAN, 0.0, SPAN]:
		m.box(Vector3(0.26, 0.32, span2 + 0.3), _at(x, POST_TOP - 0.16, 0), wood, 0.015, 2)
	# Eave beams (E-W) on the post tops, reaching out under the gables.
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(ROOF_WIDTH - 0.7, 0.3, 0.26), _at(0, POST_TOP + 0.15, s * SPAN), wood, 0.015, 0)
		# Bracket blocks on each post top.
		for x: float in [-SPAN, 0.0, SPAN]:
			m.box(Vector3(0.36, 0.12, 0.36), _at(x, POST_TOP + 0.36, s * SPAN), dark, 0.01, 1)
	# King posts and struts up to the purlins, purlins along the roof.
	var ridge_under := RIDGE_Y - SOFFIT - 0.1
	var mid_d := SPAN * 0.5
	var mid_under := ArchRoof.sweep_y(RIDGE_Y, EAVE_D, SLOPE_TOP, SLOPE_EAVE, mid_d) - SOFFIT - 0.1
	m.box(Vector3(ROOF_WIDTH - 0.7, 0.3, 0.26), _at(0, ridge_under - 0.15, 0), wood, 0.015, 0)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(ROOF_WIDTH - 0.7, 0.24, 0.2), _at(0, mid_under - 0.12, s * mid_d), wood, 0.012, 0)
	for x: float in [-SPAN, 0.0, SPAN]:
		var kp_h := ridge_under - 0.3 - POST_TOP
		m.box(Vector3(0.22, kp_h, 0.22), _at(x, POST_TOP + kp_h * 0.5, 0), wood, 0.015, 1)
		for s: float in [-1.0, 1.0]:
			var st_h := mid_under - 0.24 - POST_TOP
			m.box(Vector3(0.18, st_h, 0.18), _at(x, POST_TOP + st_h * 0.5, s * mid_d), wood, 0.012, 1)
		# A collar tie across at mid height.
		m.box(Vector3(0.14, 0.2, SPAN + 0.3), _at(x, (POST_TOP + mid_under) * 0.5, 0), wood, 0.01, 2)
	# Plastered gable infill at both ends, between the cross beam and the roof.
	for s: float in [-1.0, 1.0]:
		_gable_wall(m, s * SPAN)
	add_child(ArchPieces.instance(m.commit()))
	_name_board()


func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


func _gable_wall(m: ArchMesh.Merger, x: float) -> void:
	var plaster := _mat("plaster_white")
	var samples := 24
	for face: float in [-1.0, 1.0]:
		var fx := x + face * 0.045
		var n := Vector3.RIGHT * face
		var pos := PackedVector3Array()
		var nrm := PackedVector3Array()
		var uvs := PackedVector2Array()
		for i in samples:
			var z0 := -SPAN + 2.0 * SPAN * i / samples
			var z1 := -SPAN + 2.0 * SPAN * (i + 1) / samples
			var t0 := ArchRoof.sweep_y(RIDGE_Y, EAVE_D, SLOPE_TOP, SLOPE_EAVE, absf(z0)) - SOFFIT - 0.1
			var t1 := ArchRoof.sweep_y(RIDGE_Y, EAVE_D, SLOPE_TOP, SLOPE_EAVE, absf(z1)) - SOFFIT - 0.1
			var quad := [Vector3(fx, POST_TOP, z0), Vector3(fx, POST_TOP, z1), Vector3(fx, t1, z1), Vector3(fx, t0, z0)]
			var tris := [[0, 1, 2], [0, 2, 3]]
			for tri in tris:
				var a: Vector3 = quad[tri[0]]
				var b: Vector3 = quad[tri[1]]
				var c: Vector3 = quad[tri[2]]
				var order: Array = tri if (b - a).cross(c - a).dot(n) < 0.0 else [tri[0], tri[2], tri[1]]
				for k: int in order:
					var v: Vector3 = quad[k]
					pos.append(v)
					nrm.append(n)
					uvs.append(Vector2(v.z, -v.y))
		m.tris(plaster, pos, nrm, uvs)


func _name_board() -> void:
	# A dark board with pale gilded characters under the west gable's apex.
	var board := Node3D.new()
	board.name = "NameBoard"
	board.position = Vector3(-SPAN - 0.17, 6.75, 0)
	board.rotation.y = -PI * 0.5
	add_child(board)
	var frame_size := Vector3(0.68, 1.62, 0.08)
	board.add_child(ArchPieces.instance(ArchMesh.box(frame_size, 0.015, 1), _mat("timber_dark"), frame_size * 0.5, 4.4))
	var label := ArchMaterials.carving(NAME, 0.4 / 96.0, Color(0.86, 0.74, 0.46), true)
	label.position.z = 0.045
	label.line_spacing = -18.0
	board.add_child(label)


func _build_roof() -> void:
	var m := ArchMesh.Merger.new()
	var curve := ArchRoof.sweep(RIDGE_Y, EAVE_D, SLOPE_TOP, SLOPE_EAVE, 18)
	var opts := {"soffit_depth": SOFFIT, "rafter_spacing": 0.5}
	ArchRoof.slope(m, Transform3D.IDENTITY, ROOF_WIDTH, curve, opts)
	ArchRoof.slope(m, Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), ROOF_WIDTH, curve, opts)
	# Ridge: a stacked ridge of tiles, a roll on top, crest blocks at the ends.
	var plain := _mat("roof_tiles_plain")
	m.box(Vector3(ROOF_WIDTH + 0.1, 0.34, 0.5), _at(0, RIDGE_Y + 0.1, 0), plain, 0.02, 0)
	m.box(Vector3(ROOF_WIDTH + 0.14, 0.05, 0.54), _at(0, RIDGE_Y + 0.29, 0), _mat("plaster_white"), 0.0, 0)
	var roll := PackedVector2Array([Vector2(0, -ROOF_WIDTH * 0.5 - 0.05), Vector2(0.17, -ROOF_WIDTH * 0.5 - 0.05),
		Vector2(0.17, ROOF_WIDTH * 0.5 + 0.05), Vector2(0, ROOF_WIDTH * 0.5 + 0.05)])
	m.lathe(roll, Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(0, RIDGE_Y + 0.4, 0)), plain, 14)
	for s: float in [-1.0, 1.0]:
		var x := s * (ROOF_WIDTH * 0.5 + 0.12)
		m.box(Vector3(0.22, 0.78, 0.7), _at(x, RIDGE_Y + 0.42, 0), plain, 0.04, 1)
		m.box(Vector3(0.24, 0.16, 0.92), _at(x, RIDGE_Y + 0.86, 0), plain, 0.05, 0)
		# Upswept horns of the crest.
		for side: float in [-1.0, 1.0]:
			var horn := Transform3D(Basis(Vector3.RIGHT, -side * 0.5), Vector3(x, RIDGE_Y + 1.0, side * 0.36))
			m.box(Vector3(0.2, 0.3, 0.14), horn, plain, 0.04, 1)
		# Hanging gable pendant board under the apex.
		var apex := RIDGE_Y - SOFFIT + 0.05
		m.box(Vector3(0.06, 0.55, 0.42), _at(s * (ROOF_WIDTH * 0.5 + 0.1), apex - 0.3, 0), _mat("timber_dark"), 0.01, 1)
	var roof := ArchPieces.instance(m.commit())
	roof.name = "Roof"
	add_child(roof)
	# The school's crest on the ridge ends.
	for s: float in [-1.0, 1.0]:
		var crest := ArchMaterials.carving("源", 0.3 / 96.0, Color(0.55, 0.56, 0.58, 0.95))
		crest.position = Vector3(s * (ROOF_WIDTH * 0.5 + 0.24), RIDGE_Y + 0.42, 0)
		crest.rotation.y = PI * 0.5 * s
		add_child(crest)


func _build_ground() -> void:
	# Paving between the mat and the posts, a gravel drip line under the eaves.
	var m := ArchMesh.Merger.new()
	var paving := _mat("granite_paving")
	var gravel := _mat("gravel")
	_ring(m, paving, 5.0, SPAN + 0.45, 0.006)
	_ring(m, gravel, EAVE_D - 0.35, EAVE_D + 0.3, 0.008)
	# Flush stone edging along both sides of the drip line.
	for r: float in [EAVE_D - 0.42, EAVE_D + 0.37]:
		_ring(m, _mat("granite"), r - 0.07, r + 0.07, 0.012)
	var ground := ArchPieces.instance(m.commit())
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)


## A flat square ring between half-sizes `inner` and `outer`, at height `y`.
func _ring(m: ArchMesh.Merger, material: Material, inner: float, outer: float, y: float) -> void:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uvs := PackedVector2Array()
	var rects := [
		Rect2(-outer, -outer, outer * 2.0, outer - inner), Rect2(-outer, inner, outer * 2.0, outer - inner),
		Rect2(-outer, -inner, outer - inner, inner * 2.0), Rect2(inner, -inner, outer - inner, inner * 2.0)]
	for r: Rect2 in rects:
		var a := Vector3(r.position.x, y, r.position.y)
		var b := Vector3(r.end.x, y, r.position.y)
		var c := Vector3(r.end.x, y, r.end.y)
		var d := Vector3(r.position.x, y, r.end.y)
		for v: Vector3 in [a, b, c, a, c, d]:
			pos.append(v)
			nrm.append(Vector3.UP)
			uvs.append(Vector2(v.x, v.z))
	m.tris(material, pos, nrm, uvs)
