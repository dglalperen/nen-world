class_name IslandTown
extends IslandBuilder
## The town in the south, on its flat terrace (IslandLayout.TOWN_Y): the
## stone quay along the water with its bollards and cargo, the timber pier
## out over the sea, the main street up to the square (paving, the well, the
## notice board), the market of six stalls west of it, the inn east of it,
## houses along the cross street, and stone lanterns that light at dusk.
## At the water's edge beside the pier stands the sealed gate: an old stone
## torii in the shallows, a rope of sealing slips across it and a faint film
## of aura in its opening. Nobody passes it; the ferry is the only way on or
## off. (The island is a Hatsu; that gate is one of its conditions.)
##
## Building footprints come from IslandLayout.BUILDINGS (solid boxes), so
## the layout's walkability, the scatter and the buildings agree. The lived-in
## dressing (washing, noren, lanterns, pots, crates, a handcart, chimney
## smoke, sparrows) is IslandTownLife.

## Which way each house's front faces (toward its street).
const FRONTS := {
	"house_w1": Vector2(0, -1), "house_e1": Vector2(0, -1), "house_w3": Vector2(0, -1), "house_e3": Vector2(0, -1),
	"house_w2": Vector2(1, 0), "house_e2": Vector2(-1, 0), "house_n1": Vector2(0, 1), "house_n2": Vector2(0, 1),
	"storehouse": Vector2(0, -1), "inn": Vector2(0, -1),
}
const STALL_COLORS := [Color(0.18, 0.22, 0.4), Color(0.55, 0.3, 0.12), Color(0.86, 0.82, 0.72),
	Color(0.42, 0.17, 0.1), Color(0.24, 0.3, 0.16), Color(0.62, 0.46, 0.16)]
const SEALED_GATE := Vector3(-10.5, 0.0, 150.5)
const FILM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float strength = 0.12;
uniform float detail = 1.0;
void fragment() {
	vec2 uv = UV;
	float edge = smoothstep(0.0, 0.18, uv.x) * smoothstep(1.0, 0.82, uv.x) * smoothstep(0.0, 0.1, uv.y) * smoothstep(1.0, 0.85, uv.y);
	float n = texture(noise_tex, vec2(uv.x * 1.3, uv.y * 0.8 - TIME * 0.03)).r;
	float m = texture(noise_tex, vec2(uv.x * 2.1 + 0.4, uv.y * 1.4 - TIME * 0.05)).r;
	float smoke = mix(0.6, smoothstep(0.35, 0.85, n * 0.6 + m * 0.5), detail);
	ALBEDO = vec3(0.88, 0.93, 1.0) * edge * smoke * strength;
}
"""

var film_material: ShaderMaterial


func _ready() -> void:
	_build_quay()
	_build_pier()
	_build_sealed_gate()
	_build_square()
	_build_market()
	_build_houses()
	_build_lanterns()
	_build_cargo()
	# By path: IslandTownLife reads house_frame here, and a two-way class
	# reference between the scripts leaked both at exit (and crashed it).
	var life: Node3D = load("res://scripts/island/world/island_town_life.gd").new()
	life.name = "TownLife"
	add_child(life)


# --- Quay and pier -----------------------------------------------------------------------

func _build_quay() -> void:
	var y := IslandLayout.TOWN_Y
	var half := IslandLayout.QUAY_HALF
	var qz := IslandLayout.QUAY_Z
	var m := ArchMesh.Merger.new()
	# The sea wall: dry stone down into the water under a granite coping.
	m.box(Vector3(half * 2.0, y + 3.2, 1.2), IslandArch.at(0, (y - 3.2) * 0.5, qz - 0.2), IslandArch.mat("drystone"), 0.0, 1, [Vector3.UP])
	m.box(Vector3(half * 2.0 + 0.2, 0.3, 1.0), IslandArch.at(0, y - 0.1, qz), IslandArch.mat("granite"), 0.02, 0)
	# Paving along the waterfront.
	flat(m, IslandArch.mat("granite_paving"), Rect2(-half, qz - 8.0, half * 2.0, 7.5), y + 0.03)
	# Steps down at each end, to the beach.
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(1.4, y + 3.0, 2.0), IslandArch.at(s * (half + 0.5), (y - 3.0) * 0.5, qz - 1.0), IslandArch.mat("drystone"), 0.0, 1)
	var mesh := mesh_at(m.commit(), Transform3D.IDENTITY, 0.0)
	mesh.name = "Quay"
	var body := solid_box(Transform3D.IDENTITY, Vector3(half * 2.0, 4.0, 0.9), Vector3(0, y - 2.0, qz - 0.1))
	body.name = "QuayWall"
	# Bollards along the edge.
	var bollard := ArchMesh.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.17, 0.45), Vector2(0.22, 0.55),
		Vector2(0.18, 0.62), Vector2(0, 0.66)]), 10)
	var x := -half + 3.0
	while x < half - 2.0:
		if absf(x) > 4.0:
			mesh_at(bollard, IslandArch.at(x, y, qz - 0.4), 90.0).material_override = IslandArch.mat("granite")
			solid_cylinder(Vector3(x, y, qz - 0.4), 0.2, 0.66)
		x += 7.5


func _build_pier() -> void:
	var r := IslandLayout.PIER_RECT
	var y := IslandLayout.PIER_Y
	var centre_x := r.get_center().x
	var m := ArchMesh.Merger.new()
	var planks := IslandArch.mat("timber_planks")
	var wood := IslandArch.mat("timber")
	var dark := IslandArch.mat("timber_dark")
	# Deck boards across, on two stringers.
	var z := r.position.y
	var k := 0
	while z < r.end.y:
		var w := r.size.x + (0.06 if k % 3 == 0 else 0.0)
		m.box(Vector3(w, 0.07, 0.28), IslandArch.at(centre_x, y - 0.035, z + 0.15), planks, 0.006, 0)
		z += 0.3
		k += 1
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.22, 0.3, r.size.y), IslandArch.at(centre_x + s * (r.size.x * 0.5 - 0.2), y - 0.22, r.get_center().y), dark, 0.01, 2)
	# Piles every three metres down to the seabed, with cross braces; low
	# posts along the edges carrying a rope rail.
	var pz := r.position.y + 1.5
	var rail_points: Array[Vector3] = []
	while pz < r.end.y:
		var bed := IslandLayout.land_height(centre_x, pz)
		for s: float in [-1.0, 1.0]:
			var px := centre_x + s * (r.size.x * 0.5 + 0.05)
			var length := y - bed + 0.2
			m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.16, 0), Vector2(0.15, length), Vector2(0, length)]), IslandArch.at(px, bed - 0.2, pz), wood, 9)
			m.box(Vector3(0.12, 0.9, 0.12), IslandArch.at(px, y + 0.45, pz), dark, 0.01, 1)
		m.box(Vector3(r.size.x + 0.3, 0.12, 0.12), Transform3D(Basis(Vector3.BACK, 0.5), Vector3(centre_x, (y + bed) * 0.5, pz)), wood, 0.0, 0)
		rail_points.append(Vector3(0, y + 0.85, pz))
		pz += 3.0
	for s: float in [-1.0, 1.0]:
		var px := centre_x + s * (r.size.x * 0.5 + 0.05)
		for i in rail_points.size() - 1:
			var a := rail_points[i] + Vector3(px, 0, 0)
			var b := rail_points[i + 1] + Vector3(px, 0, 0)
			var pts := PackedVector3Array()
			for t in 7:
				var u := t / 6.0
				pts.append(a.lerp(b, u) + Vector3.DOWN * sin(u * PI) * 0.12)
			m.tube(pts, 0.025, Transform3D.IDENTITY, IslandArch.mat("rope"), 5)
	# Mooring posts at the end, standing proud.
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.24, 1.3, 0.24), IslandArch.at(centre_x + s * 1.5, y + 0.3, r.end.y - 0.6), dark, 0.02, 1)
	var pier := mesh_at(m.commit(), Transform3D.IDENTITY, 0.0)
	pier.name = "Pier"
	# Collision: the deck, and walls along its sides and end (into the sea is
	# nowhere to go).
	solid_box(Transform3D.IDENTITY, Vector3(r.size.x, 0.4, r.size.y), Vector3(centre_x, y - 0.2, r.get_center().y), "wood").name = "PierDeck"
	var wall := StaticBody3D.new()
	wall.name = "PierRails"
	add_child(wall)
	for s: float in [-1.0, 1.0]:
		_wall_shape(wall, Vector3(0.3, 2.5, r.size.y), Vector3(centre_x + s * (r.size.x * 0.5 + 0.1), y + 1.25, r.get_center().y))
	_wall_shape(wall, Vector3(r.size.x + 0.6, 2.5, 0.3), Vector3(centre_x, y + 1.25, r.end.y + 0.1))
	lantern_point(Vector3(centre_x + 1.5, y + 1.15, r.end.y - 0.6), 0.6, 6.0)


func _wall_shape(body: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = at
	body.add_child(col)


## The sealed gate in the shallows beside the pier.
func _build_sealed_gate() -> void:
	var at := SEALED_GATE
	var bed := IslandLayout.land_height(at.x, at.z)
	var root := Node3D.new()
	root.name = "SealedGate"
	root.position = Vector3(at.x, bed, at.z)
	# It faces the open sea, a little turned toward the pier.
	root.rotation.y = 0.25
	add_child(root)
	var height := 4.6 - bed
	var span := 3.2
	var gate := mesh_at(IslandArch.gate(span, height, true), Transform3D.IDENTITY, 0.0, root)
	gate.name = "Gate"
	var m := ArchMesh.Merger.new()
	IslandArch.rope_with_papers(m, Vector3(-span * 0.5, height * 0.8 - 0.25, 0.16), Vector3(span * 0.5, height * 0.8 - 0.25, 0.16), 0.32, 9, true)
	# A broad sealing slip pasted across the tie beam, brushed with one character.
	m.box(Vector3(0.5, 1.1, 0.01), IslandArch.at(0, height * 0.8 - 0.2, 0.135), IslandArch.cloth(Color(0.95, 0.93, 0.86), 0.8), 0.0, 0)
	mesh_at(m.commit(), Transform3D.IDENTITY, 0.0, root)
	var mark := ArchMaterials.carving("封", 0.36 / 96.0, Color(0.55, 0.08, 0.06, 0.95))
	mark.position = Vector3(0, height * 0.8 - 0.2, 0.145)
	root.add_child(mark)
	for s: float in [-1.0, 1.0]:
		var col := solid_cylinder(Vector3(s * span * 0.5, 0, 0), 0.24, height, "stone", root)
		col.name = "GatePost"
	# The film of aura in the opening.
	var shader := Shader.new()
	shader.code = FILM_SHADER
	film_material = ShaderMaterial.new()
	film_material.shader = shader
	var noise := NoiseTexture2D.new()
	noise.width = 128
	noise.height = 128
	noise.seamless = true
	noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.seed = 23
	fn.frequency = 0.04
	fn.fractal_octaves = 3
	noise.noise = fn
	film_material.set_shader_parameter("noise_tex", noise)
	film_material.set_shader_parameter("detail", 0.0 if GraphicsQuality.level(&"effects") == GraphicsQuality.LOW else 1.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(span - 0.4, height * 0.8 + bed - 0.4)
	var film := MeshInstance3D.new()
	film.name = "Film"
	film.mesh = quad
	film.material_override = film_material
	film.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	film.position = Vector3(0, -bed + (height * 0.8 + bed - 0.4) * 0.5 + 0.05, 0)
	root.add_child(film)


# --- Square and market ------------------------------------------------------------------

func _build_square() -> void:
	var y := IslandLayout.TOWN_Y
	var sq := IslandLayout.SQUARE
	var m := ArchMesh.Merger.new()
	flat(m, IslandArch.mat("granite_paving"), sq, y + 0.025)
	# Kerb stones round it.
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(sq.size.x + 0.3, 0.1, 0.3), IslandArch.at(sq.get_center().x, y + 0.03, sq.get_center().y + s * sq.size.y * 0.5), IslandArch.mat("granite"), 0.02, 0)
		m.box(Vector3(0.3, 0.1, sq.size.y), IslandArch.at(sq.get_center().x + s * sq.size.x * 0.5, y + 0.03, sq.get_center().y), IslandArch.mat("granite"), 0.02, 2)
	var paving := mesh_at(m.commit(), Transform3D.IDENTITY, 0.0, null, false)
	paving.name = "Square"
	var w := IslandLayout.WELL
	mesh_at(IslandArch.well(), IslandArch.at(w.x, y, w.y), 120.0).name = "Well"
	solid_cylinder(Vector3(w.x, y, w.y), 1.05, 0.95).name = "WellBody"
	var nb := IslandLayout.NOTICE_BOARD
	mesh_at(IslandArch.notice_board(), IslandArch.at(nb.x, y, nb.z), 120.0).name = "NoticeBoard"
	solid_box(IslandArch.at(nb.x, y, nb.z), Vector3(2.3, 2.6, 0.3), Vector3(0, 1.3, 0), "wood").name = "NoticeBoardBody"
	var title := ArchMaterials.carving("告", 0.28 / 96.0, Color(0.12, 0.1, 0.09, 0.9))
	title.position = Vector3(nb.x, y + 2.36, nb.z + 0.12)
	add_child(title)
	# Benches along the square's edge.
	var bench := ArchMesh.Merger.new()
	bench.box(Vector3(1.8, 0.08, 0.4), IslandArch.at(0, 0.45, 0), IslandArch.mat("timber_planks"), 0.01, 0)
	for s: float in [-0.7, 0.7]:
		bench.box(Vector3(0.12, 0.42, 0.36), IslandArch.at(s, 0.21, 0), IslandArch.mat("timber_dark"), 0.01, 1)
	var bench_mesh := bench.commit()
	for spot: Array in [[Vector3(-10.5, 0, 112.0), PI * 0.5], [Vector3(10.5, 0, 104.0), -PI * 0.5], [Vector3(10.5, 0, 114.0), -PI * 0.5]]:
		var p: Vector3 = spot[0]
		var xf := Transform3D(Basis(Vector3.UP, spot[1]), Vector3(p.x, y, p.z))
		mesh_at(bench_mesh, xf, 70.0)
		solid_box(xf, Vector3(1.8, 0.5, 0.4), Vector3(0, 0.25, 0), "wood")


func _build_market() -> void:
	var y := IslandLayout.TOWN_Y
	for i in IslandLayout.STALLS.size():
		var s: Array = IslandLayout.STALLS[i]
		var p: Vector2 = s[0]
		var xf := Transform3D(Basis(Vector3.UP, s[1]), Vector3(p.x, y, p.y))
		var stall := mesh_at(IslandArch.stall(STALL_COLORS[i % STALL_COLORS.size()], i), xf, 110.0)
		stall.name = "Stall%d" % i
		solid_box(xf, Vector3(3.8, 1.0, 0.8), Vector3(0, 0.5, 0.95), "wood")
		for sx: float in [-1.7, 1.7]:
			solid_box(xf, Vector3(0.16, 2.6, 0.16), Vector3(sx, 1.3, -1.1), "wood")


# --- Houses and the inn -----------------------------------------------------------------

func _build_houses() -> void:
	var y := IslandLayout.TOWN_Y
	for id: String in FRONTS:
		var f := house_frame(id)
		var rect: Rect2 = IslandLayout.BUILDINGS[id]
		var centre := rect.get_center()
		var inn := id == "inn"
		var wall_h: float = f.wall_h
		var mesh := IslandArch.house(Vector3(f.w, wall_h, f.d), 2 if inn else 1, int(f.index))
		var node := mesh_at(mesh, f.xf, 260.0)
		node.name = id.capitalize().replace(" ", "")
		solid_box(Transform3D(Basis.IDENTITY, Vector3(centre.x, y, centre.y)), Vector3(rect.size.x, wall_h + 0.6, rect.size.y), Vector3(0, (wall_h + 0.6) * 0.5, 0), "plaster")
		if inn:
			_inn_front(f.xf, f.w, f.d, wall_h)


## One house's frame, shared with the town's dressing (IslandTownLife) so
## curtains, lanterns and pots land on the doors IslandArch.house drew:
## {xf (origin at the footprint's centre on the terrace, front +Z), w, d,
## wall_h, door_x (local), index (its variant)}.
static func house_frame(id: String) -> Dictionary:
	var index := FRONTS.keys().find(id)
	var rect: Rect2 = IslandLayout.BUILDINGS[id]
	var front: Vector2 = FRONTS[id]
	var yaw := atan2(front.x, front.y)
	var sideways := absf(front.x) > 0.5
	var w := rect.size.y if sideways else rect.size.x
	var d := rect.size.x if sideways else rect.size.y
	var wall_h := 5.6 if id == "inn" else (3.1 if index % 3 else 3.4)
	var centre := rect.get_center()
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(centre.x, IslandLayout.TOWN_Y, centre.y))
	var door_x := -w * 0.18 if index % 2 == 0 else w * 0.18
	return {"xf": xf, "w": w, "d": d, "wall_h": wall_h, "door_x": door_x, "index": index}


## The inn's front: a porch roof over the door, the curtain, a name board
## and red lanterns either side.
func _inn_front(xf: Transform3D, w: float, d: float, wall_h: float) -> void:
	var m := ArchMesh.Merger.new()
	var front := d * 0.5
	IslandArch.porch_roof(m, Transform3D(Basis.IDENTITY, Vector3(-w * 0.18, 0, front)), 3.2, 1.6, 3.15)
	# The door curtain: three dark panels.
	for k in 3:
		m.box(Vector3(0.4, 0.7, 0.01), IslandArch.at(-w * 0.18 + (k - 1) * 0.42, 2.0, front + 0.08), IslandArch.cloth(Color(0.12, 0.15, 0.3)), 0.0, 0)
	m.box(Vector3(1.6, 0.6, 0.08), IslandArch.at(w * 0.12, wall_h * 0.52 + 0.6, front + 0.12), IslandArch.mat("timber_dark"), 0.01, 0)
	mesh_at(m.commit(), xf, 160.0)
	var sign_label := ArchMaterials.carving("宿", 0.42 / 96.0, Color(0.86, 0.74, 0.46))
	sign_label.transform = xf * Transform3D(Basis.IDENTITY, Vector3(w * 0.12, wall_h * 0.52 + 0.6, front + 0.17))
	add_child(sign_label)
	for s: float in [-1.0, 1.0]:
		var local := Vector3(-w * 0.18 + s * 1.3, 2.95, front + 1.2)
		mesh_at(IslandArch.hanging_lantern(true), xf * Transform3D(Basis.IDENTITY, local), 90.0)
		lantern_point(xf * (local + Vector3.DOWN * 0.42), 0.9, 6.5, Color(1.0, 0.45, 0.25))


# --- Lanterns and cargo -----------------------------------------------------------------

func _build_lanterns() -> void:
	var y := IslandLayout.TOWN_Y
	var spots := [Vector2(-3.4, 142.5), Vector2(3.4, 142.5), Vector2(-3.4, 126.0), Vector2(3.4, 126.0),
		Vector2(-12.5, 97.5), Vector2(12.5, 97.5), Vector2(-12.5, 120.5), Vector2(12.5, 120.5),
		Vector2(-16.0, 108.5), Vector2(14.0, 110.5), Vector2(-3.0, 92.0)]
	for p: Vector2 in spots:
		var mi := mesh_at(CompoundDressing.lantern_mesh(), IslandArch.at(p.x, y, p.y), 110.0)
		mi.name = "StoneLantern"
		solid_cylinder(Vector3(p.x, y, p.y), 0.3, 1.9)
		lantern_point(Vector3(p.x, y + 1.25, p.y), 1.0, 7.5)


func _build_cargo() -> void:
	var y := IslandLayout.TOWN_Y
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var barrel := ArchMesh.Merger.new()
	barrel.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.28, 0), Vector2(0.33, 0.4), Vector2(0.28, 0.8), Vector2(0, 0.8)]), Transform3D.IDENTITY, IslandArch.mat("timber_planks"), 14)
	for by: float in [0.12, 0.68]:
		barrel.lathe(PackedVector2Array([Vector2(0, by - 0.03), Vector2(0.31, by - 0.03), Vector2(0.31, by + 0.03), Vector2(0, by + 0.03)]), Transform3D.IDENTITY, IslandArch.mat("timber_dark"), 14)
	var barrel_mesh := barrel.commit()
	var piles := [Vector2(-14.0, 141.5), Vector2(9.0, 140.5), Vector2(24.0, 142.0), Vector2(-30.0, 141.0), Vector2(-36.0, 109.0), Vector2(31.0, 111.0)]
	for p: Vector2 in piles:
		for k in 4:
			var at := Vector3(p.x + rng.randf_range(-1.2, 1.2), y, p.y + rng.randf_range(-0.8, 0.8))
			if k < 2:
				var size := 0.6 if k == 0 else 0.8
				var crate := ArchPieces.crate(size, rng.randf() * 10.0)
				crate.transform = Transform3D(Basis(Vector3.UP, rng.randf() * 0.4), at + Vector3.UP * size * 0.5)
				crate.visibility_range_end = 80.0
				add_child(crate)
				solid_box(Transform3D(Basis(Vector3.UP, 0.0), at), Vector3.ONE * size * 0.95, Vector3.UP * size * 0.5, "wood")
			else:
				mesh_at(barrel_mesh, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at), 80.0)
				solid_cylinder(at, 0.32, 0.8, "wood")


func _process(_delta: float) -> void:
	if film_material:
		# Clearer at night, never more than a breath of white.
		var night := WorldTime.night_now() if WorldTime.current else 0.0
		film_material.set_shader_parameter("strength", lerpf(0.08, 0.2, night))
