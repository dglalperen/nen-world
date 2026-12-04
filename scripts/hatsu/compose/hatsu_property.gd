class_name HatsuProperty
extends RefCounted
## What the aura is like, for carriers to read (HatsuParts.PROPERTIES):
## elastic stretches and snaps back, adhesive sticks where it lands, edged
## cuts, electric crackles and jolts, heavy hits hard and travels slow, mist
## is hard to see. Carriers ask these helpers how to move and how to look;
## the property also adds its own touch to every contact (apply_contact).
##
## CONTRACT (main agent). The effects agent implements it.


## Multiplier on a carrier's travel speed (heavy < 1, elastic > 1).
static func speed_scale(_property: StringName) -> float:
	return 1.0


## Multiplier on contact damage/strength (edged and heavy > 1).
static func impact_scale(_property: StringName) -> float:
	return 1.0


## True if the carrier should stick where it lands instead of fading.
static func sticks(_property: StringName) -> bool:
	return false


## Visibility to the naked eye (mist < 1), on top of In.
static func visibility(_property: StringName) -> float:
	return 1.0


## Styles a carrier's visuals: tints/animates `material` (a ShaderMaterial
## or StandardMaterial3D on the carrier's aura geometry) for the property
## while keeping the white-smoke aura look. Call once after building it.
static func dress(_material: Material, _property: StringName) -> void:
	pass


## Adds a node to `parent` with the property's living detail (electric
## arcs, edged glints, adhesive strands...) sized `radius`; null for plain.
static func make_detail(_parent: Node3D, _property: StringName, _radius: float) -> Node3D:
	return null


## The property's own touch on a contact (electric: a short stun chance,
## adhesive: a brief slow, edged: a deeper cut...), after the effects.
static func apply_contact(_contact: HatsuContact, _potency: float) -> void:
	pass
