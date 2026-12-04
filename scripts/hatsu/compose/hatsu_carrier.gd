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


# --- Aim of another user (net, AI) ------------------------------------------------

## Meta on a user holding its aim override (see set_aim_override).
const AIM_META := &"hatsu_aim_override"


## Gives `user` its own aim for every carrier it drives: `aim` is a
## Callable(from: Vector3) -> Vector3 returning a unit direction from `from`
## (a remote player's synced yaw and pitch, an AI's target). Carriers use it
## instead of the local camera (EmissionHands.aim_from / face_aim,
## EcCarrier.aim_ray, the puppet's look). An empty Callable clears it. It
## wins over the duck-typed hatsu_aim() / hatsu_aim_ray() of a partner.
static func set_aim_override(user: Node, aim: Callable) -> void:
	if user == null:
		return
	if aim.is_valid():
		user.set_meta(AIM_META, aim)
	elif user.has_meta(AIM_META):
		user.remove_meta(AIM_META)


## `user`'s aim override (an invalid Callable if none).
static func aim_override(user: Object) -> Callable:
	if user and user.has_meta(AIM_META):
		var aim: Variant = user.get_meta(AIM_META)
		if aim is Callable and (aim as Callable).is_valid():
			return aim
	return Callable()


## Where `user` aims from `from` when it isn't the local camera's to say:
## its override, else its own hatsu_aim(); Vector3.ZERO if neither (then the
## caller uses the camera).
static func user_aim(user: Node, from: Vector3) -> Vector3:
	var aim := aim_override(user)
	if aim.is_valid():
		var d: Variant = aim.call(from)
		if d is Vector3 and (d as Vector3).length_squared() > 1e-6:
			return (d as Vector3).normalized()
	if user and user.has_method(&"hatsu_aim"):
		return user.call(&"hatsu_aim", from)
	return Vector3.ZERO


## Which way `user` looks (unit): its own aim from the chest if it has one,
## else the local camera, else its body's forward.
static func user_look(user: Node3D) -> Vector3:
	if user == null:
		return Vector3.FORWARD
	var own := user_aim(user, user.global_position + Vector3.UP * 1.4)
	if own != Vector3.ZERO:
		return own
	var camera := user.get_viewport().get_camera_3d() if user.is_inside_tree() else null
	if camera:
		return -camera.global_basis.z
	var body: Variant = user.get(&"visual")
	return (body as Node3D).global_basis.z if body is Node3D else user.global_basis.z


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
