class_name PlayerLook
extends Node
## The player's (or a remote player's) Appearance on their body.
##
## The local player wears AppearanceStore.current() and re-dresses whenever
## it changes (the creator, "Change appearance"). A remote puppet wears a
## plain default until its owner's profile brings their look
## (RemotePlayer.apply_profile -> `wear`).
##
## Height is a uniform scale of the model, so the hands of a taller or shorter
## body would miss the ledge in a hang: while hanging, the model is shifted so
## the hands meet the edge again (LedgeClimber keeps its fixed hang depth).

## Hands' height above the feet in the hang pose, for the unscaled X Bot (m).
const HANG_REACH := 2.0

var player: Player
var dresser: CharacterDresser
var _hang := 0.0


func _ready() -> void:
	player = get_parent() as Player
	if player.remote:
		wear(Appearance.new())
		return
	wear(AppearanceStore.current())
	AppearanceStore.hub().changed.connect(wear)


func _exit_tree() -> void:
	var hub := AppearanceStore.hub()
	if hub.changed.is_connected(wear):
		hub.changed.disconnect(wear)


func wear(look: Appearance) -> void:
	dresser = CharacterDresser.dress(player.get_node(^"Visual/LeanPivot/Model"), look)


func look() -> Appearance:
	return dresser.look if dresser else null


func _process(delta: float) -> void:
	if dresser == null or dresser.look == null:
		return
	var pose := player.animator.pose if player.animator else null
	var target := pose.hang if pose else 0.0
	_hang = lerpf(_hang, target, 1.0 - exp(-12.0 * delta))
	var s := dresser.look.height_scale()
	dresser.model.position.y = _hang * (1.0 - s) * HANG_REACH
