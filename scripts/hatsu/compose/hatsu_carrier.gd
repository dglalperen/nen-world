class_name HatsuCarrier
extends Node3D
## How a composed ability reaches the world: the body itself, the next
## blows, a shot, a beam, a field, a trap, a chain, a conjured weapon, a
## construct that acts alone, a recorded path... One script per carrier in
## res://scripts/hatsu/compose/carriers/<id>.gd, made by ComposedHatsu for a
## move and freed with it.
##
## A carrier only delivers: it moves, looks and sounds like its shape, and
## emits `contact` when it reaches something. What happens then (damage,
## bind, drain, mark...) is HatsuEffects' job, so any carrier works with any
## effect. Its material (HatsuParts PROPERTIES: elastic, edged, electric...)
## changes how it moves and looks: read `property` and HatsuProperty.
##
## CONTRACT (main agent). Keep these members; add freely.

## Reached something. ComposedHatsu applies the move's effects to it.
signal contact(contact: HatsuContact)
## The carrier finished on its own (the shot faded, the trap was sprung and
## spent, the construct dissolved). ComposedHatsu frees it.
signal finished

## Set by ComposedHatsu before add_child. The ability's user: the Player,
## or another Nen user driving a carrier (Tsumugi, SparringPartner, through
## OpponentHatsu). Typed loosely so either fits; carriers read it duck-typed
## (global_position, visual, velocity, get_rid(), animator.pose, aim_yaw,
## camera_rig; `combat` only through user_combat(), since a partner has none
## of the player's). `nen` is the user's NenController, or any object with
## `aura` (AuraState) for spend()/reserve and `hatsu`.
var player: Node3D
var nen: Object
## The move (HatsuDesign.moves entry): carrier params are in move.params.
var move: Dictionary = {}
## Property id from HatsuParts.PROPERTIES (&"plain" if none).
var property: StringName = &"plain"
## Strength of this move's carrier part (affinity of its category × conditions).
var potency := 1.0
## 0..1 how hidden by In (see HatsuTechnique.concealment).
var concealment := 0.0


## The move's input went down / is held / came up. `charge` is 0..1 for
## moves with a CHARGE trigger (how long it was held, eased).
func begin(_charge: float) -> void:
	pass


func hold(_delta: float) -> void:
	pass


func release() -> void:
	pass


## Every physics frame while the carrier exists.
func tick(_delta: float) -> void:
	pass


## Stop and remove everything spawned, at once.
func cancel() -> void:
	pass


## True while it is out in the world (and so the move can't start again,
## unless the carrier allows several at once).
func is_active() -> bool:
	return false


## AP per second while it lasts (lump costs go through nen.aura.spend()).
func drain_per_second() -> float:
	return 0.0


## One HUD line ("Chain bound · 3.2 s").
func status_text() -> String:
	return ""


## `concealment` changed: fade for the naked eye, join "in_hidden" (Gyo).
func on_concealment_changed() -> void:
	pass


## The user's PlayerCombat (null for a user without one, such as the
## sparring partner). Carriers that only need it for feel (hit stop) go
## through this rather than player.combat.
func user_combat() -> Object:
	return player.get(&"combat") if player else null


## A param of this carrier (0..1, default from HatsuParts if unset).
func param(id: StringName) -> float:
	return HatsuParts.param_value(move, &"carrier", id)


## Helper for carriers: build and emit a contact.
func reach(target: Node3D, point: Vector3, normal: Vector3, direction: Vector3, strength := 1.0) -> HatsuContact:
	var c := HatsuContact.new()
	c.target = target
	c.caster = player
	c.point = point
	c.normal = normal
	c.direction = direction.normalized() if direction.length_squared() > 0.0 else Vector3.FORWARD
	c.strength = strength
	c.move = move
	c.potency = potency
	contact.emit(c)
	return c
