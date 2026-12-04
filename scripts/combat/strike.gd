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
