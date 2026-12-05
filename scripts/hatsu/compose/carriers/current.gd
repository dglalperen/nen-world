extends BtHostedCarrier
## Current as a carrier: hold and the aura on the fists turns to electricity
## (arcs crawling over the knuckles, a cold flicker); every blow that lands
## while they are charged discharges a bolt into the target, and the current
## jumps on to the nearest other one within its arc reach. Each bolt is a
## contact (the second at 60%), so the move's effects ride the current.
## Plays exactly as the Current form (Transmutation's technique runs it).


static func part_params() -> Array[Dictionary]:
	return HatsuForms.params(&"current")


func _technique_path() -> String:
	return "res://scripts/nen/hatsu/transmutation.gd"


## The tell: the colour cracks over both fists as they charge.
func _begin(charge: float) -> void:
	super(charge)
	for side in 2:
		cast_flash(BtPose.hand_point(player, side), 0.36)


## Latched (charged, a Riposte): the fists stay charged until a blow discharges.
func _latch_time() -> float:
	return 6.0


func _latch_done() -> bool:
	return _delivered > 0
