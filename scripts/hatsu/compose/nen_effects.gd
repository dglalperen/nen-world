class_name NenEffects
extends Node
## Lasting Nen effects on one body: bound, slowed, stunned, marked, drained,
## nodes sealed, compelled, shielded... Any target can carry one (training
## dummies, the sparring partner, the player, loose props); it lives as a
## child named "NenEffects" and is made on demand by NenEffects.of(node).
##
## Targets read it to behave accordingly (a bound dummy can't swing, a slowed
## partner steps short, a sealed player can't leave Zetsu); the effect
## visuals (strands, crackle, sigil...) hang off it too.
##
## CONTRACT (main agent). The effects agent implements it; targets call only
## what is declared here.

signal applied(effect: StringName, strength: float)
signal ended(effect: StringName)

## Effect ids (HatsuParts.EFFECTS) that last; one-off effects (impact,
## knockback, pull, swap, heal) never appear here.
## effect id -> {"strength": 0..1+, "left": seconds, "source": Node3D}
var active := {}


## The NenEffects of `node`, made if it has none.
static func of(node: Node) -> NenEffects:
	var existing := node.get_node_or_null(^"NenEffects") as NenEffects
	if existing:
		return existing
	var effects := NenEffects.new()
	effects.name = "NenEffects"
	node.add_child(effects)
	return effects


## The NenEffects of `node`, or null if nothing was ever applied to it.
static func find(node: Node) -> NenEffects:
	return node.get_node_or_null(^"NenEffects") as NenEffects if node else null


## Adds or refreshes a lasting effect (the stronger and longer one wins).
func apply(effect: StringName, strength: float, duration: float, source: Node3D) -> void:
	pass


func clear(effect: StringName) -> void:
	pass


func has(effect: StringName) -> bool:
	return active.has(effect)


func strength_of(effect: StringName) -> float:
	return float(active[effect].strength) if active.has(effect) else 0.0


## Multiplier on the body's movement speed (slow, bind; 1 = free).
func speed_scale() -> float:
	return 1.0


## False while the body can't attack or act (stunned, fully bound).
func can_act() -> bool:
	return true


## True if `source` has marked this body (its abilities can find it anywhere).
func is_marked_by(source: Node3D) -> bool:
	return false


## Extra defence from a Nen shield (multiplies its aura density).
func defence_scale() -> float:
	return 1.0
