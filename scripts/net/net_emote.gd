class_name NetEmote
extends Node
## A short greeting a player shows the others: a bow (the mentor's formal
## bow, StoryPoses.bow, a little deeper) or a wave (the right hand raised and
## swung). A ProceduralPose overlay on the body for a couple of seconds; on
## the local player moving or striking ends it early. Net sends it as an
## EMOTE event and every puppet plays the same one (RemotePlayer).
##
## Keys: J bow, K wave (Net registers "emote_bow" / "emote_wave"), or the
## chat commands /bow and /wave.

enum Kind { BOW, WAVE }
const NAMES := ["bow", "wave"]
const DURATION := [2.4, 2.2]

var kind := Kind.BOW
var body: Player
var t := 0.0
var _layer := Callable()


## Plays `kind_` on `player` (replacing one already playing there).
static func play(player: Player, kind_: int) -> NetEmote:
	if player == null or not is_instance_valid(player) or player.animator == null:
		return null
	var old := player.get_node_or_null(^"Emote") as NetEmote
	if old:
		old.stop()
	var e := NetEmote.new()
	e.name = "Emote"
	e.kind = clampi(kind_, 0, Kind.size() - 1) as Kind
	e.body = player
	e.process_mode = Node.PROCESS_MODE_ALWAYS
	player.add_child(e)
	e._layer = e._overlay
	player.animator.pose.add_overlay(e._layer)
	return e


func stop() -> void:
	if is_instance_valid(body) and body.animator and body.animator.pose:
		body.animator.pose.remove_overlay(_layer)
	if not is_queued_for_deletion():
		queue_free()


func _physics_process(delta: float) -> void:
	t += delta
	if t >= DURATION[kind]:
		stop()
		return
	if is_instance_valid(body) and not body.remote:
		# The local body: walking off or throwing a blow ends it.
		var moving := Vector2(body.velocity.x, body.velocity.z).length() > 1.2
		if (moving and t > 0.3) or (body.combat and body.combat.striking):
			stop()


## 0..1 how far into the emote (eased in and out).
func weight() -> float:
	var d: float = DURATION[kind]
	return _smooth(t / 0.45) * _smooth((d - t) / 0.5)


func _overlay(pose: ProceduralPose, _delta: float) -> void:
	var w := weight()
	if w < 0.001:
		return
	match kind:
		Kind.BOW:
			StoryPoses.bow(pose, 1.7 * w)
			pose.add_rotation("Head", Vector3.RIGHT, 6.0 * w)
		Kind.WAVE:
			wave(pose, w, t)


## The right hand raised beside the head, swinging from the elbow.
static func wave(pose: ProceduralPose, w: float, time: float) -> void:
	var swing := sin(time * TAU * 1.8) * _smooth((time - 0.35) / 0.25)
	pose.add_rotation("RightArm", Vector3.BACK, -62.0 * w)
	pose.add_rotation("RightArm", Vector3.RIGHT, -18.0 * w)
	pose.add_rotation("RightForeArm", Vector3.BACK, -95.0 * w)
	pose.add_rotation("RightForeArm", Vector3.UP, 22.0 * swing * w)
	pose.add_rotation("RightHand", Vector3.BACK, 10.0 * swing * w)
	pose.add_rotation("Spine2", Vector3.BACK, 4.0 * w)
	pose.add_rotation("Head", Vector3.BACK, -5.0 * w)


static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
