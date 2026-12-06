class_name SlipCatalog
extends RefCounted
## CONTRACT (main agent; entries filled by the island-core agent). Every
## slip that can exist on the island, as data. Pure logic, no nodes.
##
## Kinds:
##   TREASURE  collected. Those with "register": true make up the register
##             (the win condition). Limited copies per island.
##   WORKING   one use: spent on yourself or on someone in reach for an
##             effect (travel, tracking, reading a case, taking a slip,
##             guarding your case...). Resolved by IslandState.use_working.
##   BOUND     rare: bends one island rule for a while (later rounds).
##
## Entry fields (all required unless marked optional):
##   "id": StringName, "name": String (original), "kanji": String (one or
##   two characters for the slip's face), "kind": Kind, "rarity": int
##   (0 common .. 3 legendary), "copies": int (most on the island at once),
##   "text": String (what is written on the slip, one line),
##   "found": String (how it is found, for the guide: "a Ko-sealed shrine in
##   the forest", "beasts at dusk", ...), "source": StringName (a source id
##   the world uses: see SOURCES), "register": bool (treasures only),
##   "effect": StringName (workings only, see WORKINGS), "params": Dictionary
##   (optional, the working's numbers).
##
## Everything original: no names, cards or rules from any existing work.

enum Kind { TREASURE, WORKING, BOUND }

## How a slip comes into the world (the world agent places sources by id):
const SOURCES := {
	&"hidden": "Hidden with In: only Gyo shows it",
	&"felt": "Buried or shut away: En finds it",
	&"sealed": "Behind a seal only Ko breaks",
	&"beast": "Carried by a conjured beast: beat it",
	&"task": "Given for a task in town",
	&"trial": "A Nen trial at a shrine (Ren, Ryu, Shu, Hatsu...)",
	&"market": "Bought or traded in town",
	&"drift": "Drifts on the wind somewhere on the island at random",
}

## Working effects IslandState.use_working understands:
const WORKINGS := [
	&"ferry",      # travel at once to a place on the island you have visited
	&"trace",      # learn where a named holder is, for a while
	&"glance",     # read a visitor's pockets (which slips, how many)
	&"lift",       # take one random pocketed slip from a visitor in reach
	&"latch",      # guard your case: lifts against you fail for a while
	&"mirror",     # the next working used on you turns back on its user
	&"census",     # how many copies of a slip exist and how many are held
	&"recall",     # back to the pier at once (also out of a fight)
]


## Copies on the island at once, by rarity (common .. legendary).
const COPIES_BY_RARITY: Array[int] = [6, 4, 2, 1]

static var _all: Array[Dictionary] = []
static var _by_id := {}


## Every entry: 20 register treasures, the 8 workings (one slip each) and a
## few non-register treasures for trade. Built once and cached: sources,
## rivals and the HUD call this every frame or two. Treat it as read-only.
static func all() -> Array[Dictionary]:
	if _all.is_empty():
		_all = _build()
		for e in _all:
			_by_id[e.id] = e
	return _all


static func _treasure(id: StringName, name: String, kanji: String, rarity: int, source: StringName,
		text: String, found: String, in_register := true) -> Dictionary:
	return {"id": id, "name": name, "kanji": kanji, "kind": Kind.TREASURE, "rarity": rarity,
		"copies": COPIES_BY_RARITY[rarity], "text": text, "found": found, "source": source,
		"register": in_register}


static func _working(id: StringName, name: String, kanji: String, rarity: int, source: StringName,
		effect: StringName, params: Dictionary, text: String, found: String) -> Dictionary:
	return {"id": id, "name": name, "kanji": kanji, "kind": Kind.WORKING, "rarity": rarity,
		"copies": COPIES_BY_RARITY[rarity], "text": text, "found": found, "source": source,
		"register": false, "effect": effect, "params": params}


## The data. Register order is the order below (the HUD's register page).
## Spread so every source matters: 2-3 register treasures each, the rarest
## behind the hardest Nen (Ko seals, shrine trials) and one behind the town.
## Working params: "reach" metres (the target must be that close), and
## "duration" seconds (how long the effect lasts).
static func _build() -> Array[Dictionary]:
	return [
		# --- Register: common (6 copies) ---
		_treasure(&"lantern_moth", "Lantern Moth", "灯蛾", 0, &"drift",
			"A moth of folded paper that glows brighter when someone nearby lies.",
			"drifts over the meadows, most often at dusk"),
		_treasure(&"salt_needle", "Salt Needle", "塩針", 0, &"market",
			"Sews any tear shut, cloth or skin, and leaves no seam.",
			"sold at the market stalls in town"),
		_treasure(&"rain_ledger", "Rain Ledger", "雨帳", 0, &"task",
			"Writes down every drop that falls on it and never runs out of pages.",
			"the innkeeper's thanks for an errand in town"),
		_treasure(&"listening_pot", "Listening Pot", "聴壺", 0, &"hidden",
			"Keeps the last word spoken into it until someone lifts the lid.",
			"hidden with In along the shore; only Gyo shows it"),
		_treasure(&"ember_seed", "Ember Seed", "熾種", 0, &"beast",
			"Planted, it grows a small warm fire instead of a shoot.",
			"carried by the ember-backed hounds of the meadows"),
		_treasure(&"knotted_road", "Knotted Road", "結道", 0, &"felt",
			"Untie the knot and yesterday's road unrolls under your feet again.",
			"buried beside the meadow road; En finds it"),
		_treasure(&"napping_quilt", "Quilt of Short Naps", "仮寝", 0, &"task",
			"Ten minutes beneath it rest the body like a full night.",
			"a reward for mending nets at the fishing hut"),
		# --- Register: uncommon (4 copies) ---
		_treasure(&"glass_carp", "Glass Carp", "玻鯉", 1, &"felt",
			"A carp that swims through stone as if it were water.",
			"shut in a jar under the reed marsh; En finds it"),
		_treasure(&"crows_wage", "Crow's Wage", "鴉銭", 1, &"market",
			"A coin that comes home to whoever spent it, three days later.",
			"traded for at the market, when a stall has one"),
		_treasure(&"weather_comb", "Weather Comb", "晴櫛", 1, &"hidden",
			"Comb the air once and the sky above you clears for an hour.",
			"hidden with In on the watchtower stair; Gyo shows it"),
		_treasure(&"stone_tea", "Stone Tea", "石茶", 1, &"trial",
			"One cup and the drinker cannot be moved for a minute.",
			"won in a Ren trial at the forest shrine"),
		_treasure(&"thornback_hare", "Thornback Hare", "棘兎", 1, &"beast",
			"Sheds a thorn for every lie told within earshot.",
			"beasts in the forest at dusk"),
		_treasure(&"twin_ink", "Twin Ink", "双墨", 1, &"drift",
			"What you write with it appears, word for word, in its twin bottle.",
			"drifts anywhere on the island, carried by the wind"),
		# --- Register: rare (2 copies) ---
		_treasure(&"hollow_mask", "Hollow Mask", "虚面", 2, &"sealed",
			"Whoever wears it is forgotten by anyone who looks away.",
			"behind a Ko seal in the old watchtower"),
		_treasure(&"marrow_flute", "Marrow Flute", "髄笛", 2, &"trial",
			"Its low note knits a broken bone, if played before dawn.",
			"won in a Ryu trial at the forest shrine"),
		_treasure(&"star_net", "Star-Catching Net", "星網", 2, &"felt",
			"A net fine enough to pull a falling star out of the sky.",
			"buried deep in the forest; only a wide En reaches it"),
		_treasure(&"moon_ox", "Moon-Horned Ox", "月角", 2, &"beast",
			"Its horn grows back each full moon; ground fine, it breaks a fever.",
			"the great ox that walks the northern forest"),
		# --- Register: legendary (1 copy) ---
		_treasure(&"founders_brush", "The Founder's Brush", "祖筆", 3, &"sealed",
			"The brush that wrote this island. It writes one more line for its keeper.",
			"behind the deepest Ko seal at the forest shrine"),
		_treasure(&"ebb_key", "Key of the Ebb", "潮鍵", 3, &"task",
			"Opens any door the sea has closed.",
			"given to whoever finishes every errand on the town's notice board"),
		_treasure(&"dawn_lantern", "The Unsetting Lantern", "不落", 3, &"trial",
			"Wherever it hangs, it is the hour before dawn.",
			"won in the Hatsu trial at the forest shrine"),
		# --- Workings (one use each) ---
		_working(&"ferry_fold", "Ferryman's Fold", "渡", 0, &"market", &"ferry", {},
			"Unfold it and step out at a place you have already walked.",
			"sold at the market; sometimes drifts by the pier"),
		_working(&"red_thread", "Red Thread", "縁糸", 1, &"drift", &"trace", {"duration": 90.0},
			"Tie it to a name: for a while you know where its holder stands.",
			"drifts anywhere on the island"),
		_working(&"paper_eye", "Paper Eye", "覗", 0, &"hidden", &"glance", {"reach": 20.0},
			"Look through it at someone close and read their pockets.",
			"hidden with In around town; Gyo shows it"),
		_working(&"light_fingers", "Light Fingers", "掏", 1, &"beast", &"lift", {"reach": 6.0},
			"Take one sealed slip, at random, from someone within arm's reach.",
			"carried by the fox-masked beasts of the forest edge"),
		_working(&"iron_clasp", "Iron Clasp", "錠", 1, &"task", &"latch", {"duration": 180.0},
			"Clasp your case: for a while, no hand but yours opens it.",
			"the smith's thanks for an errand in town"),
		_working(&"turning_water", "Turning Water", "返水", 2, &"trial", &"mirror", {"duration": 300.0},
			"The next working aimed at you turns back on the one who used it.",
			"won in a Shu trial at the forest shrine"),
		_working(&"island_tally", "Island Tally", "数", 0, &"felt", &"census", {},
			"Tells how many of a slip exist on the island and how many are held.",
			"buried under the town square; En finds it"),
		_working(&"homeward_tide", "Homeward Tide", "帰潮", 0, &"market", &"recall", {},
			"Back to the pier at once, even out of a fight.",
			"sold at the market, and given to every first-time visitor at the pier"),
		# --- Trade treasures (not in the register) ---
		_treasure(&"river_pearl", "River Pearl", "川珠", 0, &"market",
			"Worth a hot meal and a bed at the inn, no questions asked.",
			"bought and sold at the market", false),
		_treasure(&"cedar_charm", "Cedar Charm", "杉守", 0, &"drift",
			"Smells of rain on cedar; travellers trade it for luck.",
			"drifts through the forest", false),
		_treasure(&"fishwife_chart", "Fishwife's Chart", "漁図", 1, &"task",
			"Marks where the fish run this week, and where they will run next.",
			"given at the fishing hut for a morning's help", false),
		_treasure(&"amber_bee", "Amber Bee", "琥蜂", 1, &"beast",
			"A bee asleep in amber that hums when honey is near.",
			"beasts in the reed marsh", false),
	]


static func entry(id: StringName) -> Dictionary:
	all()
	return _by_id.get(id, {})


## The register: ids of every treasure needed to win, in register order.
static func register() -> Array[StringName]:
	var out: Array[StringName] = []
	for e in all():
		if e.kind == Kind.TREASURE and e.get("register", false):
			out.append(e.id)
	return out


## Ids of every entry of `kind` (optionally only those from `source`).
static func ids_of(kind: Kind, source: StringName = &"") -> Array[StringName]:
	var out: Array[StringName] = []
	for e in all():
		if e.kind == kind and (source == &"" or e.source == source):
			out.append(e.id)
	return out


## The working slip id for an effect (&"" if none), e.g. &"recall".
static func working_for(effect: StringName) -> StringName:
	for e in all():
		if e.kind == Kind.WORKING and e.get("effect", &"") == effect:
			return e.id
	return &""
