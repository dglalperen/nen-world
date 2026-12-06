class_name LockOn
extends RefCounted
## Soft lock-on: one fighter to keep in view and to aim at. Toggled by the
## player (`lock_on`); picks whoever is closest to where the camera looks,
## and lets go on its own when the target leaves (too far, freed, hidden).
## Anyone who can be fought is a candidate: training dummies, the sparring
## partner, wandering Nen users and other players' avatars, and on the Isle
## of Slips its conjured beasts (SlipBeast).
##
## The camera (CameraRig) frames the player and the target together; strikes
## turn to and aim at it (PlayerCombat); the body faces it while standing,
## guarding or striking, and looks at it while running.

const GROUPS := [&"training_dummy", &"sparring_partner", &"wanderer", &"remote_player", &"slip_beast"]
## Pick within this range (m) and this far off the camera's line (deg).
const PICK_RANGE := 14.0
const PICK_ANGLE := 75.0
## Let go beyond this range (m).
const KEEP_RANGE := 20.0
## Chest height (m) a target's point sits above its origin.
const CHEST := 1.2

var target: Node3D = null


## Locks onto the best candidate, or lets go if already locked. Returns the target (or null).
func toggle(player: Player) -> Node3D:
	if target:
		target = null
		return null
	target = pick(player)
	return target


## The candidate nearest the camera's line of sight, weighing distance.
func pick(player: Player, exclude: Node3D = null) -> Node3D:
	var origin := player.global_position
	var look := -player.camera_rig.get_planar_basis().z
	var best: Node3D = null
	var best_score := INF
	for node in candidates(player):
		if node == exclude:
			continue
		var offset := node.global_position - origin
		offset.y = 0.0
		var dist := offset.length()
		if dist > PICK_RANGE or dist < 0.2:
			continue
		var angle := rad_to_deg(look.angle_to(offset.normalized()))
		if angle > PICK_ANGLE:
			continue
		var score := dist + angle * 0.12
		if score < best_score:
			best_score = score
			best = node
	return best


## Everyone who could be locked onto right now.
static func candidates(player: Player) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if player == null or not player.is_inside_tree():
		return out
	for group: StringName in GROUPS:
		for node in player.get_tree().get_nodes_in_group(group):
			var n := node as Node3D
			if n and n != player and not out.has(n) and lockable(n):
				out.append(n)
	return out


## True while `node` can stay locked: in the tree, shown, not dismissed.
static func lockable(node: Node3D) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	if not node.is_visible_in_tree():
		return false
	return true


## Drops the target if it left. Call every frame.
func update(player: Player) -> void:
	# A freed target compares equal to null, so `target == null` alone kept a
	# beaten island beast (freed after it unravels) as the lock, and every
	# reader of lock_target() was handed a freed object.
	if not is_instance_valid(target):
		target = null
		return
	# Left every lockable group (a beast beaten, unravelling): let go now.
	if not GROUPS.any(func(g: StringName) -> bool: return target.is_in_group(g)):
		target = null
		return
	if not lockable(target) or player.global_position.distance_to(target.global_position) > KEEP_RANGE:
		target = null


## Where to look and aim on the target (world).
static func point_of(node: Node3D) -> Vector3:
	return node.global_position + Vector3.UP * CHEST
