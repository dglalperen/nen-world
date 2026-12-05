class_name WandererIdentity
extends RefCounted
## Who a wandering Nen user is, generated from a seed (the same seed is the
## same person, so someone you met can come back): an original name and
## where they come from, a short background, a temperament, a Nen type, how
## far their training goes (an OpponentTier level), a composed Hatsu built
## from the catalog, their voice (barks and a greeting), how they spend
## their time in the valley, and their look (WandererLook dresses it).
## Pure logic: tests/test_wanderers.gd.

enum Archetype { TRAVELLER, HERMIT, RIVAL, BOUNTY, WATCHER, PILGRIM }
enum Temper { CALM, PROUD, CURIOUS, GRUFF, PLAYFUL, WEARY }

const ARCHETYPE_NAMES := ["Traveller", "Hermit", "Rival", "Bounty-seeker", "Watcher", "Pilgrim"]
const ARCHETYPE_KANJI := ["旅", "隠", "競", "賞", "観", "巡"]
const TEMPER_NAMES := ["calm", "proud", "curious", "gruff", "playful", "weary"]
const L := OpponentTier.Level
const T := NenType.Type

## How often each archetype comes through (watchers are rare).
const ARCHETYPE_WEIGHT := [3.0, 1.6, 2.0, 1.6, 0.8, 1.6]
## Level odds per archetype [novice, steady, adept].
const LEVEL_ODDS := [
	[0.5, 0.45, 0.05], [0.0, 0.35, 0.65], [0.0, 0.6, 0.4],
	[0.0, 0.5, 0.5], [0.0, 0.0, 1.0], [0.4, 0.6, 0.0],
]
## Time spent per activity (relative weights): meditate, train, wander, pause, watch.
const HABITS := [
	{"meditate": 1.0, "train": 1.0, "wander": 4.0, "pause": 2.0, "watch": 1.0},
	{"meditate": 5.0, "train": 1.0, "wander": 1.0, "pause": 1.0, "watch": 0.5},
	{"meditate": 0.5, "train": 5.0, "wander": 1.5, "pause": 1.0, "watch": 1.5},
	{"meditate": 0.3, "train": 1.0, "wander": 3.0, "pause": 1.0, "watch": 3.0},
	{"meditate": 1.0, "train": 0.0, "wander": 0.8, "pause": 1.0, "watch": 6.0},
	{"meditate": 4.0, "train": 0.5, "wander": 2.0, "pause": 1.5, "watch": 0.5},
]

## Carriers a wanderer can drive (the same OpponentHatsu adapter Tsumugi
## uses; the shot, seeker and beam still need the player's own body): a
## tether thrown from range, and fields (thrown down at range, opened round
## the body, or lying in wait to answer a blow).
const RANGED_CARRIERS: Array[StringName] = [&"tether"]
const FIELD_CARRIER := &"field"
## A field's anchor at or above this is thrown down where they aim.
const THROWN_ANCHOR := 0.5
## Effects that make sense thrown at a sparring opponent.
const FIGHT_EFFECTS: Array[StringName] = [&"impact", &"knockback", &"pull", &"bind", &"slow", &"stun", &"drain", &"seal"]

const _ONSETS := ["", "k", "s", "t", "n", "h", "m", "y", "r", "w", "g", "z", "d", "b", "sh", "ch", "ts", "f"]
const _VOWELS := ["a", "i", "u", "e", "o", "a", "o", "ae", "ei"]
const _CODAS := ["", "", "", "n", "", "", "ku", "ro", "ne", "sa", "ki"]
## Not to be generated (names and places of the source work, and words).
const _BLACKLIST := ["gon", "killua", "kurapika", "leorio", "hisoka", "illumi", "chrollo", "netero", "biscuit", "bisky",
	"wing", "zushi", "kite", "kaito", "knov", "morel", "shoot", "pariston", "ging", "meruem", "komugi", "pitou", "youpi",
	"pouf", "machi", "nobunaga", "feitan", "phinks", "shalnark", "franklin", "shizuku", "kortopi", "uvogin", "pakunoda",
	"kalluto", "alluka", "nanika", "milluki", "silva", "zeno", "kikyo", "palm", "ikalgo", "mito", "kanzai", "cheadle",
	"botobai", "ginta", "saiyu", "gotoh", "canary", "tsubone", "amane", "hanzo", "pokkle", "ponzu", "tonpa", "bodoro",
	"satotz", "menchi", "buhara", "lippo", "togari", "kastro", "gido", "sadaso", "razor", "genthru", "goreinu",
	"abengane", "welfin", "meleoron", "kakin", "yorknew", "zoldyck", "kukuroo", "greed", "dolle", "masadora", "mizai",
	"oito", "woble", "nasubi", "halkenburg", "camilla", "tserriednich", "senritsu", "melody", "baise", "neon", "bean",
	"colt", "rammot", "zazan", "kurt", "kalt", "shiki", "hina", "kurapica", "baro", "shoot", "nichol", "gotou"]

const _PLACE_A := ["Kasu", "Ume", "Tori", "Haya", "Nagi", "Sumi", "Oka", "Kiri", "Asa", "Yuki", "Shio", "Kura", "Mizo", "Hase", "Tama"]
const _PLACE_B := ["no", "mi", "ri", "bara", "zawa", "ta", "saki", "gawa", "hora", "ne"]
const _LANDFORM := ["Ford", "Pass", "Terraces", "Flats", "Weir", "Hollow", "Steps", "Reach", "Narrows", "Saltpans"]
const _SCHOOLS := ["Kestrel Gate", "Nine Lanterns", "Iron Reed", "Still Water", "Red Pine", "Broken Bell", "Low Cloud"]

var seed := 0
var archetype := Archetype.TRAVELLER
var temper := Temper.CALM
var given := ""
var place := ""
var school := ""
## "she", "he" or "they".
var pronoun := "she"
var background := ""
var nen_type := T.ENHANCER
var level := L.STEADY
## Their composed Hatsu (null: none to speak of) and each move's role for
## the brain (OpponentHatsu.LINE ranged, COCOON riposte, CLOSE up close).
var design: HatsuDesign
var roles: Array[StringName] = []
var ability_kanji := "技"
## Seconds the spoken name takes (their tell). How well they have each move
## in hand is `progress` below (it replaced one flat skill for the Hatsu).
var chant := 1.0
## Index of the move their Hatsu was built round (the one from its catalog
## draft): the move they have drilled longest.
var signature := 0
## Their book of move mastery, kept as the player's is (NenProgress
## hatsu_mastery, move_key()): WandererHatsu performs each move through the
## same hooks as the player's ComposedHatsu (HatsuParts.move_potencies,
## refined_move, mastery_factor). See _assign_mastery.
var progress: NenProgress
## False for those who only watch: they talk, never bow in.
var fights := true
var habits := {}
## Seconds they stay in the valley before moving on.
var stay := 240.0
## WandererLook's recipe (colours, headwear, outer layer, carried things).
var look := {}


## The person for `seed_` (`archetype_` < 0: chosen by the seed too).
static func generate(seed_: int, archetype_ := -1) -> WandererIdentity:
	var id := WandererIdentity.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	id.seed = seed_
	id.archetype = (archetype_ if archetype_ >= 0 else pick_weighted(rng, ARCHETYPE_WEIGHT)) as Archetype
	id.temper = (rng.randi() % Temper.size()) as Temper
	if id.archetype == Archetype.WATCHER:
		id.temper = [Temper.CALM, Temper.CURIOUS, Temper.WEARY][rng.randi() % 3]
		id.pronoun = "she"
		id.fights = false
	else:
		var r := rng.randf()
		id.pronoun = "she" if r < 0.46 else ("he" if r < 0.92 else "they")
	id.given = make_name(rng)
	id.place = "%s%s %s" % [_PLACE_A[rng.randi() % _PLACE_A.size()], _PLACE_B[rng.randi() % _PLACE_B.size()],
		_LANDFORM[rng.randi() % _LANDFORM.size()]]
	id.school = _SCHOOLS[rng.randi() % _SCHOOLS.size()]
	id.level = pick_weighted(rng, LEVEL_ODDS[id.archetype]) as OpponentTier.Level
	id.nen_type = (rng.randi() % NenType.COUNT) as NenType.Type
	id.habits = HABITS[id.archetype].duplicate()
	id.stay = rng.randf_range(180.0, 360.0) * (1.4 if id.archetype == Archetype.HERMIT or id.archetype == Archetype.WATCHER else 1.0)
	id.background = _background(id, rng)
	id.chant = [1.3, 1.0, 0.65][id.level] * rng.randf_range(0.9, 1.15)
	_build_hatsu(id, rng)
	id.look = WandererLook.recipe(id, rng)
	_assign_mastery(id)
	return id


## A made-up name of 2..3 syllables, never one from the source work.
static func make_name(rng: RandomNumberGenerator) -> String:
	for attempt in 40:
		var n := ""
		var count := 2 + (1 if rng.randf() < 0.45 else 0)
		for i in count:
			n += _ONSETS[rng.randi() % _ONSETS.size()] + _VOWELS[rng.randi() % _VOWELS.size()]
		n += _CODAS[rng.randi() % _CODAS.size()]
		if n.length() < 4 or n.length() > 9 or not allowed_name(n):
			continue
		return n.capitalize()
	return "Asane"


static func allowed_name(n: String) -> bool:
	var lower := n.to_lower()
	for word: String in _BLACKLIST:
		if lower == word or (word.length() >= 4 and lower.contains(word)):
			return false
	return true


static func pick_weighted(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w: float in weights:
		total += w
	var r := rng.randf() * total
	for i in weights.size():
		r -= float(weights[i])
		if r < 0.0:
			return i
	return weights.size() - 1


# --- Words ------------------------------------------------------------------------

var full_name: String:
	get: return "%s of %s" % [given, place] if archetype != Archetype.RIVAL else "%s of the %s school" % [given, school]

var kanji: String:
	get: return ARCHETYPE_KANJI[archetype]

var archetype_name: String:
	get: return ARCHETYPE_NAMES[archetype]

var type_name: String:
	get: return NenType.USER_NAMES[nen_type]

var possessive: String:
	get: return {"she": "her", "he": "his", "they": "their"}[pronoun]


static func _background(id: WandererIdentity, rng: RandomNumberGenerator) -> String:
	var options: Array = []
	var p := id.pronoun.capitalize()
	var pos := id.possessive
	var verb_s := "" if id.pronoun == "they" else "s"
	var be := "are" if id.pronoun == "they" else "is"
	match id.archetype:
		Archetype.TRAVELLER:
			options = [
				"Walks the trade roads out of %s with a pack of dried persimmons. %s learned Nen from a ferryman who never charged a fare." % [id.place, p],
				"Carries letters between hill villages. Says the valley is a short cut. It isn't.",
				"Left %s to see the sea and keeps getting lost on the way. Trains wherever %s stop%s." % [id.place, id.pronoun, verb_s],
			]
		Archetype.HERMIT:
			options = [
				"Lived %d years above %s with a kettle and a waterfall. Comes down when the tea runs out." % [rng.randi_range(9, 31), id.place],
				"Sat under the same cedar so long the moss took %s for a stone. %s aura is very quiet and very deep." % [{"she": "her", "he": "him", "they": "them"}[id.pronoun], pos.capitalize()],
				"Speaks rarely. Meditates in the open in any weather. Some say %s once outlasted a landslide in Zetsu." % id.pronoun,
			]
		Archetype.RIVAL:
			options = [
				"Senior student of the %s school. Heard an old master here takes apprentices, and came to see what for." % id.school,
				"Trained at the %s school since childhood. Counts every bout %s has ever lost; the list is short." % [id.school, id.pronoun],
				"Sent by the %s school to measure other dojos. Polite about it, mostly." % id.school,
			]
		Archetype.BOUNTY:
			options = [
				"Hunts bounties posted in %s. Says %s %s only passing through. Watches everyone's hands." % [id.place, id.pronoun, be],
				"Tracks deserters and thieves across the passes for a living. Pays for information, never for food.",
				"A bounty-seeker with a ledger of names. Yours isn't in it. Yet, %s jokes." % id.pronoun,
			]
		Archetype.WATCHER:
			options = [
				"An old woman from %s who sits where the paths cross and watches people train. Nobody remembers her arriving." % id.place,
				"She was a teacher once, she says, of what she won't say. Now she only watches, and sometimes nods.",
			]
		Archetype.PILGRIM:
			options = [
				"On a walk of %d shrines, carrying a pebble from each. The valley is the %s." % [rng.randi_range(33, 108), ["third", "ninth", "twelfth", "twentieth", "last but one"][rng.randi() % 5]],
				"A pilgrim from %s who meditates at every crossing. %s Ten is steady as a candle in still air." % [id.place, pos.capitalize()],
			]
	return options[rng.randi() % options.size()]


## Short spoken lines over their head (OpponentBarks keys), in their voice.
func lines() -> Dictionary:
	var out := {
		&"bow_in": ["Let's see your Ten.", "Begin.", "Show me."],
		&"line_caught": ["Got you.", "Stay."],
		&"line_guarded": ["Good forearms.", "Hm. Guarded."],
		&"line_dodged": ["Quick.", "Missed."],
		&"cocoon": ["You hit it. It answers.", "Careful."],
		&"break_bind": ["No.", "That won't hold."],
		&"compelled": ["My legs...!", "Let go!"],
		&"counter_ko": ["All in one fist? I see it.", "Your Ko is loud."],
		&"counter_in": ["Hiding? I'll look.", "In won't hide it from Gyo."],
		&"counter_field": ["Not stepping in that.", "Keep your field."],
		&"counter_ranged": ["Same angle again.", "I've seen that throw."],
		&"counter_guard": ["Guard after you swing.", "There's the gap."],
		&"hit_hard": ["Ngh.", "That one landed."],
		&"yield": ["Enough. You have it.", "I yield."],
		&"won": ["Breathe. Then again.", "Rest."],
		&"tier_up": ["..."],
		&"gyo_noticed": ["You're reading me with Gyo.", "Looking, are you?"],
		&"farewell": ["Time I moved on.", "The road's waiting."],
		&"read_you": ["Seen that one.", "Not twice."],
		&"remember_you": ["You again. I remember what you showed me.", "We've met. I haven't forgotten your Hatsu."],
	}
	match temper:
		Temper.PROUD:
			out[&"bow_in"] = ["Try to keep up.", "I won't hold back for a student.", "Show me what this valley teaches."]
			out[&"yield"] = ["...Fine. You win this one.", "I yield. Don't get used to it."]
			out[&"won"] = ["Train harder.", "Is that all?"]
			out[&"gyo_noticed"] = ["Stare all you like.", "Reading me? Rude."]
			out[&"read_you"] = ["Predictable.", "You'll need a new trick."]
		Temper.PLAYFUL:
			out[&"bow_in"] = ["Ooh, a bout! Ready?", "Let's play.", "Don't blink!"]
			out[&"yield"] = ["Okay, okay, you win!", "Ha! I yield, I yield."]
			out[&"hit_hard"] = ["Ow! Good one!", "Hey!"]
			out[&"gyo_noticed"] = ["Peeking? Ha.", "Like what you see?"]
			out[&"read_you"] = ["Ha! Knew it!", "That one again?"]
		Temper.GRUFF:
			out[&"bow_in"] = ["Hmph. Begin.", "Fine. One bout."]
			out[&"yield"] = ["Enough.", "...You win."]
			out[&"won"] = ["Get up.", "Again, when you can stand."]
		Temper.WEARY:
			out[&"bow_in"] = ["One bout. Then I sit down.", "Alright, alright."]
			out[&"yield"] = ["My knees say enough.", "I yield. Gladly."]
		Temper.CURIOUS:
			out[&"bow_in"] = ["Show me how they teach here.", "Interesting. Begin."]
			out[&"gyo_noticed"] = ["Oh, you can read aura?", "Your Gyo is on me. Good."]
			out[&"read_you"] = ["I wrote that one down last time.", "Interesting. Same as before."]
	return out


## What they say when you first greet them (the dialogue box), as lines.
func greeting() -> Array[String]:
	var hello := ""
	match temper:
		Temper.CALM: hello = "Peace on your road. I'm %s, from %s." % [given, place]
		Temper.PROUD: hello = "You train here? I'm %s. Remember it." % given
		Temper.CURIOUS: hello = "Oh! Someone with their nodes open. I'm %s. What are you working on?" % given
		Temper.GRUFF: hello = "...%s. Don't crowd me." % given
		Temper.PLAYFUL: hello = "Hello hello! %s, at your service. Mostly." % given
		Temper.WEARY: hello = "Mm. %s. Just resting my feet a while." % given
	var second := ""
	match archetype:
		Archetype.TRAVELLER: second = "I'm only passing through. But if you want a bout before I go, ask."
		Archetype.HERMIT: second = "I came down for salt and tea. A bout, if you must. I am not gentle."
		Archetype.RIVAL: second = "I came to see what your teacher makes of people. Bow in when you're ready to show me."
		Archetype.BOUNTY: second = "Don't mind me. I'm looking for someone. If you want to test yourself, I'll oblige."
		Archetype.WATCHER: second = "I don't fight anymore, child. I watch. Go on, show me your Ten. Look at me with Gyo if you like."
		Archetype.PILGRIM: second = "This valley is on my way. A bout is a kind of prayer too, if you want one."
	return [hello, second]


## A line when you talk to them again (the watcher's, mostly).
func idle_line(rng: RandomNumberGenerator) -> String:
	if archetype == Archetype.WATCHER:
		var options := ["Your Ten wobbles when you're thinking. Stop thinking.",
			"Gyo first, then decide. Not the other way round.",
			"Aura follows attention. Mine follows you. Interesting.",
			"I've seen a hundred apprentices in this valley. You're not the worst."]
		return options[rng.randi() % options.size()]
	return "Still here? Then bow in, or let me be."


# --- Their Hatsu ----------------------------------------------------------------------

## A move's role: a tether or a thrown field reaches from range (LINE), a
## field set off by being struck answers a blow (COCOON), a field opened
## round the body is for up close (CLOSE).
static func role_of(move: Dictionary) -> StringName:
	var carrier := HatsuParts.carrier_of(move)
	if carrier in RANGED_CARRIERS:
		return OpponentHatsu.LINE
	if carrier == FIELD_CARRIER:
		if HatsuParts.trigger_of(move) == &"on_hit":
			return OpponentHatsu.COCOON
		return OpponentHatsu.LINE if thrown(move) else OpponentHatsu.CLOSE
	return &""


static func thrown(move: Dictionary) -> bool:
	return HatsuParts.carrier_of(move) == FIELD_CARRIER and HatsuParts.param_value(move, &"carrier", &"anchor") >= THROWN_ANCHOR


## Moves per level: a novice has one, the strong ones two or three.
static func move_count(level_: int, rng: RandomNumberGenerator) -> int:
	match level_:
		L.NOVICE: return 1
		L.STEADY: return 1 + (1 if rng.randf() < 0.7 else 0)
	return 2 + (1 if rng.randf() < 0.55 else 0)


static func _build_hatsu(id: WandererIdentity, rng: RandomNumberGenerator) -> void:
	var want := move_count(id.level, rng)
	var moves: Array = []
	var roles: Array[StringName] = []
	# Which moves came from the catalog draft (their own idea, the signature)
	# and which were added to it to round it out (newer, less practised).
	var drafted: Array[bool] = []
	# A catalog design for their type first (HatsuPresets.random_design), kept
	# where its moves are ones a wanderer can drive.
	var candidate := HatsuPresets.random_design(id.nen_type, rng)
	var ability := candidate.ability_name if candidate else ""
	if candidate:
		for move: Dictionary in candidate.moves:
			var fitted := _fit_move(move, id.level)
			var role := role_of(fitted)
			if role == &"" or role in roles or moves.size() >= want:
				continue
			moves.append(fitted)
			roles.append(role)
			drafted.append(true)
	# Always something thrown from range (it leads: the brain opens with it).
	if not OpponentHatsu.LINE in roles:
		if moves.size() >= want:
			moves.pop_back()
			roles.pop_back()
			drafted.pop_back()
		moves.append(_make_move(OpponentHatsu.LINE, id.nen_type, id.level, rng))
		roles.append(OpponentHatsu.LINE)
		drafted.append(false)
	# Fill the rest from parts that suit their type.
	for role: StringName in [OpponentHatsu.CLOSE, OpponentHatsu.COCOON]:
		if moves.size() >= want or role in roles:
			continue
		var move := _make_move(role, id.nen_type, id.level, rng)
		moves.append(move)
		roles.append(role)
		drafted.append(false)
	for move: Dictionary in moves:
		_type_fit(move, id.nen_type)
	# The ranged move leads (the brain opens with it).
	var order := range(moves.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _role_rank(roles[a]) < _role_rank(roles[b]))
	var sorted_moves: Array = []
	var sorted_roles: Array[StringName] = []
	var sorted_drafted: Array[bool] = []
	for i: int in order:
		sorted_moves.append(moves[i])
		sorted_roles.append(roles[i])
		sorted_drafted.append(drafted[i])
	_unique_names(sorted_moves, rng)
	if ability == "":
		ability = _ability_name(id, rng)
	var design := HatsuDesign.composed(ability, sorted_moves)
	design.conditions.append({"id": &"chant", "level": 0 if id.level >= L.ADEPT else 1})
	# Over capacity: lighter first (the later moves, then every property and
	# the extra effects), then fewer moves until it holds.
	_lighten(design, id.nen_type)
	while not design.validate(id.nen_type).is_empty() and design.moves.size() > 1:
		design.moves.pop_back()
		sorted_roles.pop_back()
		sorted_drafted.pop_back()
	if not design.validate(id.nen_type).is_empty():
		design = HatsuDesign.composed(ability, [_make_move(OpponentHatsu.LINE, id.nen_type, L.NOVICE, rng)])
		sorted_roles = [OpponentHatsu.LINE]
		sorted_drafted = [false]
	id.design = design
	id.roles = sorted_roles
	# No drafted move survived: the ranged opener they lead with is the one
	# they know best.
	id.signature = maxi(sorted_drafted.find(true), 0)
	id.ability_kanji = ["糸", "礫", "蛾", "霧", "鐘", "沼", "縄", "雷", "鉛", "影"][rng.randi() % 10]


# --- Their mastery ----------------------------------------------------------------------

## Mastery (0..1, HatsuParts' scale: MASTERY_BASE 0.5 is a move as written)
## of the signature move and of the moves added to it since, by tier
## (OpponentTier.Level: novice, steady, adept). A novice's one move is
## "steady" at best; a steady fighter has drilled the signature to "adept"
## or past and is still clumsy with what they added; an adept's signature is
## "skilled" to "mastered", their newer moves near as written. A hermit,
## alone with one move for years, has it a little deeper still.
const SIGNATURE_MASTERY: Array[Vector2] = [Vector2(0.3, 0.45), Vector2(0.55, 0.75), Vector2(0.8, 0.97)]
const NEWER_MASTERY: Array[Vector2] = [Vector2(0.15, 0.25), Vector2(0.2, 0.4), Vector2(0.4, 0.62)]
const HERMIT_DEPTH := 0.04
## Each further newer move is this much less practised than the one before.
const NEWER_STEP := 0.07


## Fills `id.progress` with a mastery for each move (deterministic per seed,
## on its own random stream so the look and the Hatsu stay as they were).
static func _assign_mastery(id: WandererIdentity) -> void:
	id.progress = NenProgress.apprentice()
	id.progress.awakening = NenProgress.Awakening.SLOW
	if id.design == null or id.design.moves.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = id.seed * 7919 + 101
	var tier := clampi(id.level, 0, SIGNATURE_MASTERY.size() - 1)
	var newer := 0
	for i in id.design.moves.size():
		if i == id.signature:
			continue
		var r: Vector2 = NEWER_MASTERY[tier]
		var m := rng.randf_range(r.x, r.y) - NEWER_STEP * newer
		id.progress.set_move_mastery(id.design.moves[i], maxf(m, NenProgress.MASTERY_START))
		newer += 1
	# Last: a newer move that is the same move (same key) knows it as well.
	var s: Vector2 = SIGNATURE_MASTERY[tier]
	var deep := rng.randf_range(s.x, s.y) + (HERMIT_DEPTH if id.archetype == Archetype.HERMIT else 0.0)
	id.progress.set_move_mastery(id.design.moves[id.signature], minf(deep, 0.98))


## How well they know move `index` of their Hatsu (MASTERY_BASE if unknown).
func mastery_of(index: int) -> float:
	if progress == null or design == null or index < 0 or index >= design.moves.size():
		return HatsuParts.MASTERY_BASE
	return progress.move_mastery(design.moves[index])


## Makes a design that is over its capacity lighter, step by step.
static func _lighten(design: HatsuDesign, nen_type_: int) -> void:
	var steps := [
		func(i: int, m: Dictionary) -> void:
			if i > 0:
				m["effects"] = [{"id": StringName(HatsuParts.effects_of(m)[0].id), "level": 0}],
		func(i: int, m: Dictionary) -> void:
			if i > 0:
				m["property"] = &"plain"
				m["params"] = _lean_params(m),
		func(_i: int, m: Dictionary) -> void:
			m["property"] = &"plain",
		func(i: int, m: Dictionary) -> void:
			if i == 0:
				var effects := HatsuParts.effects_of(m)
				var first: Dictionary = effects[0]
				m["effects"] = [{"id": StringName(first.id), "level": mini(int(first.get("level", 1)), 1)}]
				m["params"] = _lean_params(m),
	]
	for step: Callable in steps:
		if design.capacity_used(nen_type_) <= HatsuDesign.CAPACITY:
			return
		for i in design.moves.size():
			step.call(i, design.moves[i])


## A move's carrier tunables at their cheapest sensible values.
static func _lean_params(m: Dictionary) -> Dictionary:
	var params: Dictionary = (m.get("params", {}) as Dictionary).duplicate(true)
	var cp: Dictionary = params.get(&"carrier", {})
	for key: StringName in cp:
		if key != &"anchor":
			cp[key] = minf(float(cp[key]), 0.15)
	params[&"carrier"] = cp
	return params


## Drops what only another type may use (a Specialist's drain).
static func _type_fit(move: Dictionary, nen_type_: int) -> void:
	if nen_type_ == T.SPECIALIST:
		return
	var kept: Array = []
	for e: Dictionary in HatsuParts.effects_of(move):
		if HatsuParts.category_of(HatsuParts.KIND_EFFECT, StringName(e.id)) != T.SPECIALIST:
			kept.append(e)
	if kept.is_empty():
		kept.append({"id": &"impact" if HatsuParts.carrier_of(move) != &"tether" else &"pull", "level": 1})
	move["effects"] = kept


## Their fighting habits seasoned by temperament (and a novice's rare Hatsu).
static func season(p: OpponentTier.Profile, id: WandererIdentity, for_level: int) -> OpponentTier.Profile:
	match id.temper:
		Temper.CALM:
			# A counter-fighter: parries, leans to defence, waits for the whiff.
			p.think *= 0.9
			p.guard_chance = minf(0.95, p.guard_chance + 0.05)
			p.parry_chance = minf(0.6, p.parry_chance + 0.1)
			p.punish_chance = minf(0.95, p.punish_chance + 0.15)
			p.bias_lean = -0.2
			# Ren as a shield: holds it through lights, flares when crowded.
			p.armour_chance = minf(0.7, p.armour_chance + 0.15)
			p.flare_chance = minf(0.7, p.flare_chance + 0.1)
		Temper.PROUD:
			# Pressure: strings, high kicks, offence.
			p.combo_chance = minf(0.8, p.combo_chance + 0.12)
			p.feint_chance += 0.04
			p.high_low = minf(0.9, p.high_low + 0.15)
			p.bias_lean = 0.2
			# Shows off: charged heavies, launches and long juggles.
			p.charge_chance = minf(0.7, p.charge_chance + 0.15)
			p.launch_chance = minf(0.8, p.launch_chance + 0.15)
		Temper.CURIOUS:
			# Tries things: feints to bait, mixes high and low.
			p.read_chance = minf(0.98, p.read_chance + 0.1)
			p.bait_chance = minf(0.8, p.bait_chance + 0.2)
			p.high_low = minf(0.9, p.high_low + 0.2)
			# Reads and exploits: Ko-kicks where Gyo shows them thin.
			p.ko_kick_chance = minf(0.8, p.ko_kick_chance + 0.2)
		Temper.GRUFF:
			# A wrestler: grabs, kicks, leans forward.
			p.speed *= 1.08
			p.hatsu_chance += 0.05
			p.grab_chance = minf(0.8, p.grab_chance + 0.25)
			p.kick_share = minf(0.7, p.kick_share + 0.15)
			p.bias_lean = 0.3
			# Bulls through: holds Ren and walks through lights, charges.
			p.armour_chance = minf(0.8, p.armour_chance + 0.25)
			p.charge_chance = minf(0.7, p.charge_chance + 0.2)
		Temper.PLAYFUL:
			p.feint_chance += 0.08
			p.broken_rhythm = minf(0.6, p.broken_rhythm + 0.1)
			p.bait_chance = minf(0.8, p.bait_chance + 0.25)
			# Loves the air game: launches, juggles, kips up.
			p.launch_chance = minf(0.8, p.launch_chance + 0.2)
			p.juggle_hits = maxi(p.juggle_hits, 1) if for_level >= L.STEADY else p.juggle_hits
			p.kip_up = minf(0.9, p.kip_up + 0.3)
		Temper.WEARY:
			# Economical: kicks less, guards and breaks grabs, leans to defence.
			p.speed *= 0.9
			p.reaction += 0.03
			p.kick_share *= 0.6
			p.grab_break = minf(0.8, p.grab_break + 0.15)
			p.bias_lean = -0.3
			# Spends nothing it needn't: rarely flares, never kips up.
			p.flare_chance *= 0.5
			p.kip_up = 0.0
			p.roll_away = minf(0.8, p.roll_away + 0.3)
	_season_cunning(p, id.temper)
	if for_level == L.NOVICE:
		p.hatsu_chance = 0.12
		p.hatsu_gap = 9.0
	if id.archetype == Archetype.HERMIT:
		p.max_health += 20.0
	if id.design == null or id.roles.is_empty():
		p.hatsu_chance = 0.0
	return p


## The information war by temperament, on top of the tier's (OpponentTier
## .cunning; a novice stays honest whatever its temper):
##   calm     patient: probes long, saves its best, looks often
##   proud    shows off: casts in the open, throws its best early
##   curious  reads: probes, looks with Gyo, learns fastest
##   gruff    direct: no false tells, short probe
##   playful  baits: false tells, surprises
##   weary    economical: rarely spends AP on Gyo or probing
static func _season_cunning(p: OpponentTier.Profile, temper_: int) -> void:
	if p.level == L.NOVICE:
		return
	match temper_:
		Temper.CALM:
			p.probe_time += 2.0
			p.save_best = minf(0.95, p.save_best + 0.15)
			p.gyo_quiet = minf(0.8, p.gyo_quiet + 0.1)
		Temper.PROUD:
			p.cloak_chance *= 0.3
			p.save_best *= 0.4
			p.probe_time *= 0.5
		Temper.CURIOUS:
			p.probe_time += 1.5
			p.gyo_quiet = minf(0.85, p.gyo_quiet + 0.2)
			p.learns *= 1.2
		Temper.GRUFF:
			p.hatsu_feint = 0.0
			p.probe_time *= 0.4
		Temper.PLAYFUL:
			p.hatsu_feint = minf(0.5, p.hatsu_feint + 0.15)
			p.prefers_unseen = minf(1.0, p.prefers_unseen + 0.2)
		Temper.WEARY:
			p.gyo_quiet *= 0.5
			p.probe_time *= 0.5


static func _role_rank(role: StringName) -> int:
	return [OpponentHatsu.LINE, OpponentHatsu.CLOSE, OpponentHatsu.COCOON].find(role)


## A catalog move made drivable by a wanderer: a press trigger on ranged
## moves, a close anchor on fields, only effects that act on an opponent.
static func _fit_move(move: Dictionary, level_: int) -> Dictionary:
	var m := move.duplicate(true)
	var carrier := HatsuParts.carrier_of(m)
	if not (carrier in RANGED_CARRIERS or carrier == FIELD_CARRIER):
		return m
	if carrier in RANGED_CARRIERS:
		m.trigger = &"press"
	elif HatsuParts.trigger_of(m) != &"on_hit":
		m.trigger = &"press"
	if carrier == FIELD_CARRIER:
		var params: Dictionary = m.get("params", {})
		var cp: Dictionary = params.get(&"carrier", {})
		if HatsuParts.trigger_of(m) == &"on_hit":
			cp[&"anchor"] = 0.0
		cp[&"radius"] = minf(float(cp.get(&"radius", 0.3)), 0.35)
		cp[&"duration"] = minf(float(cp.get(&"duration", 0.3)), 0.35)
		params[&"carrier"] = cp
		m.params = params
	var kept: Array = []
	for e: Dictionary in HatsuParts.effects_of(m):
		var eid := StringName(e.get("id", &""))
		if eid in FIGHT_EFFECTS and HatsuParts.effect_problem(carrier, eid).is_empty():
			kept.append({"id": eid, "level": mini(int(e.get("level", 1)), 1 if level_ < L.ADEPT else 2)})
	if kept.is_empty():
		kept.append({"id": &"impact" if carrier != &"tether" else &"pull", "level": 1})
	m.effects = kept
	if not HatsuParts.move_problems(m).is_empty():
		m.property = &"plain"
	if not HatsuParts.move_problems(m).is_empty():
		return {}
	return m


const _PROPERTY_FOR := {
	T.ENHANCER: [&"heavy", &"plain"], T.TRANSMUTER: [&"adhesive", &"elastic", &"electric", &"edged"],
	T.EMITTER: [&"plain", &"heavy"], T.CONJURER: [&"edged", &"plain"],
	T.MANIPULATOR: [&"plain", &"mist"], T.SPECIALIST: [&"mist", &"plain"],
}


static func _make_move(role: StringName, nen_type_: int, level_: int, rng: RandomNumberGenerator) -> Dictionary:
	var depth := 0 if level_ == L.NOVICE else (1 if level_ == L.STEADY or rng.randf() < 0.5 else 2)
	var props: Array = _PROPERTY_FOR[nen_type_]
	var property: StringName = props[rng.randi() % props.size()]
	match role:
		OpponentHatsu.LINE:
			var carrier: StringName
			match nen_type_:
				T.EMITTER, T.ENHANCER: carrier = FIELD_CARRIER if rng.randf() < 0.7 else &"tether"
				T.MANIPULATOR, T.SPECIALIST: carrier = FIELD_CARRIER if rng.randf() < 0.45 else &"tether"
				_: carrier = &"tether" if rng.randf() < 0.75 else FIELD_CARRIER
			if carrier == &"tether":
				var second: StringName = [&"bind", &"slow", &"stun", &"drain"][rng.randi() % 4]
				return HatsuParts.make_move("", carrier, [&"pull", {"id": second, "level": mini(depth, 1)}], property, &"press",
					{&"carrier": {&"reach": rng.randf_range(0.15, 0.4), &"reel": rng.randf_range(0.4, 0.7), &"strength": 0.35}})
			# A field thrown down where they aim: a mire, a jolt, a blast.
			var first: StringName = [&"slow", &"stun", &"knockback", &"impact"][rng.randi() % 4]
			var effects: Array = [{"id": first, "level": depth}]
			if level_ > L.NOVICE:
				var extra: StringName = [&"impact", &"slow", &"seal"][rng.randi() % 3]
				if extra != first:
					effects.append({"id": extra, "level": mini(depth, 1)})
			return HatsuParts.make_move("", carrier, effects, property if property != &"mist" else &"plain", &"press",
				{&"carrier": {&"radius": rng.randf_range(0.1, 0.3), &"duration": rng.randf_range(0.1, 0.3), &"anchor": rng.randf_range(0.7, 1.0)}})
		OpponentHatsu.COCOON:
			var e: StringName = [&"slow", &"knockback", &"stun"][rng.randi() % 3]
			return HatsuParts.make_move("", FIELD_CARRIER, [{"id": e, "level": mini(depth, 1)}], property if property != &"mist" else &"plain",
				&"on_hit", {&"carrier": {&"radius": 0.1, &"duration": 0.15, &"anchor": 0.0}})
	var pair: Array = [[&"knockback", &"impact"], [&"slow", &"drain"], [&"stun"], [&"seal"]][rng.randi() % 4]
	var list: Array = []
	for eid: StringName in pair:
		list.append({"id": eid, "level": mini(depth, 1)})
	return HatsuParts.make_move("", FIELD_CARRIER, list, property if property != &"mist" else &"plain", &"press",
		{&"carrier": {&"radius": rng.randf_range(0.05, 0.25), &"duration": rng.randf_range(0.1, 0.3), &"anchor": 0.0}})


const _NOUNS := {
	&"tether": ["Ferry Knot", "Snare", "Reel", "Hawser", "Kite String"],
	&"shot": ["Hailstone", "Pebble", "Ember", "Acorn", "Flint"],
	&"seeker": ["Moth", "Firefly", "Swallow", "Lantern Bug"],
	&"field": ["Tide Pool", "Mire", "Temple Bell", "Hollow", "Rain Ring"],
}
const _PREFIX := {
	&"plain": ["Old", "Quiet", "Salt", "Morning"], &"heavy": ["Anvil", "Lead", "Millstone"],
	&"adhesive": ["Pitch", "Resin", "Sap"], &"elastic": ["Willow", "Sinew", "Spring"],
	&"electric": ["Static", "Thunder", "Spark"], &"edged": ["Reed", "Razor", "Shard"], &"mist": ["Haze", "Veil", "Fog"],
}


static func _unique_names(moves: Array, rng: RandomNumberGenerator) -> void:
	var used := {}
	for move: Dictionary in moves:
		var name := String(move.get("name", "")).strip_edges()
		var tries := 0
		while name.is_empty() or used.has(name.to_lower()):
			var nouns: Array = _NOUNS.get(HatsuParts.carrier_of(move), ["Knack"])
			var prefixes: Array = _PREFIX.get(HatsuParts.property_of(move), ["Old"])
			name = "%s %s" % [prefixes[rng.randi() % prefixes.size()], nouns[rng.randi() % nouns.size()]]
			tries += 1
			if tries > 8:
				name += " %d" % tries
		used[name.to_lower()] = true
		move["name"] = name.substr(0, HatsuDesign.MAX_NAME_LENGTH)


static func _ability_name(id: WandererIdentity, rng: RandomNumberGenerator) -> String:
	var options := [
		["Wayfarer's Knack", "Road Dust", "Ferryman's Fare"], ["Kettle Steam", "Cedar Silence", "Moss Breath"],
		["%s Form" % id.school.split(" ")[0], "Measured Answer", "Rival's Proof"], ["Ledger of Names", "Hound's Patience", "Last Notice"],
		["Old Eyes", "Long Memory"], ["Shrine Pebbles", "Candle Vigil", "Rosary of Steps"],
	]
	var list: Array = options[id.archetype]
	return list[rng.randi() % list.size()]


## A hint of one of their moves, the way Gyo shows it on their body.
func gyo_hint(index := 0) -> String:
	if design == null or design.moves.is_empty():
		return "Nothing gathered: no Hatsu worth the name."
	var move: Dictionary = design.moves[clampi(index, 0, design.moves.size() - 1)]
	var shape := ""
	match HatsuParts.carrier_of(move):
		&"tether": shape = "twisted into a cord along the forearm, ready to be flung"
		&"shot": shape = "packed hard into the palms, wanting to leave them"
		&"seeker": shape = "humming in a ball at the palm, restless, as if to hunt"
		&"field":
			if HatsuParts.trigger_of(move) == &"on_hit":
				shape = "pooled under the skin, waiting to be struck"
			elif thrown(move):
				shape = "balled in the throwing hand, a seed to be cast where you stand"
			else:
				shape = "pooled low round the feet, ready to spread"
		_: shape = "gathered somewhere you can't quite place"
	var bite := ""
	var effects := HatsuParts.effects_of(move)
	if not effects.is_empty():
		match StringName(effects[effects.size() - 1].get("id", &"")):
			&"bind": bite = "It would hold you fast."
			&"slow": bite = "It would drag at your legs."
			&"stun": bite = "It would jolt you still."
			&"drain": bite = "It wants to drink aura."
			&"knockback": bite = "It would throw you back."
			&"pull": bite = "It would drag you in."
			&"seal": bite = "It would shut your nodes."
			_: bite = "It would hit hard."
	return "Aura %s. %s" % [shape, bite]


func move_names() -> Array[String]:
	var out: Array[String] = []
	if design:
		for move: Dictionary in design.moves:
			out.append(HatsuParts.move_name(move))
	return out
