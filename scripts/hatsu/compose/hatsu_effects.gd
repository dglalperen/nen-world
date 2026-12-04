class_name HatsuEffects
extends RefCounted
## What a composed ability does to whatever it reaches. ComposedHatsu calls
## apply() for every HatsuContact a carrier emits; one-off effects (impact,
## knockback, pull, swap, heal) happen at once, lasting ones go into the
## target's NenEffects. Works on any target: training dummies, the sparring
## partner, loose props, the user (body carrier).
##
## CONTRACT (main agent). The effects agent implements it.


## Applies every effect of `contact.move` to `contact.target`. `potencies`
## maps effect id -> strength of that effect for this user (HatsuParts.potency_of).
static func apply(_contact: HatsuContact, _potencies: Dictionary) -> void:
	pass


## Tunables of an effect: Array of {id, label, description, cost, default}.
static func effect_params(_id: StringName) -> Array[Dictionary]:
	return []
