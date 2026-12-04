class_name BtTouchLog
extends Node
## What the user's body has touched lately: every blow that landed (and the
## body that just struck the user), with when. Possession needs a medium,
## and a fresh touch is one. Lives on the player as "BtTouchLog", made by the
## first carrier that asks (BtTouchLog.of).

## Seconds an entry is kept at most.
const KEEP := 12.0
## How close (m) and how far in front a body must be to count as the one that
## just hit the user.
const HURT_REACH := 2.6

var player: Node3D
## instance id -> {"node": WeakRef, "msec": int}
var _touched := {}


static func of(p: Node3D) -> BtTouchLog:
	var existing := p.get_node_or_null(^"BtTouchLog") as BtTouchLog
	if existing:
		return existing
	var log := BtTouchLog.new()
	log.name = "BtTouchLog"
	log.player = p
	p.add_child(log)
	return log


func _ready() -> void:
	var combat: Variant = player.get(&"combat") # Duck-typed: wanderers and Tsumugi have none.
	if combat != null:
		combat.struck.connect(_on_struck)
		combat.hurt.connect(_on_hurt)


## Marks `node` as touched now.
func note(node: Node3D) -> void:
	if node == null or node == player:
		return
	_touched[node.get_instance_id()] = {"node": weakref(node), "msec": Time.get_ticks_msec()}


## True if `node` was touched within the last `seconds`.
func touched(node: Node, seconds: float) -> bool:
	if node == null:
		return false
	var entry: Dictionary = _touched.get(node.get_instance_id(), {})
	return not entry.is_empty() and Time.get_ticks_msec() - int(entry.msec) <= int(seconds * 1000.0)


## Every body still around that was touched within `seconds`, newest first.
func recent(seconds: float) -> Array[Node3D]:
	var now := Time.get_ticks_msec()
	var entries: Array = []
	for id: int in _touched.keys():
		var entry: Dictionary = _touched[id]
		var node := (entry.node as WeakRef).get_ref() as Node3D
		var age := now - int(entry.msec)
		if node == null or not is_instance_valid(node) or age > int(KEEP * 1000.0):
			_touched.erase(id)
			continue
		if age <= int(seconds * 1000.0):
			entries.append([age, node])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[Node3D] = []
	for e: Array in entries:
		out.append(e[1])
	return out


func _on_struck(target: Object, _result: DamageModel.Result) -> void:
	if target is Node3D:
		note(target as Node3D)


## Hit: the body that struck is touched too (the nearest strike target in front).
func _on_hurt(_result: DamageModel.Result) -> void:
	var facing: Vector3 = (player.get(&"visual") as Node3D if player.get(&"visual") is Node3D else player).global_basis.z
	var best: Node3D = null
	var best_d := HURT_REACH
	for node in get_tree().get_nodes_in_group(&"strike_target"):
		var body := node as Node3D
		if body == null or body == player:
			continue
		var to := body.global_position - player.global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d and (d < 0.8 or facing.dot(to / maxf(d, 0.001)) > -0.2):
			best_d = d
			best = body
	note(best)
