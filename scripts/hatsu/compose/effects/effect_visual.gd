class_name NenEffectVisual
extends Node3D
## The look of one lasting effect on one body (strands binding it, smoke
## dragging at its legs, a sigil under Gyo...). NenEffects makes one per
## active effect, as a child of the target, and tells it when the effect is
## refreshed (`refresh`), struck (`flash`) or over (`finish`: it fades out and
## frees itself). It does not rotate with the body: it follows the feet.
##
## Subclasses build in _build() and animate in _animate(delta) with `shown`
## (0..1, eased in and out, and faded by In), `strength`, `tint` and `age`.
##
## In: an effect laid by a concealed ability (`concealment` > 0) is hidden
## like the ability itself: it joins "in_hidden" and only GyoVision's
## set_gyo_reveal() brings it back.

var target: Node3D
var effects: NenEffects
var effect: StringName
var source: Node3D
var strength := 1.0
var tint := NenFx.AURA_WHITE
## What an onlooker sees: eased presence × visibility under In.
var shown := 0.0
## 0..1 how hidden by In (the concealment of the ability that laid it).
var concealment := 0.0
## Eased presence: 0 = gone, 1 = fully there.
var _presence := 0.0
var _gyo_seen := 0.0
var age := 0.0
var dying := false
## Seconds to come in and to go.
var fade_in := 0.25
var fade_out := 0.45
## Body size, read once.
var height := 1.75
var radius := 0.27
## 1 on a refresh or a blow, decaying.
var pulse := 0.0


func setup(target_: Node3D, effects_: NenEffects, effect_: StringName, strength_: float, tint_: Color, source_: Node3D,
		concealment_ := 0.0) -> void:
	set_concealment(concealment_)
	target = target_
	effects = effects_
	effect = effect_
	strength = strength_
	tint = tint_
	source = source_


func _ready() -> void:
	top_level = true
	if target:
		height = NenTarget.height_of(target)
		radius = NenTarget.radius_of(target)
	_follow()
	_build()


func _process(delta: float) -> void:
	if not NenTarget.alive(target):
		queue_free()
		return
	age += delta
	if dying:
		_presence = maxf(0.0, _presence - delta / maxf(fade_out, 0.01))
	else:
		_presence = minf(1.0, _presence + delta / maxf(fade_in, 0.01))
	shown = _presence * visibility()
	pulse = maxf(0.0, pulse - delta * 2.5)
	if concealment > 0.001:
		visible = shown > 0.004
		if not visible:
			if dying and _presence <= 0.0:
				queue_free()
			return
	_follow()
	_animate(delta)
	_drive_sound()
	if dying and _presence <= 0.0:
		queue_free()


## How much of it an onlooker sees (1 without In).
func visibility() -> float:
	return 1.0 - concealment * (1.0 - _gyo_seen)


## A plainer application lowers the concealment; never raises it.
func set_concealment(c: float) -> void:
	concealment = clampf(c, 0.0, 1.0)
	if concealment > 0.001:
		add_to_group(&"in_hidden")
	elif is_in_group(&"in_hidden"):
		remove_from_group(&"in_hidden")
		visible = true


## GyoVision (and Reveal), every frame someone looks through In.
func set_gyo_reveal(t: float) -> void:
	_gyo_seen = clampf(t, 0.0, 1.0)


## The effect was applied again (maybe stronger).
func refresh(strength_: float) -> void:
	strength = maxf(strength, strength_)
	pulse = 1.0
	if dying:
		dying = false


## Something struck the body while the effect holds.
func flash() -> void:
	pulse = 1.0
	NenFx.hatsu(&"effect", [effect, &"hit", target, strength])


func finish() -> void:
	# `quiet_end`: the end has a sound of its own (a covenant broken).
	if not dying and shown > 0.05 and not has_meta(&"quiet_end"):
		NenFx.hatsu(&"effect", [effect, &"off", target, strength])
	dying = true


## The body's facing (yaw basis): the partner's and player's visual, else the node.
func facing_basis() -> Basis:
	var body: Variant = target.get(&"visual") if target else null
	var b := (body as Node3D).global_basis if body is Node3D else target.global_basis
	var forward := b.z
	forward.y = 0.0
	if forward.length_squared() < 1e-4:
		forward = Vector3.BACK
	forward = forward.normalized()
	return Basis(Vector3.UP.cross(forward).normalized(), Vector3.UP, forward)


## Height on a person-sized body scaled to this body (1.75 m reference).
func at_height(h: float) -> float:
	return h * height / NenTarget.BODY_HEIGHT


func _follow() -> void:
	if target and is_instance_valid(target):
		global_position = NenTarget.feet(target)


func _build() -> void:
	pass


## The effect's quiet loop on the body while it holds (HatsuSfx), following
## what an onlooker sees of it: In hides it with the look, a mark is heard
## only through Gyo.
func _drive_sound() -> void:
	var gain := shown * clampf(0.55 + 0.45 * strength, 0.4, 1.0) * (0.6 if dying else 1.0)
	if effect == &"mark":
		gain *= _gyo_seen
	NenFx.hatsu(&"effect_loop", [self, effect, target, gain, 1.0 + 0.06 * pulse])


func _animate(_delta: float) -> void:
	pass
