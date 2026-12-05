class_name KnowledgeWatch
extends RefCounted
## The information war of one bout, both ways (HatsuKnowledge): what the
## player learns of a sparring partner's Hatsu (Tsumugi, a wanderer, Oboro),
## and what the partner learns of the player's. Owned by SparringPartner,
## begun and ended with its bouts, stepped every frame of one.
##
## The player learns of the partner (record you = Book.of("you", id)):
## - a move going off (USED), at what the player can see of it: the cast's
##   cloak (OpponentHatsu.cloak, In) against the player's Gyo reading;
## - a move landing on them (HIT; hidden, only what it did is felt);
## - a spoken name in a tell (HEARD: the rule it is bound by);
## - Gyo on a move while it is out (the tell, lying armed, its carrier in
##   the world); a hidden trap found with Gyo becomes known.
## And it acts on them (OpponentHatsu calls factor_on_player / after_contact_on_player):
## a known move is braced against (HatsuKnowledge.brace), a dodge step is
## evasive for its whole length against it (dodge_widened; an unknown one
## only inside the step's own i-frames), a known hold is thrown off sooner
## (break_speed), and a trap they never knew was there lands +15 %.
##
## The partner learns of the player (record mine = Book.of(id, "you")) the
## same way through its own eyes and Gyo (its acuity is profile.learns): the
## player's casts against their In (the technique's concealment), contacts,
## Gyo on their carriers, their tells (ComposedHatsu tell_started if agent A
## provides it, else cast_pressed) and whether those came to anything (a
## feint teaches it to believe tells less). It answers with
## factor_on_partner_strike (Hatsu damage braced, or +15 % from an unknown
## trap), shortened holds, and the brain's tell reflex and choices.

## Seconds after a tell with nothing fired before it counts as a feint.
const FEINT_AFTER := 0.8
## A dodge step stays evasive this long after it ends against a known move.
const DODGE_GRACE := 0.1
## PlayerMoves.State values of a dodge (STEP, AIR_DASH). Kept as numbers:
## naming PlayerMoves would chain Player and the autoloads into the
## headless `-s` tests that load this.
const STEP_STATES: Array[int] = [1, 2]
## Effects whose time a known hold loses (divided by break_speed).
const HOLDS: Array[StringName] = [&"bind", &"seal", &"stun"]

var partner: Node3D
var book: HatsuKnowledge.Book
var you: HatsuKnowledge
var mine: HatsuKnowledge
var player: Node3D
var active := false
## The tell of the player's showing right now (-1 none), its age, and
## whether it was seen (visible to the partner).
var their_tell := -1
var their_tell_t := 0.0
## Seconds since the player last threw a blow or a cast (Seen.quiet).
var quiet := 0.0
## The player used their Hatsu this bout.
var shown_hatsu := false
## The last cast of theirs it couldn't read (In): suspicion fades.
var suspect := 0.0
## How well it knew the hold it is in (0..1, for break_hold).
var hold_known := 0.0
## Counts (tests, the post-bout card): known moves braced, steps that read a
## move, tells it answered, casts it read.
var braced := 0
var read_dodges := 0
var answered := 0
## Someone was read for the first time (KnowledgeWatch.first_read signal for UI).
signal read_happened(by_partner: bool)

var _tech: Object
var _player_traps := {}
var _player_armed := {}
var _step_t := -10.0
var _clock := 0.0
var _partner_tell: StringName = &""
var _partner_tell_cloaked := false


func bind(partner_: Node3D, book_: HatsuKnowledge.Book = null) -> void:
	partner = partner_
	book = book_ if book_ else HatsuKnowledge.Book.shared()


## A bout begins with `who`: the records, familiarity, the brain's view.
func begin(who: Node3D) -> void:
	end()
	if partner == null or who == null:
		return
	if book == null:
		book = HatsuKnowledge.Book.shared()
	player = who
	var id := String(partner.call(&"knowledge_id"))
	var hatsu: OpponentHatsu = partner.get(&"hatsu")
	you = book.of(HatsuKnowledge.Book.YOU, id)
	you.describe(String(partner.get(&"display_name")), String(partner.get(&"display_kanji")),
		partner.call(&"knowledge_kind"), hatsu.design if hatsu else null, _color_of(hatsu.design if hatsu else null))
	if hatsu:
		you.ability_kanji = hatsu.ability_kanji()
	you.start_bout()
	mine = book.of(id, HatsuKnowledge.Book.YOU)
	var their_design: HatsuDesign = _their_design()
	mine.describe("You", "汝", &"player", their_design, _color_of(their_design))
	var profile: OpponentTier.Profile = partner.get(&"profile")
	mine.acuity = profile.learns if profile else 1.0
	mine.start_bout()
	var brain: OpponentBrain = partner.get(&"brain")
	if brain:
		brain.knowledge = mine
		brain.shown = you
	if hatsu:
		_link(hatsu, &"move_fired", _on_partner_fired)
		_link(hatsu, &"armed_changed", _on_partner_armed)
	their_tell = -1
	quiet = 0.0
	shown_hatsu = false
	suspect = 0.0
	braced = 0
	read_dodges = 0
	answered = 0
	_player_traps.clear()
	_player_armed.clear()
	active = true


## The bout is over: let go of every signal, write the book.
func end() -> void:
	if partner:
		var hatsu: Object = partner.get(&"hatsu")
		if hatsu:
			_unlink(hatsu, &"move_fired", _on_partner_fired)
			_unlink(hatsu, &"armed_changed", _on_partner_armed)
	_watch_technique(null)
	if active and book:
		book.save()
	active = false


static func _link(o: Object, sig: StringName, c: Callable) -> void:
	if o and o.has_signal(sig) and not o.is_connected(sig, c):
		o.connect(sig, c)


static func _unlink(o: Object, sig: StringName, c: Callable) -> void:
	if o and is_instance_valid(o) and o.has_signal(sig) and o.is_connected(sig, c):
		o.disconnect(sig, c)


## The Hatsu's colour (HatsuTint: chosen, or derived from its parts).
static func _color_of(design: HatsuDesign) -> Color:
	return HatsuTint.of_design(design) if design else Color(0, 0, 0, 0)


func _their_nen() -> Object:
	return player.get(&"nen") if player and is_instance_valid(player) else null


func _their_design() -> HatsuDesign:
	var nen := _their_nen()
	var d: Variant = nen.get(&"design") if nen else null
	return d as HatsuDesign if d is HatsuDesign else null


func _their_moves() -> Array:
	if _tech and is_instance_valid(_tech) and _tech.has_method(&"moves"):
		return _tech.call(&"moves")
	return []


# --- Eyes -------------------------------------------------------------------------------

func _distance() -> float:
	if player == null or not is_instance_valid(player) or partner == null:
		return 99.0
	var d := player.global_position - partner.global_position
	d.y = 0.0
	return d.length()


## How strongly the player reads the partner with Gyo right now (0..1).
func player_reading() -> float:
	var nen := _their_nen()
	if nen == null:
		return 0.0
	var flow: AuraFlow = nen.get(&"flow")
	var aura: AuraState = nen.get(&"aura")
	if flow == null or aura == null:
		return 0.0
	return GyoReading.at(flow.gyo_strength, aura.stats.gyo_clarity, _distance())


## How strongly the partner reads the player with Gyo right now (0..1).
func partner_reading() -> float:
	var flow: AuraFlow = partner.get(&"flow")
	var stats: NenStats = partner.get(&"stats")
	if flow == null or stats == null:
		return 0.0
	return GyoReading.at(flow.gyo_strength, stats.gyo_clarity, _distance())


## How much of the partner's casts the player sees (the cast's cloak vs their Gyo).
func vis_of_partner() -> float:
	var hatsu: OpponentHatsu = partner.get(&"hatsu")
	return InVeil.visibility(hatsu.cloak if hatsu else 0.0, player_reading())


## How much of the player's casts the partner sees (their In vs its Gyo).
func vis_of_player() -> float:
	var hidden := 0.0
	if _tech and is_instance_valid(_tech) and "concealment" in _tech:
		hidden = float(_tech.get(&"concealment"))
	return InVeil.visibility(hidden, partner_reading())


# --- Every frame --------------------------------------------------------------------------

func step(delta: float) -> void:
	if not active or player == null or not is_instance_valid(player):
		return
	_clock += delta
	var nen := _their_nen()
	_watch_technique(nen.get(&"hatsu") if nen else null)
	var combat: Object = player.get(&"combat")
	var busy := combat != null and bool(combat.get(&"striking"))
	quiet = 0.0 if busy else quiet + delta
	suspect = maxf(0.0, suspect - delta * 0.15)
	var moves: Object = player.get(&"moves")
	if moves and int(moves.get(&"state")) in STEP_STATES:
		_step_t = _clock
	if their_tell >= 0:
		their_tell_t += delta
		if their_tell_t > FEINT_AFTER:
			mine.tell_seen(true) # Nothing came of it: a feint.
			their_tell = -1
	_read_partner(delta)
	_read_player(delta)


## The player's Gyo on the partner's moves while they are out, and on its traps.
func _read_partner(delta: float) -> void:
	var hatsu: OpponentHatsu = partner.get(&"hatsu")
	if hatsu == null or hatsu.design == null:
		return
	var reading := player_reading()
	if reading < 0.05:
		return
	var vis := InVeil.visibility(hatsu.cloak, reading)
	for i in hatsu.design.moves.size():
		var id := hatsu.id_at(i)
		var out := hatsu.is_out(id) or hatsu.is_armed(id) or (_partner_tell == id) or hatsu.trap_live(i)
		if not out:
			continue
		if you.gyo_read(hatsu.design.moves[i], delta, reading, vis):
			read_happened.emit(false)
		if hatsu.trap_live(i) and vis >= HatsuKnowledge.HIDDEN_BELOW:
			you.trap_spotted(hatsu.trap_ids[i])


## The partner's Gyo on the player's moves while they are out, and their traps.
func _read_player(delta: float) -> void:
	var list := _their_moves()
	if list.is_empty() or _tech == null:
		return
	for i in list.size():
		var armed := _tech.has_method(&"is_armed") and bool(_tech.call(&"is_armed", i))
		var was: bool = _player_armed.get(i, false)
		if armed and not was and _is_trap(list[i]):
			_new_player_trap(i)
		_player_armed[i] = armed
	var reading := partner_reading()
	if reading < 0.05:
		return
	var vis := vis_of_player()
	for i in list.size():
		var c: Variant = _tech.call(&"carrier_of_move", i) if _tech.has_method(&"carrier_of_move") else null
		var out := (c is HatsuCarrier and (c as HatsuCarrier).is_active()) or bool(_player_armed.get(i, false))
		if not out:
			continue
		mine.gyo_read(list[i], delta, reading, vis)
		if _player_traps.has(i) and vis >= HatsuKnowledge.HIDDEN_BELOW:
			mine.trap_spotted(int(_player_traps[i]))


static func _is_trap(move: Dictionary) -> bool:
	return HatsuParts.trigger_of(move) in [&"on_hit", &"after_strike", &"proximity", &"delay"] \
		or HatsuParts.reach(HatsuParts.carrier_of(move)) == HatsuParts.Reach.TRAP


func _new_player_trap(i: int) -> void:
	var id := (hash(str(i, ":", _clock)) & 0x7fffffff)
	_player_traps[i] = id
	mine.trap_set(id, vis_of_player())
	if vis_of_player() < HatsuKnowledge.HIDDEN_BELOW:
		suspect = 1.0 # Something was done that it couldn't see.


# --- The player's technique ------------------------------------------------------------------

func _watch_technique(t: Variant) -> void:
	var tech: Object = t as Object if t is Object and is_instance_valid(t) else null
	if tech == _tech:
		return
	if _tech and is_instance_valid(_tech):
		for pair: Array in _tech_hooks():
			_unlink(_tech, pair[0], pair[1])
	_tech = tech
	if _tech:
		for pair: Array in _tech_hooks():
			_link(_tech, pair[0], pair[1])
	if mine and _tech:
		var d := _their_design()
		mine.conditions = HatsuKnowledge.condition_names(d)


func _tech_hooks() -> Array:
	# tell_started (agent A's cast tell, if present) is preferred over
	# cast_pressed; both lead to the same reading of the tell.
	return [[&"move_fired", _on_player_fired], [&"contact_made", _on_player_contact],
		[&"tell_started", _on_player_tell], [&"cast_pressed", _on_player_pressed]]


func _on_player_pressed(index: int) -> void:
	if _tech and _tech.has_signal(&"tell_started"):
		return # The proper tell signal will come.
	_on_player_tell(index)


## A tell of the player's began (`args`: index first; A's signal may carry
## more, e.g. seconds and whether it is a feint, which it can't know).
func _on_player_tell(index: int, _a: Variant = null, _b: Variant = null) -> void:
	if not active:
		return
	quiet = 0.0
	if vis_of_player() < HatsuKnowledge.HIDDEN_BELOW:
		suspect = 1.0 # A cast it can't see: look with Gyo.
		return
	their_tell = index
	their_tell_t = 0.0
	if partner.has_method(&"on_their_tell"):
		partner.call(&"on_their_tell", index)


func _on_player_fired(index: int) -> void:
	if not active:
		return
	quiet = 0.0
	shown_hatsu = true
	var list := _their_moves()
	if index < 0 or index >= list.size():
		return
	var vis := vis_of_player()
	if their_tell == index:
		mine.tell_seen(false)
		their_tell = -1
	if vis < HatsuKnowledge.HIDDEN_BELOW:
		suspect = 1.0
	mine.observe(list[index], HatsuKnowledge.Seen.USED, vis)
	if _is_trap(list[index]) and HatsuParts.trigger_of(list[index]) in [&"proximity", &"delay"] \
			or HatsuParts.reach(HatsuParts.carrier_of(list[index])) == HatsuParts.Reach.TRAP:
		_new_player_trap(index)


## The player's move reached the partner (effects applied already): learn
## it, and throw off a known hold sooner.
func _on_player_contact(contact: HatsuContact, index: int) -> void:
	if not active or contact == null or contact.target != partner:
		return
	var list := _their_moves()
	if index < 0 or index >= list.size():
		return
	var move: Dictionary = list[index]
	var profile: OpponentTier.Profile = partner.get(&"profile")
	var counters := profile.counters_known if profile else 0.0
	var speed := 1.0 + (mine.break_speed(move) - 1.0) * counters
	var fx := NenEffects.find(partner)
	if fx and speed > 1.001:
		for id: StringName in HOLDS:
			if fx.has(id) and fx.source_of(id) == player and fx.active.has(id):
				fx.active[id]["left"] = float(fx.active[id].get("left", 0.0)) / speed
	hold_known = mine.edge(move) if HatsuParts.has_effect(move, &"bind") or HatsuParts.has_effect(move, &"compel") else hold_known
	if contact.first:
		mine.observe(move, HatsuKnowledge.Seen.HIT, vis_of_player())
		if _player_traps.has(index):
			mine.trap_gone(int(_player_traps[index]))
			_player_traps.erase(index)


## Damage share a Hatsu blow of the player's lands with on the partner:
## braced if it knows the move (by its counters), +15 % from a trap it never
## knew was there. 1 for anything else.
func factor_on_partner_strike(strike: Strike) -> float:
	if not active or strike == null or strike.move != null or strike.attacker != player or strike.caption == "":
		return 1.0
	var list := _their_moves()
	for i in list.size():
		if HatsuParts.move_name(list[i]).to_upper() != strike.caption:
			continue
		var profile: OpponentTier.Profile = partner.get(&"profile")
		var counters := profile.counters_known if profile else 0.0
		var f := 1.0 - (1.0 - mine.brace(list[i])) * counters
		if _player_traps.has(i):
			f *= mine.trap_factor(int(_player_traps[i]))
		if f < 0.97:
			braced += 1
			read_happened.emit(true)
		return f
	return 1.0


# --- The partner's Hatsu, as the player meets it ----------------------------------------------

func _on_partner_fired(index: int) -> void:
	if not active:
		return
	var hatsu: OpponentHatsu = partner.get(&"hatsu")
	if hatsu == null or hatsu.design == null or index >= hatsu.design.moves.size():
		return
	var vis := vis_of_partner()
	if you.observe(hatsu.design.moves[index], HatsuKnowledge.Seen.USED, vis):
		read_happened.emit(false)
	if hatsu.is_trap(index) and not hatsu.is_armed(hatsu.id_at(index)):
		you.trap_set(hatsu.trap_ids[index], vis)


func _on_partner_armed(index: int, on: bool) -> void:
	if not active or not on:
		return
	var hatsu: OpponentHatsu = partner.get(&"hatsu")
	if hatsu and index < hatsu.trap_ids.size():
		you.trap_set(hatsu.trap_ids[index], vis_of_partner())


## The partner began a tell (its own Hatsu: the name, the two fingers).
func partner_tell_started(id: StringName, cloaked: bool) -> void:
	_partner_tell = id
	_partner_tell_cloaked = cloaked


## The tell ended: `fired` false if it was broken off (a feint, a blow).
## A voiced tell gives its rule away whether or not In hides the rest.
func partner_tell_ended(fired: bool, said: float) -> void:
	var id := _partner_tell
	_partner_tell = &""
	if not active or id == &"":
		return
	var hatsu: OpponentHatsu = partner.get(&"hatsu")
	if hatsu == null:
		return
	var move := hatsu.move_of(id)
	if move.is_empty():
		return
	var seen := vis_of_partner() >= HatsuKnowledge.HIDDEN_BELOW
	if seen or hatsu.voiced():
		you.tell_seen(not fired)
	if hatsu.voiced() and said > 0.5 and not hatsu.design.conditions.is_empty():
		you.observe(move, HatsuKnowledge.Seen.HEARD)


## The move the partner is winding up right now ({} none).
func partner_telling() -> StringName:
	return _partner_tell


## Strength the partner's move `index` lands with on the player (0 =
## stepped clear of it): the player's brace, +15 % from an unknown trap.
func factor_on_player(contact: HatsuContact, index: int) -> float:
	if not active or contact == null or contact.target != player:
		return 1.0
	var hatsu: OpponentHatsu = partner.get(&"hatsu")
	if hatsu == null or hatsu.design == null or index >= hatsu.design.moves.size():
		return 1.0
	var move: Dictionary = hatsu.design.moves[index]
	var moves: Object = player.get(&"moves")
	if moves:
		var core := moves.has_method(&"invulnerable") and bool(moves.call(&"invulnerable"))
		var stepping := _clock - _step_t <= DODGE_GRACE
		if core or (stepping and you.dodge_widened(move)):
			if contact.first:
				read_dodges += 1 if not core else 0
				NenEffectCaption.spawn(player, player.global_position + Vector3.UP * 2.0, "READ", Color(0.85, 0.92, 1.0))
			return 0.0
	var f := you.brace(move)
	if hatsu.is_trap(index) and index < hatsu.trap_ids.size():
		var trap := hatsu.trap_ids[index]
		f *= you.trap_factor(trap)
		if contact.first:
			you.trap_gone(trap)
	return f


## After the partner's move landed on the player: learn it, and a known
## hold is thrown off sooner (its time divided by break_speed).
func after_contact_on_player(contact: HatsuContact, index: int) -> void:
	if not active or contact == null or contact.target != player:
		return
	var hatsu: OpponentHatsu = partner.get(&"hatsu")
	if hatsu == null or hatsu.design == null or index >= hatsu.design.moves.size():
		return
	var move: Dictionary = hatsu.design.moves[index]
	var speed := you.break_speed(move)
	var fx := NenEffects.find(player)
	if fx and speed > 1.001:
		for id: StringName in HOLDS:
			if fx.has(id) and fx.source_of(id) == partner and fx.active.has(id):
				fx.active[id]["left"] = float(fx.active[id].get("left", 0.0)) / speed
	if contact.first and you.observe(move, HatsuKnowledge.Seen.HIT, vis_of_partner()):
		read_happened.emit(false)


## How well the player knows each of the partner's moves (Own.hatsu_known)
## and whose tell they'd recognise (Own.hatsu_tell_known).
func fill_own(own: OpponentBrain.Own) -> void:
	var hatsu: OpponentHatsu = partner.get(&"hatsu")
	if hatsu == null or hatsu.design == null:
		return
	own.hatsu_best = hatsu.strongest()
	if you == null:
		return
	for i in hatsu.design.moves.size():
		var id := hatsu.id_at(i)
		own.hatsu_known[id] = you.edge(hatsu.design.moves[i])
		own.hatsu_tell_known[id] = you.tell_shown(hatsu.design.moves[i])


## What it reads of the player's casts for its brain (Seen).
func fill_seen(seen: OpponentBrain.Seen) -> void:
	if not active:
		return
	seen.quiet = quiet
	seen.shown_hatsu = shown_hatsu
	seen.suspect = maxf(suspect, 1.0 if mine.unknown_traps() > 0 else 0.0)
	var list := _their_moves()
	if their_tell >= 0 and their_tell < list.size():
		seen.their_tell = true
		seen.their_tell_move = list[their_tell]
		seen.their_tell_known = mine.edge(list[their_tell])
	var charging := _tech != null and is_instance_valid(_tech) and "charge" in _tech and float(_tech.get(&"charge")) > 0.05
	seen.committed = seen.recovering or seen.whiffed or seen.guard_broken or their_tell >= 0 or charging
