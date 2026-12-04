class_name HatsuContact
extends RefCounted
## The moment an ability reaches something: a shot lands, a chain wraps, a
## field takes someone in, a conjured blade cuts. Carriers produce contacts;
## HatsuEffects applies the move's effects to them.
##
## CONTRACT (main agent). Carriers fill it in; effects read it.

## What was reached: a node in "strike_target" (dummy, partner, slab, stack),
## a loose RigidBody3D prop, or the caster itself (BODY carrier, self effects).
var target: Node3D
## The ability's user (the Player, or a partner using Nen).
var caster: Node3D
## World point and surface normal where it touched (normal faces the caster).
var point := Vector3.ZERO
var normal := Vector3.UP
## Direction the ability was travelling (unit), for knockback and pull.
var direction := Vector3.FORWARD
## 0..1 how fully it arrived (a grazing beam 0.3, a point-blank shot 1).
var strength := 1.0
## Seconds the target has been inside a lasting carrier (fields, tethers):
## effects that build over time read it; one-off contacts leave it 0.
var dwell := 0.0
## True for the first contact of a lasting carrier with this target.
var first := true
## The move (HatsuDesign.moves entry) and its potency (affinity × conditions,
## per part: see HatsuParts.potency_of).
var move: Dictionary = {}
var potency := 1.0
## Collider and shape, as a strike query would give them (may be null).
var collider: Object
var shape := -1
