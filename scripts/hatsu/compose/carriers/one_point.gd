extends BtHostedCarrier
## One Point as a carrier: hold and the aura pools in the right fist (a dense
## knot of smoke in the ability's colour, wisps streaming in), the rest of the body thinning
## and slowing; the next right that lands carries all of it into what it
## hits as one contact, and the fist must be gathered again. Plays exactly as
## the One Point form (Enhancement's technique runs it); the blow's force is
## the move's effects', scaled by how full the fist was.

var _dressed := false
var _detail: Node3D


static func part_params() -> Array[Dictionary]:
	return HatsuForms.params(&"one_point")


func _technique_path() -> String:
	return "res://scripts/nen/hatsu/enhancement.gd"


## Latched (a charged gather): the fist stays gathered until a right lands.
func _latch_time() -> float:
	return 6.0


func _latch_done() -> bool:
	return _delivered > 0


## The tell: the colour flares at the right fist as the gather begins.
func _begin(charge: float) -> void:
	super(charge)
	cast_flash(BtPose.hand_point(player, 1), 0.4)


func _tick(delta: float) -> void:
	super(delta)
	if _dressed:
		return
	var point := technique.get("_point") as OnePointVisual
	if point == null:
		return
	_dressed = true
	point.set_tint(aura_tint())
	HatsuProperty.dress(point.glow_material(), property, aura_tint())
	_detail = dress_node(point, 0.13)


func _cancel() -> void:
	super()
	if is_instance_valid(_detail):
		_detail.queue_free()
	_detail = null
	_dressed = false
