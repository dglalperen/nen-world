class_name NetHurtbox
extends AnimatableBody3D
## The body other players' blows and abilities find on a remote player's
## puppet: a copy of the player's collision cylinder that answers
## take_strike(), so fists, held objects, Aura Shots and composed carriers
## reach it like any training dummy, without knowing about the network.
##
## take_strike() hands the blow to the puppet's PlayerCombat.receive_strike,
## where PlayerCombat.remote_strike_hook (NetPvp) sends it to the owner's
## machine, which resolves it against the real aura and guard. Carrier
## contacts on it are taken over by NetHatsu (ComposedHatsu.net_contact_hook).
##
## While sparring between players is off the hurtbox stands down (no layer,
## out of "strike_target") and the puppet's own body collides instead, so
## players still bump into each other but can't touch each other.

var peer_id := 0
var puppet: Player
var _layer := 1


## Builds the hurtbox on `puppet_` (owned by peer `peer_id_`).
static func attach(puppet_: Player, peer_id_: int) -> NetHurtbox:
	var box := NetHurtbox.new()
	box.name = "NetHurtbox"
	box.peer_id = peer_id_
	box.puppet = puppet_
	box._layer = puppet_.collision_layer
	box.collision_mask = 0
	box.sync_to_physics = false
	box.set_meta("surface", "body")
	var source := puppet_.get_node_or_null(^"Collision") as CollisionShape3D
	var shape := CollisionShape3D.new()
	shape.name = "Collision"
	if source and source.shape:
		shape.shape = source.shape
		shape.transform = source.transform
	else:
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.3
		cylinder.height = 1.8
		shape.shape = cylinder
		shape.position = Vector3.UP * 0.9
	box.add_child(shape)
	puppet_.add_child(box)
	puppet_.add_collision_exception_with(box)
	return box


## On: this body takes blows and abilities (and is what others bump into).
## Off: out of reach; the puppet's own body collides instead.
func set_enabled(on: bool) -> void:
	collision_layer = _layer if on else 0
	puppet.collision_layer = 0 if on else _layer
	if on and not is_in_group(&"strike_target"):
		add_to_group(&"strike_target")
	elif not on and is_in_group(&"strike_target"):
		remove_from_group(&"strike_target")


var enabled: bool:
	get: return collision_layer != 0


## A blow from this machine: the owner's machine decides what it does.
func take_strike(strike: Strike) -> DamageModel.Result:
	return puppet.combat.receive_strike(strike)


## Where abilities aim on this body (its chest), as on the player.
func get_aim_point() -> Vector3:
	return puppet.global_position + Vector3.UP * 1.1
