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


## Lying in Wait: a sentinel's order already is the waiting (once soaked it
## watches and rams whoever comes near, on its own). Set waiting like the
## other body-side carriers, it reached for a loose object only when someone
## came within BtCarrier.WAIT_RADIUS, when the aim was on them and not on a
## crate, so it almost never took anything. Now the tap soaks the object in
## the crosshair at once (as the duel sim and the presets' text assume); a
## second tap calls the order off.
func begin(charge: float) -> void:
	if trigger() == &"proximity":
		_begin(charge)
		return
	super(charge)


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


## No loose object in the aim when it reached out (ComposedHatsu says so).
func cast_miss() -> String:
	return String(technique.call(&"take_miss")) if technique else ""


func _concealable() -> Array[Node]:
	var detail := _dress.detail()
	return [detail] if detail else []
