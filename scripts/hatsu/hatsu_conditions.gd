class_name HatsuConditions
extends RefCounted
## The limitations and vows a Hatsu can be bound by. Pure data and pure
## checks: HatsuDesign weighs them into its strength, HatsuVows enforces them
## in play, and the builder UI lists them.
##
## Every entry is something the game can see happen, never flavour text:
## - PRECONDITION: the ability simply will not start unless it holds (a strike
##   just landed, the body standing still, the aura low, its name spoken).
## - COST: paid on every use (health, the nodes forced shut afterwards, one of
##   a few uses a day).
## - VOW: a promise kept while the ability is in use. Nothing stops the user
##   breaking it, but breaking it is punished as sworn. A vow's levels are its
##   penalties: the heavier the penalty sworn, the more strength it gives.
##
## The checks take a plain `state` Dictionary, so tests can feed them fake
## states and HatsuVows feeds them the live one. Keys (all optional):
##   since_strike  s since the user last landed a strike (INF if never)
##   since_struck  s since the user was last struck by someone (INF if never)
##   planar_speed  m/s the body moves over the ground
##   aura_ratio    0..1 of the reserve left
##   health        combat health left
##   uses          uses of the ability so far this session
##   chanted       s the ability's name has been spoken for, this use
##   active        the ability is in use right now
##   gyo, ren      Gyo is up, the body is in Ren
##   starting      this is the moment of use (checked once, on starting)

enum Kind { PRECONDITION, COST, VOW }
enum Penalty { NONE, SEAL, BURNOUT, LOSS }

const KIND_NAMES := {Kind.PRECONDITION: "Condition", Kind.COST: "Cost", Kind.VOW: "Vow"}
const PENALTY_NAMES := {
	Penalty.NONE: "",
	Penalty.SEAL: "Sealed",
	Penalty.BURNOUT: "Aura burnt out",
	Penalty.LOSS: "Ability lost",
}

## Below this the body counts as standing still (m/s): idle sway and the
## settling after a step stay under it, a walk does not.
const STILL_SPEED := 0.6
## Above this a vow of not moving is broken (m/s): a slow walk is ~1.7.
const MOVE_SPEED := 1.2
## The window (s) of the vow to use the ability only in answer to a blow.
const RETALIATE_WINDOW := 6.0
## Most conditions a design can carry: a mind can only keep so many rules.
const MAX_CONDITIONS := 4

## A vow's levels: the penalty sworn, and how much it multiplies the
## restriction's own weight. Losing the ability outright is the heaviest oath.
const VOW_LEVELS: Array[Dictionary] = [
	{"label": "Sealed for 3 minutes", "penalty": Penalty.SEAL, "amount": 180.0, "factor": 1.4},
	{"label": "Aura burnt out, 45 s of Zetsu", "penalty": Penalty.BURNOUT, "amount": 45.0, "factor": 1.8},
	{"label": "The ability is lost", "penalty": Penalty.LOSS, "amount": 0.0, "factor": 2.4},
]

## id -> entry. Non-vow levels: {"label", "value", "weight"}; vow entries
## carry the weight of the restriction itself in "restriction" and use
## VOW_LEVELS.
const CATALOG := {
	# --- Preconditions -------------------------------------------------------
	&"after_strike": {
		"name": "Follow-through",
		"description": "It can only be started within moments of landing a blow of your own.",
		"kind": Kind.PRECONDITION,
		"levels": [
			{"label": "Within 3 s of a hit", "value": 3.0, "weight": 0.12},
			{"label": "Within 1.5 s of a hit", "value": 1.5, "weight": 0.25},
			{"label": "Within 0.7 s of a hit", "value": 0.7, "weight": 0.4},
		],
	},
	&"stillness": {
		"name": "Rooted",
		"description": "It can only be started standing still; at the strictest, moving ends it.",
		"kind": Kind.PRECONDITION,
		"levels": [
			{"label": "Still to begin", "value": 0.0, "weight": 0.1},
			{"label": "Still throughout", "value": 1.0, "weight": 0.3},
		],
	},
	&"low_aura": {
		"name": "Last Reserves",
		"description": "It only answers when the aura is running low.",
		"kind": Kind.PRECONDITION,
		"levels": [
			{"label": "Below 75% aura", "value": 0.75, "weight": 0.08},
			{"label": "Below half the aura", "value": 0.5, "weight": 0.2},
			{"label": "Below a quarter of the aura", "value": 0.25, "weight": 0.4},
		],
	},
	&"struck_first": {
		"name": "Answer Only",
		"description": "It can only be started soon after someone has struck you.",
		"kind": Kind.PRECONDITION,
		"levels": [
			{"label": "Within 10 s of being hit", "value": 10.0, "weight": 0.15},
			{"label": "Within 4 s of being hit", "value": 4.0, "weight": 0.3},
			{"label": "Within 1.5 s of being hit", "value": 1.5, "weight": 0.5},
		],
	},
	&"chant": {
		"name": "Spoken Name",
		"description": "Its name must be spoken in full before it answers. Hold the input through the chant; letting go breaks it off.",
		"kind": Kind.PRECONDITION,
		"levels": [
			{"label": "A short chant (0.6 s)", "value": 0.6, "weight": 0.1},
			{"label": "A full chant (1.2 s)", "value": 1.2, "weight": 0.22},
			{"label": "A long invocation (2.5 s)", "value": 2.5, "weight": 0.4},
		],
	},
	# --- Costs ---------------------------------------------------------------
	&"zetsu_after": {
		"name": "Spent Nodes",
		"description": "After every use the nodes slam shut: forced Zetsu, no aura at all, for a while.",
		"kind": Kind.COST,
		"levels": [
			{"label": "4 s of Zetsu", "value": 4.0, "weight": 0.12},
			{"label": "10 s of Zetsu", "value": 10.0, "weight": 0.25},
			{"label": "25 s of Zetsu", "value": 25.0, "weight": 0.45},
		],
	},
	&"blood_price": {
		"name": "Blood Price",
		"description": "Every use is paid for in the body's own health. Too wounded to pay, it will not start.",
		"kind": Kind.COST,
		"levels": [
			{"label": "5 health a use", "value": 5.0, "weight": 0.1},
			{"label": "12 health a use", "value": 12.0, "weight": 0.22},
			{"label": "25 health a use", "value": 25.0, "weight": 0.4},
		],
	},
	&"session_uses": {
		"name": "Counted Uses",
		"description": "Only so many uses a day; after that it will not answer until the next.",
		"kind": Kind.COST,
		"levels": [
			{"label": "6 uses a day", "value": 6.0, "weight": 0.1},
			{"label": "3 uses a day", "value": 3.0, "weight": 0.25},
			{"label": "Once a day", "value": 1.0, "weight": 0.5},
		],
	},
	# --- Vows ----------------------------------------------------------------
	&"vow_no_gyo": {
		"name": "Blind Oath",
		"description": "Sworn: never to use Gyo while the ability is in use.",
		"kind": Kind.VOW,
		"restriction": 0.2,
	},
	&"vow_no_ren": {
		"name": "Quiet Oath",
		"description": "Sworn: never to use Ren while the ability is in use.",
		"kind": Kind.VOW,
		"restriction": 0.22,
	},
	&"vow_unmoving": {
		"name": "Oath of Ground",
		"description": "Sworn: never to walk or run while the ability is in use.",
		"kind": Kind.VOW,
		"restriction": 0.3,
	},
	&"vow_retaliate": {
		"name": "Oath of Answer",
		"description": "Sworn: only ever to use it within 6 s of being struck. Using it unprovoked breaks the vow.",
		"kind": Kind.VOW,
		"restriction": 0.3,
	},
}

## Pairs that bind the same thing twice, so cannot be chosen together.
const CONFLICTS := [
	[&"stillness", &"vow_unmoving", "Rooted and the Oath of Ground bind the same thing."],
	[&"struck_first", &"vow_retaliate", "Answer Only and the Oath of Answer bind the same thing."],
]
## Forms that cannot be used without moving the body, which these forbid.
const MOVING_FORMS := [&"cling"]
const NO_MOVING := [&"vow_unmoving"]


## Every entry: Array of {"id", "name", "description", "kind", "levels"}, the
## levels as {"label", "weight", "penalty", "amount"} (penalty NONE unless a vow).
static func catalog() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: StringName in CATALOG:
		out.append(entry(id))
	return out


## One entry, as catalog() lists it ({} if unknown).
static func entry(id: StringName) -> Dictionary:
	if not CATALOG.has(id):
		return {}
	var raw: Dictionary = CATALOG[id]
	return {
		"id": id,
		"name": raw.name,
		"description": raw.description,
		"kind": raw.kind,
		"levels": levels(id),
	}


static func has(id: StringName) -> bool:
	return CATALOG.has(id)


static func kind(id: StringName) -> int:
	return CATALOG[id].kind if CATALOG.has(id) else Kind.PRECONDITION


static func is_vow(id: StringName) -> bool:
	return kind(id) == Kind.VOW


static func condition_name(id: StringName) -> String:
	return CATALOG[id].name if CATALOG.has(id) else String(id)


## Severity levels of `id`, mildest first: {"label", "weight", "value",
## "penalty", "amount"}.
static func levels(id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not CATALOG.has(id):
		return out
	var raw: Dictionary = CATALOG[id]
	if raw.kind == Kind.VOW:
		for level in VOW_LEVELS:
			out.append({
				"label": level.label,
				"weight": raw.restriction * level.factor,
				"value": RETALIATE_WINDOW if id == &"vow_retaliate" else 0.0,
				"penalty": level.penalty,
				"amount": level.amount,
			})
	else:
		for level: Dictionary in raw.levels:
			out.append({"label": level.label, "weight": level.weight, "value": level.value,
				"penalty": Penalty.NONE, "amount": 0.0})
	return out


## One level of `id` (clamped into range; {} if unknown).
static func level(id: StringName, index: int) -> Dictionary:
	var list := levels(id)
	if list.is_empty():
		return {}
	return list[clampi(index, 0, list.size() - 1)]


## How restrictive `id` at `index` is: the share of strength it is worth
## before diminishing returns (see HatsuDesign.condition_multiplier).
static func weight(id: StringName, index: int) -> float:
	var l := level(id, index)
	return l.get("weight", 0.0)


static func level_value(id: StringName, index: int) -> float:
	return level(id, index).get("value", 0.0)


## What breaking the vow `id` at `index` costs: {"penalty": Penalty, "amount"}.
static func penalty(id: StringName, index: int) -> Dictionary:
	var l := level(id, index)
	return {"penalty": l.get("penalty", Penalty.NONE), "amount": l.get("amount", 0.0)}


## Why `id` at `index` keeps the ability from starting in `state` ("" = it
## may start). Vows never refuse: they are kept or broken (is_broken).
static func refusal(id: StringName, index: int, state: Dictionary) -> String:
	if not CATALOG.has(id):
		return ""
	var v := level_value(id, index)
	match id:
		&"after_strike":
			if state.get("since_strike", INF) > v:
				return "Only right after landing a blow"
		&"stillness":
			if state.get("planar_speed", 0.0) > STILL_SPEED:
				return "Only standing still"
		&"low_aura":
			if state.get("aura_ratio", 1.0) >= v:
				return "Only below %d%% aura" % roundi(v * 100.0)
		&"struck_first":
			if state.get("since_struck", INF) > v:
				return "Only in answer to a blow"
		&"chant":
			if state.get("chanted", 0.0) < v:
				return "Its name must be spoken first"
		&"blood_price":
			if state.get("health", INF) <= v:
				return "Too wounded to pay its price"
		&"session_uses":
			if state.get("uses", 0) >= int(v):
				return "No uses left today"
	return ""


## True if the vow `id` is broken in `state`. Non-vows are never broken.
static func is_broken(id: StringName, index: int, state: Dictionary) -> bool:
	if kind(id) != Kind.VOW:
		return false
	var active: bool = state.get("active", false)
	match id:
		&"vow_no_gyo":
			return active and state.get("gyo", false)
		&"vow_no_ren":
			return active and state.get("ren", false)
		&"vow_unmoving":
			return active and state.get("planar_speed", 0.0) > MOVE_SPEED
		&"vow_retaliate":
			return state.get("starting", false) and state.get("since_struck", INF) > level_value(id, index)
	return false


## True if `id` at `index` also ends the ability while it is in use when it
## stops holding (Rooted at its strictest).
static func ends_when_unmet(id: StringName, index: int) -> bool:
	return id == &"stillness" and level_value(id, index) >= 1.0


## Why `a` and `b` cannot be chosen together ("" if they can).
static func conflict(a: StringName, b: StringName) -> String:
	for pair: Array in CONFLICTS:
		if (pair[0] == a and pair[1] == b) or (pair[0] == b and pair[1] == a):
			return pair[2]
	return ""


## Why condition `id` at `index` cannot bind `form` ("" if it can).
static func form_conflict(id: StringName, form: StringName, index := 0) -> String:
	if form in MOVING_FORMS and (id in NO_MOVING or ends_when_unmet(id, index)):
		return "%s cannot be used without moving, which %s forbids." % [HatsuForms.form_name(form), condition_name(id)]
	return ""


## Why condition `id` at `index` cannot bind the composed move `move` (a
## HatsuDesign.moves entry; "" if it can): a carrier that can't be used
## without moving under a vow of stillness, a trigger that the condition
## makes impossible to meet.
static func move_conflict(id: StringName, move: Dictionary, index := 0) -> String:
	var carrier := StringName(move.get("carrier", &""))
	if carrier in MOVING_FORMS and (id in NO_MOVING or ends_when_unmet(id, index)):
		return "%s cannot be used without moving, which %s forbids." % [HatsuParts.part_name(&"carrier", carrier), condition_name(id)]
	return ""
