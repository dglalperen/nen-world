class_name HatsuParts
extends RefCounted
## The parts a Hatsu is composed from. A Hatsu has 1..MAX_MOVES moves; each
## move is one way of using it (like a fighter's three variations of one
## ability), made of:
##   carrier   how the aura reaches the world (a shot, a chain, a field...)
##   property  what the aura is like (elastic, edged, electric...): optional
##   effects   what it does to whatever it reaches (1..MAX_EFFECTS)
##   trigger   when it fires (on press, charged, after landing a blow...)
## Every part belongs to a Nen category. Its strength is the user's affinity
## for that category (so an Emitter's shot is strong and its conjured chain
## weak), and parts far from the user's type cost more memory capacity.
##
## CONTRACT (main agent). The ids below are fixed: carriers live in
## res://scripts/hatsu/compose/carriers/<id>.gd, effects in HatsuEffects.
## The composition agent fills in names, descriptions, costs and the
## functions; carrier and effect owners declare their own tunables
## (HatsuCarrier scripts: `static func part_params() -> Array[Dictionary]`;
## HatsuEffects: `static func effect_params(id) -> Array[Dictionary]`, each
## {id, label, description, cost, default}).

const MAX_MOVES := 3
const MAX_EFFECTS := 3

const T := NenType.Type

## id -> category. Existing forms became carriers (their bespoke behaviour
## kept); the rest are new.
const CARRIERS := {
	&"body": T.ENHANCER,        # the user's own body: self effects (heal, shield, surge)
	&"strike": T.ENHANCER,      # the next blows carry the effects
	&"one_point": T.ENHANCER,   # existing form
	&"cling": T.TRANSMUTER,     # existing form (tacky aura)
	&"current": T.TRANSMUTER,   # existing form
	&"shot": T.EMITTER,         # existing form: a projectile
	&"seeker": T.EMITTER,       # existing form: a tracking orb
	&"mine": T.EMITTER,         # existing form: a trap on a surface
	&"beam": T.EMITTER,         # a held ray
	&"field": T.EMITTER,        # a zone around the user or thrown down
	&"slab": T.CONJURER,        # existing form
	&"bulwark": T.CONJURER,     # existing form
	&"pillar": T.CONJURER,      # existing form
	&"tether": T.CONJURER,      # a conjured chain/cord thrown out that latches on
	&"weapon": T.CONJURER,      # a conjured weapon held in the hand
	&"puppet_line": T.MANIPULATOR,  # existing form (threads on props)
	&"sentinel": T.MANIPULATOR,     # existing form (a construct that acts alone)
	&"puppet": T.MANIPULATOR,   # take over a body you've marked or touched
	&"foresight": T.SPECIALIST, # existing form
	&"rewind": T.SPECIALIST,    # existing form
}

## What the aura is like. All are Transmutation (their potency is the user's
## Transmutation affinity); &"plain" costs nothing.
const PROPERTIES := [&"plain", &"elastic", &"adhesive", &"edged", &"electric", &"heavy", &"mist"]

## id -> category.
const EFFECTS := {
	&"impact": T.ENHANCER,      # damage through DamageModel
	&"heal": T.ENHANCER,        # restore health (self, or what it reaches)
	&"shield": T.CONJURER,      # a hardened layer: raises defence for a while
	&"knockback": T.EMITTER,    # thrown away from the contact
	&"pull": T.MANIPULATOR,     # drawn toward the user
	&"compel": T.MANIPULATOR,   # forced to move as the user steers, briefly
	&"mark": T.MANIPULATOR,     # tagged: found anywhere, other moves home in
	&"bind": T.CONJURER,        # held fast in place
	&"seal": T.CONJURER,        # nodes forced shut (Zetsu) for a while
	&"slow": T.TRANSMUTER,      # movement dragged down
	&"stun": T.TRANSMUTER,      # can't act for a moment
	&"drain": T.SPECIALIST,     # aura taken and given to the user
	&"swap": T.SPECIALIST,      # user and target trade places
	&"reveal": T.SPECIALIST,    # hidden things (In) shown as if by Gyo
}

const TRIGGERS := [&"press", &"charge", &"after_strike", &"on_hit", &"proximity", &"delay"]


## {id, name, description, category, cost, params: Array[Dictionary]} for a
## part of `kind` (&"carrier", &"property", &"effect", &"trigger").
static func part(_kind: StringName, _id: StringName) -> Dictionary:
	return {}


## Strength of one part of a move for a user of `nen_type`: affinity for
## the part's category × the design's condition multiplier.
static func potency_of(_design: HatsuDesign, _kind: StringName, _id: StringName, _nen_type: int) -> float:
	return 1.0


## A tunable of a move's part (0..1; the part's default if unset). Move
## params are stored as move.params[<part key>][<param id>], where the part
## key is &"carrier", &"property" or the effect id.
static func param_value(_move: Dictionary, _part_key: StringName, _id: StringName) -> float:
	return 0.5


## Memory capacity one move takes for a user of `nen_type`.
static func move_capacity(_move: Dictionary, _nen_type: int) -> float:
	return 0.0


## Why this move can't be made (empty = fine): unknown parts, too many
## effects, effects that make no sense on this carrier (heal on a mine...).
static func move_problems(_move: Dictionary) -> Array[String]:
	return []


## One plain sentence of what the move does, for the builder and Oboro:
## "An edged chain thrown from the hand; whatever it latches onto is bound
## and drained."
static func describe(_move: Dictionary) -> String:
	return ""
