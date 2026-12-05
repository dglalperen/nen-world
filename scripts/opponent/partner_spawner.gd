extends Node3D
## Puts Tsumugi (SparringPartner) on the dojo mat: at the south-east corner,
## clear of the training dummies' spar range and of Oboro's trial spot, facing
## west along the open strip of mat so a bout (Tsumugi on the east side, the
## player on the west) stays clear of the dummies. The trials find the partner through the
## "sparring_partner" group.

const SPOT := Vector3(16.6, 0.02, 13.2)
const FACE := Vector3(10.0, 0.0, 13.2)


func _ready() -> void:
	var partner := SparringPartner.new()
	partner.name = "Tsumugi"
	partner.home = SPOT
	partner.training = PartnerProgress.shared() # Her level and record, kept between sessions.
	var d := FACE - SPOT
	partner.home_yaw = atan2(d.x, d.z)
	add_child(partner)
