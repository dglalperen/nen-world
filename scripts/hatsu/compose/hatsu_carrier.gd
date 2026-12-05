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
##
## COLOUR (HatsuTint). Every carrier draws in its ability's colour:
##   aura_tint() -> Color      the move's colour (its own "tint", else the
##                             design's chosen colour, else derived from the
##                             property and type). Cached; reset_tint() after
##                             a design edit.
##   cast_flash(at, size)      the crisp cast tell in that colour (call it in
##                             begin, where the move visibly starts), and a
##                             pulse on the caster's aura (HatsuTint.note_cast).
## Contacts made through reach() (and EcCarrier._emit / BtCarrier.touch) are
## stamped with the colour (HatsuTint.of_contact) and get a coloured impact
## accent (HatsuFlash.impact) on their first touch.
##
## CLOAK (for casting under In, agent A / B). Hide a carrier from viewers
## who can't see it:
##   set_cloak(amount: float)  0 = plainly visible, 1 = hidden to the naked
##                             eye. It is the carrier's `concealment`: the
##                             carrier joins the "in_hidden" group, so
##                             GyoVision's set_gyo_reveal(t) reads it back for
##                             a viewer with Gyo, and every mesh, ribbon,
##                             light and shot it spawned fades with it (EC and
##                             BT bases, hosted forms through their technique).
##                             Its cast flash and impact accents are skipped
##                             while an onlooker sees less than NenFx.SEE_MIN.
##   cloak() -> float          the amount set.
##   visibility() -> float     0..1 what an onlooker sees now (In, Gyo, mist).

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


## 0..1 what an onlooker sees of it now (EcCarrier / BtCarrier refine it
## with Gyo and the property's faintness).
func visibility() -> float:
	return 1.0 - clampf(concealment, 0.0, 1.0)


## Hides the carrier from viewers who can't see it (0 visible .. 1 hidden):
## the In of a cast made under In. See CLOAK in the class comment.
func set_cloak(amount: float) -> void:
	var a := clampf(amount, 0.0, 1.0)
	if absf(a - concealment) < 0.0005 and (a > 0.0) == is_in_group(&"in_hidden"):
		return
	concealment = a
	on_concealment_changed()


func cloak() -> float:
	return concealment


# --- Colour ------------------------------------------------------------------------

var _tint := HatsuTint.AUTO
## Target instance id -> msec of its last impact accent (one per beat, not
## one per dwell pulse).
var _accented := {}
## Seconds between two impact accents on one target.
const ACCENT_GAP := 0.3


## The move's colour (HatsuTint.of_move inside the user's design).
func aura_tint() -> Color:
	if _tint.a <= 0.0:
		_tint = HatsuTint.of_move(move, HatsuTint.design_of_user(player) if player else null)
	return _tint


## Forget the cached colour (the design's colour was changed while it lived).
func reset_tint() -> void:
	_tint = HatsuTint.AUTO


## The cast tell at `at` (world) in the move's colour, `size` m across, and
## a flare on the caster's aura. Call where the move visibly begins.
func cast_flash(at: Vector3, size := 0.5) -> void:
	var c := aura_tint()
	if player:
		HatsuTint.note_cast(player, c, 0.7)
	if has_meta(&"hatsu_echo"):
		size *= 0.7
	HatsuFlash.cast(self, at, c, size, visibility())


## Stamps a contact with the colour and gives its first touch an accent.
## Called by every contact builder (reach, EcCarrier._emit, BtCarrier.touch)
## before the contact is emitted.
func dress_contact(c: HatsuContact) -> void:
	c.set_meta(&"hatsu_tint", aura_tint())
	if c.target == null or not is_inside_tree():
		return
	var key := c.target.get_instance_id()
	var now := Time.get_ticks_msec()
	if not c.first and now - int(_accented.get(key, -100000)) < int(ACCENT_GAP * 4000.0):
		return # A lasting hold: an accent on first touch and now and then, not every pulse.
	if now - int(_accented.get(key, -100000)) < int(ACCENT_GAP * 1000.0):
		return
	_accented[key] = now
	HatsuFlash.impact(self, c.point, c.normal, aura_tint(), clampf(c.strength, 0.35, 1.0) * visibility())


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
	dress_contact(c)
	contact.emit(c)
	return c


# --- Casting in a fight (agent A: ComposedHatsu, NenController) ---------------------
# TEMPO. ComposedHatsu sets `tempo` from the user's mastery of the move
#   (HatsuParts.carrier_tempo: 0.8 clumsy .. 1 as written .. 1.35 mastered)
#   before every begin(). A carrier with a windup of its own (a beam's wind,
#   a field's slam, the body's gather, a shot's thrust) runs it through
#   windup(seconds), so a master's forms sooner and a novice's later.
# READY. ready_in() says how long until begin() would act again (a shot's
#   cooldown, a relay's recharge); ComposedHatsu holds a press that long in
#   its buffer (HatsuParts.CAST_BUFFER) instead of losing it.
# TRAPS. A carrier of a trap move (HatsuParts.is_trap: a mine, anything set
#   to go off when someone comes close) is in the TRAP_GROUP while it is in
#   the tree; En reads trap_points() (NenController.en_traps).

## Group of every carrier whose move is a trap (see TRAPS above).
const TRAP_GROUP := &"hatsu_trap"

## How fast this carrier's own windup runs (1 = as written). Set by the user's technique.
var tempo := 1.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE and not move.is_empty() and HatsuParts.is_trap(move):
		add_to_group(TRAP_GROUP)


## `seconds` of windup at this carrier's tempo.
func windup(seconds: float) -> float:
	return seconds / clampf(tempo, 0.5, 2.0)


## Seconds until begin() would act again (0 = now). Override where a
## carrier refuses a press while it cools down.
func ready_in() -> float:
	return 0.0


## Where this trap lies in the world (En senses these). By default the
## nodes it spawned outside itself (its `_concealable()`, if it has one:
## an armed mine's ball), else its own position while it is out.
func trap_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	# Shot-built traps (the mine) keep their balls in `_shots`: the armed ones lie in wait.
	var shots: Variant = get(&"_shots")
	if shots is Array:
		for shot: Variant in shots:
			if is_instance_valid(shot) and shot is Node3D and (shot as Node3D).is_inside_tree() \
					and (not (shot as Object).has_method(&"is_armed") or (shot as Object).call(&"is_armed")):
				out.append((shot as Node3D).global_position)
		return out
	if has_method(&"_concealable"):
		for node: Variant in call(&"_concealable"):
			if node is Node3D and is_instance_valid(node) and (node as Node3D).is_inside_tree():
				out.append((node as Node3D).global_position)
	if out.is_empty() and is_active() and is_inside_tree():
		out.append(global_position)
	return out
