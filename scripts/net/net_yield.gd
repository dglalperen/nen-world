class_name NetYield
extends Node
## Giving the bout, between players: when a blow from another player (or
## their Hatsu) takes the last of a player's health, they don't fall. They
## sink into seiza, bow, and rise again with some health back, the way the
## sparring partner yields. While it lasts nothing from the others lands.
##
## On the player's own machine it holds locomotion (Player.take_movement) and
## lowers the body (set_body_pose; the snapshots carry it). Puppets get the
## same pose layer from a YIELD event (`for_puppet`), without the movement.

signal finished

## Seconds from the blow to standing again.
const DURATION := 3.6
## Share of max health it comes back with.
const RECOVER_HEALTH := 0.4

var player: Player
var puppet_mode := false
var t := 0.0
var _w_sit := 0.0
var _w_bow := 0.0
var _mover := Callable(self, "_move")
var _overlay := Callable(self, "_pose_layer")
var _done := false


## Starts a yield on the local `player_`.
static func begin(player_: Player) -> NetYield:
	var y := NetYield.new()
	y.name = "NetYield"
	y.player = player_
	player_.add_child(y)
	player_.combat.cancel()
	player_.combat.guarding = false
	player_.take_movement(y._mover)
	player_.animator.pose.add_overlay(y._overlay)
	NenSfx.play(&"zetsu_close", player_, -6.0, 0.9)
	return y


## Shows a yield on a remote player's puppet (pose only).
static func for_puppet(player_: Player) -> NetYield:
	var y := NetYield.new()
	y.name = "NetYield"
	y.player = player_
	y.puppet_mode = true
	player_.add_child(y)
	player_.animator.pose.add_overlay(y._overlay)
	return y


## Ends early (the session ended, the player teleported).
func stop() -> void:
	_finish()


func _physics_process(delta: float) -> void:
	if _done:
		return
	t += delta
	# Down into seiza, a bow, back up.
	var sit_goal := 1.0 if t < DURATION - 0.9 else 0.0
	var bow_goal := 1.0 if t > 1.0 and t < 2.3 else 0.0
	_w_sit = lerpf(_w_sit, sit_goal, 1.0 - exp(-(5.0 if sit_goal > 0.5 else 4.0) * delta))
	_w_bow = lerpf(_w_bow, bow_goal, 1.0 - exp(-4.0 * delta))
	if t >= DURATION and not puppet_mode:
		_finish()
	elif puppet_mode and t >= DURATION + 1.0:
		_finish() # Safety: the owner's end event was lost.


func _move(delta: float) -> void:
	if player.is_on_floor():
		player.velocity.y = -0.5
	else:
		player.velocity.y -= 20.0 * delta
	player.velocity.x = move_toward(player.velocity.x, 0.0, 30.0 * delta)
	player.velocity.z = move_toward(player.velocity.z, 0.0, 30.0 * delta)
	player.move_and_slide()
	player.set_body_pose(0.0, Vector3.DOWN * StoryPoses.SEIZA_DROP * _smooth(_w_sit))


func _pose_layer(pose: ProceduralPose, _delta: float) -> void:
	StoryPoses.seiza(pose, _smooth(_w_sit), sin(Time.get_ticks_msec() * 0.001 * 1.1))
	StoryPoses.bow(pose, _smooth(_w_bow) * 1.6)


func _finish() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(player):
		if not puppet_mode:
			player.release_movement(_mover)
			player.combat.health = maxf(player.combat.health, player.combat.max_health * RECOVER_HEALTH)
		if player.animator and player.animator.pose:
			player.animator.pose.remove_overlay(_overlay)
	finished.emit()
	queue_free()


func _exit_tree() -> void:
	if not _done and is_instance_valid(player):
		_done = true
		if not puppet_mode:
			player.release_movement(_mover)
		if player.animator and player.animator.pose:
			player.animator.pose.remove_overlay(_overlay)


static func _smooth(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)
