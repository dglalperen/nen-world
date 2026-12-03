class_name CompoundDressing
extends Node3D
## The lived-in details of the training compound: stone lanterns, weapon
## racks with staffs, rope-wrapped striking posts, a stone water basin, raked
## gravel round the divination glass, cloth banners with brushed characters,
## low stone borders along the trodden paths, and a roofed gateway south of
## the long wall where the valley path comes in.
##
## Everything stays outside the gameplay footprints (WorldLayout.blocked).
## Only things a player would expect to bump into are solid: lantern bodies,
## racks, the basin, gate posts and banner poles (group "arch_solid").

const BUCKET := "res://assets/models/architecture/wooden_bucket_01/wooden_bucket_01_1k.gltf"
const GATE_Z := 28.0
## Lanterns: (x, z, yaw).
const LANTERNS := [
	Vector3(3.68, 4.07, 0.5), Vector3(5.32, 1.33, 0.5),
	Vector3(-2.6, 26.4, 0.0), Vector3(2.6, 26.4, 0.0),
	Vector3(-8.6, -22.5, 0.3), Vector3(8.6, -22.5, -0.3),
	Vector3(-6.0, 1.9, 0.9),
]
## Banners: (x, z, yaw, text).
const BANNERS := [
	[Vector3(5.5, 0, 8.4), -PI * 0.5, "修心"],
	[Vector3(5.5, 0, 11.6), -PI * 0.5, "錬気"],
	[Vector3(-4.1, 0, 27.4), 0.0, "源流"],
	[Vector3(4.1, 0, 27.4), 0.0, "不動"],
]
const SMALL_RANGE := 55.0

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 1919
	for l: Vector3 in LANTERNS:
		_lantern(Vector3(l.x, 0, l.y), l.z)
	_weapon_rack(Vector3(20.5, 0, 8.4), -PI * 0.5, 0)
	_weapon_rack(Vector3(20.5, 0, 11.6), -PI * 0.5, 1)
	for i in 3:
		_makiwara(Vector3(9.6 + i * 1.6, 0, 18.4), 0.0)
	_basin(Vector3(5.0, 0, 7.0))
	_gravel_bed(Vector3(-3.5, 0, 4.0), 1.35)
	for b: Array in BANNERS:
		_banner(b[0], b[1], b[2])
	_path_borders()
	_gateway(Vector3(0, 0, GATE_Z))


func _mat(name: String) -> Material:
	return ArchMaterials.get_material(name)


func _solid(at: Transform3D, shape: Shape3D, shape_offset := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = at
	body.add_to_group(&"arch_solid")
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = shape_offset
	body.add_child(collision)
	add_child(body)
	return body


func _box_shape(size: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s


# --- Stone lantern ----------------------------------------------------------

static var _lantern_mesh: ArrayMesh


static func lantern_mesh() -> ArrayMesh:
	if _lantern_mesh:
		return _lantern_mesh
	var m := ArchMesh.Merger.new()
	var stone := ArchMaterials.get_material("granite")
	var I := Basis.IDENTITY
	# Base: hexagonal plinth with a lotus-like step.
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.36, 0), Vector2(0.36, 0.1), Vector2(0.3, 0.16), Vector2(0.2, 0.2), Vector2(0, 0.2)]),
		Transform3D(I, Vector3.ZERO), stone, 6, false)
	# Shaft with a band.
	m.lathe(PackedVector2Array([Vector2(0, 0.2), Vector2(0.12, 0.2), Vector2(0.105, 0.55), Vector2(0.13, 0.57), Vector2(0.13, 0.62),
		Vector2(0.105, 0.64), Vector2(0.1, 0.98), Vector2(0, 0.98)]), Transform3D(I, Vector3.ZERO), stone, 14)
	# Middle platform.
	m.lathe(PackedVector2Array([Vector2(0, 0.96), Vector2(0.16, 0.96), Vector2(0.29, 1.04), Vector2(0.29, 1.1), Vector2(0, 1.1)]),
		Transform3D(I, Vector3.ZERO), stone, 6, false)
	# Fire box: four corner posts round a paper lantern, a lintel ring.
	for i in 4:
		var a := PI * 0.25 + i * PI * 0.5
		m.box(Vector3(0.07, 0.3, 0.07), Transform3D(Basis(Vector3.UP, a), Vector3(cos(a), 0, sin(a)) * 0.17 + Vector3.UP * 1.25), stone, 0.01)
	m.box(Vector3(0.26, 0.26, 0.26), Transform3D(I, Vector3.UP * 1.25), ArchMaterials.get_material("paper_glow"), 0.0)
	m.box(Vector3(0.4, 0.05, 0.4), Transform3D(I, Vector3.UP * 1.415), stone, 0.01)
	# Roof: a broad hexagonal cap with lifted eaves, and a jewel finial.
	m.lathe(PackedVector2Array([Vector2(0, 1.44), Vector2(0.44, 1.44), Vector2(0.48, 1.49), Vector2(0.4, 1.52), Vector2(0.2, 1.62),
		Vector2(0.1, 1.68), Vector2(0, 1.68)]), Transform3D(I, Vector3.ZERO), stone, 6, false)
	m.lathe(PackedVector2Array([Vector2(0, 1.68), Vector2(0.06, 1.68), Vector2(0.06, 1.72), Vector2(0.09, 1.78), Vector2(0.075, 1.84),
		Vector2(0.03, 1.9), Vector2(0, 1.93)]), Transform3D(I, Vector3.ZERO), stone, 12)
	_lantern_mesh = m.commit()
	return _lantern_mesh


func _lantern(at: Vector3, yaw: float) -> void:
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.3
	cyl.height = 1.9
	var body := _solid(Transform3D(Basis(Vector3.UP, yaw), at), cyl, Vector3.UP * 0.95)
	body.set_meta("surface", "stone")
	var mi := ArchPieces.instance(lantern_mesh())
	mi.visibility_range_end = 90.0
	body.add_child(mi)


# --- Weapon rack ----------------------------------------------------------

func _weapon_rack(at: Vector3, yaw: float, variant: int) -> void:
	var m := ArchMesh.Merger.new()
	var wood := _mat("timber_dark")
	var light := _mat("timber_light")
	var I := Basis.IDENTITY
	for x: float in [-0.8, 0.8]:
		m.box(Vector3(0.09, 1.55, 0.09), Transform3D(I, Vector3(x, 0.775, 0)), wood, 0.012)
		m.box(Vector3(0.12, 0.08, 0.6), Transform3D(I, Vector3(x, 0.04, 0)), wood, 0.012, 2)
	m.box(Vector3(1.8, 0.09, 0.12), Transform3D(I, Vector3(0, 1.38, 0)), wood, 0.012, 0)
	m.box(Vector3(1.7, 0.07, 0.24), Transform3D(I, Vector3(0, 0.22, 0.02)), wood, 0.01, 0)
	# Staffs leaning on the top bar; wooden swords hung across.
	var count := 6 if variant == 0 else 4
	for i in count:
		var x := -0.6 + 1.2 * i / maxf(1.0, count - 1)
		var lean := Basis(Vector3.RIGHT, -0.08 + _rng.randf_range(-0.02, 0.02)) * Basis(Vector3.BACK, _rng.randf_range(-0.03, 0.03))
		var staff := PackedVector2Array([Vector2(0, 0), Vector2(0.016, 0), Vector2(0.016, 1.82), Vector2(0, 1.82)])
		m.lathe(staff, Transform3D(lean, Vector3(x, 0.26, 0.1)), light, 8)
	if variant == 1:
		for i in 3:
			var y := 0.62 + i * 0.22
			var sword := Transform3D(Basis(Vector3.BACK, 0.04), Vector3(0, y, 0.09))
			m.box(Vector3(1.0, 0.035, 0.022), sword, light, 0.006, 0)
			m.box(Vector3(0.26, 0.04, 0.028), Transform3D(I, Vector3(-0.58, y - 0.02, 0.09)), wood, 0.006, 0)
			m.box(Vector3(0.025, 0.07, 0.06), Transform3D(I, Vector3(-0.44, y - 0.01, 0.09)), wood, 0.004, 1)
		for x: float in [-0.4, 0.4]:
			m.box(Vector3(0.05, 0.62, 0.05), Transform3D(I, Vector3(x, 0.82, 0.05)), wood, 0.008)
	var body := _solid(Transform3D(Basis(Vector3.UP, yaw), at), _box_shape(Vector3(1.8, 1.55, 0.5)), Vector3(0, 0.775, 0))
	body.set_meta("surface", "wood")
	var mi := ArchPieces.instance(m.commit())
	mi.visibility_range_end = SMALL_RANGE
	body.add_child(mi)


# --- Makiwara -----------------------------------------------------------------

static var _makiwara_mesh: ArrayMesh


func _makiwara(at: Vector3, yaw: float) -> void:
	if _makiwara_mesh == null:
		var m := ArchMesh.Merger.new()
		var wood := _mat("timber_light")
		# A tapered board, thick at the ground, springy at the top.
		var steps := 6
		for i in steps:
			var y0 := 0.0 + 1.3 * i / steps
			var y1 := 1.3 * (i + 1) / steps
			var thick := lerpf(0.09, 0.035, (y0 + y1) * 0.5 / 1.3)
			m.box(Vector3(0.11, y1 - y0 + 0.002, thick), Transform3D(Basis.IDENTITY, Vector3(0, (y0 + y1) * 0.5, -0.045 + thick * 0.5)), wood, 0.004, 1)
		# Straw rope wound round the striking pad.
		var coil := PackedVector3Array()
		var turns := 15.0
		var n := 360
		for i in n + 1:
			var t := float(i) / n
			var a := t * turns * TAU
			var y := 1.02 + t * 0.26
			coil.append(Vector3(cos(a) * 0.075, y, sin(a) * 0.045 - 0.02))
		m.tube(coil, 0.012, Transform3D.IDENTITY, _mat("rope"), 6)
		# A stone collar at the foot.
		m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.18, 0.08), Vector2(0, 0.08)]), Transform3D.IDENTITY, _mat("granite"), 8, false)
		_makiwara_mesh = m.commit()
	var body := _solid(Transform3D(Basis(Vector3.UP, yaw), at), _box_shape(Vector3(0.16, 1.3, 0.14)), Vector3(0, 0.65, 0))
	body.set_meta("surface", "wood")
	var mi := ArchPieces.instance(_makiwara_mesh)
	mi.visibility_range_end = SMALL_RANGE
	body.add_child(mi)


# --- Water basin ----------------------------------------------------------

func _basin(at: Vector3) -> void:
	var m := ArchMesh.Merger.new()
	var stone := _mat("granite")
	# A round stone basin with a carved bowl.
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.4, 0), Vector2(0.44, 0.12), Vector2(0.43, 0.46), Vector2(0.38, 0.54),
		Vector2(0.29, 0.54), Vector2(0.27, 0.48), Vector2(0.18, 0.4), Vector2(0, 0.38)]), Transform3D.IDENTITY, stone, 18)
	m.lathe(PackedVector2Array([Vector2(0, 0.47), Vector2(0.272, 0.47), Vector2(0, 0.47)]), Transform3D.IDENTITY, _mat("water"), 18)
	# Bamboo spout on crossed stakes.
	var bamboo := _mat("timber_light")
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.03, 0), Vector2(0.03, 1.1), Vector2(0, 1.1)]),
		Transform3D(Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.RIGHT, 0.0), Vector3(1.25, 0.82, 0)), bamboo, 10)
	for s: float in [-1.0, 1.0]:
		m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.022, 0), Vector2(0.022, 0.95), Vector2(0, 0.95)]),
			Transform3D(Basis(Vector3.RIGHT, s * 0.25), Vector3(1.0, 0, 0)), bamboo, 8)
	m.box(Vector3(0.06, 0.06, 0.06), Transform3D(Basis.IDENTITY, Vector3(0.18, 0.82, 0)), bamboo, 0.01)
	# A ladle resting across the rim.
	var ladle := Transform3D(Basis(Vector3.UP, 0.6), Vector3(0, 0.56, 0))
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.008, 0), Vector2(0.008, 0.62), Vector2(0, 0.62)]),
		ladle * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.28, 0, 0)), bamboo, 6)
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.045, 0), Vector2(0.048, 0.07), Vector2(0, 0.07)]),
		ladle * Transform3D(Basis.IDENTITY, Vector3(-0.36, -0.02, 0)), bamboo, 10)
	# Flat stones to stand on.
	for p in [Vector3(-0.75, 0, 0.1), Vector3(-0.2, 0, 0.75)]:
		m.lathe(PackedVector2Array([Vector2(0, -0.02), Vector2(0.24, -0.02), Vector2(0.23, 0.04), Vector2(0, 0.05)]), Transform3D(Basis.IDENTITY, p), stone, 7, false)
	var body := _solid(Transform3D(Basis(Vector3.UP, 0.0), at), _box_shape(Vector3(0.86, 0.54, 0.86)), Vector3(0, 0.27, 0))
	body.set_meta("surface", "stone")
	var mi := ArchPieces.instance(m.commit())
	mi.visibility_range_end = SMALL_RANGE
	body.add_child(mi)
	var bucket_scene: PackedScene = load(BUCKET)
	if bucket_scene:
		var bucket: Node3D = bucket_scene.instantiate()
		bucket.position = at + Vector3(0.35, 0, 0.85)
		bucket.rotation.y = 0.8
		add_child(bucket)


# --- Gravel bed -----------------------------------------------------------

func _gravel_bed(centre: Vector3, radius: float) -> void:
	var gravel: ShaderMaterial = (_mat("gravel") as ShaderMaterial).duplicate()
	gravel.set_shader_parameter(&"rake", 0.09)
	gravel.set_shader_parameter(&"rake_center", Vector2(centre.x, centre.z))
	gravel.set_shader_parameter(&"rake_inner", 0.32)
	var m := ArchMesh.Merger.new()
	m.lathe(PackedVector2Array([Vector2(0, 0.01), Vector2(radius, 0.01), Vector2(0, 0.01)]), Transform3D.IDENTITY, gravel, 40)
	# A ring of low edging stones.
	var count := 30
	for i in count:
		var a := TAU * i / count + _rng.randf_range(-0.02, 0.02)
		var p := Vector3(cos(a), 0, sin(a)) * (radius + 0.08)
		var s := Vector3(0.28 + _rng.randf_range(-0.03, 0.04), 0.07 + _rng.randf_range(0.0, 0.03), 0.13)
		m.box(s, Transform3D(Basis(Vector3.UP, -a + PI * 0.5), p + Vector3.UP * (s.y * 0.5 - 0.02)), _mat("granite"), 0.025)
	var mi := ArchPieces.instance(m.commit())
	mi.position = centre
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# --- Banners ------------------------------------------------------------------

func _banner(at: Vector3, yaw: float, text: String) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = yaw
	add_child(root)
	var m := ArchMesh.Merger.new()
	var pole := _mat("timber_dark")
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.038, 0), Vector2(0.032, 4.3), Vector2(0, 4.32)]), Transform3D.IDENTITY, pole, 10)
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.015, 0), Vector2(0.015, 0.78), Vector2(0, 0.78)]),
		Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(0.0, 4.08, 0)), pole, 6)
	m.lathe(PackedVector2Array([Vector2(0, -0.02), Vector2(0.14, -0.02), Vector2(0.12, 0.12), Vector2(0, 0.14)]), Transform3D.IDENTITY, _mat("granite"), 8, false)
	var mi := ArchPieces.instance(m.commit())
	mi.visibility_range_end = 80.0
	root.add_child(mi)
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.06
	cyl.height = 4.3
	var body := StaticBody3D.new()
	body.add_to_group(&"arch_solid")
	body.set_meta("surface", "wood")
	var col := CollisionShape3D.new()
	col.shape = cyl
	col.position.y = 2.15
	body.add_child(col)
	root.add_child(body)
	# The cloth: the characters are laid out once in a small viewport.
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 1024)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(vp)
	var label := Label.new()
	var chars := PackedStringArray()
	for i in text.length():
		chars.append(text[i])
	label.text = "\n".join(chars)
	label.add_theme_font_override(&"font", ArchMaterials.kanji_font())
	label.add_theme_font_size_override(&"font_size", 200)
	label.add_theme_constant_override(&"line_spacing", 40)
	label.add_theme_color_override(&"font_color", Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(256, 1024)
	vp.add_child(label)
	var cloth_mat := ShaderMaterial.new()
	cloth_mat.shader = ArchMaterials.BANNER
	cloth_mat.set_shader_parameter(&"ink", vp.get_texture())
	cloth_mat.set_shader_parameter(&"phase", at.x * 1.3 + at.z)
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.66, 2.64)
	quad.orientation = PlaneMesh.FACE_Z
	quad.subdivide_width = 4
	quad.subdivide_depth = 16
	var cloth := MeshInstance3D.new()
	cloth.mesh = quad
	cloth.material_override = cloth_mat
	cloth.position = Vector3(0.39, 4.06 - 1.32, 0)
	cloth.visibility_range_end = 80.0
	root.add_child(cloth)


# --- Path borders -----------------------------------------------------------

func _path_borders() -> void:
	var stone := ArchMesh.box(Vector3(0.3, 0.13, 0.17), 0.035)
	var xforms: Array[Transform3D] = []
	var ends: Array = WorldLayout.PATH_ENDS
	var offset := 1.75
	for k in ends.size():
		var target: Vector2 = ends[k]
		var length := target.length()
		if length < 6.0:
			continue
		var dir := target / length
		var side := Vector2(-dir.y, dir.x)
		for s: float in [-1.0, 1.0]:
			var d := 3.2
			while d < length - 0.6:
				var p: Vector2 = dir * d + side * offset * s
				d += _rng.randf_range(0.3, 0.36)
				if _rng.randf() < 0.08:
					continue
				if WorldLayout.blocked(p.x, p.y, 0.35) or _near_other_path(p, k, offset - 0.15) or p.length() < 3.8:
					continue
				var yaw := atan2(-dir.y, dir.x) + _rng.randf_range(-0.18, 0.18)
				var scale := Vector3(_rng.randf_range(0.8, 1.25), _rng.randf_range(0.7, 1.15), _rng.randf_range(0.85, 1.2))
				var basis := Basis(Vector3.UP, yaw) * Basis.from_scale(scale)
				xforms.append(Transform3D(basis, Vector3(p.x, 0.02, p.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = stone
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "PathBorders"
	mmi.multimesh = mm
	mmi.material_override = _mat("granite")
	mmi.visibility_range_end = 70.0
	add_child(mmi)


func _near_other_path(p: Vector2, own: int, limit: float) -> bool:
	var ends: Array = WorldLayout.PATH_ENDS
	for k in ends.size():
		if k == own:
			continue
		var b: Vector2 = ends[k]
		var t := clampf(p.dot(b) / b.length_squared(), 0.0, 1.0)
		if p.distance_to(b * t) < limit:
			return true
	return false


# --- Gateway ------------------------------------------------------------------

func _gateway(at: Vector3) -> void:
	var root := Node3D.new()
	root.name = "Gateway"
	root.position = at
	add_child(root)
	var m := ArchMesh.Merger.new()
	var wood := _mat("timber")
	var dark := _mat("timber_dark")
	var I := Basis.IDENTITY
	var post_x := 1.55
	var rear_z := 1.3
	var footing := ArchMesh.lathe(PackedVector2Array([Vector2(0, -0.04), Vector2(0.3, -0.04), Vector2(0.3, 0.06), Vector2(0.22, 0.14), Vector2(0, 0.14)]), 8, false)
	for s: float in [-1.0, 1.0]:
		# Main and rear posts on stone footings.
		m.add(footing, Transform3D(I, Vector3(s * post_x, 0, 0)), _mat("granite"))
		m.add(footing, Transform3D(Basis(Vector3.UP, 0.5), Vector3(s * post_x, 0, rear_z)), _mat("granite"))
		m.box(Vector3(0.3, 3.25, 0.3), Transform3D(I, Vector3(s * post_x, 0.14 + 1.625, 0)), wood, 0.025)
		m.box(Vector3(0.2, 2.8, 0.2), Transform3D(I, Vector3(s * post_x, 0.14 + 1.4, rear_z)), wood, 0.02)
		# Ties front to back, and the side beams carrying the roof.
		m.box(Vector3(0.14, 0.2, rear_z + 0.4), Transform3D(I, Vector3(s * post_x, 2.75, rear_z * 0.5)), wood, 0.012, 2)
		m.box(Vector3(0.22, 0.26, 3.0), Transform3D(I, Vector3(s * post_x, 3.52, rear_z * 0.5)), wood, 0.015, 2)
		m.box(Vector3(0.18, 0.75, 0.18), Transform3D(I, Vector3(s * post_x, 3.9, rear_z * 0.5)), wood, 0.012)
		var body := StaticBody3D.new()
		body.add_to_group(&"arch_solid")
		body.set_meta("surface", "wood")
		body.position = Vector3(s * post_x, 0, rear_z * 0.5)
		var col := CollisionShape3D.new()
		col.shape = _box_shape(Vector3(0.3, 3.4, rear_z + 0.3))
		col.position.y = 1.7
		body.add_child(col)
		root.add_child(body)
		# Plank doors swung open against the side.
		var hinge := Vector3(s * (post_x - 0.18), 0.12, 0.08)
		var door_basis := Basis(Vector3.UP, s * (PI * 0.5 + 0.08))
		var door_c := hinge + door_basis * Vector3(-s * 0.66, 1.35, 0)
		m.box(Vector3(1.32, 2.7, 0.06), Transform3D(door_basis, door_c), _mat("timber_planks"), 0.008, 1)
		for y: float in [0.45, 1.35, 2.25]:
			m.box(Vector3(1.2, 0.12, 0.04), Transform3D(door_basis, hinge + door_basis * Vector3(-s * 0.66, y, 0.05)), dark, 0.008, 0)
	# Lintels.
	m.box(Vector3(post_x * 2.0 + 0.7, 0.3, 0.24), Transform3D(I, Vector3(0, 3.24, 0)), wood, 0.015, 0)
	m.box(Vector3(post_x * 2.0 + 0.4, 0.22, 0.16), Transform3D(I, Vector3(0, 2.9, rear_z)), wood, 0.012, 0)
	# Roof: ridge along X over the middle, eaves north and south.
	var ridge_y := 4.75
	var eave := 1.8
	var curve := ArchRoof.sweep(ridge_y, eave, 0.75, 0.4, 10)
	var roof_frame := Transform3D(I, Vector3(0, 0, rear_z * 0.5))
	var opts := {"soffit_depth": 0.2, "rafter_spacing": 0.32}
	ArchRoof.slope(m, roof_frame, post_x * 2.0 + 1.5, curve, opts)
	ArchRoof.slope(m, roof_frame * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), post_x * 2.0 + 1.5, curve, opts)
	var plain := _mat("roof_tiles_plain")
	var w := post_x * 2.0 + 1.6
	m.box(Vector3(w, 0.22, 0.34), Transform3D(I, Vector3(0, ridge_y + 0.06, rear_z * 0.5)), plain, 0.015, 0)
	m.lathe(PackedVector2Array([Vector2(0, -w * 0.5), Vector2(0.11, -w * 0.5), Vector2(0.11, w * 0.5), Vector2(0, w * 0.5)]),
		Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(0, ridge_y + 0.2, rear_z * 0.5)), plain, 12)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.16, 0.42, 0.42), Transform3D(I, Vector3(s * (w * 0.5 + 0.05), ridge_y + 0.22, rear_z * 0.5)), plain, 0.03)
	# Name board over the opening (read right to left).
	m.box(Vector3(1.24, 0.46, 0.06), Transform3D(I, Vector3(0, 3.66, -0.16)), dark, 0.012, 0)
	# A twisted rope with paper streamers across the opening.
	var rope := PackedVector3Array()
	for i in 21:
		var t := i / 20.0
		rope.append(Vector3(lerpf(-post_x + 0.12, post_x - 0.12, t), 3.0 - sin(t * PI) * 0.2, -0.2))
	m.tube(rope, 0.055, Transform3D.IDENTITY, _mat("rope"), 10)
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.95, 0.94, 0.9)
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	paper.roughness = 0.9
	for x: float in [-0.8, 0.0, 0.8]:
		var top := 3.0 - sin((x + post_x) / (post_x * 2.0) * PI) * 0.2 - 0.06
		for k in 4:
			var off := 0.035 if k % 2 == 0 else -0.035
			m.box(Vector3(0.07, 0.11, 0.004), Transform3D(I, Vector3(x + off, top - 0.06 - k * 0.1, -0.2)), paper, 0.0)
	var mi := ArchPieces.instance(m.commit())
	mi.name = "GatewayMesh"
	root.add_child(mi)
	var label := ArchMaterials.carving("流源", 0.3 / 96.0, Color(0.86, 0.74, 0.46))
	label.position = Vector3(0, 3.66, -0.195)
	label.rotation.y = PI
	root.add_child(label)
