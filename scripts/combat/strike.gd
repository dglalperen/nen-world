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
var counter := false


## Copies the receiver contract (kind, guard wear, unblockable, knockback
## along `direction`) from the move that threw it; null leaves the defaults.
func take_contract(from_move: StrikeMove) -> void:
	if from_move == null:
		return
	kind = from_move.strike_kind
	guard_wear = from_move.guard_wear
	unblockable = from_move.unblockable
	knockback = from_move.knockback_along(direction)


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
