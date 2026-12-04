class_name NetPartnerBox
extends AnimatableBody3D
## The body a client's puppet of the host's Tsumugi shows the world (see
## NetPartners): players bump into it and blows find it, but a blow only
## makes her flinch here. Her bouts are the host's.

var partner: SparringPartner


static func attach(p: SparringPartner) -> NetPartnerBox:
	var box := NetPartnerBox.new()
	box.partner = p
	box.collision_layer = int(p.get_meta(&"net_layer", 1))
	box.collision_mask = 0
	box.sync_to_physics = false
	box.set_meta("surface", "cloth")
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.3
	cylinder.height = 1.8
	shape.shape = cylinder
	shape.position = Vector3.UP * 0.9
	box.add_child(shape)
	p.add_child(box)
	box.add_to_group(&"strike_target")
	return box


func take_strike(strike: Strike) -> DamageModel.Result:
	var result := DamageModel.Result.new()
	if is_instance_valid(partner):
		partner._react(strike, result)
	return result


func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * 1.1
