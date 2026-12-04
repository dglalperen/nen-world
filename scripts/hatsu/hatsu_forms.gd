class_name HatsuForms
extends RefCounted
## The shapes a Hatsu can take, per category. A form is the ability's basic
## mechanic (a whole-body surge, a tracking orb, a column of condensed aura);
## its tunables are how far each part of it is pushed. Pure data, no nodes:
## the builder UI lists these, HatsuDesign prices them in memory capacity and
## each category's technique becomes its design's form in on_design_changed().
##
## The first form of every category is that category's basic technique, so a
## design that keeps it plays like the technique the user already knows.
##
## Tunables are 0..1 (0.5 = the basic technique's own strength). Each one
## costs `cost` capacity at 1.0, proportionally less below: pushing a part of
## an ability further takes more of the mind to hold it. `complexity` is what
## the form's shape costs before any tuning.

const T := NenType.Type

const FORMS := {
	T.ENHANCER: [&"surge", &"one_point"],
	T.TRANSMUTER: [&"cling", &"current"],
	T.EMITTER: [&"shot", &"seeker", &"mine"],
	T.CONJURER: [&"slab", &"bulwark", &"pillar"],
	T.MANIPULATOR: [&"puppet_line", &"sentinel"],
	T.SPECIALIST: [&"foresight", &"rewind"],
}

const INFO := {
	# --- Enhancement ---------------------------------------------------------
	&"surge": {
		"category": T.ENHANCER,
		"name": "Surge",
		"description": "Aura poured through the whole body: stronger, faster, higher jumps, wounds closing. Held as long as the aura lasts.",
		"complexity": 12.0,
		"params": [
			{"id": &"might", "label": "Might", "description": "How much the strength of blows and pushes rises.", "cost": 16.0},
			{"id": &"swiftness", "label": "Swiftness", "description": "How much running speed and jump height rise.", "cost": 12.0},
			{"id": &"mending", "label": "Mending", "description": "How fast wounds close while it is held.", "cost": 10.0},
			{"id": &"economy", "label": "Economy", "description": "How little aura it burns per second.", "cost": 8.0},
		],
	},
	&"one_point": {
		"category": T.ENHANCER,
		"name": "One Point",
		"description": "Everything gathered into the right fist and nowhere else: a blow from it lands many times harder, but the rest of the body goes thin and slow.",
		"complexity": 12.0,
		"params": [
			{"id": &"concentration", "label": "Concentration", "description": "How much harder the right fist strikes.", "cost": 18.0},
			{"id": &"gather", "label": "Gathering", "description": "How quickly the aura pools in the fist.", "cost": 8.0},
		],
	},
	# --- Transmutation -------------------------------------------------------
	&"cling": {
		"category": T.TRANSMUTER,
		"name": "Tacky Aura",
		"description": "The aura on palms and soles turned sticky as a gecko's grip: hang from any wall and crawl over it.",
		"complexity": 12.0,
		"params": [
			{"id": &"grip", "label": "Grip", "description": "How well it holds the body's weight on steep and overhanging faces.", "cost": 12.0},
			{"id": &"crawl", "label": "Crawl speed", "description": "How fast the body moves across a surface.", "cost": 8.0},
		],
	},
	&"current": {
		"category": T.TRANSMUTER,
		"name": "Current",
		"description": "The aura on the fists turned to electricity. Held, the hands crackle; every blow that lands discharges into the target and arcs on to the next.",
		"complexity": 16.0,
		"params": [
			{"id": &"voltage", "label": "Voltage", "description": "How much harm each discharge does.", "cost": 16.0},
			{"id": &"arc", "label": "Arc reach", "description": "How far the current jumps to a second target.", "cost": 10.0},
		],
	},
	# --- Emission ------------------------------------------------------------
	&"shot": {
		"category": T.EMITTER,
		"name": "Aura Shot",
		"description": "A ball of aura gathered between the palms and thrust away along the aim. It thins with every metre it flies.",
		"complexity": 10.0,
		"params": [
			{"id": &"density", "label": "Density", "description": "How hard a ball hits.", "cost": 14.0},
			{"id": &"reach", "label": "Reach", "description": "How far it flies before it comes apart.", "cost": 12.0},
			{"id": &"gather", "label": "Gathering", "description": "How quickly a ball fills.", "cost": 8.0},
		],
	},
	&"seeker": {
		"category": T.EMITTER,
		"name": "Seeker Orb",
		"description": "A slow ball that keeps a thread of will in it: it turns after the nearest target and follows it. Weaker than a shot, but hard to step away from.",
		"complexity": 18.0,
		"params": [
			{"id": &"tracking", "label": "Tracking", "description": "How sharply it turns after its target.", "cost": 14.0},
			{"id": &"persistence", "label": "Persistence", "description": "How long it holds together in flight.", "cost": 10.0},
			{"id": &"density", "label": "Density", "description": "How hard it hits.", "cost": 12.0},
		],
	},
	&"mine": {
		"category": T.EMITTER,
		"name": "Aura Mine",
		"description": "The ball is set down where you aim and left there, armed. Anyone who comes close sets it off; press again to set it off yourself.",
		"complexity": 16.0,
		"params": [
			{"id": &"blast", "label": "Blast radius", "description": "How wide the detonation reaches.", "cost": 14.0},
			{"id": &"yield", "label": "Yield", "description": "How hard the detonation hits.", "cost": 14.0},
		],
	},
	# --- Conjuration ---------------------------------------------------------
	&"slab": {
		"category": T.CONJURER,
		"name": "Condensed Slab",
		"description": "A slab of solid aura made where you aim: a step on the ground, a shelf on a wall, a wall in open air.",
		"complexity": 10.0,
		"params": [
			{"id": &"durability", "label": "Durability", "description": "How long a slab holds before it dissolves.", "cost": 12.0},
			{"id": &"size", "label": "Size", "description": "How large it is made.", "cost": 10.0},
			{"id": &"count", "label": "Count", "description": "How many can stand at once.", "cost": 10.0},
		],
	},
	&"bulwark": {
		"category": T.CONJURER,
		"name": "Bulwark",
		"description": "A curved rampart of condensed panels raised around you, facing the aim. It blocks what is thrown and shoves aside what stands in it.",
		"complexity": 16.0,
		"params": [
			{"id": &"durability", "label": "Durability", "description": "How long the rampart holds.", "cost": 12.0},
			{"id": &"breadth", "label": "Breadth", "description": "How far around you it reaches.", "cost": 10.0},
		],
	},
	&"pillar": {
		"category": T.CONJURER,
		"name": "Rising Pillar",
		"description": "A column of condensed aura that erupts from the ground where you aim, striking and lifting whatever stands there.",
		"complexity": 16.0,
		"params": [
			{"id": &"force", "label": "Force", "description": "How hard it strikes on the way up.", "cost": 14.0},
			{"id": &"height", "label": "Height", "description": "How tall it rises.", "cost": 8.0},
		],
	},
	# --- Manipulation --------------------------------------------------------
	&"puppet_line": {
		"category": T.MANIPULATOR,
		"name": "Puppet Line",
		"description": "Remote control: a thread of aura into a loose object, steered by your hand and hurled where you aim.",
		"complexity": 10.0,
		"params": [
			{"id": &"lift", "label": "Lift", "description": "How heavy a thing can be held.", "cost": 12.0},
			{"id": &"throw", "label": "Throw", "description": "How fast it is hurled.", "cost": 12.0},
			{"id": &"reach", "label": "Reach", "description": "How far away a thing can be taken.", "cost": 8.0},
		],
	},
	&"sentinel": {
		"category": T.MANIPULATOR,
		"name": "Sentinel",
		"description": "Automatic control: a loose object soaked with an order and let go. It hovers at your shoulder and rams whatever comes near, on its own, until the order runs out.",
		"complexity": 20.0,
		"params": [
			{"id": &"lift", "label": "Lift", "description": "How heavy a thing can be given the order.", "cost": 10.0},
			{"id": &"vigilance", "label": "Vigilance", "description": "How far it watches and how often it strikes.", "cost": 12.0},
			{"id": &"duration", "label": "Duration", "description": "How long the order lasts.", "cost": 10.0},
		],
	},
	# --- Specialization ------------------------------------------------------
	&"foresight": {
		"category": T.SPECIALIST,
		"name": "Foresight",
		"description": "A reflex state: the world slows around you, and other Nen users' next guard shows before they take it.",
		"complexity": 18.0,
		"params": [
			{"id": &"depth", "label": "Depth", "description": "How far the world slows.", "cost": 16.0},
			{"id": &"duration", "label": "Duration", "description": "How long the state can be held.", "cost": 14.0},
		],
	},
	&"rewind": {
		"category": T.SPECIALIST,
		"name": "Rewind",
		"description": "Your own body is wound back along the path it took: hold to see where it was, release to be there again, with the wounds since undone.",
		"complexity": 24.0,
		"params": [
			{"id": &"span", "label": "Span", "description": "How many seconds back it can reach.", "cost": 16.0},
			{"id": &"restore", "label": "Restoration", "description": "How much of the harm taken since is undone.", "cost": 14.0},
		],
	},
}


## Form ids of `category`, the basic technique's form first.
static func forms(category: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for form: StringName in FORMS.get(category, []):
		out.append(form)
	return out


## The basic technique's form for `category`.
static func default_form(category: int) -> StringName:
	var list: Array = FORMS.get(category, [])
	return list[0] if not list.is_empty() else &""


static func has_form(form: StringName) -> bool:
	return INFO.has(form)


## NenType.Type a form belongs to (-1 if unknown).
static func category_of(form: StringName) -> int:
	return INFO[form].category if INFO.has(form) else -1


static func form_name(form: StringName) -> String:
	return INFO[form].name if INFO.has(form) else String(form)


static func form_description(form: StringName) -> String:
	return INFO[form].description if INFO.has(form) else ""


## Capacity the form's shape takes before any tuning.
static func complexity(form: StringName) -> float:
	return INFO[form].complexity if INFO.has(form) else 0.0


## Tunables: Array of {"id": StringName, "label", "description", "cost"
## (capacity at 1.0), "default" (0.5)}.
static func params(form: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not INFO.has(form):
		return out
	for p: Dictionary in INFO[form].params:
		var entry := p.duplicate()
		entry["default"] = 0.5
		out.append(entry)
	return out


## Every tunable of `form` at its default.
static func default_params(form: StringName) -> Dictionary:
	var out := {}
	for p in params(form):
		out[p.id] = p.default
	return out


## Capacity `form` takes with these tunables, before the distance of its
## category from the user's type is counted (see HatsuDesign.capacity_used).
static func capacity_cost(form: StringName, values: Dictionary) -> float:
	if not INFO.has(form):
		return 0.0
	var total := complexity(form)
	for p in params(form):
		total += p.cost * value(values, p.id, p.default)
	return total


## A tunable's value from `values` (keys may be String or StringName), clamped
## to 0..1, or `fallback` if it isn't set.
static func value(values: Dictionary, id: StringName, fallback := 0.5) -> float:
	if values.has(id):
		return clampf(float(values[id]), 0.0, 1.0)
	var key := String(id)
	if values.has(key):
		return clampf(float(values[key]), 0.0, 1.0)
	return fallback
