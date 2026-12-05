class_name HatsuRangeGrounds
extends Node3D
## The Hatsu range itself: a lane laid out on open ground just east of the
## dojo pavilion (outside every WorldLayout footprint and WorldSites clearing,
## so nothing solid lands in a reserved area), looking east into the valley.
## It exists only while a range session is on (HatsuRange spawns it and
## frees it after), in the dojo's timber and canvas:
##
##   stand        a timber sill flush with the ground and a carved plaque
##                (射場), where "Go to the range" sets the user down
##   dummy        a plain TrainingDummy, 5 m out to the left: damage,
##                effects, the Ryu habit Gyo reads
##   guard        HatsuRangeGuard, 4 m out to the right: a raised Ryu guard
##                for guard wear and breaks
##   strafer      HatsuRangeStrafer on a rail track 10 m out, running across
##                the lane: aim, seekers, beams, traps
##   wall         a plank wall with a canvas target 14 m out: slabs, pillars
##                and bulwarks against it, tethers to anchor on, a splat
##                for what gets thrown
##   props        crates, staves and stones (HeldObject) lying by the stand
##                on the left: puppet lines, sentinels, tethers, Possession
##
## Rope lines on low stakes mark the lane, and stakes mark 5 m and 10 m.
## Only the wall and the props are solid (and the targets, as dummies are);
## the sill, rails, stakes and ropes are visual only. Everything is plain
## meshes and the dojo's materials (ArchMaterials): no extra cost on Low.
## Things arrive and leave with a puff of dust, never popping.

## Where the user stands, and the way the lane runs (east, +X).
const STAND := Vector3(23.4, 0.0, 10.0)
const LANE := Vector3(1, 0, 0)
const DUMMY_AT := Vector3(28.4, 0.0, 7.6)
const GUARD_AT := Vector3(27.4, 0.0, 12.7)
const TRACK_FROM := Vector3(33.4, 0.0, 6.0)
const TRACK_TO := Vector3(33.4, 0.0, 14.0)
const WALL_AT := Vector3(37.4, 0.0, 10.0)
const WALL_SIZE := Vector3(0.22, 2.6, 5.0)
## Where Tsumugi is set down when she is called (she then fights anywhere).
const PARTNER_AT := Vector3(27.6, 0.02, 10.0)
## The lane's sides (z) and how far it runs (x).
const SIDE_Z := Vector2(4.8, 15.2)
const LANE_END_X := 38.4

var dummy: TrainingDummy
var guard: HatsuRangeGuard
var strafer: HatsuRangeStrafer
var wall: StaticBody3D
var props: Array[RigidBody3D] = []
var _decor: Node3D


## The yaw the user's body takes at the stand (the model faces +Z at 0).
static func stand_facing() -> float:
	return atan2(LANE.x, LANE.z)


## The camera yaw that looks down the lane (CameraRig.set_view).
static func camera_yaw() -> float:
	return atan2(-LANE.x, -LANE.z)


## The three targets that hold still to be hit (dummy, guard, strafer).
func targets() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for t: Node3D in [dummy, guard, strafer]:
		if t and is_instance_valid(t):
			out.append(t)
	return out


func _ready() -> void:
	name = "HatsuRangeGrounds"
	_decor = Node3D.new()
	_decor.name = "Lane"
	add_child(_decor)
	_build_lane()
	_build_track()
	_build_wall()
	_spawn_targets()
	_spawn_props()


## Frees everything with a puff of dust (props still in a hand stay: the hand
## owns them now, and they become ordinary loose props).
func teardown() -> void:
	var scene := get_parent()
	for t in targets():
		FeelFx.dust(scene, t.global_position, Vector3.ZERO, 0.7)
	for p in props:
		if not is_instance_valid(p):
			continue
		if p is HeldObject and ((p as HeldObject).held or p.get_parent() != self):
			continue
		FeelFx.dust(scene, p.global_position, Vector3.ZERO, 0.35)
		p.queue_free()
	props.clear()
	queue_free()


# --- Lane --------------------------------------------------------------------------

func _build_lane() -> void:
	var sill_mat := ArchMaterials.get_material("timber_dark")
	# The stand: a sill across the lane at the user's toes.
	_box(_decor, Vector3(0.14, 0.03, 2.6), STAND + Vector3(0.45, 0.015, 0), sill_mat)
	# The plaque on its stake, to the left of the stand, facing down the lane.
	var plaque_at := STAND + Vector3(0.2, 0, -1.9)
	_box(_decor, Vector3(0.07, 1.1, 0.07), plaque_at + Vector3(0, 0.55, 0), sill_mat)
	_box(_decor, Vector3(0.05, 0.5, 0.26), plaque_at + Vector3(-0.05, 1.0, 0), ArchMaterials.get_material("timber"))
	var carve := ArchMaterials.carving("射場", 0.0024, Color(0.1, 0.08, 0.07, 0.92), true)
	carve.position = plaque_at + Vector3(-0.081, 1.0, 0)
	carve.rotation.y = -PI * 0.5
	_decor.add_child(carve)
	# Rope lines along both sides, on low stakes.
	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_color = Color(0.62, 0.52, 0.38)
	rope_mat.roughness = 0.95
	for z: float in [SIDE_Z.x, SIDE_Z.y]:
		var x := STAND.x + 0.6
		var last := Vector3.INF
		while x <= LANE_END_X + 0.01:
			var at := Vector3(x, 0, z)
			_box(_decor, Vector3(0.06, 0.5, 0.06), at + Vector3(0, 0.25, 0), sill_mat)
			if last.is_finite():
				_box(_decor, Vector3(at.x - last.x, 0.018, 0.018), (at + last) * 0.5 + Vector3(0, 0.44, 0), rope_mat)
			last = at
			x += 3.0
	# Distance stakes on the left side: 5 m and 10 m from the stand.
	for metres: int in [5, 10]:
		var at := Vector3(STAND.x + metres, 0, SIDE_Z.x + 0.35)
		_box(_decor, Vector3(0.08, 0.8, 0.08), at + Vector3(0, 0.4, 0), sill_mat)
		var label := Label3D.new()
		label.text = "%d m" % metres
		label.font_size = 64
		label.pixel_size = 0.004
		label.modulate = Color(0.95, 0.93, 0.88, 0.95)
		label.outline_size = 10
		label.outline_modulate = Color(0.08, 0.06, 0.05, 0.8)
		label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		label.position = at + Vector3(0, 0.98, 0)
		_decor.add_child(label)


func _build_track() -> void:
	var wood := ArchMaterials.get_material("timber_dark")
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.2, 0.2, 0.22)
	iron.metallic = 0.7
	iron.roughness = 0.45
	var length := TRACK_FROM.distance_to(TRACK_TO) + 0.8
	var mid := (TRACK_FROM + TRACK_TO) * 0.5
	for x: float in [-0.34, 0.34]:
		_box(_decor, Vector3(0.05, 0.035, length), mid + Vector3(x, 0.03, 0), iron)
	var z := -length * 0.5 + 0.2
	while z <= length * 0.5 - 0.15:
		_box(_decor, Vector3(0.95, 0.03, 0.14), mid + Vector3(0, 0.012, z), wood)
		z += 0.7
	for end: Vector3 in [TRACK_FROM, TRACK_TO]:
		var out := (end - mid).normalized() * 0.55
		for x: float in [-0.34, 0.34]:
			_box(_decor, Vector3(0.12, 0.42, 0.12), end + out + Vector3(x, 0.21, 0), wood)


func _build_wall() -> void:
	wall = StaticBody3D.new()
	wall.name = "RangeWall"
	wall.set_meta(&"surface", "wood")
	add_child(wall)
	wall.global_position = WALL_AT
	var planks := ArchMaterials.get_material("timber_planks")
	var posts := ArchMaterials.get_material("timber_dark")
	_box(wall, WALL_SIZE, Vector3(0, WALL_SIZE.y * 0.5, 0), planks)
	var shape := BoxShape3D.new()
	shape.size = WALL_SIZE
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0, WALL_SIZE.y * 0.5, 0)
	wall.add_child(collision)
	for z: float in [-WALL_SIZE.z * 0.5 - 0.12, WALL_SIZE.z * 0.5 + 0.12]:
		_box(wall, Vector3(0.28, WALL_SIZE.y + 0.3, 0.24), Vector3(0, (WALL_SIZE.y + 0.3) * 0.5, z), posts)
		var post_shape := BoxShape3D.new()
		post_shape.size = Vector3(0.28, WALL_SIZE.y + 0.3, 0.24)
		var post_collision := CollisionShape3D.new()
		post_collision.shape = post_shape
		post_collision.position = Vector3(0, (WALL_SIZE.y + 0.3) * 0.5, z)
		wall.add_child(post_collision)
	_box(wall, Vector3(0.34, 0.14, WALL_SIZE.z + 0.6), Vector3(0, WALL_SIZE.y + 0.22, 0), posts)
	# A canvas target on the face toward the stand, inked with 的.
	var canvas := StandardMaterial3D.new()
	canvas.albedo_color = Color(0.86, 0.82, 0.72)
	canvas.roughness = 0.97
	_box(wall, Vector3(0.02, 1.2, 1.2), Vector3(-WALL_SIZE.x * 0.5 - 0.012, 1.45, 0), canvas)
	var mark := ArchMaterials.carving("的", 0.0085, Color(0.08, 0.06, 0.06, 0.9))
	mark.position = Vector3(-WALL_SIZE.x * 0.5 - 0.024, 1.45, 0)
	mark.rotation.y = -PI * 0.5
	wall.add_child(mark)


# --- Targets and props ---------------------------------------------------------------

func _spawn_targets() -> void:
	dummy = TrainingDummy.new()
	dummy.name = "RangeDummy"
	add_child(dummy)
	_settle(dummy, DUMMY_AT)
	guard = HatsuRangeGuard.new()
	guard.name = "RangeGuard"
	add_child(guard)
	_settle(guard, GUARD_AT)
	strafer = HatsuRangeStrafer.new()
	strafer.name = "RangeStrafer"
	strafer.track_from = TRACK_FROM
	strafer.track_to = TRACK_TO
	strafer.face_point = STAND
	add_child(strafer)
	var scene := get_parent()
	for t in targets():
		FeelFx.dust(scene, t.global_position, Vector3.ZERO, 0.8)


## Stands a post at `at`, facing the stand.
func _settle(target: Node3D, at: Vector3) -> void:
	target.global_position = at + Vector3.UP * 0.01
	var to := STAND - at
	target.rotation.y = atan2(to.x, to.z)
	target.reset_physics_interpolation()


func _spawn_props() -> void:
	var base := STAND + Vector3(2.0, 0, -3.9)
	for spot: Vector3 in [Vector3(0, 0.3, 0), Vector3(0.68, 0.3, 0.08), Vector3(0.34, 0.9, 0.04)]:
		props.append(_crate(base + spot))
	for i in 3:
		var stave := HeldObject.new()
		stave.kind = HeldObject.Kind.STICK
		add_child(stave)
		stave.global_transform = Transform3D(Basis(Vector3.FORWARD, PI * 0.5) * Basis(Vector3.RIGHT, 0.12 * i),
			base + Vector3(-0.9 + 0.12 * i, 0.06, 1.0 + 0.22 * i))
		stave.reset_physics_interpolation()
		props.append(stave)
	for i in 2:
		var stone := HeldObject.new()
		stone.kind = HeldObject.Kind.STONE
		add_child(stone)
		stone.global_position = base + Vector3(-0.4 + 0.25 * i, 0.08, 1.9)
		stone.reset_physics_interpolation()
		props.append(stone)
	var scene := get_parent()
	FeelFx.dust(scene, base, Vector3.ZERO, 0.6)


## A loose timber crate (0.6 m, light enough to throw with a puppet line).
func _crate(at: Vector3) -> RigidBody3D:
	var crate := RigidBody3D.new()
	crate.name = "RangeCrate"
	crate.mass = 14.0
	crate.set_meta(&"surface", "wood")
	add_child(crate)
	crate.global_position = at
	var size := Vector3(0.6, 0.6, 0.6)
	_box(crate, size, Vector3.ZERO, ArchMaterials.get_material("timber_planks"))
	var dark := ArchMaterials.get_material("timber_dark")
	# Corner battens, so it reads as a crate and not a block.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(crate, Vector3(0.07, 0.62, 0.07), Vector3(sx * 0.27, 0, sz * 0.27), dark)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	crate.add_child(collision)
	crate.reset_physics_interpolation()
	return crate


func _box(parent: Node, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	parent.add_child(node)
	if parent == _decor:
		node.global_position = at
	else:
		node.position = at
	return node
