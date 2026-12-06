extends Node3D
## Builds the training compound: stairs, ramps, jump posts, the props yard,
## ledge walls, the landmark lantern towers, the long courtyard wall and the
## dojo. Player spawns at the origin looking down -Z.
##
## Layout (top view, -Z is "north"):
##   x = 0      granite steps (0.18 m and 0.36 m risers) up to a 1.8 m terrace
##   x = +8..20 timber ramps at 15°, 30°, 45°; a 55° rock slab (too steep)
##   x = -7     jump posts, 0.5 m to 2.5 m
##   x = -16    crates, a pyramid and balls to push around
##   z = -22    ledge walls 2.2 m, 3.0 m and 3.6 m tall, to grab and climb
##   x = 8..18, z = 5..15  dojo: a tatami floor under a tiled pavilion, dummies
##
## Every gameplay body keeps the prototype's collision box, transform, mass
## and creation order; only the visuals (scripts/world/architecture/) change.
## The dojo pavilion and the dressing are added after all of them.

## Training dummies: position and the point they face.
const DUMMY_SPOTS := [Vector3(10.5, 0, 8.0), Vector3(13.5, 0, 10.5), Vector3(16.0, 0, 7.0)]
const DUMMY_FACE := Vector3(9.0, 0, 3.0)
## One character carved on each landmark tower, going round.
const LANDMARK_GLYPHS := ["心", "技", "体", "気", "静", "動", "守", "破", "離", "誠", "忍", "道"]

var _crate_count := 0


func _ready() -> void:
	_build_stairs(Vector3(0, 0, -8), 10, 0.18, 0.32, 3.0)
	_build_stairs(Vector3(3.5, 0, -8), 5, 0.36, 0.64, 2.0)
	var deck_size := Vector3(7.5, 1.8, 4)
	_static_box(deck_size, Vector3(1.6, 0.9, -11.2 - 2.0), ArchPieces.terrace(deck_size)).set_meta("surface", "stone")
	_build_ramps()
	_build_platforms()
	_build_props()
	_build_ledge_walls()
	_build_landmarks()
	_build_training_ground()
	var dojo := DojoPavilion.new()
	dojo.name = "Dojo"
	dojo.position = Vector3(13, 0, 10)
	add_child(dojo)
	var dressing := CompoundDressing.new()
	dressing.name = "Dressing"
	add_child(dressing)
	add_child(ValleyPier.new())  # The ferry to Fudajima, at the valley's east edge (scripts/island/world/).


func _build_stairs(start: Vector3, steps: int, rise: float, run: float, width: float) -> void:
	for i in steps:
		var height := rise * (i + 1)
		var size := Vector3(width, height, run)
		_static_box(size, start + Vector3(0, height * 0.5, -run * (i + 0.5)), ArchPieces.step(size, rise)).set_meta("surface", "stone")


func _build_ramps() -> void:
	var angles := [15.0, 30.0, 45.0, 55.0]
	var length := 7.0
	for i in angles.size():
		var angle := deg_to_rad(angles[i])
		var x := 9.0 + i * 3.5
		var top := length * sin(angle)
		var ramp := Transform3D(Basis(Vector3.RIGHT, angle), Vector3.ZERO)
		ramp.origin = Vector3(x, top * 0.5 - 0.2 * cos(angle), -4.0 - length * 0.5 * cos(angle))
		var ramp_size := Vector3(3, 0.4, length)
		_static_box_xform(ramp_size, ramp, ArchPieces.ramp(ramp_size, ramp, angles[i] > 50.0)).set_meta("surface", "rock" if angles[i] > 50.0 else "wood")
		var deck_z := -4.0 - length * cos(angle) - 1.5
		var deck_size := Vector3(3, top, 3)
		_static_box(deck_size, Vector3(x, top * 0.5, deck_z), ArchPieces.terrace(deck_size)).set_meta("surface", "stone")


func _build_platforms() -> void:
	var heights := [0.5, 1.0, 1.5, 2.0, 2.5]
	for i in heights.size():
		var h: float = heights[i]
		var size := Vector3(2.2, h, 2.2)
		_static_box(size, Vector3(-7, h * 0.5, -3.0 - i * 3.2), ArchPieces.platform(size, i)).set_meta("surface", "wood")


func _build_props() -> void:
	var origin := Vector3(-16, 0, -4)
	# Light crates (0.5 m, 8 kg) in a loose grid.
	for ix in 3:
		for iz in 3:
			_crate(Vector3.ONE * 0.5, 8.0, origin + Vector3(ix * 1.2, 0.25, iz * 1.2))
	# Medium crates (1 m, 40 kg) and a heavy granite block (1.5 m, 400 kg).
	_crate(Vector3.ONE, 40.0, origin + Vector3(4.5, 0.5, 0))
	_crate(Vector3.ONE, 40.0, origin + Vector3(4.5, 0.5, 2.2))
	_crate(Vector3.ONE * 1.5, 400.0, origin + Vector3(4.5, 0.75, -3), ArchPieces.heavy_block(1.5)).set_meta("surface", "stone")
	# Pyramid of light crates.
	var base := origin + Vector3(0, 0, -6)
	for layer in 4:
		for i in 4 - layer:
			_crate(Vector3.ONE * 0.6, 10.0, base + Vector3(i * 0.62 + layer * 0.31, 0.3 + layer * 0.6, 0))
	# Balls, lightest to heaviest: woven rattan, leather, a strength stone.
	for i in 3:
		_ball(0.35 + i * 0.15, 5.0 + i * 10.0, origin + Vector3(-3, 1.0, i * 2.0), i)


func _build_ledge_walls() -> void:
	var heights := [2.2, 3.0, 3.6]
	for i in heights.size():
		var h: float = heights[i]
		var size := Vector3(3.5, h, 2)
		_static_box(size, Vector3(-4.5 + i * 4.5, h * 0.5, -23), ArchPieces.ledge_wall(size)).set_meta("surface", "stone")


func _build_landmarks() -> void:
	for i in 12:
		var angle := TAU * i / 12.0
		var pos := Vector3(cos(angle), 0, sin(angle)) * 45.0
		var size := Vector3(1.5, 8, 1.5)
		_static_box(size, pos + Vector3.UP * 4.0, ArchPieces.pillar(size, pos, LANDMARK_GLYPHS[i])).set_meta("surface", "stone")
	var wall_size := Vector3(20, 4, 1)
	_static_box(wall_size, Vector3(0, 2, 22), ArchPieces.courtyard_wall(wall_size)).set_meta("surface", "plaster")


func _build_training_ground() -> void:
	# A low sparring mat (2 cm: walk-on, no step), laid as the dojo floor.
	var mat_size := Vector3(10, 0.02, 10)
	_static_box(mat_size, Vector3(13, 0.01, 10), ArchPieces.dojo_floor(mat_size)).set_meta("surface", "tatami")
	for i in DUMMY_SPOTS.size():
		var dummy := TrainingDummy.new()
		dummy.position = DUMMY_SPOTS[i] + Vector3.UP * 0.02
		add_child(dummy)
		dummy.name = "Dummy%d" % (i + 1)
		dummy.look_at(DUMMY_FACE + Vector3.UP * 0.02, Vector3.UP, true)


func _static_box(size: Vector3, center: Vector3, skin: Array) -> StaticBody3D:
	return _static_box_xform(size, Transform3D(Basis.IDENTITY, center), skin)


func _static_box_xform(size: Vector3, xform: Transform3D, skin: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = xform
	_attach_box(body, size, skin)
	add_child(body)
	return body


## A loose box. Crates get a wooden skin unless `skin` is given.
func _crate(size: Vector3, mass: float, center: Vector3, skin: Array = []) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = mass
	body.position = center
	body.set_meta("surface", "wood")
	_crate_count += 1
	if skin.is_empty():
		skin = [ArchPieces.crate(size.x, 0.37 + _crate_count * 1.618)]
	_attach_box(body, size, skin)
	add_child(body)
	return body


func _ball(radius: float, mass: float, center: Vector3, kind: int) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = mass
	body.position = center
	body.set_meta("surface", ["rattan", "leather", "stone"][kind])
	var shape := SphereShape3D.new()
	shape.radius = radius
	_attach(body, shape, [ArchPieces.ball(radius, kind)])
	add_child(body)
	return body


func _attach_box(body: CollisionObject3D, size: Vector3, skin: Array) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_attach(body, shape, skin)


func _attach(body: CollisionObject3D, shape: Shape3D, skin: Array) -> void:
	for node: Node3D in skin:
		body.add_child(node)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
