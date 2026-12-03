class_name HatsuTechnique
extends Node3D
## Base class for a category's basic technique: the first real Hatsu a user
## learns in that category. NenController creates one per category on demand
## (from res://scripts/nen/hatsu/<category>.gd) and drives the selected one with
## the `hatsu` input (V / d-pad left).
##
## A technique's strength is `power()`: the user's affinity for its category
## (NenType.affinity), so an Enhancer can try Emission but only at 60%.
## Subclasses override the virtual methods below; they must stay cheap when
## idle and clean up everything they spawned in `cancel()`.

## Set by NenController before the node enters the tree.
var player: Player
var nen: NenController
var category: int = NenType.Type.ENHANCER


# --- Identity (override) -----------------------------------------------------

func technique_name() -> String:
	return "Hatsu"


## One line for the HUD: what it does or its current state ("Charging 60%").
func status_text() -> String:
	return ""


# --- Input (override) --------------------------------------------------------

## The hatsu input was pressed. Only called while `available()`.
func press() -> void:
	pass


## Called every physics frame while the input is held and the technique available.
func hold(_delta: float) -> void:
	pass


## The hatsu input was released (also called when it becomes unavailable mid-hold).
func release() -> void:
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


# --- Helpers -----------------------------------------------------------------

## How well this user can perform this category (0..1).
func power() -> float:
	return NenType.affinity(nen.nen_type, category)


## The nodes are open and steady enough to use Hatsu, and the category is
## within reach of this user's type.
func available() -> bool:
	return nen.techniques_available and power() > 0.0
