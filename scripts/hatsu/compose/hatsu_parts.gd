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
##
## Pricing (memory capacity, see HatsuDesign.CAPACITY = 100):
##   each part costs its base `cost` plus, for every tunable, its `cost` ×
##   PARAM_COST_SCALE × value (0..1), all × HatsuDesign.DISTANCE_COST of the
##   part's category from the user's type. An effect's level (Light, Firm,
##   Deep) scales its cost and strength. Triggers belong to no category.
## A home-type move of a carrier and two effects takes ~22..32, so three
## moves fit a mind only when they stay close to its nature.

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
	&"relay": T.EMITTER,        # round 3: a burst sent to every mark the user has left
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
const PROPERTIES := [&"plain", &"elastic", &"adhesive", &"edged", &"electric", &"heavy", &"mist", &"barbed"]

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
	&"pact": T.MANIPULATOR,     # round 3: a covenant: striking the user breaks it, and it strikes back
}

const TRIGGERS := [&"press", &"charge", &"after_strike", &"on_hit", &"proximity", &"delay", &"echo"]

## Part kinds, and the move param keys of the parts that aren't effects.
const KIND_CARRIER := &"carrier"
const KIND_PROPERTY := &"property"
const KIND_EFFECT := &"effect"
const KIND_TRIGGER := &"trigger"

## Share of a declared tunable's `cost` one full point (1.0) takes. Carrier
## and effect owners price their tunables like classic form tunables (8..18);
## a move holds several parts, so each counts for less.
const PARAM_COST_SCALE := 0.3
const SHARE_COST_SCALE := 0.65
## Capacity every move after the first takes on top of its parts: keeping
## several techniques ready at once taxes the mind.
const EXTRA_MOVE_COST := 4.0

## Effect levels (the "level" of a move's effect entry): how deep it bites.
const LEVEL_NAMES: Array[String] = ["Light", "Firm", "Deep"]
const LEVEL_STRENGTH: Array[float] = [0.7, 1.0, 1.35]
const LEVEL_COST: Array[float] = [0.65, 1.0, 1.5]
const DEFAULT_LEVEL := 1

## How a carrier reaches the world (decides which effects make sense on it).
enum Reach {
	SELF,      # the user's own body: effects land on the user
	TOUCH,     # the user's own blows or hands: lands on whatever is struck or held
	RANGED,    # flies or reaches out to something at a distance
	AREA,      # takes in whoever is inside
	TRAP,      # left in the world, goes off on its own
	CONSTRUCT, # a made thing that stands or acts by itself
	CONTROL,   # a body or object taken over
}

## Seconds a DELAY trigger waits at param 0 and 1.
const DELAY_RANGE := Vector2(0.4, 4.0)

## Round-3 balance (scripts/hatsu/sim/duel_sim.gd, every preset and 240
## random designs against a brawler, a skirmisher and Tsumugi). Each part's
## "lift" (how much better the designs that use it fare than their type's
## mean) showed the outliers; costs moved toward the middle:
## - must-picks made dearer: Possession 17 -> 20 (a free hold on any body
##   it touched), Conjured Arm 10 -> 12 (the best damage per AP of any
##   carrier), Foresight 14 -> 16 (evading a share of every blow), Aura
##   Mine 12 -> 13; Node Seal 11 -> 13 (below).
## - dead weight made cheaper: Tacky Grip 10 -> 8, Seeker Orb 13 -> 11,
##   Bulwark and Rising Pillar 12 -> 10, Sentinel 15 -> 12, Current 13 -> 12,
##   One Point 11 -> 10; Command 10 -> 7, Exchange 10 -> 8, Brand and Drag
##   5 -> 4, Mist 6 -> 4. They were sound but priced as if they won fights,
##   and in the sim they mostly set up the moves that do.
## Impact stays the strongest single pick: it is the one effect that ends a
## fight by itself. Its rivals were brought up instead (Barbed, the Relay).
##
## Balance pass after the damage rework (DamageModel's flattened offence):
## Mending on one's own blows now mends the user (HatsuEffects; it healed
## the body struck), Repulsion bruises, Command walks its catch to the
## caster, the Charged trigger gains 1.3, Node Seal 13 -> 14 and 1..4 s,
## Exchange dazes up to 1 s; carriers: composed shots and seekers cost half
## a classic ball, the Ray 5.5 AP/s, the Relay's send 3.5, Laden Blows 3.2
## AP a blow. The sim's own blind spots were fixed with it (sentinels never
## rammed, fighters could stall at 1.3 m, a held Conjured Arm cost no
## upkeep, an Exchange from the body did nothing), and random drafts that
## cannot finish a fight or brand for nothing are no longer drawn.
const CARRIER_INFO := {
	&"body": {
		"name": "Whole Body",
		"description": "Aura poured through your own flesh. What it carries happens to you: wounds knit, the skin hardens, the eyes sharpen.",
		"cost": 8.0, "reach": Reach.SELF,
		"noun": "aura poured through your own body", "target": "you",
		"triggers": [&"press", &"charge", &"after_strike", &"on_hit", &"proximity", &"delay"],
	},
	&"strike": {
		"name": "Laden Blows",
		"description": "Aura packed into your next few blows. Each one that lands delivers what the move carries.",
		"cost": 7.0, "reach": Reach.TOUCH,
		"noun": "aura packed into your next blows", "target": "whoever they land on",
		"triggers": [&"press", &"charge", &"on_hit"],
	},
	&"one_point": {
		"name": "One Point",
		"description": "Everything gathered into the right fist and nowhere else. The blow from it lands many times harder; the rest of the body goes thin.",
		"cost": 10.0, "reach": Reach.TOUCH,
		"noun": "all of your aura gathered into one fist", "target": "whatever that fist lands on",
		"triggers": [&"press", &"charge"],
	},
	&"cling": {
		"name": "Tacky Grip",
		"description": "Palms and soles turned tacky as a gecko's. Climb any face, hang from ceilings, and whatever you take hold of feels it.",
		"cost": 8.0, "reach": Reach.TOUCH,
		"noun": "tacky aura on palms and soles", "target": "whatever you take hold of",
		"triggers": [&"press"],
	},
	&"current": {
		"name": "Current",
		"description": "The aura on the fists turned to a live current. Every blow that lands discharges into its target and arcs on.",
		"cost": 12.0, "reach": Reach.TOUCH,
		"noun": "aura run through the fists as a current", "target": "whatever the blows discharge into",
		"triggers": [&"press", &"charge", &"on_hit"],
	},
	&"shot": {
		"name": "Aura Shot",
		"description": "A ball gathered between the palms and thrust away along the aim. It thins with every metre it flies.",
		"cost": 8.0, "reach": Reach.RANGED,
		"noun": "ball of aura thrust from the palms", "target": "whatever it strikes",
		"triggers": [&"press", &"charge", &"after_strike", &"on_hit", &"delay", &"echo"],
	},
	&"seeker": {
		"name": "Seeker Orb",
		"description": "A slow orb with a thread of will left in it. It turns after the nearest target ahead and curls onto one the aim missed.",
		"cost": 11.0, "reach": Reach.RANGED,
		"noun": "slow orb that turns after its target", "target": "whatever it reaches",
		"triggers": [&"press", &"charge", &"after_strike", &"on_hit", &"delay", &"echo"],
	},
	&"mine": {
		"name": "Aura Mine",
		"description": "A charge of aura set down where you aim and left armed. Whoever comes close sets it off.",
		"cost": 13.0, "reach": Reach.TRAP,
		"noun": "charge of aura left lying armed", "target": "whoever sets it off",
		"triggers": [&"press", &"charge", &"proximity", &"delay"],
	},
	&"beam": {
		"name": "Ray",
		"description": "A steady ray poured from the hands for as long as you hold it. It costs while it flows and bites the longer it rests on something.",
		"cost": 12.0, "reach": Reach.RANGED,
		"noun": "ray of aura poured from the hands", "target": "whatever it plays over",
		"triggers": [&"press", &"charge", &"after_strike"],
	},
	&"field": {
		"name": "Expanse",
		"description": "Aura spread into a zone, around you or flung down ahead. Whoever stands inside it is steeped in what it carries.",
		"cost": 13.0, "reach": Reach.AREA,
		"noun": "zone of aura spread out from you", "target": "whoever stands inside",
		"triggers": [&"press", &"charge", &"on_hit", &"proximity", &"delay", &"echo"],
	},
	&"relay": {
		"name": "Relay Burst",
		"description": "A spark of aura sent down the thread every mark of yours still holds. It bursts at the mark, wherever it stands, and takes in whoever is close to it.",
		"cost": 11.0, "reach": Reach.RANGED,
		"noun": "spark of aura sent down the thread to every mark you have left", "target": "whoever stands at a mark",
		"triggers": [&"press", &"charge", &"after_strike", &"on_hit", &"delay", &"echo"],
	},
	&"slab": {
		"name": "Condensed Slab",
		"description": "A slab of solid aura made where you aim: a step, a shelf, a wall in open air.",
		"cost": 8.0, "reach": Reach.CONSTRUCT,
		"noun": "slab of solid aura set where you aim", "target": "whatever touches it",
		"triggers": [&"press", &"charge", &"on_hit", &"proximity"],
	},
	&"bulwark": {
		"name": "Bulwark",
		"description": "A curved rampart of condensed panels raised around you, facing the aim. It stops what is thrown and shoves aside what stands in it.",
		"cost": 10.0, "reach": Reach.CONSTRUCT,
		"noun": "rampart of aura raised around you", "target": "whatever strikes against it",
		"triggers": [&"press", &"charge", &"on_hit", &"proximity"],
	},
	&"pillar": {
		"name": "Rising Pillar",
		"description": "A column of condensed aura that bursts up from the ground where you aim, striking and lifting what stands there.",
		"cost": 10.0, "reach": Reach.TRAP,
		"noun": "column of aura that bursts up from the ground", "target": "whatever it lifts",
		"triggers": [&"press", &"charge", &"after_strike", &"proximity", &"delay", &"echo"],
	},
	&"tether": {
		"name": "Tether",
		"description": "A conjured cord or chain flung from the hand. It latches onto what it reaches and holds the line between you.",
		"cost": 11.0, "reach": Reach.RANGED,
		"noun": "chain flung from the hand", "target": "whatever it latches onto",
		"triggers": [&"press", &"charge", &"after_strike", &"on_hit", &"proximity"],
	},
	&"weapon": {
		"name": "Conjured Arm",
		"description": "A weapon of solid aura made in the hand, with weight and an edge of its own. It stays until you let it go.",
		"cost": 12.0, "reach": Reach.TOUCH,
		"noun": "weapon conjured into the hand", "target": "whatever it cuts",
		"triggers": [&"press", &"charge"],
	},
	&"puppet_line": {
		"name": "Puppet Line",
		"description": "A thread of aura run into a loose object, steered by your hand and hurled where you aim.",
		"cost": 8.0, "reach": Reach.CONTROL,
		"noun": "thread of aura run into a loose object", "target": "whatever the object hits",
		"triggers": [&"press"],
	},
	&"sentinel": {
		"name": "Sentinel",
		"description": "A loose object soaked with an order and let go. It keeps at your shoulder and rams whatever comes near, on its own.",
		"cost": 12.0, "reach": Reach.CONSTRUCT,
		"noun": "object soaked with an order to guard you", "target": "whatever it rams",
		"triggers": [&"press", &"on_hit", &"proximity"],
	},
	&"puppet": {
		"name": "Possession",
		"description": "Your will forced into another body through a medium: one you have marked, or one you have just touched. For a while it moves as you say.",
		"cost": 20.0, "reach": Reach.CONTROL,
		"noun": "your will forced into a body you have touched or marked", "target": "the body taken over",
		"triggers": [&"press", &"after_strike", &"on_hit"],
	},
	&"foresight": {
		"name": "Foresight",
		"description": "A reflex state: the world slows around you and another user's next guard shows before they take it.",
		"cost": 16.0, "reach": Reach.SELF,
		"noun": "a reflex state in which the world slows", "target": "you",
		"triggers": [&"press", &"on_hit", &"proximity"],
	},
	&"rewind": {
		"name": "Rewind",
		"description": "Your own body wound back along the path it took, the harm taken since undone.",
		"cost": 18.0, "reach": Reach.SELF,
		"noun": "your body wound back along its path", "target": "you",
		"triggers": [&"press", &"on_hit", &"delay"],
	},
}

const PROPERTY_INFO := {
	&"plain": {
		"name": "Plain", "cost": 0.0, "adjective": "", "postfix": "",
		"description": "Aura as it comes: white smoke made firm.",
	},
	&"elastic": {
		"name": "Elastic", "cost": 5.0, "adjective": "elastic", "postfix": "stretched elastic",
		"description": "Stretches like gum and snaps back. Flies quick and rebounds; what it catches is jerked about.",
	},
	&"adhesive": {
		"name": "Adhesive", "cost": 5.0, "adjective": "sticky", "postfix": "turned sticky as resin",
		"description": "Tacky as resin. It stays where it lands and clings to whatever it touches.",
	},
	&"edged": {
		"name": "Edged", "cost": 6.0, "adjective": "edged", "postfix": "honed to an edge",
		"description": "Honed to a thin edge. It cuts rather than strikes, and cuts deep.",
	},
	&"electric": {
		"name": "Electric", "cost": 7.0, "adjective": "crackling", "postfix": "charged with a live current",
		"description": "Charged to a live current. It crackles, and what it touches may lock up for an instant.",
	},
	&"heavy": {
		"name": "Heavy", "cost": 6.0, "adjective": "heavy", "postfix": "made heavy as wet stone",
		"description": "Dense as wet stone. Slow to move, crushing when it arrives.",
	},
	&"mist": {
		"name": "Mist", "cost": 4.0, "adjective": "misty", "postfix": "thinned to a haze",
		"description": "Thinned to a haze. Hard to see coming even without In.",
	},
	&"barbed": {
		"name": "Barbed", "cost": 6.0, "adjective": "barbed", "postfix": "grown hooks that stay in the wound",
		"description": "The aura grows small hooks that break off in what it touches: a lasting sting, and every hold it lays bites deeper and lets go later.",
	},
}

const EFFECT_INFO := {
	&"impact": {
		"name": "Impact", "cost": 5.0,
		"description": "Force delivered: it hurts, as a blow does.",
		"other": "is struck hard", "self": "",
	},
	&"heal": {
		"name": "Mending", "cost": 8.0,
		"description": "Aura poured into living tissue: wounds close. On your own blows and hands it mends you; anywhere else, whoever it reaches.",
		"other": "has its wounds closed", "self": "your wounds close",
	},
	&"shield": {
		"name": "Hardening", "cost": 7.0,
		"description": "A shell of condensed aura laid over the body for a while: blows land softer.",
		"other": "is wrapped in a hard shell of aura", "self": "a hard shell of aura forms over your skin",
	},
	&"knockback": {
		"name": "Repulsion", "cost": 4.0,
		"description": "A shove of released aura: thrown away from the contact.",
		"other": "is thrown back", "self": "",
	},
	&"pull": {
		"name": "Reeling", "cost": 6.0,
		"description": "The aura contracts back to you and brings what it holds along.",
		"other": "is dragged toward you", "self": "",
	},
	&"compel": {
		"name": "Command", "cost": 7.0,
		"description": "An order slipped in with the aura: for a moment the body moves as you steer it, not as it wants.",
		"other": "moves as you steer it", "self": "",
	},
	&"mark": {
		"name": "Brand", "cost": 4.0,
		"description": "A trace of your aura left behind. You can find it anywhere, and your other moves home in on it.",
		"other": "is marked for your other moves", "self": "",
	},
	&"bind": {
		"name": "Binding", "cost": 9.0,
		"description": "Conjured restraints close around the body: held fast where it stands.",
		"other": "is held fast", "self": "",
	},
	&"seal": {
		"name": "Node Seal", "cost": 14.0,
		"description": "The aura nodes forced shut for a while: no Ten, no Ren, no Hatsu. A body in Zetsu is soft.",
		"other": "has its nodes forced shut", "self": "",
	},
	&"slow": {
		"name": "Drag", "cost": 4.0,
		"description": "The aura on the limbs turned thick as tar: every step comes short.",
		"other": "is slowed", "self": "",
	},
	&"stun": {
		"name": "Jolt", "cost": 8.0,
		"description": "A shock through the nerves: for a moment the body cannot act.",
		"other": "is stunned", "self": "",
	},
	&"drain": {
		"name": "Siphon", "cost": 10.0,
		"description": "Aura drawn out through the contact and into you.",
		"other": "has its aura drawn into you", "self": "",
	},
	&"swap": {
		"name": "Exchange", "cost": 8.0,
		"description": "You and what it reached trade places in an instant. From your own body, you trade places with whatever you have marked.",
		"other": "trades places with you", "self": "you trade places with whatever you have marked",
	},
	&"reveal": {
		"name": "Unveiling", "cost": 5.0,
		"description": "Hidden aura laid bare: what In conceals shows as if under Gyo.",
		"other": "is laid bare to the eye", "self": "your eyes see through In",
	},
	&"pact": {
		"name": "Covenant", "cost": 8.0,
		"description": "A term pressed into the body with your aura: for a while it must not strike you. A blow that breaks the covenant comes back on the one who struck, and the knot of it holds them still.",
		"other": "is bound by a covenant not to strike you", "self": "",
	},
}

const TRIGGER_INFO := {
	&"press": {
		"name": "On Press", "cost": 0.0, "gain": 1.0,
		"description": "It answers the moment you call on it.",
		"lead": "",
	},
	# Gain 1.3 (was 1): the gather is paid in AP (ComposedHatsu CHARGE_COST,
	# ~10 AP for a full gather) and in a second or more with the hands full,
	# and at gain 1 a full charge came out no stronger than a press. In the
	# duel sim the trigger was a straight loss (lift -0.48..-0.67); a full
	# gather now bites deeper and holds longer. (It still costs more AP than
	# it gives on a cheap carrier: CHARGE_COST itself is the next lever.)
	&"charge": {
		"name": "Charged", "cost": 2.0, "gain": 1.3,
		"description": "Hold to gather it in the hands first; let go to release. The longer the gather, the stronger it comes.",
		"lead": "Gathered in the hands and let loose, ",
	},
	&"after_strike": {
		"name": "Follow-through", "cost": 1.0, "gain": 1.1,
		"description": "Called up, it waits in the fist and goes off the moment one of your blows lands.",
		"lead": "The moment one of your blows lands, ",
	},
	&"on_hit": {
		"name": "Riposte", "cost": 2.0, "gain": 1.15,
		"description": "Called up, it lies in wait under the skin and answers the instant you are struck.",
		"lead": "The instant you are struck, ",
	},
	&"proximity": {
		"name": "Lying in Wait", "cost": 3.0, "gain": 1.0,
		"description": "Set, it waits, and goes off when someone comes close.",
		"lead": "Once someone comes close, ",
	},
	&"delay": {
		"name": "Fuse", "cost": 1.0, "gain": 1.05,
		"description": "Set, it goes off by itself after a fixed time.",
		"lead": "Moments after it is set, ",
	},
	# Round 3. Priced at 3 with gain 1: the echo is a second use for one
	# press, at ECHO_FIDELITY of the first (its lump AP too). In the duel sim
	# an echoed shot or pillar came out about a third stronger per press,
	# not twice: the echo lands where the first was aimed, so a body that
	# stepped aside from the first is rarely there for the second.
	&"echo": {
		"name": "Echo", "cost": 3.0, "gain": 1.0,
		"description": "It answers at once, then once more a moment later: a fainter, half-seen copy of the same move, cast from where the first was.",
		"lead": "",
	},
}

## Tunables of triggers (the carrier and effect owners declare their own).
const TRIGGER_PARAMS := {
	&"charge": [
		{"id": &"gather", "label": "Gathering", "description": "How quickly it fills in the hands.", "cost": 6.0, "default": 0.5},
	],
	&"delay": [
		{"id": &"delay", "label": "Fuse", "description": "How long after it is set it goes off (short to long).", "cost": 0.0, "default": 0.3},
	],
	&"echo": [
		{"id": &"lag", "label": "Lag", "description": "How long after the first the echo follows (0.4 to 2 s).", "cost": 0.0, "default": 0.35},
		{"id": &"fidelity", "label": "Fidelity", "description": "How much of the first the echo keeps (35% to 70%).", "cost": 8.0, "default": 0.4},
	],
}

## Seconds an ECHO trigger's copy follows the first, and the share of it it keeps.
const ECHO_LAG := Vector2(0.4, 2.0)
const ECHO_FIDELITY := Vector2(0.35, 0.7)

## Which carriers can take which effects. Anything not listed is allowed.
## SELF carriers take only these effects:
const SELF_EFFECTS := [&"heal", &"shield", &"reveal", &"swap"]
## Carriers that can't mend or harden anyone (traps and things that act alone).
const NO_MENDING := [&"mine", &"pillar", &"slab", &"sentinel", &"puppet_line", &"puppet", &"relay"]
## Carriers whose blows are the user's own: a STRIKE trigger on them is redundant.
const BLOW_CARRIERS := [&"strike", &"one_point", &"current"]

const EFFECTS_SCRIPT := "res://scripts/hatsu/compose/hatsu_effects.gd"

## Cached part_params() of carrier scripts (missing script -> []) and
## HatsuEffects.effect_params() per effect.
static var _carrier_params := {}
static var _effect_params := {}


# --- Catalog -----------------------------------------------------------------

## {id, name, description, category, cost, params: Array[Dictionary]} for a
## part of `kind` (&"carrier", &"property", &"effect", &"trigger").
## Unknown parts give {}.
static func part(kind: StringName, id: StringName) -> Dictionary:
	var info := _info(kind, id)
	if info.is_empty():
		return {}
	var out := {
		"id": id,
		"kind": kind,
		"name": info.name,
		"description": info.description,
		"category": category_of(kind, id),
		"cost": info.cost,
		"params": params_of(kind, id),
	}
	match kind:
		KIND_CARRIER:
			out["reach"] = info.reach
			out["triggers"] = (info.triggers as Array).duplicate()
		KIND_TRIGGER:
			out["gain"] = info.gain
	return out


## Every id of `kind`, in catalog order.
static func ids(kind: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	match kind:
		KIND_CARRIER: out.assign(CARRIERS.keys())
		KIND_PROPERTY: out.assign(PROPERTIES)
		KIND_EFFECT: out.assign(EFFECTS.keys())
		KIND_TRIGGER: out.assign(TRIGGERS)
	return out


static func has_part(kind: StringName, id: StringName) -> bool:
	return not _info(kind, id).is_empty()


## The part's Nen category (-1 for triggers and unknown parts).
static func category_of(kind: StringName, id: StringName) -> int:
	match kind:
		KIND_CARRIER: return CARRIERS.get(id, -1)
		KIND_EFFECT: return EFFECTS.get(id, -1)
		KIND_PROPERTY: return T.TRANSMUTER if PROPERTY_INFO.has(id) else -1
	return -1


static func part_name(kind: StringName, id: StringName) -> String:
	var info := _info(kind, id)
	return info.name if not info.is_empty() else String(id)


## Carriers of `category`, in catalog order.
static func carriers_of(category: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in CARRIERS:
		if CARRIERS[id] == category:
			out.append(id)
	return out


static func reach(carrier: StringName) -> int:
	return CARRIER_INFO[carrier].reach if CARRIER_INFO.has(carrier) else Reach.RANGED


## Triggers `carrier` can be used with (press first).
static func triggers_for(carrier: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	if CARRIER_INFO.has(carrier):
		out.assign(CARRIER_INFO[carrier].triggers)
	return out


## Effects that make sense on `carrier` (see move_problems).
static func effects_for(carrier: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in EFFECTS:
		if _effect_problem(carrier, id).is_empty():
			out.append(id)
	return out


## Added for the builder (round 2, additive): why `effect` makes no sense on
## `carrier` ("" if it does), the reason effects_for leaves it out.
static func effect_problem(carrier: StringName, effect: StringName) -> String:
	return _effect_problem(carrier, effect)


## Added for the builder (round 2, additive): why `carrier` can't be set off
## by `trigger` ("" if it can).
static func trigger_problem(carrier: StringName, trigger: StringName) -> String:
	if not CARRIER_INFO.has(carrier) or trigger in CARRIER_INFO[carrier].triggers:
		return ""
	return _trigger_problem(carrier, trigger)


## Tunables of a part: Array of {id, label, description, cost, default}.
## Carriers declare theirs in their script (part_params), effects in
## HatsuEffects.effect_params, triggers here; properties have none.
static func params_of(kind: StringName, id: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match kind:
		KIND_CARRIER:
			out = _carrier_part_params(id)
		KIND_EFFECT:
			if EFFECTS.has(id):
				out = _effect_part_params(id)
		KIND_TRIGGER:
			if TRIGGER_PARAMS.has(id):
				out = _normalised(TRIGGER_PARAMS[id])
	return out


## Path of a carrier's script.
static func carrier_script_path(carrier: StringName) -> String:
	return "res://scripts/hatsu/compose/carriers/%s.gd" % carrier


## Forgets cached carrier tunables (after carrier scripts change, in tests).
static func clear_cache() -> void:
	_carrier_params.clear()
	_effect_params.clear()


# --- Strength and price --------------------------------------------------------

## Strength of one part of a move for a user of `nen_type`: affinity for
## the part's category × the design's condition multiplier.
static func potency_of(design: HatsuDesign, kind: StringName, id: StringName, nen_type: int) -> float:
	var gain := design.condition_multiplier() if design else 1.0
	if kind == KIND_TRIGGER:
		return gain * float(TRIGGER_INFO[id].gain if TRIGGER_INFO.has(id) else 1.0)
	if kind == KIND_PROPERTY and (id == &"plain" or id == &""):
		return gain
	var category := category_of(kind, id)
	if category < 0:
		return 0.0
	return NenType.affinity(nen_type, category) * gain


## What ComposedHatsu hands HatsuEffects.apply for `move`: effect id -> its
## strength (potency_of × the trigger's gain), plus &"carrier", &"property"
## and &"trigger" keys for the move's other parts. The effect's level is not
## in it: HatsuEffects applies level_strength(level) itself.
##
## `mastery` (0..1, see "Mastery" below; -1 = leave it out) scales the
## effects and the carrier by how well the user knows this move, and is
## handed on under &"mastery" (HatsuEffects stretches durations by it).
static func move_potencies(design: HatsuDesign, move: Dictionary, nen_type: int, mastery := -1.0) -> Dictionary:
	var trigger_gain := potency_of(null, KIND_TRIGGER, trigger_of(move), nen_type)
	var effect_gain := mastery_factor(mastery, &"potency") if mastery >= 0.0 else 1.0
	var steady := mastery_factor(mastery, &"steady") if mastery >= 0.0 else 1.0
	var out := {
		&"carrier": potency_of(design, KIND_CARRIER, carrier_of(move), nen_type) * trigger_gain * steady,
		&"property": potency_of(design, KIND_PROPERTY, property_of(move), nen_type),
		&"trigger": trigger_gain,
	}
	for e in effects_of(move):
		var id := StringName(e.get("id", &""))
		out[id] = potency_of(design, KIND_EFFECT, id, nen_type) * trigger_gain * effect_gain
	if mastery >= 0.0:
		out[&"mastery"] = clampf(mastery, 0.0, 1.0)
	return out


# --- Mastery ---------------------------------------------------------------------
# Round 3. A move grows with use and understanding (NenProgress keeps how
# well the user knows each move of their own Hatsu: 0 clumsy .. 1 mastered).
# MASTERY_BASE is the move as written: the numbers every part was tuned at,
# what free training (sandbox) and other users' abilities always use. Below
# it a move is clumsy (weaker, dearer, slower to form, its holds shorter);
# above it, refined. At the "skilled" and "mastered" milestones it is
# refined visibly: the carrier's REFINEMENTS tunable reaches past what was
# written (refined_move), the gather in the hands draws tight and clean.

const MASTERY_BASE := 0.5
## Milestones and their words (as the journal grades techniques).
const MASTERY_MILESTONES: Array[float] = [0.25, 0.5, 0.75, 0.95]
const MASTERY_GRADES: Array[String] = ["steady", "adept", "skilled", "mastered"]
## How far past the written value the refined tunable reaches (skilled, mastered).
const MASTERY_ROOM: Array[float] = [0.2, 0.35]
## Each aspect at mastery 0 and 1 (1 at MASTERY_BASE, linear in between):
##   potency  effect strength        steady  carrier potency (holds, flight)
##   duration lasting effects        cost    AP every use and upkeep takes
##   form     charge / forming speed
## Tuned against the simulator: a clumsy move does ~70 % of its written
## damage per AP (0.8 strength at 1.25 cost), a mastered one ~150 %; that
## is felt but never decides a fight on its own (a type match is worth more).
const MASTERY_ASPECTS := {
	&"potency": Vector2(0.82, 1.15),
	&"steady": Vector2(0.8, 1.12),
	&"duration": Vector2(0.8, 1.2),
	# Balance pass: 0.78 -> 0.72. With the sim playing today's rules a
	# mastered move did 1.39x its written damage per AP (median 1.36), short
	# of the ~1.5x mastery is meant to feel like; clumsy stays at 0.70x.
	&"cost": Vector2(1.25, 0.72),
	&"form": Vector2(0.75, 1.3),
	# Casting in a fight (below): how quickly a carrier's own windup runs
	# (HatsuCarrier.tempo; a beam's wind, a field's slam, the body's gather).
	&"tempo": Vector2(0.8, 1.35),
}
## Carrier -> [tunable, what it does better]: the refinement shown at the
## skilled and mastered milestones ("your Rubber Snare reels faster now").
const REFINEMENTS := {
	&"body": [&"focus", "pours deeper"], &"strike": [&"blows", "carries another blow"],
	&"one_point": [&"gather", "gathers faster"], &"cling": [&"grip", "holds steeper faces"],
	&"current": [&"arc", "arcs farther"], &"shot": [&"velocity", "flies faster"],
	&"seeker": [&"tracking", "turns sharper"], &"mine": [&"blast", "bursts wider"],
	&"beam": [&"reach", "reaches farther"], &"field": [&"radius", "spreads wider"],
	&"slab": [&"size", "stands larger"], &"bulwark": [&"breadth", "rises wider"],
	&"pillar": [&"height", "rises higher"], &"tether": [&"reel", "reels faster"],
	&"weapon": [&"duration", "holds its shape longer"], &"puppet_line": [&"throw", "hurls harder"],
	&"sentinel": [&"vigilance", "watches farther"], &"puppet": [&"reach", "takes hold from farther"],
	&"foresight": [&"depth", "slows the world further"], &"rewind": [&"span", "reaches further back"],
	&"relay": [&"radius", "bursts wider at the mark"],
}


## `aspect` of MASTERY_ASPECTS at `mastery` (1 at MASTERY_BASE).
static func mastery_factor(mastery: float, aspect: StringName) -> float:
	var ends: Vector2 = MASTERY_ASPECTS.get(aspect, Vector2.ONE)
	var m := clampf(mastery, 0.0, 1.0)
	if m <= MASTERY_BASE:
		return lerpf(ends.x, 1.0, m / MASTERY_BASE)
	return lerpf(1.0, ends.y, (m - MASTERY_BASE) / (1.0 - MASTERY_BASE))


## Index of the highest milestone reached (-1 below the first).
static func mastery_milestone(mastery: float) -> int:
	var reached := -1
	for i in MASTERY_MILESTONES.size():
		if mastery >= MASTERY_MILESTONES[i] - 1e-6:
			reached = i
	return reached


## "novice", "steady", "adept", "skilled", "mastered".
static func mastery_grade(mastery: float) -> String:
	var i := mastery_milestone(mastery)
	return MASTERY_GRADES[i] if i >= 0 else "novice"


## The next milestone above `mastery` (-1 once mastered).
static func next_milestone(mastery: float) -> float:
	for m in MASTERY_MILESTONES:
		if mastery < m - 1e-6:
			return m
	return -1.0


## [part key, tunable id, phrase] of the move's refinement.
static func refinement(move: Dictionary) -> Array:
	var r: Array = REFINEMENTS.get(carrier_of(move), [])
	if r.is_empty():
		return []
	return [KIND_CARRIER, r[0], r[1]]


## What reaching milestone `index` does for `move`, in a few words: "reels
## faster now", "is mastered: reels faster still".
static func milestone_line(move: Dictionary, index: int) -> String:
	var r := refinement(move)
	var phrase: String = r[2] if not r.is_empty() else "answers more cleanly"
	match index:
		0: return "forms without slipping now"
		1: return "answers as it was written"
		2: return phrase + " now"
		3: return phrase + " still: mastered"
	return ""


## A copy of `move` as a user at `mastery` performs it: past "skilled" its
## refinement tunable reaches MASTERY_ROOM beyond what was written (and may
## read past 1: "mastery_room"). The written move is untouched (and priced
## as written). Below "skilled" the move itself.
static func refined_move(move: Dictionary, mastery: float) -> Dictionary:
	var step := mastery_milestone(mastery) - 2
	var r := refinement(move)
	if step < 0 or r.is_empty():
		return move
	var room: float = MASTERY_ROOM[mini(step, MASTERY_ROOM.size() - 1)]
	var copy := move.duplicate(true)
	var params: Dictionary = copy.get("params", {})
	var key: StringName = r[0]
	var values: Dictionary = params.get(key, {}).duplicate()
	values[StringName(r[1])] = param_value(move, key, r[1]) + room
	params[key] = values
	copy["params"] = params
	copy["mastery_room"] = room
	return copy


## A tunable of a move's part (0..1; the part's default if unset). Move
## params are stored as move.params[<part key>][<param id>], where the part
## key is &"carrier", &"property" or the effect id.
##
## A move refined by mastery (refined_move) may carry "mastery_room": its
## refined tunable may then read past 1 by that much (the range extended).
static func param_value(move: Dictionary, part_key: StringName, id: StringName) -> float:
	var stored := _stored_params(move, part_key)
	var top := 1.0 + clampf(float(move.get("mastery_room", 0.0)), 0.0, 0.5)
	if stored.has(id):
		return clampf(float(stored[id]), 0.0, top)
	if stored.has(String(id)):
		return clampf(float(stored[String(id)]), 0.0, top)
	for p in params_of(_kind_of_key(move, part_key), _id_of_key(move, part_key)):
		if p.id == id:
			return clampf(float(p.default), 0.0, 1.0)
	return 0.5


## Seconds a DELAY trigger waits for this move.
static func delay_seconds(move: Dictionary) -> float:
	return lerpf(DELAY_RANGE.x, DELAY_RANGE.y, param_value(move, KIND_TRIGGER, &"delay"))


## Seconds an ECHO trigger's copy follows the first (round 3).
static func echo_lag(move: Dictionary) -> float:
	return lerpf(ECHO_LAG.x, ECHO_LAG.y, param_value(move, KIND_TRIGGER, &"lag"))


## Share of the first an ECHO trigger's copy keeps: its potency and its AP.
static func echo_fidelity(move: Dictionary) -> float:
	return lerpf(ECHO_FIDELITY.x, ECHO_FIDELITY.y, param_value(move, KIND_TRIGGER, &"fidelity"))


# --- Casting in a fight ------------------------------------------------------------
# How a Hatsu is used mid-fight (ComposedHatsu, NenController): how soon it
# forms, how plainly it shows, and what the fundamentals add. A strong Nen
# user is not only stronger: their Hatsu forms sooner, costs less, can be
# hidden, and draws on their Ryu and Shu. Every factor is 1 for the move as
# written with no lean (MASTERY_BASE, bias 0), so free training's numbers,
# other users' abilities and the duel sim stay as they were.

## Seconds a cast's tell (the flick of the hands, a puff of aura on them)
## lasts at mastery 0 and 1: a novice's is broad and slow to read as
## anything else, a master's a blink. It never delays the cast itself.
const CAST_TELL := Vector2(0.32, 0.1)
## Seconds after a cast goes off before the body's own blows answer again
## (the follow-through), at mastery 0 and 1. A cast that reaches someone
## ends it at once: hit-confirm from a Hatsu into a strike.
const CAST_RECOVERY := Vector2(0.24, 0.08)
## A Hatsu input that can't start yet (mid-strike, stunned, the carrier
## still cooling) waits this long, as StrikeSequencer.BUFFER_TIME: early
## presses come out, mashing isn't rewarded. Held, it waits up to CAST_HOLD_WAIT.
const CAST_BUFFER := 0.15
const CAST_HOLD_WAIT := 0.6
## Share a Charged move snaps out at when it is only tapped (no gather),
## rising from 0 at mastery SNAP_FROM to SNAP_CHARGE at full mastery. A
## novice's tap fizzles; a master's comes out at once, lighter.
const SNAP_FROM := 0.25
const SNAP_CHARGE := 0.4
## Walking speed while gathering a charge, at mastery 0 and 1.
const CHARGE_WALK := Vector2(0.5, 0.85)
## Ryu split (AuraFlow.bias_applied, -1 defence .. +1 offence) times Ryu
## skill: offence effects gain up to this share at a full offence lean,
## defence effects (shields, mending, holds) at a full defence lean, and
## the other side loses as much: the aura moved there left it elsewhere.
const RYU_HATSU_GAIN := 0.2
const RYU_OFFENCE: Array[StringName] = [&"impact", &"knockback", &"drain", &"stun", &"pull"]
const RYU_DEFENCE: Array[StringName] = [&"shield", &"heal", &"bind", &"seal", &"slow"]
## Shu (the aura extended into a made thing) strengthens conjured carriers
## and the props threads move, up to this share at full Shu skill (nothing
## until Shu is learned).
const SHU_CONJURE_GAIN := 0.2
const SHU_CARRIERS: Array[StringName] = [&"slab", &"bulwark", &"pillar", &"tether", &"weapon", &"puppet_line"]
## In: AP a cast made under In costs on top of its own, with a novice's and
## a master's In. Hiding a technique as it forms is harder than hiding a body.
const IN_CAST_COST := Vector2(5.0, 1.5)
## A trap left lying is thin aura: this concealment even without In (Gyo
## or En finds it; under In it is hidden as deep as the In goes).
const TRAP_CONCEALMENT := 0.35
## Aim without a lock: casts bend toward a body within this cone (degrees)
## of the crosshair by this share, at mastery 0 and 1.
const AIM_ASSIST_CONE := Vector2(5.0, 9.0)
const AIM_ASSIST_PULL := Vector2(0.4, 0.85)


## Seconds the cast tell lasts for a user at `mastery`.
static func cast_tell(mastery: float) -> float:
	return lerpf(CAST_TELL.x, CAST_TELL.y, clampf(mastery, 0.0, 1.0))


## Seconds of follow-through after a cast at `mastery` (see CAST_RECOVERY).
static func cast_recovery(mastery: float) -> float:
	return lerpf(CAST_RECOVERY.x, CAST_RECOVERY.y, clampf(mastery, 0.0, 1.0))


## How fast a carrier's own windup runs at `mastery` (1 = as written).
static func carrier_tempo(mastery: float) -> float:
	return mastery_factor(mastery, &"tempo")


## The charge a tapped Charged move snaps out at (0 = it fizzles).
static func snap_charge(mastery: float) -> float:
	var m := clampf(mastery, 0.0, 1.0)
	if m <= SNAP_FROM:
		return 0.0
	return SNAP_CHARGE * (m - SNAP_FROM) / (1.0 - SNAP_FROM)


## Walking speed factor while gathering at `mastery`.
static func charge_walk(mastery: float) -> float:
	return lerpf(CHARGE_WALK.x, CHARGE_WALK.y, clampf(mastery, 0.0, 1.0))


## What the Ryu split does to effect `id`: `bias` -1..1 (AuraFlow.bias_applied),
## `ryu_skill` 0..1. 1 for effects that are neither offence nor defence.
static func ryu_gain(id: StringName, bias: float, ryu_skill: float) -> float:
	var lean := clampf(bias, -1.0, 1.0) * clampf(ryu_skill, 0.0, 1.0) * RYU_HATSU_GAIN
	if id in RYU_OFFENCE:
		return 1.0 + lean
	if id in RYU_DEFENCE:
		return 1.0 - lean
	return 1.0


## What Shu adds to a move whose carrier is `carrier` (1 if Shu doesn't
## reach it or isn't known: pass `shu_skill` 0 then).
static func shu_gain(carrier: StringName, shu_skill: float) -> float:
	if not carrier in SHU_CARRIERS:
		return 1.0
	return 1.0 + SHU_CONJURE_GAIN * clampf(shu_skill, 0.0, 1.0)


## Extra AP a cast made under In costs, by In skill.
static func in_cast_cost(in_skill: float) -> float:
	return lerpf(IN_CAST_COST.x, IN_CAST_COST.y, clampf(in_skill, 0.0, 1.0))


## A move whose carrier lies in wait in the world (a mine, anything set to
## go off when someone comes close): thin to the eye, felt by En.
static func is_trap(move: Dictionary) -> bool:
	return reach(carrier_of(move)) == Reach.TRAP or trigger_of(move) == &"proximity"


## Lying in Wait on a shape that does not wait by itself (the Emission and
## Conjuration shapes below; body-side carriers wait in BtCarrier, a mine
## lies armed by nature). A tap SETS the move: a small, faint mark of aura
## left lying at the aim (or round the user, for a shape anchored on the
## body), thin to the eye like any trap. When someone other than the user
## comes within `radius` m of it, the move goes off there by itself
## (ComposedHatsu, HatsuSetTrap). `reach`: the farthest from the user it can
## be set, and how far the user may wander from it before it comes undone
## (it is their aura out there, and the shape still forms from their hands).
## `aim`: where the shape is cast as it goes off: &"feet" at the ground
## under whoever set it off (a pillar under them, a field thrown on them),
## &"body" at them (a cord, a rampart facing them), &"point" at the spot it
## was set (a slab rising there).
const SET_TRAPS := {
	&"pillar": {"radius": 1.8, "reach": 9.0, "aim": &"feet"},
	&"slab": {"radius": 1.8, "reach": 6.0, "aim": &"point"},
	&"field": {"radius": 2.4, "reach": 11.0, "aim": &"feet"},
	&"tether": {"radius": 2.4, "reach": 9.0, "aim": &"body"},
	&"bulwark": {"radius": 3.5, "reach": 0.0, "aim": &"body"},
}
## Someone this close to the user sets off a set trap that lies round them
## (as BtCarrier.WAIT_RADIUS for the body-side carriers).
const SET_WAIT_RADIUS := 3.5
## Seconds a set trap lies before the aura in it thins away.
const SET_TRAP_LIFE := 30.0


## Whether a tap of `move` sets it lying in wait (see SET_TRAPS).
static func is_set_trap(move: Dictionary) -> bool:
	return trigger_of(move) == &"proximity" and SET_TRAPS.has(carrier_of(move))


## Whether a set trap of `move` lies round the user and moves with them
## (a field anchored on the body, a rampart round it) rather than at the aim.
static func set_trap_on_user(move: Dictionary) -> bool:
	match carrier_of(move):
		&"bulwark": return true
		&"field": return param_value(move, KIND_CARRIER, &"anchor") < 0.5
	return false


## Metres from a set trap of `move` (from the user, if it lies round them)
## that set it off.
static func set_trap_radius(move: Dictionary) -> float:
	if set_trap_on_user(move):
		return SET_WAIT_RADIUS
	return float(SET_TRAPS.get(carrier_of(move), {}).get("radius", 2.0))


## Farthest (m) from the user a set trap of `move` is laid, and holds.
static func set_trap_reach(move: Dictionary) -> float:
	return float(SET_TRAPS.get(carrier_of(move), {}).get("reach", 0.0))


## Aim assist cone (degrees) and pull (0..1) at `mastery`.
static func aim_assist(mastery: float) -> Vector2:
	var m := clampf(mastery, 0.0, 1.0)
	return Vector2(lerpf(AIM_ASSIST_CONE.x, AIM_ASSIST_CONE.y, m), lerpf(AIM_ASSIST_PULL.x, AIM_ASSIST_PULL.y, m))


## Memory capacity one move takes for a user of `nen_type`.
static func move_capacity(move: Dictionary, nen_type: int) -> float:
	var total := 0.0
	for entry in cost_breakdown(move, nen_type):
		total += float(entry.capacity)
	return total


## Per part: Array of {kind, id, name, base, tuning, distance, capacity}, the
## capacity being (base + tuning) × the distance cost. For the builder's
## capacity panel.
static func cost_breakdown(move: Dictionary, nen_type: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var carrier := carrier_of(move)
	if CARRIER_INFO.has(carrier):
		out.append(_priced(move, KIND_CARRIER, carrier, KIND_CARRIER, 1.0, nen_type))
	var property := property_of(move)
	if PROPERTY_INFO.has(property) and property != &"plain":
		out.append(_priced(move, KIND_PROPERTY, property, KIND_PROPERTY, 1.0, nen_type))
	for e in effects_of(move):
		var id := StringName(e.get("id", &""))
		if EFFECT_INFO.has(id):
			out.append(_priced(move, KIND_EFFECT, id, id, level_cost(int(e.get("level", DEFAULT_LEVEL))), nen_type))
	var trigger := trigger_of(move)
	if TRIGGER_INFO.has(trigger):
		out.append(_priced(move, KIND_TRIGGER, trigger, KIND_TRIGGER, 1.0, nen_type))
	return out


## Capacity one full point (1.0) of tunable `p` of a part takes. Tunables
## priced like classic form tunables (cost 2+) count PARAM_COST_SCALE of it;
## a cost of at most 1 is read as a share of the part's own base cost, at
## SHARE_COST_SCALE (0.5: pushing it all the way costs a third as much again).
static func param_cost(kind: StringName, id: StringName, p: Dictionary) -> float:
	var cost := float(p.get("cost", 0.0))
	if cost <= 1.0:
		return cost * float(_info(kind, id).get("cost", 0.0)) * SHARE_COST_SCALE
	return cost * PARAM_COST_SCALE


static func level_strength(level: int) -> float:
	return LEVEL_STRENGTH[clampi(level, 0, LEVEL_STRENGTH.size() - 1)]


static func level_cost(level: int) -> float:
	return LEVEL_COST[clampi(level, 0, LEVEL_COST.size() - 1)]


# --- Rules -------------------------------------------------------------------

## Why this move can't be made (empty = fine): unknown parts, too many
## effects, effects that make no sense on this carrier (heal on a mine...).
static func move_problems(move: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var carrier := carrier_of(move)
	var label := _move_label(move)
	if not CARRIER_INFO.has(carrier):
		problems.append("%s needs a way to reach the world (a carrier)." % label if carrier == &"" \
			else "%s: there is no carrier called \"%s\"." % [label, carrier])
		return problems
	var carrier_name := part_name(KIND_CARRIER, carrier)
	var property := property_of(move)
	if not PROPERTY_INFO.has(property):
		problems.append("%s: there is no property called \"%s\"." % [label, property])
	var trigger := trigger_of(move)
	if not TRIGGER_INFO.has(trigger):
		problems.append("%s: there is no trigger called \"%s\"." % [label, trigger])
	elif not trigger in CARRIER_INFO[carrier].triggers:
		problems.append(_trigger_problem(carrier, trigger))
	var effects := effects_of(move)
	if effects.is_empty():
		problems.append("%s does nothing yet: give it an effect." % label)
	elif effects.size() > MAX_EFFECTS:
		problems.append("%s carries %d effects; a move can hold at most %d." % [label, effects.size(), MAX_EFFECTS])
	var seen := {}
	for e in effects:
		var id := StringName(e.get("id", &""))
		if not EFFECT_INFO.has(id):
			problems.append("%s: there is no effect called \"%s\"." % [label, id])
			continue
		if seen.has(id):
			problems.append("%s carries %s twice." % [label, part_name(KIND_EFFECT, id)])
			continue
		seen[id] = true
		var level := int(e.get("level", DEFAULT_LEVEL))
		if level < 0 or level >= LEVEL_NAMES.size():
			problems.append("%s: %s has no such depth." % [label, part_name(KIND_EFFECT, id)])
		var clash := _effect_problem(carrier, id)
		if not clash.is_empty():
			problems.append(clash)
	if seen.has(&"pull") and seen.has(&"knockback"):
		problems.append("%s cannot both throw a body back and drag it in." % label)
	if seen.has(&"swap") and seen.has(&"pull"):
		problems.append("%s: trading places and dragging in pull against each other." % label)
	if property == &"mist" and reach(carrier) == Reach.SELF:
		problems.append("%s has nothing to hide: mist is for what leaves the body." % carrier_name)
	elif property == &"barbed" and reach(carrier) == Reach.SELF:
		problems.append("%s would only hook into you: barbs are for what it reaches." % carrier_name)
	elif property != &"plain" and (carrier == &"foresight" or carrier == &"rewind"):
		problems.append("%s is a state of the mind, not a substance: it takes no property." % carrier_name)
	for key: Variant in _all_params(move):
		var values: Variant = move.params[key]
		if not values is Dictionary:
			problems.append("%s: tunables of \"%s\" are malformed." % [label, key])
			continue
		for id: Variant in values:
			var v := float(values[id])
			if v < 0.0 or v > 1.0:
				problems.append("%s: \"%s\" is outside its range." % [label, id])
	var name := String(move.get("name", "")).strip_edges()
	if name.length() > HatsuDesign.MAX_NAME_LENGTH:
		problems.append("The name of %s is too long." % label)
	return problems


## Problems of the moves taken together (empty = fine): Possession needs a
## medium, the move names must differ, a swap from your own body needs a mark.
static func design_problems(moves: Array) -> Array[String]:
	var problems: Array[String] = []
	var marks := false
	var names := {}
	for move: Dictionary in moves:
		for e in effects_of(move):
			if StringName(e.get("id", &"")) == &"mark":
				marks = true
		var name := String(move.get("name", "")).strip_edges().to_lower()
		if not name.is_empty():
			if names.has(name):
				problems.append("Two moves are both called \"%s\"." % String(move.get("name", "")).strip_edges())
			names[name] = true
	for move: Dictionary in moves:
		var carrier := carrier_of(move)
		var trigger := trigger_of(move)
		if carrier == &"puppet" and not marks and trigger != &"after_strike" and trigger != &"on_hit":
			problems.append("Possession needs a medium: a touch (Follow-through or Riposte) or a move that marks.")
		if carrier == &"relay" and not marks:
			problems.append("The Relay Burst has nowhere to go: it needs a move that marks.")
		if reach(carrier) == Reach.SELF and not marks:
			for e in effects_of(move):
				if StringName(e.get("id", &"")) == &"swap":
					problems.append("Trading places from your own body needs something marked: add a move that marks.")
	return problems


# --- Words ---------------------------------------------------------------------

## One plain sentence of what the move does, for the builder and Oboro:
## "An edged chain flung from the hand; whatever it latches onto is held
## fast and has its aura drawn into you."
static func describe(move: Dictionary) -> String:
	var carrier := carrier_of(move)
	if not CARRIER_INFO.has(carrier):
		return "A move still without a carrier."
	var info: Dictionary = CARRIER_INFO[carrier]
	var trigger := trigger_of(move)
	var lead: String = TRIGGER_INFO[trigger].lead if TRIGGER_INFO.has(trigger) else ""
	if trigger == &"delay":
		lead = "%s after it is set, " % _seconds(delay_seconds(move))
	elif is_set_trap(move):
		lead = "Set round you, once someone comes close, " if set_trap_on_user(move) \
			else "Set where you aim, once someone steps near it, "
	var adjective: String = PROPERTY_INFO.get(property_of(move), {}).get("adjective", "")
	var noun: String = info.noun
	var subject: String
	var self_reach: bool = info.reach == Reach.SELF
	var postfix: String = PROPERTY_INFO.get(property_of(move), {}).get("postfix", "")
	if self_reach or noun.begins_with("your ") or noun.begins_with("all ") or noun.begins_with("aura ") \
			or noun.begins_with("tacky ") or noun.begins_with("a "):
		# Mass nouns and possessives take no article; the property follows.
		subject = (noun + ", " + postfix) if not postfix.is_empty() else noun
	else:
		var head := (adjective + " " + noun) if not adjective.is_empty() else noun
		subject = _article(head) + " " + head
	var clauses: Array[String] = []
	var self_clauses: Array[String] = []
	for e in effects_of(move):
		var id := StringName(e.get("id", &""))
		if not EFFECT_INFO.has(id):
			continue
		var effect: Dictionary = EFFECT_INFO[id]
		if self_reach or mends_user(carrier, id):
			if not String(effect.self).is_empty():
				self_clauses.append(effect.self)
		else:
			clauses.append(effect.other)
	var sentence := lead + subject
	var rest: Array[String] = []
	if not clauses.is_empty():
		rest.append("%s %s" % [info.target, _join_predicates(clauses)])
	if not self_clauses.is_empty():
		rest.append(_join(self_clauses))
	var echo := ""
	if trigger == &"echo":
		echo = " A fainter echo of it follows %s later." % _seconds(echo_lag(move))
	if rest.is_empty():
		return _capitalise(sentence) + "." + echo
	return _capitalise(sentence) + ("; " if self_reach or not clauses.is_empty() else ": ") + ", and ".join(rest) + "." + echo


## "Bound and Drained": a short title of the move's effects.
static func effects_title(move: Dictionary) -> String:
	var names: Array[String] = []
	for e in effects_of(move):
		names.append(part_name(KIND_EFFECT, StringName(e.get("id", &""))))
	return _join(names)


# --- Move access ------------------------------------------------------------------

## A new move (for presets, tests and the builder). `effects` may hold ids
## (level DEFAULT_LEVEL) or {id, level} dictionaries.
static func make_move(name: String, carrier: StringName, effects: Array, property: StringName = &"plain",
		trigger: StringName = &"press", params := {}) -> Dictionary:
	var list: Array[Dictionary] = []
	for e: Variant in effects:
		if e is Dictionary:
			list.append({"id": StringName(e.get("id", &"")), "level": int(e.get("level", DEFAULT_LEVEL))})
		else:
			list.append({"id": StringName(e), "level": DEFAULT_LEVEL})
	var plain_params := {}
	for key: Variant in params:
		var values := {}
		for id: Variant in params[key]:
			values[StringName(id)] = float(params[key][id])
		plain_params[StringName(key)] = values
	return {
		"name": name,
		"carrier": carrier,
		"property": property,
		"effects": list,
		"trigger": trigger,
		"params": plain_params,
	}


static func carrier_of(move: Dictionary) -> StringName:
	return StringName(move.get("carrier", &""))


static func property_of(move: Dictionary) -> StringName:
	var p := StringName(move.get("property", &"plain"))
	return &"plain" if p == &"" else p


static func trigger_of(move: Dictionary) -> StringName:
	var t := StringName(move.get("trigger", &"press"))
	return &"press" if t == &"" else t


static func effects_of(move: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Variant in move.get("effects", []):
		if e is Dictionary:
			out.append(e)
		elif e is StringName or e is String:
			out.append({"id": StringName(e), "level": DEFAULT_LEVEL})
	return out


static func has_effect(move: Dictionary, id: StringName) -> bool:
	for e in effects_of(move):
		if StringName(e.get("id", &"")) == id:
			return true
	return false


## The move's name, or its carrier's if it has none.
static func move_name(move: Dictionary) -> String:
	var name := String(move.get("name", "")).strip_edges()
	return name if not name.is_empty() else part_name(KIND_CARRIER, carrier_of(move))


## Plain data (Strings, numbers) of a move, for saving.
static func move_to_dict(move: Dictionary) -> Dictionary:
	var effects := []
	for e in effects_of(move):
		effects.append({"id": String(e.get("id", "")), "level": int(e.get("level", DEFAULT_LEVEL))})
	var params := {}
	for key: Variant in _all_params(move):
		var values := {}
		var raw: Variant = move.params[key]
		if raw is Dictionary:
			for id: Variant in raw:
				values[String(id)] = float(raw[id])
		params[String(key)] = values
	return {
		"name": String(move.get("name", "")),
		"carrier": String(carrier_of(move)),
		"property": String(property_of(move)),
		"effects": effects,
		"trigger": String(trigger_of(move)),
		"params": params,
	}


## A move from saved data (StringName ids again).
static func move_from_dict(data: Dictionary) -> Dictionary:
	var effects: Array[Dictionary] = []
	for e: Variant in data.get("effects", []):
		if e is Dictionary:
			effects.append({"id": StringName(str(e.get("id", ""))), "level": int(e.get("level", DEFAULT_LEVEL))})
	var params := {}
	var raw_params: Variant = data.get("params", {})
	if raw_params is Dictionary:
		for key: Variant in raw_params:
			var values := {}
			var raw: Variant = raw_params[key]
			if raw is Dictionary:
				for id: Variant in raw:
					values[StringName(str(id))] = float(raw[id])
			params[StringName(str(key))] = values
	return {
		"name": str(data.get("name", "")),
		"carrier": StringName(str(data.get("carrier", ""))),
		"property": StringName(str(data.get("property", "plain"))),
		"effects": effects,
		"trigger": StringName(str(data.get("trigger", "press"))),
		"params": params,
	}


# --- Internals -------------------------------------------------------------------

static func _info(kind: StringName, id: StringName) -> Dictionary:
	match kind:
		KIND_CARRIER: return CARRIER_INFO.get(id, {})
		KIND_PROPERTY: return PROPERTY_INFO.get(id, {})
		KIND_EFFECT: return EFFECT_INFO.get(id, {})
		KIND_TRIGGER: return TRIGGER_INFO.get(id, {})
	return {}


static func _carrier_part_params(carrier: StringName) -> Array[Dictionary]:
	if _carrier_params.has(carrier):
		return _carrier_params[carrier]
	var out: Array[Dictionary] = []
	var path := carrier_script_path(carrier)
	if CARRIERS.has(carrier) and ResourceLoader.exists(path):
		var script := load(path) as GDScript
		if script and script.can_instantiate():
			var declared: Variant = script.call(&"part_params") if _declares(script, &"part_params") else []
			if declared is Array:
				out = _normalised(declared)
	_carrier_params[carrier] = out
	return out


## HatsuEffects is loaded when first needed rather than named here: it
## pulls in the targets (dummies, the partner) and their autoloads, which a
## headless test that only prices designs must not have to compile.
static func _effect_part_params(effect: StringName) -> Array[Dictionary]:
	if _effect_params.has(effect):
		return _effect_params[effect]
	var out: Array[Dictionary] = []
	if ResourceLoader.exists(EFFECTS_SCRIPT):
		var script := load(EFFECTS_SCRIPT) as GDScript
		if script and script.can_instantiate() and _declares(script, &"effect_params"):
			var declared: Variant = script.call(&"effect_params", effect)
			if declared is Array:
				out = _normalised(declared)
	_effect_params[effect] = out
	return out


static func _declares(script: GDScript, method: StringName) -> bool:
	for m in script.get_script_method_list():
		if StringName(m.name) == method:
			return true
	return false


## Tunables with every key present and typed (id StringName, cost and
## default floats).
static func _normalised(list: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Variant in list:
		if not p is Dictionary or not p.has("id"):
			continue
		out.append({
			"id": StringName(p.id),
			"label": str(p.get("label", String(p.id).capitalize())),
			"description": str(p.get("description", "")),
			"cost": float(p.get("cost", 0.0)),
			"default": clampf(float(p.get("default", 0.5)), 0.0, 1.0),
		})
	return out


static func _priced(move: Dictionary, kind: StringName, id: StringName, key: StringName, base_scale: float, nen_type: int) -> Dictionary:
	var base: float = float(_info(kind, id).cost) * base_scale
	var tuning := 0.0
	for p in params_of(kind, id):
		tuning += param_cost(kind, id, p) * param_value(move, key, p.id)
	var category := category_of(kind, id)
	var distance := NenType.distance(nen_type, category) if category >= 0 else 0
	return {
		"kind": kind,
		"id": id,
		"name": part_name(kind, id),
		"base": base,
		"tuning": tuning * base_scale,
		"distance": distance,
		"capacity": (base + tuning * base_scale) * HatsuDesign.DISTANCE_COST[distance],
	}


static func _stored_params(move: Dictionary, part_key: StringName) -> Dictionary:
	var params: Variant = move.get("params", {})
	if not params is Dictionary:
		return {}
	var stored: Variant = params.get(part_key, params.get(String(part_key), {}))
	return stored if stored is Dictionary else {}


static func _all_params(move: Dictionary) -> Dictionary:
	var params: Variant = move.get("params", {})
	return params if params is Dictionary else {}


## Which kind of part a move param key names.
static func _kind_of_key(_move: Dictionary, part_key: StringName) -> StringName:
	match part_key:
		KIND_CARRIER, KIND_PROPERTY, KIND_TRIGGER: return part_key
	return KIND_EFFECT


static func _id_of_key(move: Dictionary, part_key: StringName) -> StringName:
	match part_key:
		KIND_CARRIER: return carrier_of(move)
		KIND_PROPERTY: return property_of(move)
		KIND_TRIGGER: return trigger_of(move)
	return part_key


static func _effect_problem(carrier: StringName, effect: StringName) -> String:
	var carrier_name := part_name(KIND_CARRIER, carrier)
	var effect_name := part_name(KIND_EFFECT, effect)
	var how := reach(carrier)
	if how == Reach.SELF:
		if not effect in SELF_EFFECTS:
			return "%s works on your own body; %s needs something else to work on." % [carrier_name, effect_name]
		if carrier != &"body" and effect == &"swap":
			return "%s cannot trade places: only the Whole Body can." % carrier_name
		return ""
	if (effect == &"heal" or effect == &"shield") and carrier in NO_MENDING:
		return "%s can't mend or harden anyone: %s needs living contact or your own aura around it." % [carrier_name, effect_name]
	if effect == &"swap" and how == Reach.TOUCH:
		return "%s already stands where it lands: trading places does nothing." % carrier_name
	if effect == &"pull" and (how == Reach.TOUCH or carrier == &"bulwark"):
		return "%s is already at arm's length: there is nothing to drag in." % carrier_name
	if carrier == &"puppet" and (effect == &"bind" or effect == &"compel"):
		return "Possession already holds the body: %s adds nothing." % effect_name
	return ""


static func _trigger_problem(carrier: StringName, trigger: StringName) -> String:
	var carrier_name := part_name(KIND_CARRIER, carrier)
	var trigger_name := part_name(KIND_TRIGGER, trigger)
	if trigger == &"after_strike" and carrier in BLOW_CARRIERS:
		return "%s already rides your blows: Follow-through adds nothing." % carrier_name
	return "%s can't be set off by %s." % [carrier_name, trigger_name]


## True if `effect` on `carrier` lands on the user rather than on what is
## reached (HatsuEffects.apply sends it there): mending on one's own blows.
static func mends_user(carrier: StringName, effect: StringName) -> bool:
	if effect != &"heal" and effect != &"shield":
		return false
	return reach(carrier) == Reach.TOUCH


static func _move_label(move: Dictionary) -> String:
	var name := String(move.get("name", "")).strip_edges()
	return "\"%s\"" % name if not name.is_empty() else "A move"


static func _join(parts: Array[String]) -> String:
	if parts.is_empty():
		return ""
	if parts.size() == 1:
		return parts[0]
	return ", ".join(parts.slice(0, parts.size() - 1)) + " and " + parts[parts.size() - 1]


## "is held fast", "is slowed", "has its aura drawn into you" ->
## "is held fast and slowed, and has its aura drawn into you".
static func _join_predicates(parts: Array[String]) -> String:
	var passive: Array[String] = []
	var others: Array[String] = []
	for p in parts:
		if p.begins_with("is "):
			passive.append(p.substr(3))
		else:
			others.append(p)
	var out: Array[String] = []
	if not passive.is_empty():
		out.append("is " + _join(passive))
	out.append_array(others)
	return _join(out)


static func _article(phrase: String) -> String:
	return "an" if phrase.substr(0, 1).to_lower() in ["a", "e", "i", "o", "u"] else "a"


static func _capitalise(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1) if not text.is_empty() else text


static func _seconds(s: float) -> String:
	return ("%.1f s" % s).replace(".0 s", " s")
