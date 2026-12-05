extends BtHostedCarrier
## Rewind as a carrier: the last seconds of the body's path are kept; hold to
## see it (a smoke ribbon back along it, a ghost where it begins), release to
## be pulled back along it in a rush, with the harm taken since undone. Plays
## exactly as the Rewind form (Specialization's technique runs it).
##
## It works on the user (a SELF carrier): arriving back is one contact on the
## user's own body (more mending, a shield on arrival, eyes opened...).

var _was_travelling := false


static func part_params() -> Array[Dictionary]:
	return HatsuForms.params(&"rewind")


func _technique_path() -> String:
	return "res://scripts/nen/hatsu/specialization.gd"


## The tell: the colour flares at the chest as the kept path is called up.
func _begin(charge: float) -> void:
	super(charge)
	cast_flash(BtPose.chest_point(player), 0.5)


func _tick(delta: float) -> void:
	super(delta)
	var travelling := float(technique.get("_travel_t")) >= 0.0
	if _was_travelling and not travelling and float(technique.get("_cooldown")) > 0.0:
		HatsuSfx.carrier(self, &"end")
		touch(player, player.global_position + Vector3.UP * 1.1, Vector3.UP, player.visual.global_basis.z, 1.0)
	_was_travelling = travelling
