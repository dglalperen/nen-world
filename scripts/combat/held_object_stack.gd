class_name HeldObjectStack
extends Node3D
## A breaking stand: pine boards laid across two stone pillars, the classic
## test of a blow (and of Shu: a bare stave snaps on it, a coated one goes
## through). Original prop, built in code.
##
## A strike's breaking force is its offence (DamageModel: BODY_OFFENCE + the
## striking density) × sqrt(strength) × base damage / 10; every BOARD_STRENGTH
## of it takes one board, top down. A Ten fist's cross takes two, a bare stave
## one before it snaps, a settled Shu stave all three. Broken boards fall in
## halves with splinters; the stack restacks itself after a while unless
## `auto_restack` is off (a trial restacks it when it wants).

signal boards_broken(count: int, remaining: int)

const BOARD_STRENGTH := 0.6
const BOARD_SIZE := Vector3(0.44, 0.022, 0.3)
const PILLAR_SIZE := Vector3(0.2, 0.74, 0.3)
const PILLAR_GAP := 0.32
const RESTACK_TIME := 5.0

@export var board_count := 3
@export var auto_restack := true

var remaining := 0
## The last strike's breaking force (for tests and trials).
var last_force := 0.0
## Whether the last strike met boards (else the bare pillars).
var _struck_boards := false
var _boards: Array[MeshInstance3D] = []
var _body: StaticBody3D
var _shape: CollisionShape3D
var _restack_in := -1.0
var _shake := 0.0
var _board_material: StandardMaterial3D
var _board_mesh: BoxMesh


func _ready() -> void:
	add_to_group(&"strike_target")
	_build()
	restack()


## Puts a full stack of boards back on the pillars.
func restack() -> void:
	for board in _boards:
		board.queue_free()
	_boards.clear()
	for i in board_count:
		var board := MeshInstance3D.new()
		board.mesh = _board_mesh
		board.material_override = _board_material
		board.position = Vector3(0, PILLAR_SIZE.y + BOARD_SIZE.y * (i + 0.5) + 0.003 * i, 0)
		board.rotation.y = randf_range(-0.03, 0.03)
		add_child(board)
		_boards.append(board)
	remaining = board_count
	_restack_in = -1.0
	_fit_shape()


func take_strike(strike: Strike) -> DamageModel.Result:
	_struck_boards = remaining > 0
	var offence := DamageModel.BODY_OFFENCE + maxf(strike.attacker_density, 0.0)
	var force := offence * sqrt(maxf(strike.strength, 0.0)) * strike.base_damage / 10.0
	last_force = force
	var count := mini(remaining, floori(force / BOARD_STRENGTH + 0.0001))
	var result := DamageModel.Result.new()
	result.attacker_density = strike.attacker_density
	result.defender_density = 0.0
	result.damage = force * 10.0
	result.ratio = force
	result.verdict = DamageModel.Verdict.NORMAL
	for i in count:
		_break_top(strike.direction, i)
	_shake = 1.0
	if count > 0:
		NenSfx.play(&"hit_wood", strike.point, 1.0 + 1.5 * count, 1.35)
		Sfx.play_at("res://assets/audio/foley/props/wood_light", strike.point, &"Foley", -2.0, 1.25, 0.1, 4.0, 40.0)
	if remaining == 0 and auto_restack:
		_restack_in = RESTACK_TIME
	_fit_shape()
	boards_broken.emit(count, remaining)
	return result


## HeldObject.hardness_of: a blow that took boards met boards, even where
## the sweep touched a pillar first.
func surface_hardness() -> float:
	return HeldObject.TARGET_HARDNESS["boards"] if _struck_boards else HeldObject.TARGET_HARDNESS["stone"]


func _process(delta: float) -> void:
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 4.0)
		for i in _boards.size():
			_boards[i].position.x = sin(Time.get_ticks_msec() * 0.06 + i) * 0.006 * _shake
	if _restack_in > 0.0:
		_restack_in -= delta
		if _restack_in <= 0.0:
			restack()


## The top board breaks in two across the middle; the halves fold down and
## fall away from the blow.
func _break_top(direction: Vector3, order: int) -> void:
	var board: MeshInstance3D = _boards.pop_back()
	remaining = _boards.size()
	var scene := get_tree().current_scene
	var at := board.global_transform
	var half := BoxMesh.new()
	half.size = Vector3(BOARD_SIZE.x * 0.5, BOARD_SIZE.y, BOARD_SIZE.z)
	var push := Vector3(direction.x, 0, direction.z).normalized() * 0.6
	for side: float in [-1.0, 1.0]:
		var center := at * Vector3(side * BOARD_SIZE.x * 0.25, 0, 0)
		var spin := at.basis.z * side * -9.0 + Vector3(randf_range(-2, 2), randf_range(-2, 2), 0)
		HeldObjectDebris.piece(scene, half, _board_material, center, at.basis, half.size * 0.5,
			push + at.basis.x * side * 0.8 + Vector3.DOWN * (1.0 + order * 0.4), spin)
	HeldObjectDebris.splinters(scene, at.origin, Vector3.DOWN + push, Color(0.86, 0.76, 0.56))
	board.queue_free()


func _fit_shape() -> void:
	var box := _shape.shape as BoxShape3D
	var height := BOARD_SIZE.y * maxi(remaining, 1) + 0.01
	box.size = Vector3(BOARD_SIZE.x, height, BOARD_SIZE.z)
	_shape.position = Vector3(0, PILLAR_SIZE.y + height * 0.5, 0)
	# Nothing left on top: the blow passes between the pillars.
	_shape.disabled = remaining == 0


func _build() -> void:
	_board_material = StandardMaterial3D.new()
	_board_material.albedo_color = Color(0.84, 0.72, 0.52)
	_board_material.roughness = 0.75
	_board_mesh = BoxMesh.new()
	_board_mesh.size = BOARD_SIZE
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.5, 0.49, 0.46)
	stone.roughness = 0.9
	var pillar_mesh := BoxMesh.new()
	pillar_mesh.size = PILLAR_SIZE
	var pillars := StaticBody3D.new()
	pillars.name = "Pillars"
	pillars.set_meta(&"surface", "stone")
	add_child(pillars)
	for side: float in [-1.0, 1.0]:
		var x := side * (PILLAR_GAP * 0.5 + PILLAR_SIZE.x * 0.5)
		var mesh := MeshInstance3D.new()
		mesh.mesh = pillar_mesh
		mesh.material_override = stone
		mesh.position = Vector3(x, PILLAR_SIZE.y * 0.5, 0)
		pillars.add_child(mesh)
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = PILLAR_SIZE
		collision.shape = box
		collision.position = mesh.position
		pillars.add_child(collision)
	_body = StaticBody3D.new()
	_body.name = "Boards"
	_body.set_meta(&"surface", "boards")
	add_child(_body)
	_shape = CollisionShape3D.new()
	_shape.shape = BoxShape3D.new()
	_body.add_child(_shape)
