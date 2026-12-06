class_name RivalCombatProxy
extends RefCounted
## What another fighter's brain sees as a rival's `combat` while two rivals
## fight each other. SparringPartner resolves its blows and reads its
## opponent through `opponent.combat` (the player's PlayerCombat); a rival
## body has none, so in a rival-against-rival bout it lends this stand-in
## (RivalBody._get, only for the striker's own step: never visible to Hatsu
## carriers or to systems that tell the player apart by a `combat` member).
## Blows go to the rival's own take_strike, so damage, guard, reactions and
## the island's stakes are exactly those of a bout with the player.

signal strike_started(move: StrikeMove)
signal struck(target: Object, result: DamageModel.Result)
signal guard_broken()

var body: SparringPartner


func _init(body_: SparringPartner = null) -> void:
	body = body_


var health: float:
	get: return body.health if body else 0.0
	set(v):
		if body:
			body.health = v

var max_health: float:
	get: return body.max_health if body else 1.0

var guarding: bool:
	get: return body != null and body.act == SparringPartner.Act.GUARD

var striking: bool:
	get: return body != null and (body.act == SparringPartner.Act.TELL or body.act == SparringPartner.Act.STRIKE)

var guard_broken_now: bool:
	get: return body != null and body.guard.is_broken(body._time)

## The player's sequencer is not there: callers check for null.
var seq: Object = null


func receive_strike(strike: Strike) -> DamageModel.Result:
	if body == null or not is_instance_valid(body):
		return DamageModel.Result.new()
	return body.take_strike(strike)


## Feel-only calls the player's combat answers; a rival has no camera to stop.
func hit_stop(_seconds: float) -> void:
	pass


func cancel() -> void:
	pass
