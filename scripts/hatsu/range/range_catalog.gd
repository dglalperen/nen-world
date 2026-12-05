class_name HatsuRangeCatalog
extends RefCounted
## What the Hatsu range (HatsuRange) can put in the player's hands, in the
## order [ / ] steps through it: the player's own sealed ability first ("My
## Hatsu", when there is one), then, type by type in NenType.LIST_ORDER, every
## preset written for that type (HatsuPresets) followed by a random design
## for it (HatsuPresets.random_design, rolled afresh each time it is chosen).
##
## Also the range's mastery stops and their words. Pure logic: no nodes, so
## tests/test_hatsu_range.gd steps it headless.

enum Kind { MINE, PRESET, RANDOM }

## The mastery slider: -1 is the user's own mastery of each move (no
## override); the rest perform every move at that mastery (HatsuParts:
## 0 clumsy, 0.5 the written numbers, 1 mastered). Never saved.
const MASTERY_STOPS: Array[float] = [-1.0, 0.0, 0.25, 0.5, 0.75, 1.0]
const MASTERY_WORDS: Array[String] = ["yours", "novice", "steady", "as written", "skilled", "mastered"]


## Every entry, in stepping order. `has_own`: the player has a design of
## their own to list first. Each entry: {"kind", "id" (preset id, or &""),
## "type" (the NenType it is written for; -1 for the player's own), "name"}.
static func entries(has_own: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if has_own:
		out.append({"kind": Kind.MINE, "id": &"", "type": -1, "name": "My Hatsu"})
	for nen_type: int in NenType.LIST_ORDER:
		for p: Dictionary in HatsuPresets.all():
			if int(p.type) == nen_type:
				out.append({"kind": Kind.PRESET, "id": p.id, "type": nen_type, "name": String(p.name)})
		out.append({"kind": Kind.RANDOM, "id": &"", "type": nen_type, "name": "Random design"})
	return out


## Indices of `list` grouped by type: {type: [index, ...]} (MINE under -1).
static func by_type(list: Array[Dictionary]) -> Dictionary:
	var out := {}
	for i in list.size():
		var t := int(list[i].type)
		if not out.has(t):
			out[t] = []
		(out[t] as Array).append(i)
	return out


## The entry `direction` steps from `index` (wrapping round); from nothing
## (-1) forward is the first entry and back the last.
static func step(index: int, count: int, direction: int) -> int:
	if count <= 0:
		return -1
	if index < 0 or index >= count:
		return 0 if direction >= 0 else count - 1
	return posmod(index + signi(direction), count)


## Index of the entry for preset `id` (-1 if it isn't listed).
static func index_of_preset(list: Array[Dictionary], id: StringName) -> int:
	for i in list.size():
		if int(list[i].kind) == Kind.PRESET and list[i].id == id:
			return i
	return -1


## A fresh design for `entry`, never the object the player owns: a preset as
## written, a new random design for the entry's type, or a copy of `own`.
## Null if there is nothing to make (no design of their own).
static func design_for(entry: Dictionary, own: HatsuDesign, rng: RandomNumberGenerator) -> HatsuDesign:
	match int(entry.get("kind", -1)):
		Kind.MINE:
			return HatsuDesign.from_dict(own.to_dict()) if own else null
		Kind.PRESET:
			return HatsuPresets.design(entry.id)
		Kind.RANDOM:
			return HatsuPresets.random_design(int(entry.type), rng)
	return null


## The type the user takes for `entry` when the type follows the design:
## the type it was written for; their own (`own_type`) for their own ability.
static func type_for(entry: Dictionary, own_type: int) -> int:
	var t := int(entry.get("type", -1))
	return own_type if t < 0 else t


## The mastery a stop performs at (-1: the user's own).
static func mastery_at(stop: int) -> float:
	return MASTERY_STOPS[clampi(stop, 0, MASTERY_STOPS.size() - 1)]


static func mastery_word(stop: int) -> String:
	var i := clampi(stop, 0, MASTERY_STOPS.size() - 1)
	if i == 0:
		return MASTERY_WORDS[0]
	return "%s %d%%" % [MASTERY_WORDS[i], roundi(MASTERY_STOPS[i] * 100.0)]


## How well a user of `user_type` can use what `design` is made of: the
## affinity for its category (NenType.affinity), 1 for no design.
static func fit(design: HatsuDesign, user_type: int) -> float:
	if design == null:
		return 1.0
	return NenType.affinity(user_type, design.category)
