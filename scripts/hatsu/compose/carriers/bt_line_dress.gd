class_name BtLineDress
extends RefCounted
## Keeps a property's living detail on whatever a puppet line or sentinel is
## holding: made when a body is taken, freed when it is let go.

var _body: Node3D
var _detail: Node3D


## Call every tick with the held body (null when none).
func follow(carrier: BtHostedCarrier, body: Node3D) -> void:
	if body == _body and (body == null or is_instance_valid(_detail) or carrier.property == &"plain"):
		return
	clear()
	_body = body
	if body == null:
		return
	var radius := 0.3
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh:
			radius = maxf(radius, mesh.get_aabb().size.length() * 0.5)
			break
	_detail = carrier.dress_node(body, radius)


func detail() -> Node3D:
	return _detail if is_instance_valid(_detail) else null


func clear() -> void:
	if is_instance_valid(_detail):
		_detail.queue_free()
	_detail = null
	_body = null
