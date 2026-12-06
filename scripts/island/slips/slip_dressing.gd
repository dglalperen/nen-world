class_name SlipDressing
extends RefCounted
## The small props each kind of slip source stands in, built in code from
## primitives (original designs): a sealed chest, a market stall, a notice
## board (or the inn's lantern post), a trial stone girded with rope and
## paper, a patch of turned earth. Each builder returns a Node3D whose
## pieces the source animates by name (the chest's "Lid", the seal's
## "Seal", the stone's "Stone"), so the look stays in one place.

const WOOD := Color(0.36, 0.25, 0.17)
const WOOD_DARK := Color(0.22, 0.15, 0.1)
const IRON := Color(0.16, 0.16, 0.17)
const STONE := Color(0.46, 0.45, 0.42)
const SOIL := Color(0.24, 0.18, 0.13)
const CLOTH := Color(0.2, 0.26, 0.38)
const ROPE := Color(0.78, 0.7, 0.52)


static func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color, name := "") -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = SlipFx.prop_material(color)
	mi.position = at
	if not name.is_empty():
		mi.name = name
	parent.add_child(mi)
	return mi


static func _cylinder(parent: Node3D, radius: float, height: float, at: Vector3, color: Color, sides := 12) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = SlipFx.prop_material(color)
	mi.position = at
	parent.add_child(mi)
	return mi


static func _collider(parent: Node3D, size: Vector3, at: Vector3, surface := "wood") -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	body.set_meta(&"surface", surface)
	parent.add_child(body)
	return body


## A paper strip with `kanji`, for seals and notices: paper shader + ink.
static func paper_strip(size: Vector2, kanji: String, red_ink := false) -> Node3D:
	var root := Node3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	var paper := MeshInstance3D.new()
	paper.name = "Paper"
	paper.mesh = quad
	var mat := SlipFx.material(&"paper")
	mat.set_shader_parameter(&"glow", 0.0)
	paper.material_override = mat
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(paper)
	if not kanji.is_empty():
		var label := Label3D.new()
		label.name = "Ink"
		label.text = kanji
		label.font = UiStyle.kanji_font()
		label.font_size = 96
		label.pixel_size = minf(size.x, size.y) * 0.0075
		label.modulate = SlipFx.SEAL_RED if red_ink else SlipFx.INK
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.render_priority = 2
		label.position = Vector3(0, 0, 0.002)
		root.add_child(label)
	return root


## A low wooden chest bound in iron with a paper seal across the lid's
## front. Children: "Lid" (hinged at the back), "Seal" (the strip),
## "Body" (StaticBody3D, takes strikes through the source).
static func chest() -> Node3D:
	var root := Node3D.new()
	_box(root, Vector3(0.8, 0.42, 0.5), Vector3(0, 0.21, 0), WOOD)
	for x: float in [-0.3, 0.3]:
		_box(root, Vector3(0.05, 0.44, 0.52), Vector3(x, 0.22, 0), IRON)
	var hinge := Node3D.new()
	hinge.name = "Lid"
	hinge.position = Vector3(0, 0.42, -0.25)
	root.add_child(hinge)
	_box(hinge, Vector3(0.84, 0.1, 0.54), Vector3(0, 0.05, 0.25), WOOD_DARK)
	for x: float in [-0.3, 0.3]:
		_box(hinge, Vector3(0.05, 0.11, 0.56), Vector3(x, 0.05, 0.25), IRON)
	var seal := paper_strip(Vector2(0.12, 0.34), "封", true)
	seal.name = "Seal"
	seal.position = Vector3(0, 0.38, 0.262)
	root.add_child(seal)
	var body := _collider(root, Vector3(0.84, 0.52, 0.54), Vector3(0, 0.26, 0))
	body.name = "Body"
	return root


## A market stall: counter, two posts, a cloth awning, a hanging line the
## slip on offer is pegged to, and a small paper sign. "Hang" marks where
## the slip hangs.
static func stall() -> Node3D:
	var root := Node3D.new()
	_box(root, Vector3(1.6, 0.9, 0.6), Vector3(0, 0.45, 0), WOOD)
	_box(root, Vector3(1.7, 0.06, 0.7), Vector3(0, 0.93, 0), WOOD_DARK)
	for x: float in [-0.8, 0.8]:
		_box(root, Vector3(0.08, 2.3, 0.08), Vector3(x, 1.15, -0.25), WOOD_DARK)
	var awning := _box(root, Vector3(1.9, 0.04, 1.0), Vector3(0, 2.25, 0.1), CLOTH)
	awning.rotation.x = -0.22
	var line := _cylinder(root, 0.006, 1.6, Vector3(0, 1.95, -0.2), ROPE, 6)
	line.rotation.z = PI * 0.5
	var hang := Node3D.new()
	hang.name = "Hang"
	hang.position = Vector3(0, 1.6, -0.15)
	root.add_child(hang)
	var sign := paper_strip(Vector2(0.22, 0.3), "換")
	sign.position = Vector3(0.55, 1.1, 0.31)
	sign.rotation.x = -0.25
	root.add_child(sign)
	_collider(root, Vector3(1.7, 0.96, 0.7), Vector3(0, 0.48, 0))
	return root


## The town's notice board: two posts, a roofed board with notices pinned
## to it; `inn` makes it the inn's lantern post with a single small board.
## "Pin" marks where the reward slip is pinned.
static func notice_board(inn := false) -> Node3D:
	var root := Node3D.new()
	var width := 0.7 if inn else 1.5
	for x: float in ([0.0] if inn else [-0.7, 0.7]):
		_box(root, Vector3(0.1, 2.2, 0.1), Vector3(x, 1.1, -0.06), WOOD_DARK)
	_box(root, Vector3(width, 0.9 if not inn else 0.55, 0.05), Vector3(0, 1.45, 0), WOOD)
	var roof := _box(root, Vector3(width + 0.3, 0.05, 0.4), Vector3(0, 2.0 if not inn else 1.85, 0.02), WOOD_DARK)
	roof.rotation.x = 0.18
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 if inn else 11
	var notes := ["告", "求", "急"] if not inn else ["宿"]
	for i in notes.size():
		var note := paper_strip(Vector2(0.24, 0.32), notes[i])
		note.position = Vector3(-0.45 + i * 0.45 if not inn else -0.16, 1.48 + rng.randf_range(-0.06, 0.06), 0.03)
		note.rotation.z = rng.randf_range(-0.06, 0.06)
		root.add_child(note)
	if inn:
		var lantern := _cylinder(root, 0.12, 0.3, Vector3(0.0, 2.05, 0.12), Color(0.95, 0.85, 0.65), 10)
		lantern.name = "Lantern"
	var pin := Node3D.new()
	pin.name = "Pin"
	pin.position = Vector3(0.45 if not inn else 0.16, 1.5, 0.06)
	root.add_child(pin)
	return root


## A standing trial stone with a rope girdle and zigzag paper streamers.
## "Stone" carries the StaticBody3D (struck in a Shu trial).
static func trial_stone() -> Node3D:
	var root := Node3D.new()
	var stone := _cylinder(root, 0.42, 1.7, Vector3(0, 0.85, 0), STONE, 9)
	stone.name = "Stone"
	(stone.mesh as CylinderMesh).top_radius = 0.3
	var rope := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.37
	torus.outer_radius = 0.44
	rope.mesh = torus
	rope.material_override = SlipFx.prop_material(ROPE)
	rope.position = Vector3(0, 1.15, 0)
	root.add_child(rope)
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		var streamer := paper_strip(Vector2(0.07, 0.22), "")
		streamer.position = Vector3(cos(a) * 0.43, 1.0, sin(a) * 0.43)
		streamer.rotation.y = -a + PI * 0.5
		root.add_child(streamer)
	var body := _collider(root, Vector3(0.75, 1.7, 0.75), Vector3(0, 0.85, 0), "stone")
	body.name = "StoneBody"
	return root


## A patch of turned earth with a few pebbles: where something is buried.
## "Mound" sinks as it is dug.
static func soil_patch(rng_seed: int) -> Node3D:
	var root := Node3D.new()
	var mound := MeshInstance3D.new()
	mound.name = "Mound"
	var sphere := SphereMesh.new()
	sphere.radius = 0.45
	sphere.height = 0.22
	sphere.radial_segments = 14
	sphere.rings = 6
	mound.mesh = sphere
	mound.material_override = SlipFx.prop_material(SOIL, 1.0)
	mound.position.y = 0.0
	root.add_child(mound)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	for i in 4:
		var pebble := MeshInstance3D.new()
		var p := SphereMesh.new()
		p.radius = rng.randf_range(0.03, 0.06)
		p.height = p.radius * 1.4
		pebble.mesh = p
		pebble.material_override = SlipFx.prop_material(STONE)
		var a := rng.randf() * TAU
		pebble.position = Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.3, 0.55)
		root.add_child(pebble)
	return root
