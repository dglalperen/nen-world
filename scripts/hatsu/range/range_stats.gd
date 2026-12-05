class_name HatsuRangeStats
extends RefCounted
## The numbers behind the Hatsu range's readout (HatsuRangeReadout), kept as
## plain data so tests/test_hatsu_range.gd can check the arithmetic headless.
## HatsuRange feeds it from the live signals; nothing here reads the scene.
##
## - A cast (`cast`): the move, its trigger, the AP it took (the lump the
##   carrier spent, ComposedHatsu.last_cost, plus what gathering a charge
##   cost before it, plus its upkeep while it stays out: `add_ap`), whether
##   it went out hidden by In, and when it first reached something.
## - A contact (`contact`): who it reached, the damage dealt, the effects
##   laid with their level and how long each really held on the body (an
##   effect can be cut short by diminishing returns or thrown off), and how
##   far the body was knocked. A lasting carrier (a field, a chain) touches
##   many times: touches of the same cast on the same body within MERGE_GAP
##   are one contact, its damage adding up.
## - The session: casts, hits (casts that reached someone other than the
##   caster), damage, AP, damage per AP, and how many casts were hidden.

## Casts kept for the readout's list (newest last).
const HISTORY := 6
## A cast waits this long (s) for its first contact; after it, a contact of
## that move belongs to no cast (a mine lying for minutes still counts).
const CONTACT_WINDOW := 120.0
## Touches of one cast on one body this close together (s) are one contact.
const MERGE_GAP := 0.75
## Below this concealment a cast was seen.
const HIDDEN_FROM := 0.05

var casts: Array[Dictionary] = []
var last_contact: Dictionary = {}
var totals := {}
## AP spent gathering a charge (or before a cast goes off), owed to the next cast.
var _gather := 0.0
var _gathering := false
var _next_id := 1


func _init() -> void:
	reset()


## Clears everything (the readout's reset key, a new session).
func reset() -> void:
	casts.clear()
	last_contact = {}
	totals = {"casts": 0, "hits": 0, "contacts": 0, "damage": 0.0, "ap": 0.0, "hidden": 0, "seen": 0}
	_gather = 0.0
	_gathering = false


## A move's input went down: what it costs from now until it goes off is
## gathering, counted to that cast.
func press() -> void:
	_gathering = true


## AP spent by the Hatsu over a frame (upkeep, a charge gathering): to the
## gather while a press waits to go off, else to the newest cast.
func add_ap(amount: float) -> void:
	if amount <= 0.0:
		return
	totals.ap = float(totals.ap) + amount
	if _gathering or casts.is_empty():
		_gather += amount
		return
	var newest: Dictionary = casts[casts.size() - 1]
	newest.upkeep = float(newest.upkeep) + amount


## More of the price of the newest cast of move `index`, paid after it went
## off (a tapped shot's snap on release).
func add_lump(index: int, amount: float) -> void:
	if amount <= 0.0:
		return
	for i in range(casts.size() - 1, -1, -1):
		var rec: Dictionary = casts[i]
		if int(rec.index) == index:
			rec.lump = float(rec.lump) + amount
			totals.ap = float(totals.ap) + amount
			return


## A move went off. `lump`: the AP its carrier took at once (with In's extra);
## `hidden`: the concealment it went out under (0 = seen). Returns the record.
func cast(index: int, move_name: String, trigger: String, lump: float, hidden: float, now: float) -> Dictionary:
	var rec := {
		"id": _next_id, "index": index, "name": move_name, "trigger": trigger,
		"lump": maxf(lump, 0.0), "gather": _gather, "upkeep": 0.0,
		"hidden": clampf(hidden, 0.0, 1.0), "at": now, "contact_time": -1.0, "hit": false,
		"damage": 0.0,
	}
	_next_id += 1
	totals.ap = float(totals.ap) + rec.lump
	_gather = 0.0
	_gathering = false
	totals.casts = int(totals.casts) + 1
	if float(rec.hidden) >= HIDDEN_FROM:
		totals.hidden = int(totals.hidden) + 1
	else:
		totals.seen = int(totals.seen) + 1
	casts.append(rec)
	while casts.size() > HISTORY:
		casts.pop_front()
	return rec


## All the AP a cast took so far (lump + gather + upkeep).
static func ap_of(rec: Dictionary) -> float:
	return float(rec.get("lump", 0.0)) + float(rec.get("gather", 0.0)) + float(rec.get("upkeep", 0.0))


## True if the cast went out hidden by In.
static func was_hidden(rec: Dictionary) -> bool:
	return float(rec.get("hidden", 0.0)) >= HIDDEN_FROM


## The newest cast of move `index` still waiting or reaching ({} if none).
func cast_of(index: int, now: float) -> Dictionary:
	for i in range(casts.size() - 1, -1, -1):
		var rec: Dictionary = casts[i]
		if int(rec.index) == index and now - float(rec.at) <= CONTACT_WINDOW:
			return rec
	return {}


## Move `index` reached `target_key` (a body; `target_name` for the readout).
## `on_self`: the caster's own body (a shield, a mend). `damage` dealt by
## this touch. Returns the contact record (merged into the last one if it is
## the same cast on the same body a moment later).
func contact(index: int, target_key: int, target_name: String, on_self: bool, damage: float, now: float) -> Dictionary:
	var rec := cast_of(index, now)
	var cast_id := int(rec.get("id", 0))
	if not rec.is_empty():
		if float(rec.contact_time) < 0.0:
			rec.contact_time = maxf(0.0, now - float(rec.at))
		if not on_self and not bool(rec.hit):
			rec.hit = true
			totals.hits = int(totals.hits) + 1
		rec.damage = float(rec.damage) + maxf(damage, 0.0)
	totals.damage = float(totals.damage) + maxf(damage, 0.0)
	var same := not last_contact.is_empty() and int(last_contact.cast_id) == cast_id and cast_id != 0 \
		and int(last_contact.target_key) == target_key and now - float(last_contact.last) <= MERGE_GAP
	if same:
		last_contact.damage = float(last_contact.damage) + maxf(damage, 0.0)
		last_contact.last = now
		last_contact.touches = int(last_contact.touches) + 1
		return last_contact
	totals.contacts = int(totals.contacts) + 1
	last_contact = {
		"cast_id": cast_id, "move": String(rec.get("name", "")), "target_key": target_key, "target": target_name,
		"on_self": on_self, "damage": maxf(damage, 0.0), "at": now, "last": now, "touches": 1,
		"effects": [], "knockback": -1.0,
	}
	return last_contact


## Damage that landed later on a body the Hatsu still holds (barbs, a pact's
## toll): to the session and to `contact` if it is still the one shown.
func add_damage(contact_rec: Dictionary, damage: float) -> void:
	if damage <= 0.0:
		return
	totals.damage = float(totals.damage) + damage
	if not contact_rec.is_empty():
		contact_rec.damage = float(contact_rec.damage) + damage


## A lasting effect `id` at `level` (0..2, HatsuParts.LEVEL_NAMES) took hold
## from `contact` at `now`, expected to last `expected` s. Returns its entry
## (kept by HatsuRange to close it when the body's NenEffects ends it).
func effect_on(contact_rec: Dictionary, id: StringName, level: int, expected: float, now: float) -> Dictionary:
	var entry := {"id": id, "level": level, "start": now, "end": -1.0, "expected": maxf(expected, 0.0), "lasting": true}
	if not contact_rec.is_empty():
		(contact_rec.effects as Array).append(entry)
	return entry


## A one-off effect (impact, a shove, an exchange) in `contact`: listed, no time.
func effect_once(contact_rec: Dictionary, id: StringName, level: int, now: float) -> void:
	if contact_rec.is_empty():
		return
	for e: Dictionary in contact_rec.effects:
		if e.id == id:
			return
	(contact_rec.effects as Array).append({"id": id, "level": level, "start": now, "end": now, "expected": 0.0, "lasting": false})


## The effect let go at `now`.
static func effect_off(entry: Dictionary, now: float) -> void:
	if float(entry.get("end", -1.0)) < 0.0:
		entry.end = maxf(now, float(entry.start))


## How long the effect held (so far, if it still holds).
static func held(entry: Dictionary, now: float) -> float:
	var end := float(entry.get("end", -1.0))
	return (end if end >= 0.0 else now) - float(entry.get("start", now))


## The furthest the body was knocked from where the contact found it (m).
static func knocked(contact_rec: Dictionary, distance: float) -> void:
	if contact_rec.is_empty():
		return
	contact_rec.knockback = maxf(float(contact_rec.get("knockback", -1.0)), distance)


## Damage per AP over the session (0 before any AP is spent).
func damage_per_ap() -> float:
	var ap := float(totals.ap)
	return float(totals.damage) / ap if ap > 0.01 else 0.0


## Share of casts that reached someone other than the caster.
func hit_rate() -> float:
	var n := int(totals.casts)
	return float(totals.hits) / n if n > 0 else 0.0
