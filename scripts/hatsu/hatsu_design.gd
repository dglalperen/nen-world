class_name HatsuDesign
extends RefCounted
## A Nen user's own ability: what it is, how it is shaped, and what it is
## bound by. Pure logic, no nodes (like NenProgress): the builder UI edits
## one, NenController hands it to the HatsuTechnique of its category, and it
## is saved inside NenProgress.
##
## Canon rules this models:
## - Built from your type. Any category can be chosen, but its strength is
##   capped by affinity (NenType.affinity), and an ability far from your type
##   costs far more of your memory capacity to hold.
## - Memory capacity is finite (CAPACITY). Every form, every point of a
##   tunable, takes part of it; an over-full design cannot be made.
## - Limitations ("conditions") make an ability stronger, by how much they
##   restrict its use. A vow is a condition with a penalty when broken: the
##   stricter the vow and the heavier the penalty, the greater the gain.
## - Breaking a vow is punished as sworn (the ability sealed for a time, the
##   aura burnt out, the ability lost).
##
## CONTRACT (main agent). Implemented by the Hatsu core agent; the builder UI
## and NenController use only what is declared here. Keep the signatures.

## Total memory capacity of a mind. A design must fit inside it.
const CAPACITY := 100.0
## Name length the builder accepts.
const MAX_NAME_LENGTH := 32

## The ability's own name, as the user wrote it ("" until named).
var ability_name := ""
## NenType.Type the ability is built in.
var category: int = NenType.Type.ENHANCER
## Form id from HatsuForms.forms(category) (the ability's basic shape).
var form: StringName = &""
## Form tunables: id -> 0..1, as HatsuForms.params(form) declares them.
var params := {}
## Chosen conditions: Array of {"id": StringName, "level": int} from
## HatsuConditions.catalog(); "level" picks one of the condition's severities.
var conditions: Array[Dictionary] = []
## A composed ability (HatsuParts): 1..HatsuParts.MAX_MOVES moves, each
##   {"name": String, "carrier": StringName, "property": StringName,
##    "effects": Array of {"id": StringName, "level": int},
##    "trigger": StringName, "params": {part key: {param id: 0..1}}}
## (part key: &"carrier", &"property", &"trigger" or an effect id). When moves
## is empty the design is a classic single form (`form`/`params` above).
## For a composed design `category` is the first move's carrier category and
## `form` is empty.
var moves: Array[Dictionary] = []
## Unix time the design was sealed (0 while still a draft).
var sealed_at := 0
## Vow broken: what remains of the penalty. See HatsuVows.
var broken := {}
## The colour the ability manifests in (HatsuTint): chosen in the builder,
## or HatsuTint.AUTO (alpha 0) to derive it from the moves' property and
## type. The plain aura stays white; only what the ability makes is coloured.
## A move may carry its own "tint" (a Color) over this one.
var color := HatsuTint.AUTO


## Capacity multiplier by hexagon distance from the user's type (0..3): an
## ability built far from one's nature takes far more of the mind to hold.
const DISTANCE_COST: Array[float] = [1.0, 1.35, 1.8, 2.4]
## Most a design's conditions can multiply its strength by (approached, never
## reached), and how much total restriction gets about 63% of the way there.
const MAX_CONDITION_GAIN := 1.5
const CONDITION_SCALE := 1.2


## Memory capacity the design takes for a user of `nen_type` (0..CAPACITY+).
## A composed design: every move's parts, each priced by its own category's
## distance (HatsuParts.move_capacity), plus HatsuParts.EXTRA_MOVE_COST for
## every move after the first.
func capacity_used(nen_type: int) -> float:
	if is_composed():
		var total := 0.0
		for move in moves:
			total += HatsuParts.move_capacity(move, nen_type)
		return total + HatsuParts.EXTRA_MOVE_COST * maxi(0, moves.size() - 1)
	if not HatsuForms.has_form(form):
		return 0.0
	return HatsuForms.capacity_cost(form, params) * DISTANCE_COST[NenType.distance(nen_type, category)]


## Capacity left for a user of `nen_type` (negative when over-full).
func capacity_left(nen_type: int) -> float:
	return CAPACITY - capacity_used(nen_type)


## Strength gained from conditions and vows (>= 1). Multiplies the
## technique's effect on top of affinity.
func condition_multiplier() -> float:
	return multiplier_for(restriction())


## Total weight of the chosen conditions (vows already weigh more through
## their penalties; see HatsuConditions.levels).
func restriction() -> float:
	var total := 0.0
	var seen := {}
	for c in conditions:
		var id := StringName(c.get("id", &""))
		if seen.has(id) or not HatsuConditions.has(id):
			continue
		seen[id] = true
		total += HatsuConditions.weight(id, int(c.get("level", 0)))
	return total


## The multiplier a total restriction gives: each further condition adds
## less than the one before, so a pile of trivial rules can't make a god.
static func multiplier_for(total_restriction: float) -> float:
	return 1.0 + MAX_CONDITION_GAIN * (1.0 - exp(-maxf(total_restriction, 0.0) / CONDITION_SCALE))


## Problems that keep this design from being sealed for `nen_type`
## (empty = can be sealed): over capacity, no name, Specialization for a
## non-Specialist, conflicting conditions...
func validate(nen_type: int) -> Array[String]:
	var problems: Array[String] = []
	var trimmed := ability_name.strip_edges()
	if trimmed.is_empty():
		problems.append("It has no name yet.")
	elif trimmed.length() > MAX_NAME_LENGTH:
		problems.append("Its name is too long (%d of %d letters)." % [trimmed.length(), MAX_NAME_LENGTH])
	if not NenType.CATEGORY_NAMES.has(category):
		problems.append("It belongs to no category.")
		return problems
	if is_composed():
		_validate_moves(nen_type, problems)
	elif NenType.affinity(nen_type, category) <= 0.0:
		problems.append("Only a Specialist can build in Specialization.")
	if is_composed():
		pass  # The moves were checked above.
	elif not HatsuForms.has_form(form):
		problems.append("Choose what shape it takes.")
	elif HatsuForms.category_of(form) != category:
		problems.append("%s is not a form of %s." % [HatsuForms.form_name(form), NenType.CATEGORY_NAMES[category]])
	else:
		var declared := {}
		for p in HatsuForms.params(form):
			declared[String(p.id)] = true
		for key: Variant in params:
			if not declared.has(String(key)):
				problems.append("%s has no tunable called \"%s\"." % [HatsuForms.form_name(form), key])
			elif float(params[key]) < 0.0 or float(params[key]) > 1.0:
				problems.append("\"%s\" is outside its range." % key)
	var used := capacity_used(nen_type)
	if used > CAPACITY + 0.001:
		problems.append("It needs %d of your memory capacity, but there is only %d." % [ceili(used), int(CAPACITY)])
	if conditions.size() > HatsuConditions.MAX_CONDITIONS:
		problems.append("A mind can keep at most %d conditions on one ability." % HatsuConditions.MAX_CONDITIONS)
	var ids: Array[StringName] = []
	for c in conditions:
		var id := StringName(c.get("id", &""))
		var index := int(c.get("level", 0))
		if not HatsuConditions.has(id):
			problems.append("Unknown condition \"%s\"." % id)
			continue
		if id in ids:
			problems.append("%s is chosen twice." % HatsuConditions.condition_name(id))
			continue
		if index < 0 or index >= HatsuConditions.levels(id).size():
			problems.append("%s has no such severity." % HatsuConditions.condition_name(id))
		for other in ids:
			var clash := HatsuConditions.conflict(id, other)
			if not clash.is_empty():
				problems.append(clash)
		if is_composed():
			for move in moves:
				var with_move := HatsuConditions.move_conflict(id, move, index)
				if not with_move.is_empty() and not with_move in problems:
					problems.append(with_move)
		else:
			var with_form := HatsuConditions.form_conflict(id, form, index)
			if not with_form.is_empty():
				problems.append(with_form)
		ids.append(id)
	return problems


## The moves' own problems (count, parts, names, Specialization) into `problems`.
func _validate_moves(nen_type: int, problems: Array[String]) -> void:
	if moves.size() > HatsuParts.MAX_MOVES:
		problems.append("A mind can hold at most %d moves in one ability." % HatsuParts.MAX_MOVES)
	var first := HatsuParts.carrier_of(moves[0])
	if HatsuParts.CARRIERS.has(first) and HatsuParts.CARRIERS[first] != category:
		problems.append("It belongs to %s, the category of its first move." % NenType.CATEGORY_NAMES[HatsuParts.CARRIERS[first]])
	var specialist_parts: Array[String] = []
	for move in moves:
		problems.append_array(HatsuParts.move_problems(move))
		for kind_id: Array in [[HatsuParts.KIND_CARRIER, HatsuParts.carrier_of(move)]] + _effect_ids(move):
			if HatsuParts.category_of(kind_id[0], kind_id[1]) >= 0 \
					and NenType.affinity(nen_type, HatsuParts.category_of(kind_id[0], kind_id[1])) <= 0.0:
				var label := HatsuParts.part_name(kind_id[0], kind_id[1])
				if not label in specialist_parts:
					specialist_parts.append(label)
	for label in specialist_parts:
		problems.append("Only a Specialist can use %s." % label)
	problems.append_array(HatsuParts.design_problems(moves))


static func _effect_ids(move: Dictionary) -> Array:
	var out := []
	for e in HatsuParts.effects_of(move):
		out.append([HatsuParts.KIND_EFFECT, StringName(e.get("id", &""))])
	return out


## A new composed design named `name` with these moves (HatsuParts.make_move),
## its category that of the first move's carrier.
static func composed(name: String, new_moves: Array) -> HatsuDesign:
	var design := HatsuDesign.new()
	design.ability_name = name
	for move: Dictionary in new_moves:
		design.moves.append(move)
	design.sync_category()
	return design


## Makes `category` the first move's carrier category (call after editing moves).
func sync_category() -> void:
	if is_composed() and HatsuParts.CARRIERS.has(HatsuParts.carrier_of(moves[0])):
		category = HatsuParts.CARRIERS[HatsuParts.carrier_of(moves[0])]
		form = &""


## The colour the ability shows in: the chosen one, else derived (HatsuTint).
func aura_color() -> Color:
	return HatsuTint.of_design(self)


## True for a design built from parts (moves) rather than a single form.
func is_composed() -> bool:
	return not moves.is_empty()


func is_sealed() -> bool:
	return sealed_at != 0


## Level chosen for condition `id`, or -1 if the design isn't bound by it.
func condition_level(id: StringName) -> int:
	for c in conditions:
		if StringName(c.get("id", &"")) == id:
			return int(c.get("level", 0))
	return -1


## A tunable's value (0..1; the default if unset).
func param(id: StringName) -> float:
	return HatsuForms.value(params, id)


## Plain data (Strings, numbers, arrays, dictionaries) for saving.
func to_dict() -> Dictionary:
	var plain_params := {}
	for key: Variant in params:
		plain_params[String(key)] = float(params[key])
	var plain_conditions := []
	for c in conditions:
		plain_conditions.append({"id": String(c.get("id", "")), "level": int(c.get("level", 0))})
	var data := {
		"name": ability_name,
		"category": category,
		"form": String(form),
		"params": plain_params,
		"conditions": plain_conditions,
		"sealed_at": sealed_at,
		"broken": broken.duplicate(true),
	}
	if color.a > 0.0:
		data["color"] = HatsuTint.to_hex(color)
	if is_composed():
		var plain_moves := []
		var tints := []
		var any_tint := false
		for move in moves:
			plain_moves.append(HatsuParts.move_to_dict(move))
			var own := HatsuTint.parse(move.get("tint", null))
			tints.append(HatsuTint.to_hex(own))
			any_tint = any_tint or own.a > 0.0
		data["moves"] = plain_moves
		# Per-move colours ride beside the moves (HatsuParts' move format stays
		# its own); "" for a move that takes the design's colour.
		if any_tint:
			data["move_tints"] = tints
	return data


static func from_dict(data: Dictionary) -> HatsuDesign:
	var design := HatsuDesign.new()
	design.ability_name = str(data.get("name", ""))
	design.category = int(data.get("category", NenType.Type.ENHANCER))
	design.form = StringName(str(data.get("form", "")))
	var raw_params: Dictionary = data.get("params", {})
	for key: Variant in raw_params:
		design.params[StringName(str(key))] = float(raw_params[key])
	for c: Variant in data.get("conditions", []):
		if c is Dictionary:
			design.conditions.append({"id": StringName(str(c.get("id", ""))), "level": int(c.get("level", 0))})
	var raw_moves: Variant = data.get("moves", [])
	if raw_moves is Array:
		for m: Variant in raw_moves:
			if m is Dictionary:
				design.moves.append(HatsuParts.move_from_dict(m))
	# Old saves (and other players' older builds) have no colour: AUTO, so
	# HatsuTint derives one from the moves.
	design.color = HatsuTint.parse(data.get("color", ""))
	var raw_tints: Variant = data.get("move_tints", [])
	if raw_tints is Array:
		for i in mini((raw_tints as Array).size(), design.moves.size()):
			var own := HatsuTint.parse((raw_tints as Array)[i])
			if own.a > 0.0:
				design.moves[i]["tint"] = own
	design.sealed_at = int(data.get("sealed_at", 0))
	var raw_broken: Variant = data.get("broken", {})
	design.broken = (raw_broken as Dictionary).duplicate(true) if raw_broken is Dictionary else {}
	return design
