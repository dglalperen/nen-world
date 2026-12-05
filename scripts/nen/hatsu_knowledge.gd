class_name HatsuKnowledge
extends RefCounted
## What one fighter knows about another fighter's Hatsu. In the canon spirit
## information decides Nen fights: a Hatsu you have seen, been hit by and
## read with Gyo can be answered; one you have never seen lands in full.
## Pure logic, unit-tested in tests/test_hatsu_knowledge.gd. Wired in by
## KnowledgeWatch (each sparring partner, wanderer and Oboro, both ways)
## and HatsuReader (the local player against anyone in view, other players
## included); the journal's dossier (JournalDossierPage) and the target read
## (TargetRead) draw it.
##
## One record per observer and subject ("you" -> "tsumugi", "tsumugi" ->
## "you", "you" -> "wanderer:812"...). For every move of the subject seen so
## far (keyed by NenProgress.move_key: what it is, not what it is called, so a
## redesigned move is new knowledge), four facets, each 0..1 (1 = known):
##
##   carrier     what it is (a thrown cord, a field, a mine...)
##   effects     what it does to you (binds, seals, steers...)
##   trigger     how it goes off (on press, when struck, when stepped near...)
##   conditions  the rules it is bound by (a spoken name, counted uses...)
##
## How it grows (TEACH, GYO_RATE):
## - USED: seeing it go off in plain sight teaches its shape and a little of
##   how it went off (carrier +0.6, effects +0.2, trigger +0.4).
## - HIT: taking it teaches what it does (effects +0.7, carrier +0.3,
##   trigger +0.2). Two hits and you know what it does to you.
## - GYO: reading it with Gyo while it is out (in the tell, lying armed,
##   in flight) teaches more than being hit: per second of full reading
##   carrier +0.9, effects +0.55, trigger +0.8, conditions +0.45. Only Gyo
##   reads conditions.
## - HEARD: a name spoken aloud (a Spoken Name limitation) gives away a rule
##   (conditions +0.5) even when In hides everything else.
## - Hidden parts teach nothing. Every lesson is scaled by `visibility`
##   (InVeil.visibility of the caster's In against the observer's Gyo); below
##   HIDDEN_BELOW nothing is learnt, except that a body still feels what was
##   done to it (a hidden hit teaches effects at HIDDEN_FELT of the rate,
##   never what did it or how it went off).
##
## What it is worth (modest on purpose: knowledge sharpens play, it never
## wins by itself):
## - read(move): the facets weighted (0.35 / 0.3 / 0.25 / 0.1).
## - familiarity(): bouts fought with this subject, 1 - exp(-bouts / 4); it
##   adds FAMILIARITY_EDGE (0.15) to every move, seen or not: fighting someone
##   again and again makes you better against them.
## - edge(move) = read + 0.15 × familiarity (0..1).
## - brace(move): strength its effects land with on the observer,
##   1 - 0.2 × edge - wear (never below 0.68). Unknown: 1 (full surprise).
## - wear(move): a move used on the same opponent again and again in one bout
##   stops working as well: 0.04 per use past the second, at most 0.12.
## - break_speed(move): a known hold or seal is thrown off faster,
##   1 + 0.4 × edge (its time is divided by it).
## - tell_shown(move) at edge >= 0.45: its tell is highlighted when it winds up.
## - counter_open(move) at edge >= 0.5: any clean blow breaks its tell (the
##   counter window), and a dodge step is evasive for its whole length
##   (dodge_widened), not only inside the step's own i-frames.
## - Traps (a mine set down, a Riposte lying armed, a fuse burning): each
##   live one is tracked by id with whether the observer knows it is there
##   (saw it laid in the open, or found it with Gyo). One that springs on an
##   observer who didn't know lands SURPRISE (+15 %) harder: setups pay off
##   most against someone who never saw them laid.
##
## Book (inner class) holds the records, saved to user://hatsu_knowledge.cfg
## (never under autotest), bounded to Book.MAX_RECORDS records of up to
## MAX_MOVES moves each, the least recently touched dropped first.

enum Facet { CARRIER, EFFECTS, TRIGGER, CONDITIONS }
## How a move was observed.
enum Seen { USED, HIT, HEARD }

const FACET_NAMES := ["carrier", "effects", "trigger", "conditions"]
const FACET_LABELS := ["What it is", "What it does", "How it goes off", "Its rules"]
const FACET_WEIGHT := [0.35, 0.3, 0.25, 0.1]
## Lessons per observation (index by Facet).
const TEACH := {
	Seen.USED: [0.6, 0.2, 0.4, 0.0],
	Seen.HIT: [0.3, 0.7, 0.2, 0.0],
	Seen.HEARD: [0.0, 0.0, 0.0, 0.5],
}
## Gyo reading, per second at full reading (strength × clarity × visibility).
const GYO_RATE := [0.9, 0.55, 0.8, 0.45]
## Below this visibility a hidden part teaches nothing (NenFx.SEE_MIN: the
## same line under which carriers and captions hide from an onlooker).
const HIDDEN_BELOW := 0.3
## Share of a hit's effects lesson a hidden move still gives (the body feels it).
const HIDDEN_FELT := 0.5
## A facet at or past KNOWN is known; past GLIMPSED it is half-seen.
const KNOWN := 1.0
const GLIMPSED := 0.5
const FAMILIARITY_BOUTS := 4.0
const FAMILIARITY_EDGE := 0.15
const MAX_BRACE := 0.2
const WEAR_FREE_USES := 2
const WEAR_PER_USE := 0.04
const WEAR_MAX := 0.12
const BREAK_GAIN := 0.4
const SURPRISE := 0.15
const TELL_AT := 0.45
const COUNTER_AT := 0.5
## Most moves remembered per subject (a Hatsu has at most 3; redesigns add more).
const MAX_MOVES := 9

## Short verbs for the target read ("Tether · binds · on press").
const EFFECT_VERBS := {
	&"impact": "strikes", &"heal": "mends", &"shield": "hardens", &"knockback": "throws", &"pull": "pulls",
	&"compel": "steers", &"mark": "marks", &"bind": "binds", &"seal": "seals", &"slow": "slows", &"stun": "stuns",
	&"drain": "drains", &"swap": "swaps", &"reveal": "reveals", &"pact": "binds a pact",
}
## The counter a known move suggests (the tell glyph's hint), by carrier
## reach and trigger.
const COUNTERS := {
	&"ranged": "step off the line", &"area": "back out of reach", &"trap": "watch the ground",
	&"control": "break it with Ren", &"touch": "don't let it land", &"self": "wait it out",
	&"on_hit": "don't strike it", &"after_strike": "guard the next blow", &"proximity": "keep your distance",
	&"delay": "move before it goes",
}

var observer := ""
var subject := ""
## Who the subject is, for the dossier: name, kanji seal, kind (&"partner",
## &"mentor", &"wanderer", &"player", &"peer"), the ability's name and kanji
## (shown once anything of it is known), and its colour (agent C's per-Hatsu
## colour, alpha 0 = none known).
var display_name := ""
var kanji := ""
var kind: StringName = &""
var ability := ""
var ability_kanji := ""
var color := Color(0, 0, 0, 0)
## Names of the subject's design conditions (shown once the facet is known).
var conditions: Array[String] = []
var bouts := 0
## move key -> {"name", "move" (HatsuParts.move_to_dict), "facets" [4],
##   "seen", "hits", "uses" (this bout), "order"}
var moves := {}
## Live trap id -> true if the observer knows it is there.
var traps := {}
## How quickly this observer learns (a reader's skill: 1 for the player; a
## sparring partner's comes from its Gyo and Control, OpponentTier.learns).
## Not saved: it belongs to the observer, not to what they know.
var acuity := 1.0
## Tells of theirs seen, and how many came to nothing (feints).
var tells := 0
var feints := 0
## Recency (Book bounds by it) and a counter for move order.
var stamp := 0
var _order := 0


func _init(observer_ := "", subject_ := "") -> void:
	observer = observer_
	subject = subject_


static func key_of(move: Dictionary) -> String:
	return NenProgress.move_key(move)


# --- Learning --------------------------------------------------------------------------

## The entry for `move` (made on first sight).
func entry(move: Dictionary) -> Dictionary:
	var key := key_of(move)
	if moves.has(key):
		var e: Dictionary = moves[key]
		e["name"] = HatsuParts.move_name(move)
		return e
	var e := {"name": HatsuParts.move_name(move), "move": HatsuParts.move_to_dict(move), "facets": [0.0, 0.0, 0.0, 0.0],
		"seen": 0, "hits": 0, "uses": 0, "order": _order}
	_order += 1
	moves[key] = e
	_bound_moves()
	return e


## One observation of `move` (Seen.USED / HIT / HEARD) at `visibility`
## (0..1, InVeil.visibility against the observer's Gyo). True if a facet
## became known by it.
func observe(move: Dictionary, how: int, visibility := 1.0) -> bool:
	if move.is_empty():
		return false
	var lesson: Array = TEACH.get(how, [0.0, 0.0, 0.0, 0.0])
	var gains := [0.0, 0.0, 0.0, 0.0]
	var hidden := visibility < HIDDEN_BELOW
	if how == Seen.HEARD:
		# A voice isn't hidden by In: a spoken rule is heard whatever the aura does.
		gains = lesson.duplicate()
	elif hidden:
		if how != Seen.HIT:
			return false
		gains[Facet.EFFECTS] = float(lesson[Facet.EFFECTS]) * HIDDEN_FELT
	else:
		var v := clampf(visibility, 0.0, 1.0)
		for f in 4:
			gains[f] = float(lesson[f]) * v
	var e := entry(move)
	match how:
		Seen.USED:
			if not hidden:
				e["seen"] = int(e.seen) + 1
				e["uses"] = int(e.uses) + 1
		Seen.HIT:
			e["hits"] = int(e.hits) + 1
			if hidden:
				e["uses"] = int(e.uses) + 1
	return _gain(e, gains)


## Gyo on `move` while it is out, for `seconds` at a reading of `reading`
## (0..1: Gyo strength × clarity × distance falloff) against `visibility`.
func gyo_read(move: Dictionary, seconds: float, reading: float, visibility := 1.0) -> bool:
	if move.is_empty() or seconds <= 0.0 or reading <= 0.0 or visibility < HIDDEN_BELOW:
		return false
	var amount := seconds * clampf(reading, 0.0, 1.0) * clampf(visibility, 0.0, 1.0)
	var gains := [0.0, 0.0, 0.0, 0.0]
	for f in 4:
		gains[f] = GYO_RATE[f] * amount
	return _gain(entry(move), gains)


func _gain(e: Dictionary, gains: Array) -> bool:
	var facets: Array = e.facets
	var learnt := false
	for f in 4:
		var before := float(facets[f])
		var after := minf(KNOWN, before + float(gains[f]) * acuity)
		facets[f] = after
		learnt = learnt or (before < KNOWN and after >= KNOWN)
	return learnt


## A new bout with the subject: familiarity grows, the per-bout use counts
## (wear) and the traps of the last bout are forgotten.
func start_bout() -> void:
	bouts += 1
	traps.clear()
	for key: String in moves:
		moves[key]["uses"] = 0


## A tell of theirs came and went: `feint` true if nothing came of it.
func tell_seen(feint: bool) -> void:
	tells += 1
	if feint:
		feints += 1


## 0..1 how often their tells have been empty (a fighter who feints a lot
## is believed less).
func bluff_rate() -> float:
	if tells < 2:
		return 0.0
	return clampf(float(feints) / tells, 0.0, 1.0)


# --- Traps -------------------------------------------------------------------------------

## A trap of theirs was laid (`visibility` as observe): known if it was seen.
func trap_set(trap_id: int, visibility: float) -> void:
	traps[trap_id] = bool(traps.get(trap_id, false)) or visibility >= HIDDEN_BELOW


## Found with Gyo (or walked round): now it is known.
func trap_spotted(trap_id: int) -> void:
	if traps.has(trap_id):
		traps[trap_id] = true


func trap_gone(trap_id: int) -> void:
	traps.erase(trap_id)


func trap_known(trap_id: int) -> bool:
	return bool(traps.get(trap_id, false))


## How much harder trap `trap_id` lands on the observer: SURPRISE more if
## they never knew it was there, plain if they did (brace applies then).
func trap_factor(trap_id: int) -> float:
	if not traps.has(trap_id):
		return 1.0 # Not a trap it was ever told of (or already sprung).
	return 1.0 if trap_known(trap_id) else 1.0 + SURPRISE


## Live traps of theirs it doesn't know about (the reason to look with Gyo).
func unknown_traps() -> int:
	var n := 0
	for id: int in traps:
		if not traps[id]:
			n += 1
	return n


# --- Reading -----------------------------------------------------------------------------

func _facets(move_or_key: Variant) -> Array:
	var key := move_or_key as String if move_or_key is String else key_of(move_or_key as Dictionary)
	var e: Dictionary = moves.get(key, {})
	return e.get("facets", [0.0, 0.0, 0.0, 0.0])


func facet(move_or_key: Variant, f: int) -> float:
	return float(_facets(move_or_key)[f])


func knows(move_or_key: Variant, f: int) -> bool:
	return facet(move_or_key, f) >= KNOWN


func has_move(move: Dictionary) -> bool:
	return moves.has(key_of(move))


## 0..1 how well the move is known (facets weighted).
func read(move_or_key: Variant) -> float:
	var facets := _facets(move_or_key)
	var out := 0.0
	for f in 4:
		out += FACET_WEIGHT[f] * minf(float(facets[f]), KNOWN)
	return clampf(out, 0.0, 1.0)


func familiarity() -> float:
	return 1.0 - exp(-float(bouts) / FAMILIARITY_BOUTS)


func edge(move_or_key: Variant) -> float:
	return clampf(read(move_or_key) + FAMILIARITY_EDGE * familiarity(), 0.0, 1.0)


func wear(move_or_key: Variant) -> float:
	var key := move_or_key as String if move_or_key is String else key_of(move_or_key as Dictionary)
	var uses := int((moves.get(key, {}) as Dictionary).get("uses", 0))
	return clampf(WEAR_PER_USE * maxi(0, uses - WEAR_FREE_USES), 0.0, WEAR_MAX)


## Strength the move's effects land with on the observer (1 = full surprise).
func brace(move_or_key: Variant) -> float:
	return clampf(1.0 - MAX_BRACE * edge(move_or_key) - wear(move_or_key), 1.0 - MAX_BRACE - WEAR_MAX, 1.0)


func break_speed(move_or_key: Variant) -> float:
	return 1.0 + BREAK_GAIN * edge(move_or_key)


func tell_shown(move_or_key: Variant) -> bool:
	return edge(move_or_key) >= TELL_AT


func counter_open(move_or_key: Variant) -> bool:
	return edge(move_or_key) >= COUNTER_AT


func dodge_widened(move_or_key: Variant) -> bool:
	return counter_open(move_or_key)


## True once anything at all is known of the subject.
func known_any() -> bool:
	for key: String in moves:
		if read(key) > 0.0:
			return true
	return false


## 0..1 the mean read of the moves seen (the dossier's "how well read").
func overall() -> float:
	if moves.is_empty():
		return 0.0
	var total := 0.0
	for key: String in moves:
		total += read(key)
	return total / moves.size()


## Keys of the moves seen, in the order first seen.
func move_keys() -> Array[String]:
	var out: Array[String] = []
	for key: String in moves:
		out.append(key)
	out.sort_custom(func(a: String, b: String) -> bool: return int(moves[a].order) < int(moves[b].order))
	return out


## The move dictionary stored for `key` (HatsuParts move).
func move_of(key: String) -> Dictionary:
	var e: Dictionary = moves.get(key, {})
	return HatsuParts.move_from_dict(e.get("move", {})) if not e.is_empty() else {}


# --- Words --------------------------------------------------------------------------------

## The text of facet `f` of `move` as far as it is known: the word when
## known, the word with "?" when glimpsed, "???" (an ink blot) otherwise.
func facet_text(move: Dictionary, f: int) -> String:
	var value := facet(move, f)
	if value < GLIMPSED:
		return "???"
	var word := full_text(move, f, conditions)
	return word if value >= KNOWN else word + "?"


## The plain truth of facet `f` (no knowledge applied).
static func full_text(move: Dictionary, f: int, condition_names: Array[String] = []) -> String:
	match f:
		Facet.CARRIER:
			return HatsuParts.part_name(HatsuParts.KIND_CARRIER, HatsuParts.carrier_of(move))
		Facet.EFFECTS:
			var verbs: Array[String] = []
			for e in HatsuParts.effects_of(move):
				var id := StringName(e.get("id", &""))
				verbs.append(EFFECT_VERBS.get(id, String(id)))
			return ", ".join(verbs) if not verbs.is_empty() else "nothing"
		Facet.TRIGGER:
			return HatsuParts.part_name(HatsuParts.KIND_TRIGGER, HatsuParts.trigger_of(move)).to_lower()
		Facet.CONDITIONS:
			return ", ".join(condition_names) if not condition_names.is_empty() else "no rules"
	return ""


## "Tether · binds · on press": the compact read over a target. Unknown parts
## stay "???"; empty when nothing at all is known.
func summary(move: Dictionary) -> String:
	if read(move) <= 0.0:
		return ""
	var parts: Array[String] = []
	for f: int in [Facet.CARRIER, Facet.EFFECTS, Facet.TRIGGER]:
		parts.append(facet_text(move, f))
	return " · ".join(parts)


## The counter a known move suggests ("step off the line"), "" if not known enough.
func counter_hint(move: Dictionary) -> String:
	if not tell_shown(move):
		return ""
	return counter_for(move)


static func counter_for(move: Dictionary) -> String:
	var trigger := HatsuParts.trigger_of(move)
	if COUNTERS.has(trigger) and trigger != &"press" and trigger != &"charge":
		return COUNTERS[trigger]
	for e in HatsuParts.effects_of(move):
		if StringName(e.get("id", &"")) in [&"bind", &"compel", &"seal"]:
			return COUNTERS[&"control"]
	match HatsuParts.reach(HatsuParts.carrier_of(move)):
		HatsuParts.Reach.RANGED: return COUNTERS[&"ranged"]
		HatsuParts.Reach.AREA: return COUNTERS[&"area"]
		HatsuParts.Reach.TRAP: return COUNTERS[&"trap"]
		HatsuParts.Reach.CONTROL: return COUNTERS[&"control"]
		HatsuParts.Reach.SELF: return COUNTERS[&"self"]
	return COUNTERS[&"touch"]


## Fills who the subject is (name, kanji, kind, ability, conditions, colour)
## from its design; the ability's name is only shown once something is known.
func describe(name_: String, kanji_: String, kind_: StringName, design: HatsuDesign = null, color_ := Color(0, 0, 0, 0)) -> void:
	display_name = name_
	kanji = kanji_
	kind = kind_
	if design:
		ability = design.ability_name
		conditions = condition_names(design)
	if color_.a > 0.0:
		color = color_


static func condition_names(design: HatsuDesign) -> Array[String]:
	var out: Array[String] = []
	if design == null:
		return out
	for c: Variant in design.conditions:
		var id := StringName(str((c as Dictionary).get("id", ""))) if c is Dictionary else StringName(str(c))
		var info: Dictionary = HatsuConditions.CATALOG.get(id, {})
		out.append(String(info.get("name", String(id).capitalize())))
	return out


# --- Saving ------------------------------------------------------------------------------

func _bound_moves() -> void:
	while moves.size() > MAX_MOVES:
		var oldest := ""
		var lowest := 1 << 30
		for key: String in moves:
			if int(moves[key].order) < lowest:
				lowest = int(moves[key].order)
				oldest = key
		moves.erase(oldest)


func to_dict() -> Dictionary:
	var plain_moves := {}
	for key: String in moves:
		var e: Dictionary = moves[key]
		plain_moves[key] = {"name": e.name, "move": e.move, "facets": (e.facets as Array).duplicate(),
			"seen": e.seen, "hits": e.hits, "order": e.order}
	return {"observer": observer, "subject": subject, "name": display_name, "kanji": kanji, "kind": String(kind),
		"ability": ability, "ability_kanji": ability_kanji, "color": color.to_html(), "conditions": conditions.duplicate(),
		"bouts": bouts, "moves": plain_moves, "tells": tells, "feints": feints, "stamp": stamp, "next": _order}


static func from_dict(d: Dictionary) -> HatsuKnowledge:
	var k := HatsuKnowledge.new(String(d.get("observer", "")), String(d.get("subject", "")))
	k.display_name = String(d.get("name", ""))
	k.kanji = String(d.get("kanji", ""))
	k.kind = StringName(String(d.get("kind", "")))
	k.ability = String(d.get("ability", ""))
	k.ability_kanji = String(d.get("ability_kanji", ""))
	var html := String(d.get("color", ""))
	k.color = Color.from_string(html, Color(0, 0, 0, 0)) if html != "" else Color(0, 0, 0, 0)
	for c: Variant in d.get("conditions", []):
		k.conditions.append(String(c))
	k.bouts = int(d.get("bouts", 0))
	k.tells = int(d.get("tells", 0))
	k.feints = int(d.get("feints", 0))
	k.stamp = int(d.get("stamp", 0))
	k._order = int(d.get("next", 0))
	var plain: Dictionary = d.get("moves", {})
	for key: String in plain:
		var e: Dictionary = plain[key]
		var facets: Array = []
		for f in 4:
			facets.append(clampf(float((e.get("facets", []) as Array)[f]) if f < (e.get("facets", []) as Array).size() else 0.0, 0.0, KNOWN))
		k.moves[key] = {"name": String(e.get("name", "")), "move": e.get("move", {}), "facets": facets,
			"seen": int(e.get("seen", 0)), "hits": int(e.get("hits", 0)), "uses": 0, "order": int(e.get("order", 0))}
		k._order = maxi(k._order, int(e.get("order", 0)) + 1)
	k._bound_moves()
	return k


## Every record: who knows what about whom. `shared()` is the game's; tests
## make their own. Kinds in TRANSIENT (other players) are kept for the
## session only: their names aren't stable between sessions.
class Book:
	extends RefCounted

	signal changed

	const PATH := "user://hatsu_knowledge.cfg"
	const MAX_RECORDS := 64
	const TRANSIENT: Array[StringName] = [&"peer"]
	## The local player's id as observer or subject.
	const YOU := "you"

	var records := {}
	var persist := false
	var path := PATH
	## One-off flags (Oboro's remark shown...).
	var flags := {}
	var _stamp := 0
	var _dirty := false

	static var _shared: Book

	static func shared() -> Book:
		if _shared == null:
			_shared = Book.new()
			var autotest := false
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--autotest="):
					autotest = true
			_shared.persist = not autotest and not OS.has_feature("editor_hint")
			if _shared.persist:
				_shared.load_file()
		return _shared

	static func key(observer: String, subject: String) -> String:
		return "%s|%s" % [observer, subject]

	## The record of what `observer` knows about `subject` (made if missing).
	func of(observer: String, subject: String) -> HatsuKnowledge:
		var k := key(observer, subject)
		var rec: HatsuKnowledge = records.get(k)
		if rec == null:
			rec = HatsuKnowledge.new(observer, subject)
			records[k] = rec
		touch(rec)
		_bound()
		return rec

	func find(observer: String, subject: String) -> HatsuKnowledge:
		return records.get(key(observer, subject))

	func touch(rec: HatsuKnowledge) -> void:
		_stamp += 1
		rec.stamp = _stamp
		_dirty = true

	## What `observer` knows, most recently touched first (subjects with
	## nothing known and no bout are left out).
	func subjects_of(observer: String) -> Array[HatsuKnowledge]:
		var out: Array[HatsuKnowledge] = []
		for k: String in records:
			var rec: HatsuKnowledge = records[k]
			if rec.observer == observer and (rec.known_any() or rec.bouts > 0):
				out.append(rec)
		out.sort_custom(func(a: HatsuKnowledge, b: HatsuKnowledge) -> bool: return a.stamp > b.stamp)
		return out

	func _bound() -> void:
		while records.size() > MAX_RECORDS:
			var oldest := ""
			var lowest := 1 << 62
			for k: String in records:
				var rec: HatsuKnowledge = records[k]
				if rec.stamp < lowest:
					lowest = rec.stamp
					oldest = k
			records.erase(oldest)

	func flag(id: String) -> bool:
		return bool(flags.get(id, false))

	func set_flag(id: String) -> void:
		flags[id] = true
		_dirty = true
		save()

	## Writes the file if anything changed (bout ends, a wanderer leaves).
	func save() -> void:
		changed.emit()
		if not persist or not _dirty:
			return
		_dirty = false
		var file := ConfigFile.new()
		var plain := {}
		for k: String in records:
			var rec: HatsuKnowledge = records[k]
			if rec.kind in TRANSIENT:
				continue
			plain[k] = rec.to_dict()
		file.set_value("knowledge", "records", plain)
		file.set_value("knowledge", "stamp", _stamp)
		file.set_value("knowledge", "flags", flags)
		file.save(path)

	func load_file() -> void:
		var file := ConfigFile.new()
		if file.load(path) != OK:
			return
		var plain: Dictionary = file.get_value("knowledge", "records", {})
		for k: String in plain:
			if plain[k] is Dictionary:
				records[k] = HatsuKnowledge.from_dict(plain[k])
		_stamp = int(file.get_value("knowledge", "stamp", records.size()))
		flags = file.get_value("knowledge", "flags", {})
		_bound()

	func clear() -> void:
		records.clear()
		flags.clear()
		_stamp = 0
		_dirty = true
		save()
