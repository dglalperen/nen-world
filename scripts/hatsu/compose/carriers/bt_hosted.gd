class_name BtHostedCarrier
extends BtCarrier
## A carrier that runs one of the classic forms (One Point, Cling, Current,
## Puppet Line, Sentinel, Foresight, Rewind) through its own technique script,
## so the composed move moves, looks and sounds exactly like the form, while
## its blows become contacts (HostableTechnique.deliver) for the move's
## effects. Subclasses name the script and add their own contacts.
##
## With a trigger that doesn't hold the input (charge, a Follow-through, a
## Riposte, lying in wait, a fuse) begin and release come together; the form
## is then held for it for `_latch_time()` or until `_latch_done()`.

var technique: HostableTechnique
## Held for a latched trigger, and for how much longer (s).
var _auto_hold := false
var _auto_left := 0.0
## Contacts delivered since the last begin.
var _delivered := 0


## res:// path of the technique script that carries this form (override).
func _technique_path() -> String:
	return ""


## The form id (the carrier id).
func _form() -> StringName:
	return StringName(get_script().resource_path.get_file().get_basename())


## Seconds the form is held for a latched trigger (0 = let go at once).
func _latch_time() -> float:
	return 0.0


## True once a latched use has done its work (override).
func _latch_done() -> bool:
	return false


func _ready() -> void:
	var script: Script = load(_technique_path())
	technique = script.new()
	technique.name = "Technique"
	technique.player = player
	technique.nen = nen
	technique.category = HatsuParts.CARRIERS.get(_form(), NenType.Type.ENHANCER)
	technique.host = self
	technique.host_form = _form()
	technique.concealment = concealment
	technique.reached.connect(_on_reached)
	add_child(technique)
	technique.on_design_changed()
	_on_hosted()
	if concealment > 0.0 or HatsuProperty.visibility(property) < 0.999:
		on_concealment_changed()


## The technique is built (override to bind extra signals, dress visuals).
func _on_hosted() -> void:
	pass


func _begin(_charge: float) -> void:
	_delivered = 0
	_auto_hold = latched() and _latch_time() > 0.0
	_auto_left = _latch_time()
	technique._press()
	HatsuSfx.carrier(self, &"form")


func _hold(delta: float) -> void:
	technique._hold(delta)


func _release() -> void:
	if _auto_hold:
		return
	technique._release()


func _tick(delta: float) -> void:
	if _auto_hold:
		technique._hold(delta)
		_auto_left -= delta
		if _auto_left <= 0.0 or _latch_done():
			_auto_hold = false
			technique._release()
	technique.tick(delta)
	var held: Variant = technique.call(&"controlled_body") if technique.has_method(&"controlled_body") else null
	if held is Node3D and is_instance_valid(held):
		HatsuSfx.carrier_loop(self, 0.8, 1.0, held)


func _cancel() -> void:
	_auto_hold = false
	if technique:
		technique.cancel()


func _is_active() -> bool:
	return _auto_hold or (technique != null and technique.is_active())


## The hosted form's own cooldown, if it keeps one (`_cooldown`, e.g. Rewind's
## recovery), so the input buffer holds a press through it.
func ready_in() -> float:
	if technique == null:
		return 0.0
	var c: Variant = technique.get(&"_cooldown")
	return maxf(0.0, float(c)) if c is float or c is int else 0.0


func drain_per_second() -> float:
	return technique.drain_per_second() if technique else 0.0


func _status_text() -> String:
	return technique._status_text() if technique else ""


func strength_multiplier() -> float:
	return 1.0


func speed_multiplier() -> float:
	return technique.speed_multiplier() if technique else 1.0


func jump_multiplier() -> float:
	return technique.jump_multiplier() if technique else 1.0


## In and faint properties are the technique's to apply (it fades its own
## visuals, joins "in_hidden" and refreshes itself through its vows).
func on_concealment_changed() -> void:
	if technique == null:
		return
	technique.concealment = concealment
	technique.on_concealment_changed()
	_apply_visibility(0.0)


## Only what the carrier hung outside the technique (a detail on a held
## prop), at the technique's own visibility.
func _apply_visibility(_v: float) -> void:
	if technique == null:
		return
	var v := technique.visibility()
	for node in _concealable():
		if is_instance_valid(node):
			_fade_tree(node, v)


func _on_reached(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, strength: float,
		collider: Object, shape: int) -> void:
	_delivered += 1
	HatsuSfx.carrier(self, &"contact", point, clampf(strength, 0.0, 1.0))
	touch(target, point, normal, direction, strength, 0.0, true, collider, shape)


## Hangs the property's living detail (arcs, strands, glints) on `parent`;
## returns it (null for plain) so the caller can free it.
func dress_node(parent: Node3D, radius: float) -> Node3D:
	if parent == null or property == &"plain":
		return null
	return HatsuProperty.make_detail(parent, property, radius, aura_tint())
