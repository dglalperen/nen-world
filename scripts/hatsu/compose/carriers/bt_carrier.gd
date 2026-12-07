class_name BtCarrier
extends HatsuCarrier
## Shared ground for the body-side carriers (Enhancement, Transmutation,
## Manipulation, Specialization): In and the property's own faintness
## (fading for the naked eye, "in_hidden" for Gyo), contacts with dwell and
## colliders, aura costs, and a few lookups every carrier needs.
##
## Carriers here may also shape the body while they run; ComposedHatsu can
## multiply these in like a classic technique's (1 = no change).

## Seconds between visibility refreshes while hidden (new nodes get faded too).
const REFRESH := 0.2
## Lying in wait (proximity trigger): someone this close (m) sets it off.
const WAIT_RADIUS := 3.5

var _gyo_seen := 0.0
var _hidden_lights := {}
var _refresh := 0.0
var _waiting := false
var _wait_charge := 1.0


# --- The ComposedHatsu calls ---------------------------------------------------------
# Carriers here override the underscore versions; these add what every one of
# them shares: lying in wait for the proximity trigger, and In refreshes.
# They are kept for the design's life (never `finished`): a second use runs
# the same carrier again, so state that lasts between uses (a recorded path,
# a rest after Foresight) lasts.

func begin(charge: float) -> void:
	if _waiting:
		# Pressed again while lying in wait: stood down.
		_waiting = false
		return
	if trigger() == &"proximity":
		_waiting = true
		_wait_charge = charge
		return
	_begin(charge)


func hold(delta: float) -> void:
	if not _waiting:
		_hold(delta)


func release() -> void:
	if not _waiting:
		_release()


func tick(delta: float) -> void:
	refresh_visibility(delta)
	if _waiting and someone_near(WAIT_RADIUS) != null:
		_waiting = false
		_begin(_wait_charge)
		_release()
	_tick(delta)


func cancel() -> void:
	_waiting = false
	_cancel()


func is_active() -> bool:
	return _waiting or _is_active()


func status_text() -> String:
	return "Lying in wait" if _waiting else _status_text()


func _begin(_charge: float) -> void:
	pass


func _hold(_delta: float) -> void:
	pass


func _release() -> void:
	pass


func _tick(_delta: float) -> void:
	pass


func _cancel() -> void:
	pass


func _is_active() -> bool:
	return false


func _status_text() -> String:
	return ""


## The move's trigger (HatsuParts.TRIGGERS).
func trigger() -> StringName:
	return HatsuParts.trigger_of(move)


## True if the input is not held through the use (every trigger but press:
## ComposedHatsu calls begin and release together).
func latched() -> bool:
	return trigger() != &"press"


## The body that set the trigger off (a struck body, the one that hit you),
## or null.
func trigger_target() -> Node3D:
	if not has_meta(&"trigger_target"):
		return null
	var node: Variant = get_meta(&"trigger_target")
	return node as Node3D if is_instance_valid(node) and node is Node3D else null


## The nearest strike target within `radius` of the user (null if none).
func someone_near(radius: float) -> Node3D:
	var best: Node3D = null
	var best_d := radius
	for node in get_tree().get_nodes_in_group(&"strike_target"):
		var body := node as Node3D
		if body == null or body == player or not body.is_visible_in_tree():
			continue
		var d := body.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = body
	return best


func strength_multiplier() -> float:
	return 1.0


func speed_multiplier() -> float:
	return 1.0


func jump_multiplier() -> float:
	return 1.0


# --- Contacts --------------------------------------------------------------------

## Builds and emits a contact, with what `reach()` leaves out: dwell (lasting
## carriers), whether it is the first, and the collider touched.
func touch(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, strength := 1.0,
		dwell := 0.0, first := true, collider: Object = null, shape := -1) -> HatsuContact:
	var c := HatsuContact.new()
	c.target = target
	c.caster = player
	c.point = point
	c.normal = normal.normalized() if normal.length_squared() > 0.0 else Vector3.UP
	c.direction = direction.normalized() if direction.length_squared() > 0.0 else Vector3.FORWARD
	c.strength = strength
	c.dwell = dwell
	c.first = first
	c.move = move
	c.potency = potency
	c.collider = collider
	c.shape = shape
	dress_contact(c)
	contact.emit(c)
	return c


## The thing a collider belongs to that abilities can reach: a strike target
## (dummy, partner, slab...) or a loose body; null for walls and floors.
static func reachable_of(node: Object) -> Node3D:
	if node == null or not is_instance_valid(node):
		return null
	var n := node as Node
	while n:
		if n.has_method("take_strike") or n.is_in_group(&"strike_target"):
			return n as Node3D
		n = n.get_parent()
	return node as RigidBody3D


## Where on `target` an ability aims (a body's chest, a prop's centre, the
## top of a low target: Strike.low_aim_y).
static func aim_point(target: Node3D) -> Vector3:
	if target is RigidBody3D:
		return target.global_position
	var low := Strike.low_aim_y(target)
	if not is_nan(low):
		return Vector3(target.global_position.x, low, target.global_position.z)
	return target.global_position + Vector3.UP * Strike.CHEST_HEIGHT


# --- Aura --------------------------------------------------------------------------

## Spends a lump of aura if there is enough (true), else nothing (false).
func pay(amount: float) -> bool:
	if nen == null or nen.aura.reserve < amount:
		return false
	nen.aura.spend(amount)
	return true


## How strongly the effect shows: potency, but conditions brighten it only so far.
func shown() -> float:
	return clampf(potency, 0.0, 1.35)


# --- In, Gyo and faint properties --------------------------------------------------

## 0..1 how much of the carrier an onlooker sees: In and a faint property
## (mist) hide it from the naked eye, Gyo reads through both.
func visibility() -> float:
	var naked := (1.0 - clampf(concealment, 0.0, 1.0)) * clampf(HatsuProperty.visibility(property), 0.0, 1.0)
	return lerpf(naked, 1.0, _gyo_seen)


func on_concealment_changed() -> void:
	if _hidden():
		if not is_in_group(&"in_hidden"):
			add_to_group(&"in_hidden")
	else:
		if is_in_group(&"in_hidden"):
			remove_from_group(&"in_hidden")
		_gyo_seen = 0.0
	_apply_visibility(visibility())


## GyoVision, every frame Gyo is up.
func set_gyo_reveal(t: float) -> void:
	if is_equal_approx(t, _gyo_seen):
		return
	_gyo_seen = clampf(t, 0.0, 1.0)
	_apply_visibility(visibility())


## Keeps things spawned since faded too (called every tick).
func refresh_visibility(delta: float) -> void:
	if not _hidden():
		return
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = REFRESH
		_apply_visibility(visibility())


func _hidden() -> bool:
	return concealment > 0.001 or HatsuProperty.visibility(property) < 0.999


## Override to fade the carrier's visuals; the default fades everything under
## the carrier and under `_concealable()`.
func _apply_visibility(v: float) -> void:
	var roots: Array[Node] = [self]
	roots.append_array(_concealable())
	for root in roots:
		if is_instance_valid(root):
			_fade_tree(root, v)


## Nodes the carrier put outside itself (a detail on a held prop...).
func _concealable() -> Array[Node]:
	return []


func _fade_tree(root: Node, v: float) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is GeometryInstance3D:
			(node as GeometryInstance3D).transparency = clampf(1.0 - v, 0.0, 1.0)
		elif node is Light3D:
			var light := node as Light3D
			var id := light.get_instance_id()
			if v < 0.35 and light.visible:
				light.visible = false
				_hidden_lights[id] = true
			elif v >= 0.35 and _hidden_lights.has(id):
				light.visible = true
				_hidden_lights.erase(id)
		stack.append_array(node.get_children())
