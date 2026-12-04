class_name NenRevealField
extends Node3D
## Reveal: for a while, everything hidden with In within `radius` is shown as
## if the viewer looked with Gyo (concealed techniques, a dummy's guard, a
## partner's Ryu, marks, hidden messages). It drives set_gyo_reveal on the
## "in_hidden" nodes in range each frame, never below what the local player's
## own Gyo already shows, and hands them back to Gyo (or 0) when it ends.

var radius := 8.0
var duration := 6.0
var strength := 1.0
var age := 0.0
var _touched := {}


static func spawn(near: Node, at: Vector3, radius_: float, duration_: float, strength_: float) -> NenRevealField:
	var root := NenFx.scene_root(near)
	if root == null:
		return null
	var field := NenRevealField.new()
	field.radius = radius_
	field.duration = duration_
	field.strength = clampf(strength_, 0.0, 1.0)
	root.add_child(field)
	field.global_position = at
	return field


## How strongly hidden things at distance `d` show at time `t` (s since cast).
static func reveal_at(d: float, t: float, radius_: float, duration_: float, strength_: float) -> float:
	if t < 0.0 or t > duration_ or d > radius_:
		return 0.0
	# The reveal spreads out from the centre as the pulse opens (~0.5 s).
	var front := radius_ * smoothstep(0.0, 0.5, t)
	if d > front:
		return 0.0
	var edge := 1.0 - smoothstep(radius_ * 0.75, radius_, d)
	var fade := 1.0 - smoothstep(duration_ - 0.8, duration_, t)
	return clampf(strength_ * edge * fade, 0.0, 1.0)


func _process(delta: float) -> void:
	age += delta
	if age > duration:
		_release()
		queue_free()
		return
	var origin := global_position
	for node in get_tree().get_nodes_in_group(&"in_hidden"):
		if not (node is Node3D) or not node.has_method(&"set_gyo_reveal"):
			continue
		var d := (node as Node3D).global_position.distance_to(origin)
		var t := reveal_at(d, age, radius, duration, strength)
		if t <= 0.0 and not _touched.has(node.get_instance_id()):
			continue
		var own := _player_gyo(node as Node3D)
		node.set_gyo_reveal(maxf(t, own))
		_touched[node.get_instance_id()] = true


func _exit_tree() -> void:
	_release()


func _release() -> void:
	# Ids only: a touched node may have been freed since (never hold it typed).
	for id: int in _touched:
		var node := instance_from_id(id) as Node3D
		if node != null and node.is_inside_tree():
			node.call(&"set_gyo_reveal", _player_gyo(node))
	_touched.clear()


## What the local player's own Gyo shows of `node` (GyoVision's rule, roughly).
func _player_gyo(node: Node3D) -> float:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var nen: Variant = player.get(&"nen") if player else null
	if nen == null or nen.get(&"flow") == null:
		return 0.0
	var strength_: float = nen.flow.gyo_strength
	if strength_ <= 0.01:
		return 0.0
	var clarity: float = nen.aura.stats.gyo_clarity
	var d := (player.global_position + Vector3.UP * 1.6).distance_to(node.global_position)
	return strength_ * clarity * (1.0 - smoothstep(26.0 * lerpf(0.35, 1.0, clarity), 42.0 * lerpf(0.5, 1.0, clarity), d))
