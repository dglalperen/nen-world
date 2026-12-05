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
