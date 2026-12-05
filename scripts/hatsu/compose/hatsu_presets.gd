class_name HatsuPresets
extends RefCounted
## Example composed Hatsu (HatsuParts), for the builder to offer as
## inspiration and for tests. Every one is original, fits the memory capacity
## of the type it is written for, and shows a different way the parts fit:
## carriers of every category, every property, every trigger.
##
## Niches (round 3, from the duel sim: scripts/hatsu/sim/duel_sim.gd): the
## quick finishers (Tally Blade, Stone Bell, Second Thunder, Lamplighter,
## Hook and Thorn, Oathkeeper) end a fight in ~5 s; Mending Knuckle and Debt
## Collector win long fights on sustain; Iron Vine, Hollow Crown and Kite
## Warden win on control; Anvil Fall is the cheapest single blow (best
## capacity efficiency); Lantern Volley out-ranges Tsumugi; Handshake is the
## cheapest hold; Rubber Snare and Tar Step are grapplers that hold a body
## for their fists. Changeling Step answers blows with an exchange that
## leaves the striker reeling; Sleepwalker reads guards and wins the long
## game on a siphoning haze (both also see through In, which the sim does
## not score). Balance pass after the damage rework: every preset at power
## 0.8 or more (Grey Tide, Lantern Volley, Changeling Step and Sleepwalker
## were 0.3..0.6 with no way to hurt anyone; see each entry).
##
## Each entry: {"id", "name", "type" (NenType.Type it is written for), "idea"
## (one line), "play" (how to play it: its game plan in one or two plain
## sentences, for HatsuGuide and the builder's preset cards; written from the
## carriers' real behaviour, so check it when a carrier changes), "moves":
## [HatsuParts.make_move(...)], "conditions"}.

const T := NenType.Type
const P = preload("res://scripts/hatsu/compose/hatsu_parts.gd")


static func all() -> Array[Dictionary]:
	return [
		# --- Enhancement ----------------------------------------------------------
		{
			"id": &"mending_knuckle", "name": "Mending Knuckle", "type": T.ENHANCER,
			"idea": "Every blow that lands knits your own wounds; struck back, the skin turns to plate.",
			"play": "Tap Knit and fight: your next three blows that land each hurt and mend you. Arm Plate before you trade blows, and the next hit you take hardens your skin.",
			"moves": [
				P.make_move("Knit", &"strike", [&"impact", &"heal"]),
				P.make_move("Plate", &"body", [&"shield"], &"plain", &"on_hit"),
			],
		},
		{
			"id": &"anvil_fall", "name": "Anvil Fall", "type": T.ENHANCER,
			"idea": "All the aura sunk into one fist and made as heavy as wet stone, gathered slowly and brought down.",
			"play": "Hold to gather out of reach (you can walk slowly meanwhile), let go, then close in: the next punch your right fist lands within six seconds carries all of it and throws them back. One blow, so make it land.",
			"moves": [
				P.make_move("Anvil", &"one_point", [{"id": &"impact", "level": 2}, &"knockback"], &"heavy", &"charge"),
			],
		},
		{
			# Round 3: the Echo. Niche: hitting a body that stands its ground
			# twice per press (in the duel sim the brawler eats both halves).
			"id": &"second_thunder", "name": "Second Thunder", "type": T.ENHANCER,
			"idea": "A heavy shot thrown from the shoulder, and a breath later its echo, thinner and harder to see, along the same line.",
			"play": "Tap Thunderclap at someone standing their ground: a heavy ball, then under a second later its fainter echo down the same line, so a body that doesn't move takes both. Step back and hold Afterglow, then let go to mend.",
			"moves": [
				P.make_move("Thunderclap", &"shot", [{"id": &"impact", "level": 2}, &"knockback"], &"heavy", &"echo",
					{&"trigger": {&"lag": 0.25, &"fidelity": 0.5}}),
				P.make_move("Afterglow", &"body", [&"heal"], &"plain", &"charge"),
			],
		},
		# --- Transmutation ----------------------------------------------------------
		{
			"id": &"rubber_snare", "name": "Rubber Snare", "type": T.TRANSMUTER,
			"idea": "An elastic line that reels its catch in and holds it; fists that answer a blow with a jolt.",
			"play": "Throw Snap Back and keep holding: the elastic line reels them in and holds them fast while you hit them. Arm Live Wire before closing in: the next blow you take charges your fists, and your next punch jolts.",
			"moves": [
				P.make_move("Snap Back", &"tether", [&"pull", &"bind"], &"elastic"),
				# Round 3: a light Impact added. With a stun alone the snare held
				# a body and had nothing to hurt it with (0 wins in the sim).
				P.make_move("Live Wire", &"current", [&"stun", {"id": &"impact", "level": 0}], &"plain", &"on_hit"),
			],
		},
		{
			# Round 3: Barbed. Niche: attrition; the hooks keep stinging
			# and every slow it lays lasts longer, so a runner is worn down.
			"id": &"hook_and_thorn", "name": "Hook and Thorn", "type": T.TRANSMUTER,
			"idea": "A lash of burr-hooked aura that drags its catch in and leaves thorns in it, and knuckles grown thorns of their own.",
			"play": "Lash a runner with Thorn Lash and hold: they are dragged in and slowed, thorns left in them. Then tap Burr Knuckles and punch: three barbed blows that sting and jolt.",
			"moves": [
				P.make_move("Thorn Lash", &"tether", [&"pull", &"slow"], &"barbed"),
				P.make_move("Burr Knuckles", &"strike", [&"impact", {"id": &"stun", "level": 0}], &"barbed"),
			],
		},
		{
			"id": &"tar_step", "name": "Tar Step", "type": T.TRANSMUTER,
			"idea": "A pool of sticky aura that drags at every step taken in it, and hands that brand whatever they grip.",
			"play": "Tap Tar Pool to set it round you: a faint ring at your feet that moves with you. When someone comes within a few metres a sticky pool blooms round you, dragging and briefly holding whoever is in it. Then hold Gecko Brand and grab or strike them: every touch brands and stings.",
			"moves": [
				P.make_move("Tar Pool", &"field", [&"slow", {"id": &"bind", "level": 0}], &"adhesive", &"proximity"),
				# Round 3: the grip strikes as it brands (it held, but never hurt).
				P.make_move("Gecko Brand", &"cling", [&"mark", {"id": &"impact", "level": 0}]),
			],
		},
		# --- Emission ---------------------------------------------------------------
		{
			# Round 3: the Relay Burst. Niche: reach without line of sight;
			# brand two bodies, then hit both from behind cover.
			"id": &"lamplighter", "name": "Lamplighter", "type": T.EMITTER,
			"idea": "Quick sparks that leave a wick of aura on whatever they touch; then every wick is lit at once, wherever it stands.",
			"play": "Throw Wick at everyone in sight (a short hold is enough): each spark that lands leaves a wick. Then tap Kindle and a spark runs to every wick within 25 m, up to three, bursting on them even behind cover.",
			"moves": [
				P.make_move("Wick", &"shot", [&"mark", {"id": &"impact", "level": 0}], &"plain", &"press",
					{&"carrier": {&"reach": 0.6}}),
				P.make_move("Kindle", &"relay", [&"impact", &"knockback"]),
			],
		},
		{
			# Balance pass: the fog's Brand went unread (a seeker turns after
			# the nearest body, not a branded one) and the orb, charged, came
			# too seldom: 0 wins. Now the fog stings and drags, and the orb is
			# thrown at once: a slowed body can't step out of a slow orb's way.
			"id": &"grey_tide", "name": "Grey Tide", "type": T.EMITTER,
			"idea": "A bank of stinging mist that drags at everyone caught in it, then a slow orb that a dragging body can't outrun.",
			"play": "Tap Fog Bank to spread a stinging fog round you: everyone inside is dragged. Then throw Tide Lamp, a slow orb that turns after the nearest body ahead, too slow for a free body but not for one stuck in fog.",
			"moves": [
				P.make_move("Fog Bank", &"field", [&"slow", {"id": &"impact", "level": 0}], &"mist"),
				P.make_move("Tide Lamp", &"seeker", [&"impact"]),
			],
		},
		{
			"id": &"lantern_volley", "name": "Lantern Volley", "type": T.EMITTER,
			"idea": "Three ways to send aura away: a ray that scorches and shoves, a ball gathered to bursting, a charge left lying on the ground.",
			"play": "Keep them at range: lob Sleeping Spark where they will come in, hold Pressing Ray on them to scorch and shove them back, and hold Full Lantern to a full ball for the heavy hit.",
			"moves": [
				# Balance pass: the ray and the mine carry a bite too. With only
				# shoves in them two of three moves did no harm (0 wins).
				P.make_move("Pressing Ray", &"beam", [&"impact", &"knockback"]),
				# Pressed, not Charged: a pressed shot already gathers in the
				# palms while held; the Charged trigger paid for that twice.
				P.make_move("Full Lantern", &"shot", [{"id": &"impact", "level": 2}]),
				P.make_move("Sleeping Spark", &"mine", [&"impact", &"knockback"], &"plain", &"proximity"),
			],
		},
		# --- Conjuration ------------------------------------------------------------
		{
			"id": &"tally_blade", "name": "Tally Blade", "type": T.CONJURER,
			"idea": "A conjured blade that notches whatever it cuts; the debt is collected later by an orb that knows where every notch is.",
			"play": "Tap Notch for a blade in your hand and cut with your strike: every cut notches (marks) them. Throw Collection, a slow orb that curls onto the nearest body ahead, to keep chipping while you close in.",
			"moves": [
				P.make_move("Notch", &"weapon", [{"id": &"impact", "level": 0}, &"mark"], &"edged"),
				P.make_move("Collection", &"seeker", [{"id": &"impact", "level": 0}]),
			],
		},
		{
			"id": &"iron_vine", "name": "Iron Vine", "type": T.CONJURER,
			"idea": "A heavy chain that pins its catch and shuts its nodes; a crackling rampart that throws back whoever strikes at you.",
			"play": "Throw Vine and hold: whoever it catches is held fast with their nodes shut, soft to your blows for a few seconds. Arm Thorn Wall when they rush you: the next hit you take raises a crackling rampart that throws them back.",
			"moves": [
				P.make_move("Vine", &"tether", [&"bind", &"seal"], &"heavy"),
				P.make_move("Thorn Wall", &"bulwark", [&"knockback"], &"electric", &"on_hit"),
			],
		},
		{
			"id": &"stone_bell", "name": "Stone Bell", "type": T.CONJURER,
			"idea": "A pillar set like a trap: it waits under the ground and rises into whoever steps over it.",
			"play": "Aim at the ground where they will come and tap Bell Tower to set it: a faint ring lies there, and the first to step over it gets a pillar bursting up under them that strikes and jolts. Stay within about 9 m of it. Hold Step Stone and let go to set a slab where you aim: a wall to hide behind or a step, and it strikes and shoves whoever it forms against.",
			"moves": [
				P.make_move("Bell Tower", &"pillar", [&"impact", &"stun"], &"plain", &"proximity"),
				# Balance pass: the slab strikes as it shoves (Light Impact). Once
				# the bell really waited (paying its AP when it rises, with its
				# windup and its chance to miss, not a free sure hit) the slab's
				# bare shove was 8 AP of nothing and the preset fell to 0.68.
				P.make_move("Step Stone", &"slab", [&"knockback", {"id": &"impact", "level": 0}]),
			],
		},
		# --- Manipulation -----------------------------------------------------------
		{
			"id": &"hollow_crown", "name": "Hollow Crown", "type": T.MANIPULATOR,
			"idea": "A shot that brands its target; then the branded body is taken over, its nodes shut while it obeys.",
			"play": "Hit them with Brand first (hold a moment, let go): the mark lasts most of a minute. Then look at them and hold Crown within about 11 m: you steer their body with your movement keys, nodes shut, for up to six seconds.",
			"moves": [
				P.make_move("Brand", &"shot", [&"mark"]),
				P.make_move("Crown", &"puppet", [&"seal"]),
			],
		},
		{
			"id": &"kite_warden", "name": "Kite Warden", "type": T.MANIPULATOR,
			"idea": "A loose stone given an order to guard you and ram whatever comes close; a thread to hurl it yourself.",
			"play": "Aim at a loose crate, stave or stone within 10 m and tap Warden: it hovers at your shoulder and rams anyone who comes within about 8 m, for around 16 s. Then aim at another loose object, hold Kite String until it lifts and let go to hurl it: whoever it hits is struck and made to walk toward you.",
			"moves": [
				P.make_move("Warden", &"sentinel", [&"impact", &"knockback"], &"plain", &"proximity"),
				P.make_move("Kite String", &"puppet_line", [&"impact", &"compel"]),
			],
		},
		{
			"id": &"handshake", "name": "Handshake", "type": T.MANIPULATOR,
			"idea": "Whoever you strike is yours for a moment: the touch is the medium.",
			"play": "Tap to arm it, then land a punch: the body you hit is yours at once, walking slowly where you steer it with your movement keys for up to six seconds. Your fist is the way in.",
			"moves": [
				P.make_move("Handshake", &"puppet", [&"slow"], &"plain", &"after_strike"),
			],
		},
		{
			# Round 3: the Covenant. Niche: punishing a brawler; a body that
			# keeps hitting you pays for the first blow of each exchange.
			"id": &"oathkeeper", "name": "Oathkeeper", "type": T.MANIPULATOR,
			"idea": "A summons thrown like a writ: whoever it reaches is bound not to strike you, and the knot snaps shut on whoever does.",
			"play": "Throw Summons at someone (hold a moment, let go): for about ten seconds they are bound not to strike you, and a blow that breaks it comes back on them and holds them still. Arm Clause too: the next hit you take lights your fists for three blows that hurt and slow.",
			"moves": [
				P.make_move("Summons", &"shot", [&"pact", &"mark"]),
				P.make_move("Clause", &"strike", [&"impact", &"slow"], &"plain", &"on_hit"),
			],
		},
		# --- Specialization ---------------------------------------------------------
		{
			"id": &"changeling_step", "name": "Changeling Step", "type": T.SPECIALIST,
			"idea": "Leave your mark on something far off; when a blow lands on you, you are already standing where it was, and the striker reels at empty air.",
			"play": "Throw Pin to mark someone, or something, far off. Then arm Changeling: the next blow that lands on you trades your place with the mark, and the one who struck you is left reeling at empty air.",
			# Balance pass: the pin stings as it marks and the exchange leaves
			# the striker reeling a full second (Exchange daze, now up to 1 s).
			# It had no way to hurt anyone and the sim did not enact the swap
			# at all (0 wins); now it answers every blow with a free exchange.
			"moves": [
				P.make_move("Pin", &"shot", [&"mark", {"id": &"impact", "level": 0}], &"mist"),
				P.make_move("Changeling", &"body", [&"swap"], &"plain", &"on_hit", {&"swap": {&"daze": 1.0}}),
			],
		},
		{
			"id": &"debt_collector", "name": "Debt Collector", "type": T.SPECIALIST,
			"idea": "A chain that drinks the aura of what it holds and shows what it hid; when it goes wrong, the body winds back.",
			"play": "Throw Collecting Chain and hold: while it holds, it drinks their aura into you and lays bare what they hide with In. If the fight turns, hold Ledger Rewind to see your path and let go to snap back along it, the harm since undone and mended.",
			"moves": [
				P.make_move("Collecting Chain", &"tether", [&"drain", &"reveal"]),
				P.make_move("Ledger Rewind", &"rewind", [&"heal"]),
			],
		},
		{
			"id": &"sleepwalker", "name": "Sleepwalker", "type": T.SPECIALIST,
			"idea": "A haze laid down that strips the hidden bare a few breaths after it is set and drinks the aura of whoever dozes in it, and a waking state that sees the next guard.",
			"play": "Tap Night Haze to light its fuse: about 1.5 s later a haze opens round you that drags at everyone inside, drinks their aura and strips In bare. Hold Waking Dream to slow the world and see the next guard coming.",
			# Balance pass: the haze siphons (Specialization's own effect). It
			# only revealed and slowed, which wins nothing (0 wins); the drain
			# feeds the user and leaves the sleeper's aura thin.
			"moves": [
				P.make_move("Night Haze", &"field", [&"reveal", &"slow", &"drain"], &"mist", &"delay"),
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


# --- Random designs (wandering Nen users, the duel simulator) -----------------------

## Original words a random design is named from.
const _ABILITY_FIRST := ["Pale", "Quiet", "Hollow", "Ninefold", "Lantern", "Ashen", "Sleeping", "Paper", "Crooked",
	"Iron", "Low", "Salt", "Moth", "Winter", "Thread", "Borrowed", "Second", "Riverbed", "Unlit", "Grey"]
const _ABILITY_SECOND := ["Ledger", "Orchard", "Bellows", "Weir", "Kiln", "Spindle", "Lattice", "Harbour", "Cairn",
	"Tally", "Gauntlet", "Chorus", "Wicket", "Furrow", "Lantern", "Hinge", "Rookery", "Sluice", "Almanac", "Mooring"]
const _MOVE_WORDS := {
	&"body": ["Mend", "Bark Skin", "Settle", "Second Wind"], &"strike": ["Knuckle", "Heel", "Counting Fist", "Stamp"],
	&"one_point": ["Nail", "Anvil", "Keystone"], &"cling": ["Gecko", "Lichen", "Burr"], &"current": ["Spark Line", "Eel", "Arc"],
	&"shot": ["Pebble", "Lamp", "Flick", "Hailstone"], &"seeker": ["Moth", "Hound", "Lodestar"], &"mine": ["Sleeper", "Seed", "Tripwire"],
	&"beam": ["Glare", "Sightline", "Long Light"], &"field": ["Tide Pool", "Mire", "Haze", "Commons"],
	&"slab": ["Step", "Shelf", "Door"], &"bulwark": ["Rampart", "Hedge", "Palisade"], &"pillar": ["Bell", "Geyser", "Cairn"],
	&"tether": ["Line", "Leash", "Hawser", "Vine"], &"weapon": ["Sickle", "Staff", "Maul", "Awl"],
	&"puppet_line": ["Kite", "Marionette", "Pulley"], &"sentinel": ["Warden", "Watchstone", "Hound"],
	&"puppet": ["Glove", "Hand-in-hand", "Rein"], &"foresight": ["Waking", "Augury", "First Sight"],
	&"rewind": ["Ledger", "Unwind", "Backstep"], &"relay": ["Signal Fire", "Ferry", "Post Road"],
}


## A random, valid design for a user of `nen_type` that fits `budget` of
## memory capacity: 1..3 moves, parts weighted toward the user's nature
## (far-off carriers and effects come up rarely), now and then a condition.
## Deterministic for a given `rng` state. For the wandering Nen users and
## the duel simulator; the result is unsealed and validates for `nen_type`.
## Never null: if nothing random fits, a plain home-type move.
static func random_design(nen_type: int, rng: RandomNumberGenerator, budget := HatsuDesign.CAPACITY) -> HatsuDesign:
	for attempt in 60:
		var count := _pick_weighted(rng, [3.0, 4.5, 2.5]) + 1
		var moves: Array = []
		var names := {}
		for i in count:
			var move := _random_move(nen_type, rng, i == 0, moves)
			if move.is_empty():
				continue
			var name := _move_name(P.carrier_of(move), rng)
			while names.has(name.to_lower()):
				name = _move_name(P.carrier_of(move), rng) + " " + ["II", "Again", "Too", "Echo"][rng.randi() % 4]
			names[name.to_lower()] = true
			move["name"] = name
			moves.append(move)
		if moves.is_empty():
			continue
		_give_relay_a_mark(moves, rng)
		var design := HatsuDesign.composed(_ability_name(rng), moves)
		# Over budget: drop the last moves, then the last effects, until it fits.
		while design.capacity_used(nen_type) > budget and design.moves.size() > 1:
			design.moves.pop_back()
		if design.capacity_used(nen_type) > budget:
			var first: Dictionary = design.moves[0]
			while P.effects_of(first).size() > 1 and design.capacity_used(nen_type) > budget:
				(first.effects as Array).pop_back()
		if _idle_mark(design.moves) or not _can_finish(design.moves):
			continue # (After trimming: the relay that read the mark may be gone.)
		if rng.randf() < 0.35:
			_add_random_conditions(design, nen_type, rng)
		if design.validate(nen_type).is_empty() and design.capacity_used(nen_type) <= budget:
			return design
	return _fallback_design(nen_type)


## A Relay Burst goes nowhere without a mark: if no other move marks, the
## first other move learns to (else a light branding shot is put first).
## (A relay marking only itself never fires: it needs a mark to set off.)
## Only a move that reliably reaches someone (touch or ranged) counts as the
## marker: the sim showed relays fed by sentinels, mines and fields almost
## never firing (carrier:relay lift -1.18 with any marker; see duel_sim).
## The relay is put last, so trimming to budget drops it before its marker.
static func _give_relay_a_mark(moves: Array, rng: RandomNumberGenerator) -> void:
	var relay := -1
	for i in moves.size():
		if P.carrier_of(moves[i]) == &"relay":
			relay = i
	if relay < 0:
		return
	var relay_move: Dictionary = moves[relay]
	moves.remove_at(relay)
	moves.append(relay_move)
	relay = moves.size() - 1
	for i in relay:
		if _reliable_marker(moves[i]) and P.has_effect(moves[i], &"mark"):
			return
	for i in relay:
		var move: Dictionary = moves[i]
		if not _reliable_marker(move):
			continue
		if P.has_effect(move, &"mark"):
			return
		if P.effects_of(move).size() >= P.MAX_EFFECTS:
			(move.effects as Array).pop_back()
		(move.effects as Array).append({"id": &"mark", "level": 0})
		if P.move_problems(move).is_empty():
			return
		(move.effects as Array).pop_back()
	# No move fit to carry it: a light branding shot goes in, in place of an unreliable one.
	var brand := P.make_move(_move_name(&"shot", rng) + " Brand", &"shot", [{"id": &"mark", "level": 0}])
	moves.insert(0, brand)
	while moves.size() > P.MAX_MOVES:
		moves.remove_at(1)


## True if a move brands the body and nothing in the design reads the brand
## (a Relay Burst, a Possession that takes the marked, an Exchange from one's
## own body): a dead part no one would write into a fighting Hatsu. Such
## drafts are thrown away like invalid ones. They made up a quarter of the
## random Manipulation and Emission designs (Brand is next door to both) and
## dragged those types' averages down in the duel sim (effect:mark -0.53).
static func _idle_mark(moves: Array) -> bool:
	var marks := false
	for move: Dictionary in moves:
		marks = marks or P.has_effect(move, &"mark")
		if marks_read_by(move):
			return false
	return marks


## Effects that can decide a fight by themselves: they hurt (Impact, a
## Repulsion's bruise, a broken Covenant's toll), mend, or leave a body bare
## to every blow (Node Seal) or drained of the aura to guard with (Siphon).
## Every type has one at home or next door.
const FINISHERS: Array[StringName] = [&"impact", &"heal", &"knockback", &"seal", &"drain", &"pact"]


## True if some move carries a FINISHER. A wandering fighter's Hatsu is
## written to win fights: a draft of only holds, drags and marks is thrown
## away like an invalid one. In the duel sim such drafts lost every duel
## (power ~0.35, bare fists 0.33) and were a third of the random designs of
## the types whose own effects are holds (Conjuration's Binding,
## Transmutation's Drag and Jolt, Manipulation's Command and Reeling), while
## Enhancers, whose own effects are Impact and Mending, almost never wrote
## one: most of the gap between the types' averages.
static func _can_finish(moves: Array) -> bool:
	for move: Dictionary in moves:
		for e in P.effects_of(move):
			if StringName(e.get("id", &"")) in FINISHERS:
				return true
	return false


## True if `move` makes use of a body its user has marked.
static func marks_read_by(move: Dictionary) -> bool:
	var carrier := P.carrier_of(move)
	if carrier == &"relay" or (carrier == &"puppet" and P.trigger_of(move) == &"press"):
		return true
	return P.reach(carrier) == P.Reach.SELF and P.has_effect(move, &"swap")


static func _reliable_marker(move: Dictionary) -> bool:
	var carrier := P.carrier_of(move)
	var reach := P.reach(carrier)
	return carrier != &"relay" and (reach == P.Reach.TOUCH or reach == P.Reach.RANGED)


static func _random_move(nen_type: int, rng: RandomNumberGenerator, first: bool, others: Array) -> Dictionary:
	# Carrier: weighted by affinity cubed (the first move keeps closer to home).
	var carriers: Array[StringName] = []
	var weights: Array = []
	for id in P.ids(P.KIND_CARRIER):
		var a := NenType.affinity(nen_type, P.category_of(P.KIND_CARRIER, id))
		if a <= 0.0:
			continue
		carriers.append(id)
		weights.append(pow(a, 5.0 if first else 3.0))
	if carriers.is_empty():
		return {}
	var carrier: StringName = carriers[_pick_weighted(rng, weights)]
	# Trigger: on press most often.
	var triggers := P.triggers_for(carrier)
	var trigger_weights: Array = []
	for t in triggers:
		trigger_weights.append(4.0 if t == &"press" else 1.0)
	var trigger: StringName = triggers[_pick_weighted(rng, trigger_weights)]
	# Property: plain half the time.
	var property: StringName = &"plain"
	if rng.randf() < (0.1 if P.reach(carrier) == P.Reach.SELF else 0.45):
		var props: Array[StringName] = []
		for id in P.PROPERTIES:
			if id != &"plain":
				props.append(id)
		property = props[rng.randi() % props.size()]
	# Effects: 1..3 that make sense on the carrier, weighted by affinity squared.
	var possible: Array[StringName] = []
	var effect_weights: Array = []
	var reach := P.reach(carrier)
	for id in P.effects_for(carrier):
		var a := NenType.affinity(nen_type, P.category_of(P.KIND_EFFECT, id))
		if a <= 0.0:
			continue
		# Mending and hardening only where they reach the user: the body and
		# one's own blows (no one writes a shot, or a zone round the enemy,
		# that heals the enemy).
		if (id == &"heal" or id == &"shield") and not reach in [P.Reach.SELF, P.Reach.TOUCH]:
			continue
		possible.append(id)
		effect_weights.append(a * a)
	if possible.is_empty():
		return {}
	var wanted := _pick_weighted(rng, [4.5, 4.0, 1.5]) + 1
	var effects: Array = []
	var taken := {}
	for n in wanted:
		if possible.is_empty():
			break
		var k := _pick_weighted(rng, effect_weights)
		var id: StringName = possible[k]
		possible.remove_at(k)
		effect_weights.remove_at(k)
		if (id == &"pull" and (taken.has(&"knockback") or taken.has(&"swap"))) \
				or (id == &"knockback" and taken.has(&"pull")) or (id == &"swap" and taken.has(&"pull")):
			continue
		taken[id] = true
		effects.append({"id": id, "level": _pick_weighted(rng, [3.0, 5.0, 2.0])})
	if effects.is_empty():
		return {}
	# Tunables: the carrier's own, nudged off their defaults.
	var params := {}
	var carrier_params := {}
	for p in P.params_of(P.KIND_CARRIER, carrier):
		if rng.randf() < 0.5:
			carrier_params[p.id] = clampf(float(p.default) + rng.randf_range(-0.3, 0.3), 0.0, 1.0)
	if not carrier_params.is_empty():
		params[P.KIND_CARRIER] = carrier_params
	var move := P.make_move("", carrier, effects, property, trigger, params)
	if not P.move_problems(move).is_empty():
		# Mist on the body, a property on a state of mind...: plain instead.
		move.property = &"plain"
	if carrier == &"puppet" and trigger == &"press":
		var marks := false
		for other: Dictionary in others:
			marks = marks or P.has_effect(other, &"mark")
		if not marks:
			move.trigger = &"after_strike"
	return move if P.move_problems(move).is_empty() else {}


static func _add_random_conditions(design: HatsuDesign, nen_type: int, rng: RandomNumberGenerator) -> void:
	var ids: Array = HatsuConditions.CATALOG.keys()
	var count := 1 + (1 if rng.randf() < 0.3 else 0)
	for n in count:
		var id: StringName = ids[rng.randi() % ids.size()]
		if design.condition_level(id) >= 0:
			continue
		var levels := HatsuConditions.levels(id).size()
		design.conditions.append({"id": id, "level": rng.randi() % maxi(levels, 1)})
		if not design.validate(nen_type).is_empty():
			design.conditions.pop_back()


## The plainest home move: a shot, a blow, a chain...
static func _fallback_design(nen_type: int) -> HatsuDesign:
	var carrier: StringName = P.carriers_of(nen_type)[0] if not P.carriers_of(nen_type).is_empty() else &"strike"
	var effect: StringName = &"impact" if P.reach(carrier) != P.Reach.SELF else &"shield"
	if nen_type == T.SPECIALIST:
		carrier = &"foresight"
		effect = &"reveal"
	return HatsuDesign.composed("Plain Hand", [P.make_move("First Form", carrier, [effect])])


static func _ability_name(rng: RandomNumberGenerator) -> String:
	return "%s %s" % [_ABILITY_FIRST[rng.randi() % _ABILITY_FIRST.size()], _ABILITY_SECOND[rng.randi() % _ABILITY_SECOND.size()]]


static func _move_name(carrier: StringName, rng: RandomNumberGenerator) -> String:
	var words: Array = _MOVE_WORDS.get(carrier, ["Form"])
	return words[rng.randi() % words.size()]


## Index picked with probability proportional to `weights`.
static func _pick_weighted(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w: float in weights:
		total += maxf(w, 0.0)
	if total <= 0.0:
		return 0
	var roll := rng.randf() * total
	for i in weights.size():
		roll -= maxf(float(weights[i]), 0.0)
		if roll <= 0.0:
			return i
	return weights.size() - 1


## A fresh, unsealed HatsuDesign of preset `id` (null if unknown).
static func design(id: StringName) -> HatsuDesign:
	var p := entry(id)
	if p.is_empty():
		return null
	var d := HatsuDesign.composed(p.name, p.moves.duplicate(true))
	for c: Dictionary in p.get("conditions", []):
		d.conditions.append(c.duplicate())
	return d
