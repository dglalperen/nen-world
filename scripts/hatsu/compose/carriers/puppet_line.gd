extends BtHostedCarrier
## Puppet Line as a carrier: aim at a loose object and hold; a thread of aura
## reaches it from the fingertips and soaks it, then it follows the aim at the
## range it was taken, driven by forces (it collides, pushes, strains under
## too much weight). Release to hurl it along the aim. Whatever it slams into
## is reached, harder the more energy it carried. Plays exactly as the Puppet
## Line form (Manipulation's technique runs it); a property travels with the
## object (its detail rides on it, and heavy or elastic changes the throw).

var _dress := BtLineDress.new()


static func part_params() -> Array[Dictionary]:
	return HatsuForms.params(&"puppet_line")


func _technique_path() -> String:
	return "res://scripts/nen/hatsu/manipulation.gd"


## The tell: the colour sparks at the casting fingertips.
func _begin(charge: float) -> void:
	super(charge)
	cast_flash(BtPose.hand_point(player, 1), 0.36)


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
