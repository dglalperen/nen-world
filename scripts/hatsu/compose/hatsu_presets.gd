class_name HatsuPresets
extends RefCounted
## Example composed Hatsu (HatsuParts), for the builder to offer as
## inspiration and for tests. Every one is original, fits the memory capacity
## of the type it is written for, and shows a different way the parts fit:
## carriers of every category, every property, every trigger.
##
## Each entry: {"id", "name", "type" (NenType.Type it is written for), "idea"
## (one line), "moves": [HatsuParts.make_move(...)], "conditions"}.

const T := NenType.Type
const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")


static func all() -> Array[Dictionary]:
	return [
		# --- Enhancement ----------------------------------------------------------
		{
			"id": &"mending_knuckle", "name": "Mending Knuckle", "type": T.ENHANCER,
			"idea": "Every blow that lands knits your own wounds; struck back, the skin turns to plate.",
			"moves": [
				P.make_move("Knit", &"strike", [&"impact", &"heal"]),
				P.make_move("Plate", &"body", [&"shield"], &"plain", &"on_hit"),
			],
		},
		{
			"id": &"anvil_fall", "name": "Anvil Fall", "type": T.ENHANCER,
			"idea": "All the aura sunk into one fist and made as heavy as wet stone, gathered slowly and brought down.",
			"moves": [
				P.make_move("Anvil", &"one_point", [{"id": &"impact", "level": 2}, &"knockback"], &"heavy", &"charge"),
			],
		},
		# --- Transmutation ----------------------------------------------------------
		{
			"id": &"rubber_snare", "name": "Rubber Snare", "type": T.TRANSMUTER,
			"idea": "An elastic line that reels its catch in and holds it; fists that answer a blow with a jolt.",
			"moves": [
				P.make_move("Snap Back", &"tether", [&"pull", &"bind"], &"elastic"),
				P.make_move("Live Wire", &"current", [&"stun"], &"plain", &"on_hit"),
			],
		},
		{
			"id": &"tar_step", "name": "Tar Step", "type": T.TRANSMUTER,
			"idea": "A pool of sticky aura that drags at every step taken in it, and hands that brand whatever they grip.",
			"moves": [
				P.make_move("Tar Pool", &"field", [&"slow", {"id": &"bind", "level": 0}], &"adhesive", &"proximity"),
				P.make_move("Gecko Brand", &"cling", [&"mark"]),
			],
		},
		# --- Emission ---------------------------------------------------------------
		{
			"id": &"grey_tide", "name": "Grey Tide", "type": T.EMITTER,
			"idea": "A bank of mist that slows and tags everyone caught in it, then a slow orb that hunts down whoever it tagged.",
			"moves": [
				P.make_move("Fog Bank", &"field", [&"slow", &"mark"], &"mist"),
				P.make_move("Lamplighter", &"seeker", [&"impact"], &"plain", &"charge"),
			],
		},
		{
			"id": &"lantern_volley", "name": "Lantern Volley", "type": T.EMITTER,
			"idea": "Three ways to send aura away: a ray that shoves, a ball charged to bursting, a charge left lying on the ground.",
			"moves": [
				P.make_move("Pressing Ray", &"beam", [&"knockback"]),
				P.make_move("Full Lantern", &"shot", [{"id": &"impact", "level": 2}], &"plain", &"charge"),
				P.make_move("Sleeping Spark", &"mine", [&"knockback"], &"plain", &"proximity"),
			],
		},
		# --- Conjuration ------------------------------------------------------------
		{
			"id": &"tally_blade", "name": "Tally Blade", "type": T.CONJURER,
			"idea": "A conjured blade that notches whatever it cuts; the debt is collected later by an orb that knows where every notch is.",
			"moves": [
				P.make_move("Notch", &"weapon", [{"id": &"impact", "level": 0}, &"mark"], &"edged"),
				P.make_move("Collection", &"seeker", [{"id": &"impact", "level": 0}]),
			],
		},
		{
			"id": &"iron_vine", "name": "Iron Vine", "type": T.CONJURER,
			"idea": "A heavy chain that pins its catch and shuts its nodes; a crackling rampart that throws back whoever strikes at you.",
			"moves": [
				P.make_move("Vine", &"tether", [&"bind", &"seal"], &"heavy"),
				P.make_move("Thorn Wall", &"bulwark", [&"knockback"], &"electric", &"on_hit"),
			],
		},
		{
			"id": &"stone_bell", "name": "Stone Bell", "type": T.CONJURER,
			"idea": "A pillar set like a trap: it waits under the ground and rises into whoever steps over it.",
			"moves": [
				P.make_move("Bell Tower", &"pillar", [&"impact", &"stun"], &"plain", &"proximity"),
				P.make_move("Step Stone", &"slab", [&"knockback"]),
			],
		},
		# --- Manipulation -----------------------------------------------------------
		{
			"id": &"hollow_crown", "name": "Hollow Crown", "type": T.MANIPULATOR,
			"idea": "A shot that brands its target; then the branded body is taken over, its nodes shut while it obeys.",
			"moves": [
				P.make_move("Brand", &"shot", [&"mark"]),
				P.make_move("Crown", &"puppet", [&"seal"]),
			],
		},
		{
			"id": &"kite_warden", "name": "Kite Warden", "type": T.MANIPULATOR,
			"idea": "A loose stone given an order to guard you and ram whatever comes close; a thread to hurl it yourself.",
			"moves": [
				P.make_move("Warden", &"sentinel", [&"impact", &"knockback"], &"plain", &"proximity"),
				P.make_move("Kite String", &"puppet_line", [&"impact", &"compel"]),
			],
		},
		{
			"id": &"handshake", "name": "Handshake", "type": T.MANIPULATOR,
			"idea": "Whoever you strike is yours for a moment: the touch is the medium.",
			"moves": [
				P.make_move("Handshake", &"puppet", [&"slow"], &"plain", &"after_strike"),
			],
		},
		# --- Specialization ---------------------------------------------------------
		{
			"id": &"changeling_step", "name": "Changeling Step", "type": T.SPECIALIST,
			"idea": "Leave your mark on something far off; when a blow lands on you, you are already standing where it was.",
			"moves": [
				P.make_move("Pin", &"shot", [&"mark"], &"mist"),
				P.make_move("Changeling", &"body", [&"swap"], &"plain", &"on_hit"),
			],
		},
		{
			"id": &"debt_collector", "name": "Debt Collector", "type": T.SPECIALIST,
			"idea": "A chain that drinks the aura of what it holds and shows what it hid; when it goes wrong, the body winds back.",
			"moves": [
				P.make_move("Collecting Chain", &"tether", [&"drain", &"reveal"]),
				P.make_move("Ledger Rewind", &"rewind", [&"heal"]),
			],
		},
		{
			"id": &"sleepwalker", "name": "Sleepwalker", "type": T.SPECIALIST,
			"idea": "A haze laid down that strips the hidden bare a few breaths after it is set, and a waking state that sees the next guard.",
			"moves": [
				P.make_move("Night Haze", &"field", [&"reveal", &"slow"], &"mist", &"delay"),
				P.make_move("Waking Dream", &"foresight", [&"reveal"]),
			],
		},
	]


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for p in all():
		out.append(p.id)
	return out


## The entry for `id` ({} if unknown).
static func entry(id: StringName) -> Dictionary:
	for p in all():
		if p.id == id:
			return p
	return {}


## Presets written for `nen_type` first, then the rest.
static func for_type(nen_type: int) -> Array[Dictionary]:
	var own: Array[Dictionary] = []
	var rest: Array[Dictionary] = []
	for p in all():
		(own if p.type == nen_type else rest).append(p)
	own.append_array(rest)
	return own


## A fresh, unsealed HatsuDesign of preset `id` (null if unknown).
static func design(id: StringName) -> HatsuDesign:
	var p := entry(id)
	if p.is_empty():
		return null
	var d := HatsuDesign.composed(p.name, p.moves.duplicate(true))
	for c: Dictionary in p.get("conditions", []):
		d.conditions.append(c.duplicate())
	return d
