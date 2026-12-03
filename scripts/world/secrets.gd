extends Node3D
## Places the In-hidden content of the sandbox: aura concealed so that only
## Gyo shows it. Each piece is an InHiddenPiece in group "in_hidden".
##
## - On the inner face of the long wall (z = 21.5, facing spawn): a message
##   brushed in aura.
## - From just beside spawn: a trail of aura footprints leading west to...
## - ...a pebble on a low pillar with a thread of aura rising from it.
## - Nearby: a crate with a needle of aura driven into its lid.
##
## Everything stays clear of the movement course, the props and the dummies.

## Wall inner face is at z = 21.5; the writing sits a hair in front of it.
@export var message_position := Vector3(0, 2.05, 21.47)
@export var footprints_anchor := Vector3(-4.5, 0, 9.5)
@export var pillar_position := Vector3(-10, 0, 12.6)
@export var crate_position := Vector3(-12.4, 0, 7.4)
@export var crate_yaw_degrees := 18.0


func _ready() -> void:
	var message := InHiddenMessage.new()
	message.name = "WallMessage"
	message.position = message_position
	message.rotation.y = PI  # The quad faces +Z by default; turn it to face spawn.
	add_child(message)

	var trail := InHiddenFootprints.new()
	trail.name = "Footprints"
	trail.position = footprints_anchor
	trail.end = pillar_position + Vector3(0.85, 0, -0.35)
	add_child(trail)

	var thread := InHiddenThread.new()
	thread.name = "MarkedStone"
	thread.position = pillar_position
	add_child(thread)

	var needle := InHiddenNeedle.new()
	needle.name = "NeedleCrate"
	needle.position = crate_position
	needle.rotation.y = deg_to_rad(crate_yaw_degrees)
	add_child(needle)
