class_name NenTarget
extends RefCounted
## What a composed ability can reach, seen the same way whatever it is: the
## player, the sparring partner, a training dummy, a loose prop (RigidBody3D),
## a board stack or a slab, or anything else with a take_strike(). Effects go
## through here for health, aura, blows, shoves and placement, so each one
## works on every kind of target.
##
## Kinds are recognised by shape (members and groups), not by class, so the
## effects carry no compile-time dependency on the player or opponent scripts.

enum Kind { OTHER, PLAYER, PARTNER, DUMMY, RIGID }

## Standing height of a person-sized body (player, partner, dummy).
const BODY_HEIGHT := 1.75


const PARTNER_MASS := 70.0


static func kind(node: Node) -> Kind:
	if node == null or not is_instance_valid(node):
		return Kind.OTHER
	if node is CharacterBody3D and "camera_rig" in node and "combat" in node:
		return Kind.PLAYER
	if node is CharacterBody3D and node.has_method(&"nen_push"):
		return Kind.PARTNER
	if node.is_in_group(&"training_dummy") or node.has_method(&"start_sparring"):
		return Kind.DUMMY
	if node is RigidBody3D:
		return Kind.RIGID
	return Kind.OTHER


## Camera shake for the player's own view (others ignore it).
static func shake(node: Node, trauma: float) -> void:
	if kind(node) != Kind.PLAYER:
		return
	var rig: Variant = node.get(&"camera_rig")
	if rig is Node:
		rig.call(&"add_trauma", trauma)


static func is_person(node: Node) -> bool:
	var k := kind(node)
	return k == Kind.PLAYER or k == Kind.PARTNER or k == Kind.DUMMY


## The body's own AuraState (null for things without aura).
static func aura_state(node: Node) -> AuraState:
	if node == null or not is_instance_valid(node):
		return null
	if node.has_method(&"get_aura_state"):
		return node.get_aura_state() as AuraState
	var nen: Variant = node.get(&"nen")
	if nen is Object and is_instance_valid(nen) and nen.get(&"aura") is AuraState:
		return nen.get(&"aura") as AuraState
	var aura: Variant = node.get(&"aura")
	return aura as AuraState if aura is AuraState else null


## [health, max] or [-1, -1] if it has none.
static func health_of(node: Node) -> Vector2:
	if kind(node) == Kind.PLAYER:
		var combat: Variant = node.get(&"combat")
		return Vector2(combat.health, combat.max_health) if combat else Vector2(-1, -1)
	if node != null and "health" in node:
		var max_h: Variant = node.get(&"max_health")
		return Vector2(float(node.get(&"health")), float(max_h) if max_h != null else float(node.get(&"health")))
	return Vector2(-1, -1)


## Restores up to `amount` health; returns what was actually restored.
static func heal(node: Node, amount: float) -> float:
	var h := health_of(node)
	if h.x < 0.0:
		return 0.0
	var restored := clampf(amount, 0.0, maxf(h.y - h.x, 0.0))
	if kind(node) == Kind.PLAYER:
		node.get(&"combat").health = h.x + restored
	else:
		node.set(&"health", h.x + restored)
	return restored


## A blow through the target's own receive path (DamageModel against its
## aura). Null if the target has none (a prop: it is shoved instead).
static func receive(node: Node, strike: Strike) -> DamageModel.Result:
	if kind(node) == Kind.PLAYER:
		var player := node as Node3D
		var combat: Variant = player.get(&"combat")
		if combat == null:
			return null
		var result := combat.receive_strike(strike) as DamageModel.Result
		# The player's receive path shows no number of its own.
		var root := NenFx.scene_root(player)
		if root:
			DamageNumber.spawn(root, strike.point, result, strike.caption)
		return result
	if node.has_method(&"take_strike"):
		return node.take_strike(strike) as DamageModel.Result
	push(node, strike.direction * strike.impulse, strike.point)
	return null


## Shoves the body with `impulse` (N·s) applied at `point`.
static func push(node: Node, impulse: Vector3, point: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	match kind(node):
		Kind.PLAYER:
			# Its walking steers its velocity every frame: the shove rides on
			# NenEffects and dies away instead of being cancelled at once.
			var player := node as CharacterBody3D
			var v := impulse / float(player.get(&"body_mass"))
			player.velocity.y += maxf(v.y, 0.0)
			NenEffects.of(player).add_shove(v)
		Kind.PARTNER:
			node.call(&"nen_push", impulse)
		Kind.DUMMY:
			node.call(&"apply_impulse", point, impulse)
		Kind.RIGID:
			var rigid := node as RigidBody3D
			rigid.sleeping = false
			rigid.apply_impulse(impulse, point - rigid.global_position)
		_:
			if node.has_method(&"apply_impulse") and node is Node3D:
				node.apply_impulse(impulse, point - (node as Node3D).global_position)


## Mass that resists a shove (kg).
static func mass_of(node: Node) -> float:
	match kind(node):
		Kind.PLAYER, Kind.DUMMY: return float(node.get(&"body_mass"))
		Kind.PARTNER: return PARTNER_MASS
		Kind.RIGID: return (node as RigidBody3D).mass
	return 60.0


## Height of the body (m), for placing visuals on it.
static func height_of(node: Node) -> float:
	if is_person(node):
		return BODY_HEIGHT
	var box := bounds(node)
	return maxf(box.size.y, 0.2)


## Horizontal radius of the body (m).
static func radius_of(node: Node) -> float:
	match kind(node):
		Kind.PLAYER, Kind.PARTNER: return 0.27
		Kind.DUMMY: return 0.25
	var box := bounds(node)
	return clampf(maxf(box.size.x, box.size.z) * 0.5, 0.1, 2.0)


## Where its feet are (the ground point under it).
static func feet(node: Node3D) -> Vector3:
	if is_person(node):
		return node.global_position
	var box := bounds(node)
	return node.global_position + Vector3(0, box.position.y, 0)


## Middle of the body (chest height for people).
static func center(node: Node3D) -> Vector3:
	if is_person(node):
		return node.global_position + Vector3.UP * 1.15
	var box := bounds(node)
	return node.global_position + Vector3(0, box.position.y + box.size.y * 0.5, 0)


## Bounds (local to the node's position, unrotated) of its collision shapes.
static func bounds(node: Node) -> AABB:
	if node == null or not (node is Node3D):
		return AABB(Vector3(-0.25, -0.25, -0.25), Vector3(0.5, 0.5, 0.5))
	var cached: Variant = node.get_meta(&"_nen_bounds") if node.has_meta(&"_nen_bounds") else null
	if cached is AABB:
		return cached
	var origin := (node as Node3D).global_position
	var box := AABB()
	var found := false
	for child in node.find_children("*", "CollisionShape3D", true, false):
		var cs := child as CollisionShape3D
		if cs.shape == null:
			continue
		var local_box := cs.shape.get_debug_mesh().get_aabb()
		var xf := cs.global_transform
		var world_box := xf * local_box
		world_box.position -= origin
		box = world_box if not found else box.merge(world_box)
		found = true
	if not found:
		box = AABB(Vector3(-0.25, -0.25, -0.25), Vector3(0.5, 0.5, 0.5))
	node.set_meta(&"_nen_bounds", box)
	return box


## Puts the body at `at` (its feet for people, its bottom for props) facing
## `yaw` (NAN keeps its facing).
static func place(node: Node3D, at: Vector3, yaw := NAN) -> void:
	match kind(node):
		Kind.PLAYER:
			var player := node as CharacterBody3D
			player.global_position = at
			player.velocity = Vector3.ZERO
			if not is_nan(yaw):
				player.call(&"face", yaw)
			player.reset_physics_interpolation()
		Kind.PARTNER:
			node.call(&"place", at, float(node.get(&"facing")) if is_nan(yaw) else yaw)
		Kind.RIGID:
			var rigid := node as RigidBody3D
			var box := bounds(node)
			rigid.global_position = at - Vector3(0, box.position.y, 0) + Vector3.UP * 0.02
			rigid.linear_velocity = Vector3.ZERO
			rigid.angular_velocity = Vector3.ZERO
			rigid.reset_physics_interpolation()
		_:
			if is_person(node):
				node.global_position = at
			else:
				node.global_position = at - Vector3(0, bounds(node).position.y, 0)
			node.reset_physics_interpolation()


## True if the node is something effects can still act on.
## Untyped: a freed node (a multiplayer puppet gone with its player) must
## answer false, not fail the typed-argument check.
static func alive(node) -> bool:
	return is_instance_valid(node) and node is Node and (node as Node).is_inside_tree() \
		and not (node as Node).is_queued_for_deletion()
