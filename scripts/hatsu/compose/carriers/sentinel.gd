extends BtHostedCarrier
## Sentinel as a carrier: aim at a loose object and press; it is soaked with
## an order and let go. It hovers at your shoulder, wrapped in aura, and rams
## whatever can be struck within its watch, then drifts back, on its own until
## the order runs out (press again to call it off). Every ram that lands is a
## contact. Plays exactly as the Sentinel form (Manipulation's technique runs
## it); a property rides on the object.

var _dress := BtLineDress.new()


static func part_params() -> Array[Dictionary]:
	return HatsuForms.params(&"sentinel")


func _technique_path() -> String:
	return "res://scripts/nen/hatsu/manipulation.gd"


## The tell: the colour sparks at the casting fingertips.
func _begin(charge: float) -> void:
	super(charge)
	cast_flash(BtPose.hand_point(player, 1), 0.36)


## Latched (a Riposte, lying in wait): held until the object is soaked and
## takes its order (or nothing could be taken).
func _latch_time() -> float:
	return 2.5


func _latch_done() -> bool:
	var state := int(technique.get("_state"))
	return state == 0 or state == 5


func _tick(delta: float) -> void:
	super(delta)
	_dress.follow(self, technique.call(&"controlled_body"))


func _cancel() -> void:
	super()
	_dress.clear()


func _concealable() -> Array[Node]:
	var detail := _dress.detail()
	return [detail] if detail else []
