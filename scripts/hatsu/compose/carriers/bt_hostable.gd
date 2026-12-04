class_name HostableTechnique
extends HatsuTechnique
## A category's classic technique that a composed move can also run as its
## carrier (One Point, Cling, Current, Puppet Line, Sentinel, Foresight,
## Rewind). As the category's own technique it behaves exactly as before;
## run by a carrier (`host` set, see BtHostedCarrier) it takes its form,
## tunables and strength from the move, and wherever it would have dealt its
## own blow it hands a contact to the carrier instead (`deliver`), so the
## move's effects decide what happens.

## Reached something while hosted: the carrier turns it into a HatsuContact.
signal reached(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, strength: float, collider: Object, shape: int)

## The carrier running this technique (null as a classic technique).
var host: HatsuCarrier
## The form it runs as for the host (a HatsuForms id = the carrier id).
var host_form := &""


func potency() -> float:
	return host.potency if host else super()


func power() -> float:
	return host.potency if host else super()


func form() -> StringName:
	return host_form if host else super()


func tuned(id: StringName, lo: float, hi: float, plain: float) -> float:
	return lerpf(lo, hi, host.param(id)) if host else super(id, lo, hi, plain)


## A tunable of the form (0..1): the move's carrier param when hosted, the
## design's otherwise.
func setting(id: StringName) -> float:
	return host.param(id) if host else design.param(id)


## True if the technique is the one in use: selected as the category's own,
## or run by a carrier.
func in_charge() -> bool:
	return host != null or (nen != null and nen.hatsu == self)


## Hosted: emits `reached` and returns true (the caller skips its own blow).
## Classic: returns false.
func deliver(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, strength: float,
		collider: Object = null, shape := -1) -> bool:
	if host == null:
		return false
	reached.emit(target, point, normal, direction, strength, collider, shape)
	return true


## The caption a classic blow shows (the design's name, else `fallback`).
func caption(fallback: String) -> String:
	if design and not design.ability_name.is_empty():
		return design.ability_name.to_upper()
	return fallback


## Travel speed factor from the host's property (1 as a classic technique).
func travel_scale() -> float:
	return HatsuProperty.speed_scale(host.property) if host else 1.0


## Mist and other faint properties hide a hosted technique from the naked eye
## on top of In; Gyo still reads it.
func visibility() -> float:
	var v := super()
	if host:
		v *= lerpf(clampf(HatsuProperty.visibility(host.property), 0.0, 1.0), 1.0, _gyo_seen)
	return v


func on_concealment_changed() -> void:
	super()
	if host and HatsuProperty.visibility(host.property) < 0.999 and not is_in_group(&"in_hidden"):
		add_to_group(&"in_hidden")
		_apply_visibility(visibility())
