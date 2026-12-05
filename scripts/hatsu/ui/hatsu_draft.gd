class_name HatsuDraft
extends RefCounted
## The pure editing logic behind the Hatsu builder (HatsuBuilder), kept
## apart from its drawing so it can be tested headless: starting a draft
## (blank, from a preset, from an old single-form design), changing a move's
## parts, what a change would break, what each part costs and how strong it
## is for the user, how well a preset fits a type, and spatial navigation
## over a grid of option rectangles.
##
## A draft is an ordinary composed HatsuDesign (HatsuDesign.moves); a move is
## a HatsuParts move dictionary. Nothing here refuses a change silently: the
## builder asks refusal()/new_problems() and says why.

const MAX_MOVES := HatsuParts.MAX_MOVES
const MAX_EFFECTS := HatsuParts.MAX_EFFECTS
## Effects a converted single-form design starts with, best first.
const DEFAULT_EFFECTS: Array[StringName] = [&"impact", &"heal", &"shield", &"reveal", &"knockback", &"slow"]


# --- Starting a draft ------------------------------------------------------------

## A move with nothing chosen yet but the plain property and On Press.
static func blank_move() -> Dictionary:
	return HatsuParts.make_move("", &"", [], &"plain", &"press")


## An unnamed draft of one blank move, in the user's own category.
static func blank(nen_type: int) -> HatsuDesign:
	var design := HatsuDesign.composed("", [blank_move()])
	design.category = nen_type
	return design


## A fresh copy of preset `id` (HatsuPresets), or a blank draft if unknown.
static func from_preset(id: StringName, nen_type: int) -> HatsuDesign:
	var design := HatsuPresets.design(id)
	return design if design else blank(nen_type)


## An editable composed copy of `design` (unsealed, nothing broken). A
## classic single-form design becomes one move: its form as the carrier (the
## forms became carriers), the tunables the carrier shares with the form,
## and a sensible first effect.
static func editable_copy(design: HatsuDesign, nen_type: int) -> HatsuDesign:
	if design == null:
		return blank(nen_type)
	var copy := HatsuDesign.from_dict(design.to_dict())
	copy.sealed_at = 0
	copy.broken = {}
	if copy.is_composed():
		return copy
	var carrier: StringName = copy.form if HatsuParts.CARRIERS.has(copy.form) else &""
	if carrier == &"":
		var own := HatsuParts.carriers_of(copy.category)
		carrier = own[0] if not own.is_empty() else &"shot"
	var params := {}
	var carried := {}
	for p in HatsuParts.params_of(HatsuParts.KIND_CARRIER, carrier):
		if copy.params.has(p.id):
			carried[p.id] = float(copy.params[p.id])
	if not carried.is_empty():
		params[HatsuParts.KIND_CARRIER] = carried
	var move := HatsuParts.make_move("", carrier, [default_effect(carrier)], &"plain", &"press", params)
	copy.moves.append(move)
	copy.params = {}
	copy.sync_category()
	return copy


## The first effect of DEFAULT_EFFECTS that makes sense on `carrier`.
static func default_effect(carrier: StringName) -> StringName:
	var allowed := HatsuParts.effects_for(carrier)
	for id in DEFAULT_EFFECTS:
		if id in allowed:
			return id
	return allowed[0] if not allowed.is_empty() else &"impact"


# --- Changing a move -------------------------------------------------------------
# Every change keeps the rest of the move as it was, even when that no longer
# fits (an effect the new carrier can't carry): the builder shows the problem
# in red and says why, rather than throwing the player's choice away.

static func set_carrier(move: Dictionary, carrier: StringName) -> void:
	if HatsuParts.carrier_of(move) == carrier:
		return
	move["carrier"] = carrier
	_params(move).erase(HatsuParts.KIND_CARRIER)


static func set_property(move: Dictionary, property: StringName) -> void:
	move["property"] = property


static func set_trigger(move: Dictionary, trigger: StringName) -> void:
	if HatsuParts.trigger_of(move) == trigger:
		return
	move["trigger"] = trigger
	_params(move).erase(HatsuParts.KIND_TRIGGER)


## Puts effect `id` in effect slot `slot` (a new slot if `slot` is past the
## last), keeping the slot's depth. Check refusal() first.
static func set_effect(move: Dictionary, slot: int, id: StringName) -> void:
	var effects := HatsuParts.effects_of(move)
	if slot >= effects.size():
		effects.append({"id": id, "level": HatsuParts.DEFAULT_LEVEL})
	else:
		var old := StringName(effects[slot].get("id", &""))
		if old != id:
			_params(move).erase(old)
		effects[slot] = {"id": id, "level": int(effects[slot].get("level", HatsuParts.DEFAULT_LEVEL))}
	move["effects"] = effects


static func remove_effect(move: Dictionary, slot: int) -> void:
	var effects := HatsuParts.effects_of(move)
	if slot < 0 or slot >= effects.size():
		return
	_params(move).erase(StringName(effects[slot].get("id", &"")))
	effects.remove_at(slot)
	move["effects"] = effects


## Sets the depth (0 Light, 1 Firm, 2 Deep) of effect slot `slot`; returns
## the depth it now has.
static func set_level(move: Dictionary, slot: int, level: int) -> int:
	var effects := HatsuParts.effects_of(move)
	if slot < 0 or slot >= effects.size():
		return -1
	level = clampi(level, 0, HatsuParts.LEVEL_NAMES.size() - 1)
	effects[slot] = {"id": StringName(effects[slot].get("id", &"")), "level": level}
	move["effects"] = effects
	return level


static func level_of(move: Dictionary, slot: int) -> int:
	var effects := HatsuParts.effects_of(move)
	return int(effects[slot].get("level", HatsuParts.DEFAULT_LEVEL)) if slot >= 0 and slot < effects.size() else -1


static func effect_at(move: Dictionary, slot: int) -> StringName:
	var effects := HatsuParts.effects_of(move)
	return StringName(effects[slot].get("id", &"")) if slot >= 0 and slot < effects.size() else &""


static func set_param(move: Dictionary, part_key: StringName, id: StringName, value: float) -> void:
	var params := _params(move)
	var values: Dictionary = params.get(part_key, {})
	values[id] = clampf(value, 0.0, 1.0)
	params[part_key] = values


## Why choosing `id` for part `kind` (effect slot `slot`) is refused outright
## ("" if it isn't): parts beyond the user's reach, an effect the move
## already carries, a fourth effect.
static func refusal(move: Dictionary, kind: StringName, id: StringName, slot: int, nen_type: int) -> String:
	if id == &"":
		return ""
	var category := HatsuParts.category_of(kind, id)
	if category >= 0 and NenType.affinity(nen_type, category) <= 0.0:
		return "Only a Specialist can use %s: it bends rules the other five categories obey." % HatsuParts.part_name(kind, id)
	if kind == HatsuParts.KIND_EFFECT:
		var effects := HatsuParts.effects_of(move)
		for i in effects.size():
			if i != slot and StringName(effects[i].get("id", &"")) == id:
				return "This move already carries %s." % HatsuParts.part_name(kind, id)
		if slot >= effects.size() and effects.size() >= MAX_EFFECTS:
			return "A move holds at most %d effects." % MAX_EFFECTS
	return ""


## Problems choosing `id` for part `kind` (effect slot `slot`) would bring
## that the move doesn't have now (empty = it fits).
static func new_problems(move: Dictionary, kind: StringName, id: StringName, slot := 0) -> Array[String]:
	var probe := move.duplicate(true)
	match kind:
		HatsuParts.KIND_CARRIER: set_carrier(probe, id)
		HatsuParts.KIND_PROPERTY: set_property(probe, id)
		HatsuParts.KIND_TRIGGER: set_trigger(probe, id)
		HatsuParts.KIND_EFFECT:
			if id == &"":
				remove_effect(probe, slot)
			else:
				set_effect(probe, slot, id)
	var before := HatsuParts.move_problems(move)
	var out: Array[String] = []
	for problem in HatsuParts.move_problems(probe):
		if not problem in before and not problem.ends_with("give it an effect."):
			out.append(problem)
	return out


## What is wrong with one part of the move, for the red mark beside it
## ("" if nothing): `kind` &"carrier", &"property", &"trigger" or &"effect"
## with its slot.
static func slot_problem(move: Dictionary, kind: StringName, slot: int, nen_type: int) -> String:
	var carrier := HatsuParts.carrier_of(move)
	match kind:
		HatsuParts.KIND_CARRIER:
			if not HatsuParts.CARRIERS.has(carrier):
				return "Choose how it reaches the world."
			return refusal(move, kind, carrier, 0, nen_type)
		HatsuParts.KIND_PROPERTY:
			var property := HatsuParts.property_of(move)
			if property == &"mist" and HatsuParts.reach(carrier) == HatsuParts.Reach.SELF:
				return "%s has nothing to hide: mist is for what leaves the body." % HatsuParts.part_name(HatsuParts.KIND_CARRIER, carrier)
			if property != &"plain" and (carrier == &"foresight" or carrier == &"rewind"):
				return "%s is a state of the mind, not a substance: it takes no property." % HatsuParts.part_name(HatsuParts.KIND_CARRIER, carrier)
		HatsuParts.KIND_TRIGGER:
			if HatsuParts.CARRIERS.has(carrier):
				return HatsuParts.trigger_problem(carrier, HatsuParts.trigger_of(move))
		HatsuParts.KIND_EFFECT:
			var id := effect_at(move, slot)
			if id == &"":
				return "Give it something to do." if HatsuParts.effects_of(move).is_empty() else ""
			var locked := refusal({}, kind, id, 0, nen_type)
			if not locked.is_empty():
				return locked
			var effects := HatsuParts.effects_of(move)
			for i in slot:
				if StringName(effects[i].get("id", &"")) == id:
					return "This move already carries %s." % HatsuParts.part_name(kind, id)
			if HatsuParts.CARRIERS.has(carrier):
				var clash := HatsuParts.effect_problem(carrier, id)
				if not clash.is_empty():
					return clash
			if id == &"knockback" and HatsuParts.has_effect(move, &"pull"):
				return "It cannot both throw a body back and drag it in."
			if id == &"pull" and HatsuParts.has_effect(move, &"swap"):
				return "Trading places and dragging in pull against each other."
	return ""


# --- Moves -----------------------------------------------------------------------

## Adds a blank move; returns its index (-1 if the design is full).
static func add_move(design: HatsuDesign) -> int:
	if design.moves.size() >= MAX_MOVES:
		return -1
	design.moves.append(blank_move())
	design.sync_category()
	return design.moves.size() - 1


## Removes move `index` (never the last one left).
static func remove_move(design: HatsuDesign, index: int) -> bool:
	if design.moves.size() <= 1 or index < 0 or index >= design.moves.size():
		return false
	design.moves.remove_at(index)
	design.sync_category()
	return true


## Moves move `index` one place by `dir` (-1 earlier, 1 later); returns its
## new index. The first move decides the ability's category.
static func shift_move(design: HatsuDesign, index: int, dir: int) -> int:
	var to := index + dir
	if index < 0 or index >= design.moves.size() or to < 0 or to >= design.moves.size():
		return index
	var move := design.moves[index]
	design.moves[index] = design.moves[to]
	design.moves[to] = move
	design.sync_category()
	return to


# --- Reading a draft -------------------------------------------------------------

## The name it is sealed under: the one written, else the first move's.
static func effective_name(design: HatsuDesign) -> String:
	var written := design.ability_name.strip_edges()
	if not written.is_empty():
		return written
	if design.is_composed():
		var first := HatsuParts.move_name(design.moves[0])
		return first if not first.is_empty() and HatsuParts.CARRIERS.has(HatsuParts.carrier_of(design.moves[0])) else "Unnamed"
	return HatsuForms.form_name(design.form) if HatsuForms.has_form(design.form) else "Unnamed"


## Categories the design's parts are drawn from (carriers, effects, and
## Transmutation for a property other than plain), in hexagon order.
static func categories(design: HatsuDesign) -> Array[int]:
	var seen := {}
	if design.is_composed():
		for move in design.moves:
			for pair in _move_parts(move):
				var c := HatsuParts.category_of(pair[0], pair[1])
				if c >= 0:
					seen[c] = true
	else:
		seen[design.category] = true
	var out: Array[int] = []
	for c in NenType.COUNT:
		if seen.has(c):
			out.append(c)
	return out


## Per part of `move`, what it costs and how strong it comes out for a user
## of `nen_type`: Array of {kind, id, name, capacity, base, tuning, distance,
## level, strength, why, heaviest}. `why` says what makes it dear ("far
## from your type ×1.80", "Deep ×1.50", "tuned +3.1"); `strength` is
## affinity × conditions × depth × the trigger's gain (1 = the basic
## technique at full affinity).
static func part_rows(design: HatsuDesign, move: Dictionary, nen_type: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var trigger_gain := HatsuParts.potency_of(null, HatsuParts.KIND_TRIGGER, HatsuParts.trigger_of(move), nen_type)
	var levels := {}
	for e in HatsuParts.effects_of(move):
		levels[StringName(e.get("id", &""))] = int(e.get("level", HatsuParts.DEFAULT_LEVEL))
	var heaviest := -1
	for entry in HatsuParts.cost_breakdown(move, nen_type):
		var kind: StringName = entry.kind
		var id: StringName = entry.id
		var level := int(levels.get(id, -1)) if kind == HatsuParts.KIND_EFFECT else -1
		var strength := 0.0
		match kind:
			HatsuParts.KIND_TRIGGER:
				strength = trigger_gain
			HatsuParts.KIND_PROPERTY:
				strength = HatsuParts.potency_of(design, kind, id, nen_type)
			HatsuParts.KIND_EFFECT:
				strength = HatsuParts.potency_of(design, kind, id, nen_type) * HatsuParts.level_strength(level) * trigger_gain
			_:
				strength = HatsuParts.potency_of(design, kind, id, nen_type) * trigger_gain
		var why: Array[String] = []
		var distance := int(entry.distance)
		if distance > 0:
			why.append("far from your type ×%.2f" % HatsuDesign.DISTANCE_COST[distance])
		if level >= 0 and level != HatsuParts.DEFAULT_LEVEL:
			why.append("%s ×%.2f" % [HatsuParts.LEVEL_NAMES[level], HatsuParts.level_cost(level)])
		if float(entry.tuning) >= 0.5:
			why.append("tuned +%.1f" % float(entry.tuning))
		rows.append({
			"kind": kind, "id": id, "name": entry.name,
			"capacity": float(entry.capacity), "base": float(entry.base), "tuning": float(entry.tuning),
			"distance": distance, "level": level, "strength": strength,
			"why": ", ".join(why), "heaviest": false,
		})
		if heaviest < 0 or float(entry.capacity) > float(rows[heaviest].capacity):
			heaviest = rows.size() - 1
	if heaviest >= 0 and rows.size() > 1:
		rows[heaviest].heaviest = true
	return rows


## Every tunable of `move`, grouped by part: Array of {part_key, kind, id,
## part (its name), param (the declaration), value, per_point (capacity a
## full point takes for `nen_type`, distance and depth included)}.
static func tunables(move: Dictionary, nen_type: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var groups: Array = []
	var carrier := HatsuParts.carrier_of(move)
	if HatsuParts.CARRIERS.has(carrier):
		groups.append([HatsuParts.KIND_CARRIER, carrier, HatsuParts.KIND_CARRIER, 1.0])
	for e in HatsuParts.effects_of(move):
		var id := StringName(e.get("id", &""))
		if HatsuParts.EFFECTS.has(id):
			groups.append([HatsuParts.KIND_EFFECT, id, id, HatsuParts.level_cost(int(e.get("level", HatsuParts.DEFAULT_LEVEL)))])
	groups.append([HatsuParts.KIND_TRIGGER, HatsuParts.trigger_of(move), HatsuParts.KIND_TRIGGER, 1.0])
	for g: Array in groups:
		var category := HatsuParts.category_of(g[0], g[1])
		var distance_cost: float = HatsuDesign.DISTANCE_COST[NenType.distance(nen_type, category)] if category >= 0 else 1.0
		for p in HatsuParts.params_of(g[0], g[1]):
			out.append({
				"part_key": g[2], "kind": g[0], "id": g[1], "part": HatsuParts.part_name(g[0], g[1]),
				"param": p, "value": HatsuParts.param_value(move, g[2], p.id),
				"per_point": HatsuParts.param_cost(g[0], g[1], p) * float(g[3]) * distance_cost,
			})
	return out


# --- Presets ---------------------------------------------------------------------

## How well preset `entry` (HatsuPresets) suits a user of `nen_type`: the
## mean affinity of its carriers, effects and properties (0..1).
static func preset_fit(entry: Dictionary, nen_type: int) -> float:
	var total := 0.0
	var count := 0
	for move: Dictionary in entry.get("moves", []):
		for pair in _move_parts(move):
			var c := HatsuParts.category_of(pair[0], pair[1])
			if c >= 0:
				total += NenType.affinity(nen_type, c)
				count += 1
	return total / count if count > 0 else 0.0


## True if the preset uses a part a user of `nen_type` can't (Specialization).
static func preset_locked(entry: Dictionary, nen_type: int) -> bool:
	for move: Dictionary in entry.get("moves", []):
		for pair in _move_parts(move):
			var c := HatsuParts.category_of(pair[0], pair[1])
			if c >= 0 and NenType.affinity(nen_type, c) <= 0.0:
				return true
	return false


## Presets in the order the gallery shows them: best fit for `nen_type`
## first, those written for the type ahead of equal fits.
static func gallery(nen_type: int) -> Array[Dictionary]:
	var list := HatsuPresets.for_type(nen_type)
	var keyed: Array = []
	for i in list.size():
		var entry: Dictionary = list[i]
		var fit := preset_fit(entry, nen_type) + (0.05 if entry.type == nen_type else 0.0)
		if preset_locked(entry, nen_type):
			fit -= 1.0
		keyed.append([fit, i, entry])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array[Dictionary] = []
	for k: Array in keyed:
		out.append(k[2])
	return out


# --- Colour ----------------------------------------------------------------------
# The ability's colour (HatsuTint, HatsuDesign.color): Auto (derived from its
# moves, so it follows every change of property), one of the curated
# HatsuTint.PALETTE, or a colour of its own (an older choice that matches no
# swatch); each fine-tuned by a hue turn and a brightness.

## Choice index: derived from the moves.
const COLOR_AUTO := -1
## Choice index: a colour that matches no swatch (kept as it is).
const COLOR_OWN := -2
## Fine-tune steps and ranges: hue in turns (-HUE_RANGE..HUE_RANGE),
## brightness -1 (deeper) .. 1 (toward white).
const HUE_STEP := 0.02
const HUE_RANGE := 0.5
const BRIGHT_STEP := 0.1
## How close (per channel) a colour must be to a swatch to count as it.
const SWATCH_MATCH := 0.02


## What the builder shows for `design`'s colour: {"index" (COLOR_AUTO,
## COLOR_OWN or a PALETTE index), "hue", "bright", "own" (the colour for
## COLOR_OWN)}. A design without a colour (old saves too) reads as Auto.
static func color_state(design: HatsuDesign) -> Dictionary:
	var state := {"index": COLOR_AUTO, "hue": 0.0, "bright": 0.0, "own": HatsuTint.AUTO}
	if design == null or design.color.a <= 0.0:
		return state
	var c := HatsuTint.luminous(design.color)
	for i in HatsuTint.PALETTE.size():
		var p := HatsuTint.luminous(HatsuTint.PALETTE[i].color)
		if absf(p.r - c.r) < SWATCH_MATCH and absf(p.g - c.g) < SWATCH_MATCH and absf(p.b - c.b) < SWATCH_MATCH:
			state.index = i
			return state
	state.index = COLOR_OWN
	state.own = c
	return state


## The colour a choice starts from before the fine-tune: the swatch, the
## design's derived colour (Auto) or `own`.
static func color_base(design: HatsuDesign, index: int, own := HatsuTint.AUTO) -> Color:
	if index >= 0 and index < HatsuTint.PALETTE.size():
		return HatsuTint.luminous(HatsuTint.PALETTE[index].color)
	if index == COLOR_OWN and own.a > 0.0:
		return HatsuTint.luminous(own)
	return HatsuTint.default_for_design(design)


## Writes a choice to `design.color` and returns the colour it now shows.
## Auto untouched by the fine-tune stays AUTO (alpha 0), so it keeps
## following the moves; Auto fine-tuned becomes a colour of its own.
static func apply_color(design: HatsuDesign, index: int, hue := 0.0, bright := 0.0, own := HatsuTint.AUTO) -> Color:
	if design == null:
		return NenFx.AURA_WHITE
	hue = clampf(hue, -HUE_RANGE, HUE_RANGE)
	bright = clampf(bright, -1.0, 1.0)
	var tuned := absf(hue) > 0.0005 or absf(bright) > 0.0005
	if index == COLOR_AUTO and not tuned:
		design.color = HatsuTint.AUTO
		return HatsuTint.of_design(design)
	var base := color_base(design, index, own)
	var c := HatsuTint.tune(base, hue, bright) if tuned else base
	design.color = Color(c.r, c.g, c.b, 1.0)
	return design.color


## A choice's name: "Auto", a swatch's name, or "Your own".
static func color_name(index: int) -> String:
	if index >= 0 and index < HatsuTint.PALETTE.size():
		return String(HatsuTint.PALETTE[index].name)
	return "Your own" if index == COLOR_OWN else "Auto"


# --- Navigation ------------------------------------------------------------------

## The index of the rectangle in `rects` (Array of Rect2) that lies next in
## direction `dir` from rectangle `from`, or `from` if there is none: the
## nearest by distance along the direction, with sideways drift weighing
## more, so a grid of options is walked as the eye reads it.
static func nav(rects: Array, from: int, dir: Vector2i) -> int:
	if from < 0 or from >= rects.size():
		return 0 if not rects.is_empty() else -1
	var origin: Vector2 = (rects[from] as Rect2).get_center()
	var d := Vector2(dir)
	var best := from
	var best_score := INF
	for i in rects.size():
		if i == from:
			continue
		var delta: Vector2 = (rects[i] as Rect2).get_center() - origin
		var along := delta.dot(d)
		if along <= 2.0:
			continue
		var across := absf(delta.x * d.y - delta.y * d.x)
		var score := along + across * 2.5
		if score < best_score:
			best_score = score
			best = i
	return best


# --- Internals -------------------------------------------------------------------

static func _params(move: Dictionary) -> Dictionary:
	var params: Variant = move.get("params", {})
	if not params is Dictionary:
		params = {}
	move["params"] = params
	return params


## [kind, id] of the parts of a move that belong to a category.
static func _move_parts(move: Dictionary) -> Array:
	var out := [[HatsuParts.KIND_CARRIER, HatsuParts.carrier_of(move)]]
	var property := HatsuParts.property_of(move)
	if property != &"plain":
		out.append([HatsuParts.KIND_PROPERTY, property])
	for e in HatsuParts.effects_of(move):
		out.append([HatsuParts.KIND_EFFECT, StringName(e.get("id", &""))])
	return out
