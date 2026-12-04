class_name HeldObject
extends RigidBody3D
## A loose prop a hand can pick up, swing and throw: a bamboo stave or a
## fist-sized river stone. Original props, built in code.
##
## - Free, it is an ordinary rigid body (group "holdable"). HeldObjectHands
##   picks it up: the body is frozen out of the world and its `model` moves
##   into the hand (so it follows the posed bone every frame); let go, the
##   body takes the model's place and flies with the given velocity.
## - Shu: `coat` 0..1 is set by the hands while held, and a thrown object
##   keeps its coat for a while after it leaves the hand (it fades over
##   COAT_FADE seconds). ShuCoat draws it.
## - Breaking: bare, a stave snaps on the first real blow and a stone thrown
##   hard into something hard shatters; a coated one holds
##   (DamageModel.object_toughness). Snapping spawns falling halves and
##   splinters; shattering, shards and grit.
## - Thrown, it strikes what it hits: anything with take_strike() gets a
##   Strike with the object's density (hardness, plus the coat's aura).

signal broke

enum Kind { STICK, STONE }

## Seconds a thrown object keeps its coat after leaving the hand (it fades).
const COAT_FADE := 2.5
## Below this speed (m/s) a thrown object has landed and stops striking.
const LANDED_SPEED := 1.2
const TARGET_HARDNESS := {"wood": 1.0, "tatami": 0.6, "stone": 2.0, "rock": 2.0, "plaster": 1.6,
	"rattan": 0.5, "leather": 0.6, "grass": 0.3, "dirt": 0.4, "boards": 1.4}

@export var kind := Kind.STICK

## Length (m) for a stave; diameter for a stone.
var length := 1.15
var radius := 0.017
## Where the hand holds it (object space) and the direction from there to
## the striking end.
var grip_point := Vector3.ZERO
var grip_axis := Vector3.UP
## Hardness in Ten-density units (see DamageModel), and how much stress it
## takes bare before it breaks.
var hardness := 0.6
var toughness := 0.55
## Multiplier on a strike's base damage when struck with it.
var damage_scale := 1.15
## 0..1 Shu coat, and its density (shu_density × the arm's density).
var coat := 0.0
var coat_density := 1.0
var held := false
var broken := false
## The visible part: moves into the hand while held.
var model: Node3D
var shu_coat: ShuCoat

var _thrown := false
var _thrown_by: Node3D
var _thrown_age := 0.0
var _throw_coat := 0.0
var _hit_ids := {}
## Velocity before this step's contacts (body_entered sees it after the bounce).
var _flight_velocity := Vector3.ZERO
var _saved_layer := 1
var _saved_mask := 1


func _ready() -> void:
	add_to_group(&"holdable")
	_build()
	contact_monitor = true
	max_contacts_reported = maxi(max_contacts_reported, 4)
	continuous_cd = true
	body_entered.connect(_on_body_entered)
	_attach_coat.call_deferred()


func _attach_coat() -> void:
	if shu_coat:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Player
	var noise: Texture3D = null
	if player and player.has_node(^"AuraVisual"):
		noise = (player.get_node(^"AuraVisual") as AuraVisual).noise
	shu_coat = ShuCoat.new()
	shu_coat.name = "ShuCoat"
	model.add_child(shu_coat)
	shu_coat.build(model, noise)


## Length from the grip to the striking end (m): what it adds to a reach.
var reach: float:
	get: return length - grip_point.dot(grip_axis) if kind == Kind.STICK else radius

## A word for prompts.
var noun: String:
	get: return "stave" if kind == Kind.STICK else "stone"


## World position of the point `t` (0 = grip, 1 = the striking end).
func point_along(t: float) -> Vector3:
	return model.global_transform * (grip_point + grip_axis * reach * t)


func _physics_process(delta: float) -> void:
	if shu_coat:
		shu_coat.coat = coat
		shu_coat.density = coat_density
	if not _thrown:
		return
	_thrown_age += delta
	_flight_velocity = linear_velocity
	coat = _throw_coat * (1.0 - smoothstep(0.0, COAT_FADE, _thrown_age))
	if _thrown_age > 0.25 and linear_velocity.length() < LANDED_SPEED:
		_thrown = false
		_thrown_by = null
		coat = 0.0


# --- Holding --------------------------------------------------------------------

## Takes the object into `grip` (a node in the hand): the body leaves the
## world, the model follows the hand.
func pick_up(grip: Node3D) -> void:
	if held or broken:
		return
	held = true
	_thrown = false
	_saved_layer = collision_layer
	_saved_mask = collision_mask
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	model.reparent(grip, false)
	model.transform = Transform3D(Basis.IDENTITY, -grip_point)
	remove_from_group(&"holdable")


## Puts the object back in the world where the hand has it, moving at
## `velocity` and spinning at `spin`. A thrown object strikes what it hits
## for a while (`thrower` is its attacker).
func let_go(velocity: Vector3, spin: Vector3, thrower: Node3D = null) -> void:
	if not held:
		return
	held = false
	var at := model.global_transform.orthonormalized()
	model.reparent(self, false)
	model.transform = Transform3D.IDENTITY
	global_transform = at
	reset_physics_interpolation()
	collision_layer = _saved_layer
	collision_mask = _saved_mask
	freeze = false
	linear_velocity = velocity
	angular_velocity = spin
	add_to_group(&"holdable")
	if thrower:
		_thrown = true
		_thrown_by = thrower
		_thrown_age = 0.0
		_flight_velocity = velocity
		_throw_coat = coat
		_hit_ids.clear()
		add_collision_exception_with(thrower)
		_forget_thrower.call_deferred(thrower)
	else:
		coat = 0.0


func _forget_thrower(thrower: Node3D) -> void:
	await get_tree().create_timer(0.35).timeout
	if is_instance_valid(thrower) and is_instance_valid(self):
		remove_collision_exception_with(thrower)


# --- Impacts --------------------------------------------------------------------

## Would a blow of `force` into a surface of `target_hardness` break it? If so
## it breaks (snaps or shatters) and this returns true; a coat that held
## flares instead.
func take_impact(target_hardness: float, force: float, at: Vector3, direction: Vector3) -> bool:
	if broken:
		return true
	var stress := DamageModel.object_stress(target_hardness, force)
	var tough := DamageModel.object_toughness(toughness, coat, coat_density)
	if stress > tough:
		shatter(at, direction)
		return true
	if shu_coat and coat > 0.05:
		shu_coat.flare(clampf(stress / maxf(tough, 0.01) * 1.5, 0.3, 1.0))
	return false


## Hardness of what a collider is made of (its "surface" metadata). A
## target that knows better (`surface_hardness()`, e.g. a breaking stand
## whose boards took the blow, wherever the sweep touched it first) decides.
static func hardness_of(collider: Object) -> float:
	var node := collider as Node
	while node:
		if node.has_method(&"surface_hardness"):
			return node.call(&"surface_hardness")
		node = node.get_parent()
	node = collider as Node
	while node:
		if node.has_meta(&"surface"):
			return TARGET_HARDNESS.get(str(node.get_meta(&"surface")), 1.0)
		if node.has_method(&"take_strike"):
			return 1.0
		node = node.get_parent()
	return 1.0


func _on_body_entered(body: Node) -> void:
	if not _thrown or broken or held:
		return
	var flight := _flight_velocity if _flight_velocity.length() > linear_velocity.length() else linear_velocity
	var speed := flight.length()
	if speed < 3.0:
		return
	var key := body.get_instance_id()
	if _hit_ids.has(key):
		return
	_hit_ids[key] = true
	var direction := flight.normalized()
	var at := global_position
	var target := _target_of(body)
	var force := speed / 12.0
	if target:
		var strike := Strike.new()
		strike.attacker = _thrown_by
		strike.base_damage = 7.0 * damage_scale * clampf(speed / 14.0, 0.3, 1.6)
		strike.attacker_density = DamageModel.object_density(hardness, coat, coat_density, 1.0)
		strike.strength = 1.0
		strike.impulse = mass * speed * 2.5
		strike.direction = direction
		strike.point = at
		strike.collider = body
		strike.shape = 0
		strike.caption = "SHU" if coat > 0.4 else ""
		var result: DamageModel.Result = target.take_strike(strike)
		NenSfx.strike_landed(strike, result, clampf(result.damage / 40.0, 0.1, 1.0) if result else 0.3)
		HitEffect.spawn(get_tree().current_scene, at, -direction, 0.45 + 0.4 * coat, false)
		var nen := _thrown_by.get(&"nen") as NenController if _thrown_by else null
		if nen and coat > 0.05:
			nen.report_shu_use(clampf(speed / 16.0, 0.0, 1.0))
		# A blow on a body: it bounces off and drops.
		linear_velocity = -direction * speed * 0.18 + Vector3.UP * 1.5
	_flight_velocity = linear_velocity
	take_impact(hardness_of(body), force, at, direction)


func _target_of(collider: Object) -> Node:
	var node := collider as Node
	while node:
		if node.has_method(&"take_strike") and node != self:
			return node
		node = node.get_parent()
	return null


## Breaks the object: a stave snaps into two falling halves and splinters, a
## stone into shards and grit. The object itself is gone.
func shatter(at: Vector3, direction: Vector3) -> void:
	if broken:
		return
	broken = true
	var scene := get_tree().current_scene
	var basis_now := model.global_basis.orthonormalized()
	var origin := model.global_position
	var fling := direction if direction.length_squared() > 0.01 else Vector3.UP
	if kind == Kind.STICK:
		# The break sits a little past the grip, where the blow bent it.
		var split := grip_point + grip_axis * reach * 0.45
		var butt_len := split.dot(grip_axis)
		var tip_len := length - butt_len
		_debris(scene, basis_now, origin + basis_now * (grip_axis * butt_len * 0.5), butt_len,
			-fling * 1.2 + Vector3.UP * 1.0, Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)))
		_debris(scene, basis_now, origin + basis_now * (split + grip_axis * tip_len * 0.5), tip_len,
			fling * 3.5 + Vector3.UP * 2.5, Vector3(randf_range(-14, 14), randf_range(-4, 4), randf_range(-14, 14)))
		HeldObjectDebris.splinters(scene, origin + basis_now * split, fling, Color(0.82, 0.74, 0.52))
		NenSfx.play(&"hit_wood", origin + basis_now * split, 2.0, 1.55)
		Sfx.play_at("res://assets/audio/foley/props/wood_light", origin + basis_now * split, &"Foley", -2.0, 1.7, 0.08, 4.0, 40.0)
	else:
		for i in 5:
			var shard_dir := (fling * -0.4 + Vector3(randf_range(-1, 1), randf_range(0.2, 1.2), randf_range(-1, 1))).normalized()
			HeldObjectDebris.shard(scene, at + shard_dir * 0.03, radius * randf_range(0.35, 0.55), shard_dir * randf_range(2.0, 4.5))
		HeldObjectDebris.splinters(scene, at, -fling, Color(0.58, 0.57, 0.55))
		Sfx.play_at("res://assets/audio/foley/props/stone_light", at, &"Foley", 0.0, 1.45, 0.08, 4.0, 40.0)
	broke.emit()
	queue_free()


func _debris(scene: Node, basis_: Basis, center: Vector3, piece_length: float, velocity: Vector3, spin: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = maxf(piece_length, 0.05)
	mesh.radial_segments = 10
	mesh.rings = 1
	var up := basis_ * grip_axis
	HeldObjectDebris.piece(scene, mesh, _stick_material(), center, _basis_along(up),
		Vector3(radius, piece_length * 0.5, radius), velocity, spin)


# --- Construction ----------------------------------------------------------------

func _build() -> void:
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	var shape := CollisionShape3D.new()
	if kind == Kind.STICK:
		length = 1.15
		radius = 0.017
		mass = 0.5
		hardness = 0.6
		toughness = 0.55
		damage_scale = 1.15
		grip_point = Vector3(0, 0.2, 0)
		grip_axis = Vector3.UP
		set_meta(&"surface", "wood")
		var cylinder := CylinderShape3D.new()
		cylinder.radius = radius + 0.004
		cylinder.height = length
		shape.shape = cylinder
		shape.position = Vector3.UP * length * 0.5
		_build_stave()
	else:
		radius = 0.065
		mass = 0.9
		hardness = 0.9
		toughness = 0.9
		damage_scale = 1.0
		grip_point = Vector3.ZERO
		grip_axis = Vector3.UP
		set_meta(&"surface", "stone")
		var sphere := SphereShape3D.new()
		sphere.radius = radius * 0.9
		shape.shape = sphere
		_build_stone()
	add_child(shape)
	angular_damp = 0.6


## A bamboo stave: a pale culm with darker nodes, cut square at both ends.
func _build_stave() -> void:
	var culm := CylinderMesh.new()
	culm.top_radius = radius * 0.94
	culm.bottom_radius = radius
	culm.height = length
	culm.radial_segments = 12
	culm.rings = 1
	var body := MeshInstance3D.new()
	body.name = "Culm"
	body.mesh = culm
	body.material_override = _stick_material()
	body.position = Vector3.UP * length * 0.5
	model.add_child(body)
	var node_mesh := CylinderMesh.new()
	node_mesh.top_radius = radius * 1.09
	node_mesh.bottom_radius = radius * 1.09
	node_mesh.height = 0.012
	node_mesh.radial_segments = 12
	node_mesh.rings = 1
	var node_material := StandardMaterial3D.new()
	node_material.albedo_color = Color(0.56, 0.48, 0.3)
	node_material.roughness = 0.6
	for y: float in [0.09, 0.36, 0.63, 0.9]:
		var ring := MeshInstance3D.new()
		ring.mesh = node_mesh
		ring.material_override = node_material
		ring.position = Vector3.UP * length * y
		model.add_child(ring)
	# A cloth wrap where the hand goes.
	var wrap := CylinderMesh.new()
	wrap.top_radius = radius * 1.12
	wrap.bottom_radius = radius * 1.12
	wrap.height = 0.16
	wrap.radial_segments = 12
	wrap.rings = 1
	var wrap_material := StandardMaterial3D.new()
	wrap_material.albedo_color = Color(0.2, 0.22, 0.3)
	wrap_material.roughness = 0.95
	var grip := MeshInstance3D.new()
	grip.mesh = wrap
	grip.material_override = wrap_material
	grip.position = grip_point
	model.add_child(grip)


static var _stick_mat: StandardMaterial3D

static func _stick_material() -> StandardMaterial3D:
	if _stick_mat == null:
		_stick_mat = StandardMaterial3D.new()
		_stick_mat.albedo_color = Color(0.78, 0.7, 0.47)
		_stick_mat.roughness = 0.45
	return _stick_mat


## A river stone: a slightly flattened, lumpy sphere, dark grey and smooth.
func _build_stone() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 16
	sphere.rings = 10
	var material := StandardMaterial3D.new()
	var tone := randf_range(0.36, 0.5)
	material.albedo_color = Color(tone, tone * 0.98, tone * 0.95)
	material.roughness = 0.62
	var stone := MeshInstance3D.new()
	stone.name = "Stone"
	stone.mesh = sphere
	stone.material_override = material
	stone.scale = Vector3(randf_range(1.0, 1.2), randf_range(0.72, 0.85), randf_range(0.9, 1.05))
	stone.rotation = Vector3(0, randf() * TAU, randf_range(-0.2, 0.2))
	model.add_child(stone)


static func _basis_along(up: Vector3) -> Basis:
	var y := up.normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length_squared() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y)).orthonormalized()
