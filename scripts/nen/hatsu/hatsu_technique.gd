class_name HatsuTechnique
extends Node3D
## Base class for a category's basic technique: the first real Hatsu a user
## learns in that category. NenController creates one per category on demand
## (from res://scripts/nen/hatsu/<category>.gd) and drives the selected one with
## the `hatsu` input (V / d-pad left).
##
## A technique's strength is `power()`: the user's affinity for its category
## (NenType.affinity), so an Enhancer can try Emission but only at 60%.
## With the user's own design (HatsuDesign) the technique becomes the design's
## form, and `potency()` adds the strength its conditions and vows give.
##
## The controller calls press/hold/release/status_text; those go through the
## technique's HatsuVows first (preconditions, the chant, costs, a seal) and
## then on to the subclass, which overrides the underscore versions below.
## Subclasses must stay cheap when idle and clean up everything they spawned
## in `cancel()`.

## Set by NenController before the node enters the tree.
var player: Player
var nen: NenController
var category: int = NenType.Type.ENHANCER
## The user's own design for this category, or null for the plain basic
## technique. Set by NenController.apply_design(); see HatsuDesign.
var design: HatsuDesign
## 0..1 how much of this technique is hidden with In (0 = plain to see,
## 1 = invisible without Gyo). Driven by NenController; subclasses apply it
## in on_concealment_changed().
var concealment := 0.0
## Enforces the design's conditions and vows (always present; idle without a design).
var vows: HatsuVows

## How clearly Gyo sees through the concealment right now (0..1).
var _gyo_seen := 0.0
var _hidden_lights := {}


func _notification(what: int) -> void:
	# A notification reaches every class in the chain, so subclasses keep
	# their own _ready without having to call up to this one.
	if what == NOTIFICATION_READY and vows == null:
		vows = HatsuVows.new()
		vows.name = "Vows"
		vows.technique = self
		add_child(vows)
		# NenController sets `design` before the node enters the tree without
		# announcing it; become it once the subclass has built itself.
		if design:
			on_design_changed.call_deferred()


# --- Identity (override) -----------------------------------------------------

func technique_name() -> String:
	return "Hatsu"


## One line for the HUD: what it does or its current state ("Charging 60%"),
## after what the conditions have to say ("Chant 0.4 s", "Sealed 3:12").
func status_text() -> String:
	var own := _status_text()
	if vows == null:
		return own
	var lines := vows.status_text()
	if lines.is_empty():
		return own
	if not vows.is_sealed() and not own.is_empty():
		lines.append(own)
	return "  ·  ".join(lines)


## The technique's own status line (override).
func _status_text() -> String:
	return ""


## The design's name if there is one, else the technique's.
func display_name() -> String:
	if design and not design.ability_name.strip_edges().is_empty():
		return design.ability_name
	return technique_name()


# --- Input --------------------------------------------------------------------
# Called by NenController. Don't override these: override the underscore
# versions, which only run once the conditions allow the use.

## The hatsu input was pressed. Only called while `available()`.
func press() -> void:
	if vows and not vows.begin_press():
		return
	_press()


## Called every physics frame while the input is held and the technique available.
func hold(delta: float) -> void:
	if vows and not vows.in_use():
		return
	_hold(delta)


## The hatsu input was released (also called when it becomes unavailable mid-hold).
func release() -> void:
	if vows and not vows.end_press():
		return
	_release()
	if vows:
		vows.after_release()


# --- Input (override) --------------------------------------------------------

func _press() -> void:
	pass


func _hold(_delta: float) -> void:
	pass


func _release() -> void:
	pass


## Called every physics frame while this is the selected technique, held or not,
## for lingering effects (a flying shot, a conjured object, a controlled prop).
func tick(_delta: float) -> void:
	pass


## Deselected, nodes closed or player teleported: stop and remove everything.
func cancel() -> void:
	pass


## True while the technique is doing something (charging, active, sustaining).
func is_active() -> bool:
	return false


# --- Effects on the body (override as needed) -------------------------------

## AP per second while sustained. Lump costs go through nen.aura.spend().
func drain_per_second() -> float:
	return 0.0


func strength_multiplier() -> float:
	return 1.0


func speed_multiplier() -> float:
	return 1.0


func jump_multiplier() -> float:
	return 1.0


# --- Design and In (override as needed) -----------------------------------

## A new design was applied (or cleared to null): rebuild from it.
func on_design_changed() -> void:
	pass


## `concealment` changed: fade visuals out to the naked eye and join the
## "in_hidden" group so Gyo reveals them (set_gyo_reveal). Subclasses say
## what to fade in `_apply_visibility()`.
func on_concealment_changed() -> void:
	if concealment > 0.001:
		if not is_in_group(&"in_hidden"):
			add_to_group(&"in_hidden")
	else:
		if is_in_group(&"in_hidden"):
			remove_from_group(&"in_hidden")
		_gyo_seen = 0.0
	_apply_visibility(visibility())


## GyoVision, every frame Gyo is up (and once with 0 as it ends).
func set_gyo_reveal(t: float) -> void:
	if is_equal_approx(t, _gyo_seen):
		return
	_gyo_seen = clampf(t, 0.0, 1.0)
	_apply_visibility(visibility())


## 0..1 how much of the technique an onlooker sees: all of it without In,
## nothing under full In unless their Gyo reads through it.
func visibility() -> float:
	return 1.0 - clampf(concealment, 0.0, 1.0) * (1.0 - _gyo_seen)


## Override: fade the technique's own visuals to `v`. The default fades
## every mesh, particle system and light under the technique's node and
## under `_concealable()`.
func _apply_visibility(v: float) -> void:
	var roots: Array[Node] = [self]
	roots.append_array(_concealable())
	for root in roots:
		if is_instance_valid(root):
			fade_tree(root, v)


## Override: nodes the technique spawned outside itself (shots in flight,
## conjured objects) that In hides too.
func _concealable() -> Array[Node]:
	return []


## Re-applies the visibility (called a few times a second by HatsuVows while
## concealed, so things spawned since are hidden as well).
func refresh_concealment() -> void:
	_apply_visibility(visibility())


## Fades every GeometryInstance3D under `root` to `v` (0 = gone) through its
## instance transparency, and switches lights off while mostly hidden.
## Instance transparency is only the default of a shader's ALPHA, so every
## aura and Hatsu shader multiplies its own alpha into it (`ALPHA *= ...`,
## never `ALPHA = ...`): smoke, ribbons, hazes and orbs all fade with it.
## Keep it that way in new shaders, or they stay visible under In.
func fade_tree(root: Node, v: float) -> void:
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


# --- Helpers -----------------------------------------------------------------

## How well this user can perform this category (0..1).
func power() -> float:
	return NenType.affinity(nen.nen_type, category)


## power() with the design's conditions and vows applied: what effects scale by.
func potency() -> float:
	return power() * (design.condition_multiplier() if design else 1.0)


## The design's form, or the category's basic form without a design.
func form() -> StringName:
	if design and HatsuForms.category_of(design.form) == category:
		return design.form
	return HatsuForms.default_form(category)


## A tunable of the design's form mapped onto lo..hi (0.5 = the middle), or
## `plain` (the basic technique's own value) without a design.
func tuned(id: StringName, lo: float, hi: float, plain: float) -> float:
	if design == null:
		return plain
	return lerpf(lo, hi, design.param(id))


## The nodes are open and steady enough to use Hatsu, and the category is
## within reach of this user's type.
func available() -> bool:
	return nen.techniques_available and power() > 0.0
