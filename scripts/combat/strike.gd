class_name Strike
extends RefCounted
## One blow on its way into a target: who threw it, how hard, and where it
## landed. Targets resolve it with DamageModel against their own aura.

var attacker: Node3D
var move: StrikeMove
## Damage at Ten vs Ten with strength 1, already scaled by Ko charge.
var base_damage := 0.0
## Aura density of the striking fist at contact.
var attacker_density := 1.0
## Attacker's NenController.strength_multiplier.
var strength := 1.0
## Ko charge spent on this strike (0 for normal strikes).
var ko_charge := 0.0
## Knock-back impulse (N·s), along `direction`.
var impulse := 0.0
var point := Vector3.ZERO
var direction := Vector3.FORWARD
## What the fist touched: the collider and its shape index from the shape query.
var collider: Object
var shape := -1
## Caption shown under the damage number ("AURA SHOT"); empty for plain blows.
var caption := ""
## What kind of blow: &"punch", &"kick", &"grab", &"air", &"object", &"hatsu".
var kind := &"punch"
## How much a guard that blocks it is worn (GuardState.resolve), copied from
## the move; heavies and kicks wear more than jabs.
var guard_wear := 0.15
## Grabs and throws: a guard (and a parry) doesn't stop it.
var unblockable := false
## Extra launch on a clean hit (world m/s, added to the receiver's velocity
## by receivers that can move): knock-back arcs, launchers, sweeps.
var knockback := Vector3.ZERO
## Landed inside the striker's counter window (after a parry): receivers
## should stagger on it whatever its damage (the caption reads "COUNTER").
## Also set on a counter-hit (below), so every receiver staggers on both.
var counter := false
## Landed while the receiver was winding up its own blow (its anticipation):
## bonus damage (COUNTER_HIT_DAMAGE, already in base_damage) and a sure
## stun; the caption reads "COUNTER-HIT". `counter` is set with it.
var counter_hit := false
## A clean hit lifts the receiver off its feet (uppercut, throw, a Ko heavy):
## it is airborne and open to air follow-ups (a juggle) until it lands.
## `knockback.y` carries the lift. Receivers that can't leave the ground
## treat it as a knockdown.
var launch := false
## 0 = not a juggle. 1..n: the nth blow on a body still in the air from a
## launch (damage already scaled by juggle_damage_scale). From JUGGLE_CAP on
## the body is let fall: no more lift (knockback.y <= 0), it lands and techs
## (gets up at once, briefly untouchable). See juggle_gravity_scale.
var juggle_count := 0
## The striker's Ren power at contact (0..1; 0 = not in Ren). Already in the
## density and knockback; receivers may read it for reactions and captions.
var ren := 0.0
## Charged heavy: 0..1 how long it was held (full = guard-break power; the
## guard wear is already raised to GUARD_BREAK_WEAR at full charge).
var charge := 0.0
## Thrown at a run: a sprint's flying kick or a strike carrying a sprint or a
## step's speed (more knockback; CombatPose reads pose.flying).
var flying := false

## Air blows on one launched body before it is let fall (see juggle_count).
const JUGGLE_CAP := 3
## Where a standing body is aimed at (m above its origin): the chest. Shared by
## every "aim at that body" reader (Hatsu seekers, carriers' contact points).
const CHEST_HEIGHT := 1.1
## A target whose solid colliders span less than this (m, bottom to top) is a
## low target: a sealed chest, a hovering beast, a breaking stand. Blows and
## seekers go down to it instead of at an adult's chest above it.
const LOW_BODY := 1.3
## A target's own aim point (get_aim_point) this close to its origin (m) or
## lower also makes it a low target.
const LOW_AIM_POINT := 0.95
## Guard wear of a fully charged heavy: any guard short of a Ryu wall breaks.
const GUARD_BREAK_WEAR := 4.0
## Damage multiplier of a counter-hit.
const COUNTER_HIT_DAMAGE := 1.3


## Copies the receiver contract (kind, guard wear, unblockable, knockback
## along `direction`) from the move that threw it; null leaves the defaults.
func take_contract(from_move: StrikeMove) -> void:
	if from_move == null:
		return
	kind = from_move.strike_kind
	guard_wear = from_move.guard_wear
	unblockable = from_move.unblockable
	knockback = from_move.knockback_along(direction)


## Damage scale of the nth juggle blow: each air hit on the same launched
## body is worth less, so a juggle is a reward, not a loop (1, then 0.8,
## 0.65, 0.5, then 0.35 for anything past the cap).
static func juggle_damage_scale(count: int) -> float:
	if count <= 0:
		return 1.0
	return [0.8, 0.65, 0.5][count - 1] if count <= JUGGLE_CAP else 0.35


## Gravity multiplier for a body taking its nth juggle blow: it falls faster
## with each, so it drops out of reach on its own (receivers that simulate a
## launched body multiply their gravity by this).
static func juggle_gravity_scale(count: int) -> float:
	return 1.0 + 0.35 * clampi(count, 0, JUGGLE_CAP + 1)


## Where to aim at `target`: its own get_aim_point() if it has one, a loose
## prop's centre, a low target's upper body (low_aim_y), otherwise a standing
## body's chest. A blow, a seeker or a contact point aimed at an adult's
## chest sails over a 0.5 m chest or a hovering beast; this is the one place
## that knows how tall the thing really is.
static func aim_point(target: Node3D) -> Vector3:
	if target == null or not is_instance_valid(target):
		return Vector3.ZERO
	if target.has_method(&"get_aim_point"):
		return target.call(&"get_aim_point")
	if target is RigidBody3D:
		return target.global_position
	var low := low_aim_y(target)
	if not is_nan(low):
		return Vector3(target.global_position.x, low, target.global_position.z)
	return target.global_position + Vector3.UP * CHEST_HEIGHT


## World height to aim at on a low target (see LOW_BODY, LOW_AIM_POINT), or
## NAN for a standing body (aim at it as an adult). Low: just under the top
## of what takes the blow (a lid, a back), where a downward punch or a low
## kick meets it.
static func low_aim_y(target: Node3D) -> float:
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return NAN
	if target.has_method(&"get_aim_point"):
		var p: Vector3 = target.call(&"get_aim_point")
		return p.y if p.y - target.global_position.y <= LOW_AIM_POINT else NAN
	var span := body_span(target)
	if is_nan(span.x) or span.y - span.x >= LOW_BODY:
		return NAN
	return span.y - clampf((span.y - span.x) * 0.3, 0.08, 0.25)


## Vertical extent (world y: bottom, top) of the solid colliders that take
## blows for `target` (shapes of PhysicsBody3Ds whose nearest take_strike
## owner is `target`; Areas, disabled shapes and bodies off every layer don't
## count), or (NAN, NAN) if it has none.
static func body_span(target: Node3D) -> Vector2:
	var span := _span_under(target, target, 0)
	return span if span.x <= span.y else Vector2(NAN, NAN)


static func _span_under(node: Node, target: Node3D, depth: int) -> Vector2:
	var span := Vector2(INF, -INF)
	var shape := node as CollisionShape3D
	if shape:
		var body := shape.get_parent() as PhysicsBody3D
		if body and shape.shape and not shape.disabled and body.collision_layer != 0:
			var holder := _strike_owner(body)
			if holder == null or holder == target:
				var box := shape.global_transform * _local_box(shape.shape)
				span = Vector2(box.position.y, box.end.y)
		return span
	if depth >= 4:
		return span
	for child in node.get_children():
		# Visual subtrees (a rigged model's hundreds of bones) hold no colliders.
		if child is Skeleton3D or child is VisualInstance3D:
			continue
		var s := _span_under(child, target, depth + 1)
		span = Vector2(minf(span.x, s.x), maxf(span.y, s.y))
	return span


static func _strike_owner(node: Node) -> Node:
	while node:
		if node.has_method(&"take_strike"):
			return node
		node = node.get_parent()
	return null


static func _local_box(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		var size: Vector3 = (shape as BoxShape3D).size
		return AABB(-size * 0.5, size)
	if shape is SphereShape3D:
		var r: float = (shape as SphereShape3D).radius
		return AABB(-Vector3.ONE * r, Vector3.ONE * r * 2.0)
	if shape is CapsuleShape3D:
		var c := shape as CapsuleShape3D
		return AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
	if shape is CylinderShape3D:
		var y := shape as CylinderShape3D
		return AABB(Vector3(-y.radius, -y.height * 0.5, -y.radius), Vector3(y.radius * 2.0, y.height, y.radius * 2.0))
	return shape.get_debug_mesh().get_aabb()


## Wall splat probe: is there a wall (or rock, or anything solid that isn't a
## fighter) within `reach` m of `body` along its flat `velocity`? Casts a
## chest-high sphere (a ShapeCast without the node). Returns {} or
## {point, normal, collider}. Shared by the player and any receiver that is
## thrown or knocked hard (a body that meets a wall bounces off it, open).
static func wall_check(body: PhysicsBody3D, velocity: Vector3, reach := 0.6, radius := 0.32) -> Dictionary:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if body == null or not body.is_inside_tree() or flat.length_squared() < 0.01:
		return {}
	var space := body.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, body.global_position + Vector3.UP * 1.0)
	query.motion = flat.normalized() * reach
	query.exclude = [body.get_rid()]
	query.collision_mask = body.collision_mask
	var motion := space.cast_motion(query)
	if motion.is_empty() or motion[1] >= 1.0:
		return {}
	query.transform.origin += query.motion * motion[1]
	query.motion = Vector3.ZERO
	var rest := space.get_rest_info(query)
	if rest.is_empty():
		return {}
	var collider := instance_from_id(rest.collider_id) as Node
	# Fighters, props and anything that takes a blow aren't walls.
	var node := collider
	while node:
		if node.has_method(&"take_strike") or node is CharacterBody3D or node is RigidBody3D:
			return {}
		node = node.get_parent()
	var normal: Vector3 = rest.normal
	normal.y = 0.0
	if normal.length_squared() < 0.2:
		return {} # The floor or a slope underfoot, not a wall.
	return {"point": rest.point, "normal": normal.normalized(), "collider": collider}


## True if `result` (this strike landing) floors the body: a clean hit at least
## as hard as the move's own knockdown threshold (heavies, Ko), or as
## `any_move` for anything else (0 = only moves that have one).
static func floors(strike: Strike, result: DamageModel.Result, any_move := 0.0) -> bool:
	if result == null or result.blocked or result.damage <= 0.0:
		return false
	var need := any_move
	if strike and strike.move and strike.move.knockdown_damage > 0.0:
		need = strike.move.knockdown_damage if need <= 0.0 else minf(need, strike.move.knockdown_damage)
	return need > 0.0 and result.damage >= need
