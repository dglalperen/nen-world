extends "res://scripts/hatsu/compose/carriers/shot.gd"
## Mine (Emission): the ball is lobbed to stick where it lands, small and
## breathing; it arms, and goes off when something comes near or when the
## move is used again. Everything inside the blast is reached, more weakly
## toward the edge; loose things are thrown out by it (the blast's own push).
## A ball that strikes someone directly goes off on them.
##
## One mine lies armed at a time; it comes apart after a while unspent.

## Share of a shot's speed it is lobbed at.
const MINE_SPEED := 0.75


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"blast", "label": "Blast radius", "description": "How wide the detonation reaches.", "cost": 14.0, "default": 0.5},
		{"id": &"sensitivity", "label": "Sensitivity", "description": "How close something must come to set it off.", "cost": 8.0, "default": 0.5},
		{"id": &"patience", "label": "Patience", "description": "How long it lies armed before it comes apart.", "cost": 6.0, "default": 0.5},
	]


func _configure(shot: AuraShot) -> void:
	shot.speed_scale = MINE_SPEED
	shot.mine = true
	shot.blast_radius = lerpf(1.6, 4.0, param(&"blast"))
	shot.mine_life = lerpf(12.0, 45.0, param(&"patience")) * clampf(potency, 0.4, 1.4)
	shot.trigger_share = lerpf(0.35, 0.8, param(&"sensitivity"))


func _on_press_again() -> bool:
	var armed := _armed_mine()
	if armed == null:
		return false
	armed.detonate()
	player.camera_rig.kick_fov(1.5)
	return true


func _armed_mine() -> AuraShot:
	for shot in _shots:
		if is_instance_valid(shot) and shot.is_armed():
			return shot
	return null


func status_text() -> String:
	if _state == State.IDLE and _armed_mine():
		return "Mine armed: use again to set it off"
	return super()
