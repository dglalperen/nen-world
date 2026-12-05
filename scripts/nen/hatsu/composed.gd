extends HatsuTechnique
## A Hatsu composed from parts (HatsuParts): 1..3 moves, each a carrier
## (how it reaches: a shot, a chain, a field, the body...), a property, its
## effects and a trigger. NenController makes this technique for the
## category of a composed design (HatsuDesign.is_composed()).
##
## Every move gets its own carrier, made from
## res://scripts/hatsu/compose/carriers/<carrier>.gd (a HatsuCarrier). Only the
## selected move hears the hatsu input; carriers already out in the world
## (a chain still latched, a mine lying armed) keep running when another move
## is selected, and moves left armed stay armed.
##
## Triggers (HatsuParts.TRIGGERS):
## - press: the input goes straight to the carrier: begin(1) on press, hold()
##   while held, release() on release. The carrier decides whether a second
##   press while it is out does something (set off a mine, let a chain go).
## - charge: held, the aura gathers on the hands (a visible gather, the
##   body settling over it); let go and the carrier gets begin(charge 0..1,
##   eased) followed at once by release(). Let go too early and it fizzles.
## - after_strike: a press arms it (a little aura held in the fists); the
##   next blow of yours that lands sets it off (begin(1), release()). The
##   struck body is in the carrier's meta "trigger_target".
## - on_hit: a press arms it; the next blow you take sets it off (the
##   nearest body in front of you is "trigger_target").
## - proximity: on a carrier that waits by itself (the body-side ones,
##   BtCarrier; a mine, armed by nature) a press sets the carrier out
##   (begin(1), release()) and it waits for someone to come close. On the
##   Emission and Conjuration shapes that don't (HatsuParts.SET_TRAPS: a
##   pillar, slab, field, cord, rampart) a press SETS the move instead: a
##   faint mark of aura (HatsuSetTrap) left lying at the aim, or round the
##   user for a shape anchored on the body. When someone other than the user
##   comes within its radius the carrier gets begin(1), release() with the
##   aim held on them (or on the mark: see _aim_trap). One per move; a
##   second press stands it down; it thins away after SET_TRAP_LIFE, or
##   comes undone if the user wanders out of its reach.
## - delay: a press lights a fuse (HatsuParts.delay_seconds); when it burns
##   down the carrier gets begin(1), release().
## Pressing again while armed / while a fuse burns stands it down.
##
## Casting in a fight (direct casting): every move has its own input, so a
## move is one press, not "choose, then use". NenController routes keys
## 1..3 (and on a pad: hold the hatsu button, then strike / kick / step) to
## cast_press(index) / cast_release(index); the hatsu input itself (V, a tap
## of d-pad left) uses the selected move, which is simply the last one used
## (the HUD and multiplayer still read move_index). Guard + hatsu still
## steps to the next move without using it (select_move, which also shows
## the move's name).
##
## Snappy, and fair to read:
## - A press that can't start yet waits in a buffer (HatsuParts.CAST_BUFFER,
##   longer while held): mid-strike, stunned, or while the carrier cools
##   down (HatsuCarrier.ready_in).
## - Strikes and Hatsu chain by the strike's own rules (PlayerCombat
##   .hatsu_window): a strike that landed is cut into the cast once its
##   active frames are over; a whiff waits for CHAIN_AT of its recovery.
##   After a cast the body's blows wait out a short follow-through
##   (HatsuParts.cast_recovery), ended at once when the cast reaches
##   someone: Hatsu into a strike, on hit.
## - Every cast has a tell (HatsuParts.cast_tell): a flick of the hands and
##   a puff of aura on them, broad for a novice and a blink for a master.
##   Under In the tell and the carrier are cloaked like the rest (only Gyo
##   reads them) and the cast costs HatsuParts.in_cast_cost on top.
## - Casts aim at the lock-on target; without one at the crosshair, bent
##   toward a body close to it (HatsuParts.aim_assist; an aim override on
##   the local player, HatsuCarrier.set_aim_override).
##
## The fundamentals feed the Hatsu (fundamentals()): the Ryu split times
## Ryu skill powers offence effects or shields and holds
## (HatsuParts.ryu_gain), Shu skill strengthens conjured carriers
## (HatsuParts.shu_gain), mastery speeds the carrier's own windup
## (HatsuCarrier.tempo), steadies aim, cheapens the cast and lets a tapped
## Charged move snap out (HatsuParts.snap_charge).
##
## What a carrier reaches goes to HatsuEffects.apply with the move's
## potencies (HatsuParts.move_potencies), then HatsuProperty.apply_contact.
##
## Mastery (round 3): every move is performed at the user's mastery of it
## (NenProgress.move_mastery; MASTERY_BASE for users without progress, such
## as Tsumugi): its potencies, the carrier's steadiness, AP (lump costs are
## metered around every carrier call, upkeep through drain_per_second), the
## speed of a charge, and past "skilled" a refined copy of the move
## (HatsuParts.refined_move) for its carrier. Contacts that matter are
## reported back (NenController.report_hatsu_move), so the move grows.

signal move_changed(index: int, move: Dictionary)
## A move went off (its carrier began), for the HUD and tests.
signal move_fired(index: int)
## A carrier reached something; the effects have been applied.
signal contact_made(contact: HatsuContact, index: int)
## Multiplayer (scripts/net/net_hatsu.gd): a use the owner's puppets replay
## with remote_drive(). `kind`: &"press", &"release" (amount = charge),
## &"go" (a carrier set off: amount, trigger target), &"select", &"cancel",
## &"feint" (only the tell, no carrier).
signal net_used(kind: StringName, index: int, amount: float, target: Node3D)
## The input for move `index` went down (a slot of the HUD's Hatsu bar
## flashes), whether it starts now or waits in the buffer.
signal cast_pressed(index: int)
## A cast tell of move `index` began, `seconds` long (HatsuParts.cast_tell):
## on a real cast as it goes off, or alone for a feint (`feint` true, and no
## move_fired follows). Readers of the user (KnowledgeWatch) learn from it;
## an observer can't tell the two apart from the tell itself.
signal tell_started(index: int, seconds: float, feint: bool)

## Multiplayer hook (set by scripts/net/net_hatsu.gd): called for every
## contact before its effects apply; returning true takes it over (a puppet's
## carriers only show, a contact on another player is applied on their
## machine). Unset offline.
static var net_contact_hook: Callable

## A press shorter than this is a tap (s).
const TAP_TIME := 0.24
## Seconds to a full charge at middling gathering and full affinity.
const CHARGE_TIME := 1.2
## Below this a charge fizzles in the hands.
const MIN_CHARGE := 0.1
## AP per second while charging (paid as it builds), and to hold it full.
## 6.5 (was 9): at 9 the charge trigger lost lift in the duel sim on every
## carrier; the gather still costs more than an instant press.
const CHARGE_COST := 6.5
const CHARGE_HOLD_COST := 1.0
## AP per second while a move lies armed (after_strike, on_hit).
const ARMED_DRAIN := 0.7
## A landed blow counts for Follow-through if a strike started this recently (s).
const STRIKE_WINDOW := 1.2
## How long the move's name shows after a switch (s).
const BANNER_TIME := 1.7
## How far in front a Riposte looks for who struck (m).
const RIPOSTE_REACH := 3.0
## Seconds a short message stays on the status line.
const FLASH_TIME := 1.6
## Mastery training: seconds a one-off contact counts for, and how soon the
## same move on the same body counts again (no farming a lingering hit).
const CONTACT_SECONDS := 1.2
const RETRAIN_GAP := 0.6

## Index of the selected move.
var move_index := 0
## Contacts made since the design was applied (tests, HUD).
var contacts_made := 0

## Per move: its carrier (null until made or if it can't be), why it can't
## be made, armed state and fuse.
var _carriers: Array = []
var _missing: Array[String] = []
var _armed: Array[bool] = []
var _fuse: Array[float] = []
## Per move: it went off later than its press and still owes Spent Nodes.
var _cost_owed: Array[bool] = []
## Per move: the set trap lying in wait for it (HatsuSetTrap), or null.
var _set: Array = []
## A set trap going off holds the aim on its mark (or on whoever stepped in)
## for this long, so a shape that reads the aim a moment after begin() (a
## cord thrown after its wind) still goes there; then the aim the user had
## before (their own, a net puppet's, an AI's) comes back.
const TRAP_AIM_HOLD := 0.6
var _trap_aim := Callable(self, "_aim_at_trap")
var _trap_aim_prev := Callable()
var _trap_aim_point := Vector3.ZERO
var _trap_aim_body: Node3D
var _trap_aim_feet := false
var _trap_aim_left := 0.0
## A puppet's set trap the owner never lifted (a lost word) goes after this
## much longer than its life.
const REMOTE_SET_GRACE := 3.0
## The move the current press started (until its release).
var _pressed_move := -1
## The press went straight to a carrier (press trigger): which move.
var _input_move := -1
var _charging := false
var _charge := 0.0
var _charge_move := -1
var _charge_full_noted := false
## This press was a move switch: hold and release don't reach anything.
var _swallow := false
var _press_msec := 0
var _since_strike_start := INF
## Casting in a fight (see the header).
## Per move: AP its last use took (-1 until used), for the HUD.
var last_cost: Array[float] = []
## A press waiting to start: {"index", "age", "released"} (empty when none).
var _buffer := {}
## Seconds of the cast tell left, its length, and its eased pose weight.
var _tell_left := 0.0
var _tell_time := 0.2
var _w_tell := 0.0
## The move whose colour the running tell wears.
var _tell_index := -1
## Feints made (for tests and logs).
var feints := 0
## 0..1 how hidden by In the last cast was (the HUD's "hidden" mark), and
## seconds since it went off.
var last_cast_hidden := 0.0
## Free training's Hatsu range (HatsuRange): every move is performed at this
## mastery instead of the user's own (-1: off). Never saved; the range sets it
## after it hands out a design and clears it when the session ends.
var mastery_override := -1.0
var since_cast := INF
var _aim := Callable(self, "_aim_from")
var _aim_installed := false
enum Gate { OPEN, CANCEL, WAIT }
var _combat_bound := false
var _flash := ""
var _flash_left := 0.0
var _design_seen: HatsuDesign
## Seconds since the user was last struck (pressure, for mastery).
var _since_hurt := INF
## "move|target" -> msec of the last contact that trained (RETRAIN_GAP).
var _trained_at := {}
## Echo trigger (round 3): pending echoes {index, left} and the echo
## carriers out in the world {carrier, index, fidelity}. An echo is a second
## instance of the move's carrier, cast a moment after the first at
## HatsuParts.echo_fidelity of its strength and AP, and fainter to the eye
## (ECHO_CONCEALMENT: it is thinner aura; Gyo sees it plainly).
var _echo_wait: Array[Dictionary] = []
var _echoes: Array[Dictionary] = []
const ECHO_CONCEALMENT := 0.4
## A feint (guard + a cast input): the tell alone, for this much AP. Cheap,
## so it is a real option against a reader, but not free: a body that
## twitches its aura all fight runs dry.
const FEINT_COST := 2.0
## 0..1 a move's refinement flourish (milestone), and which move.
var _refine_glow := 0.0
var _refine_move := -1

# Look
var _gather: Node3D
var _gather_wisps: Array[GPUParticles3D] = []
var _gather_glows: Array[MeshInstance3D] = []
var _gather_glow_mat: ShaderMaterial
var _gather_color := Color(0, 0, 0, 0)
var _puff_left := 0.0
var _w_charge := 0.0
var _overlay := Callable(self, "_pose_layer")
var _overlay_on := false
var _banner: _MoveBanner

const WISP_SHADER := preload("res://shaders/aura_wisp.gdshader")
const GLOW_SHADER := preload("res://shaders/glow_point.gdshader")


# --- Identity ------------------------------------------------------------------

func technique_name() -> String:
	return "Composed Hatsu"


func moves() -> Array[Dictionary]:
	if design == null:
		return [] as Array[Dictionary]
	return design.moves


func move_count() -> int:
	return moves().size()


## The selected move ({} without a design).
func current_move() -> Dictionary:
	var list := moves()
	return list[move_index] if move_index < list.size() else {}


## 0..1 gathered on the hands (charge trigger), for tests and the HUD.
var charge: float:
	get: return _charge


## What NenAudio reads off the classic techniques of each category (by
## category, so a composed one must answer too): the whole-body surge (the
## strongest any carrier reports), "gathering" (1) while a charge builds,
## and no conjured shape being planned.
var surge: float:
	get:
		var most := 0.0
		for c: Variant in _carriers:
			if is_instance_valid(c):
				var v: Variant = (c as Object).get(&"surge")
				if v is float or v is int:
					most = maxf(most, float(v))
		return most
var _state: int:
	get: return 1 if _charging else 0
var _shaping := false
var _plan := {}


func is_armed(index: int) -> bool:
	return index < _armed.size() and _armed[index]


func fuse_left(index: int) -> float:
	return _fuse[index] if index < _fuse.size() else -1.0


## Whether move `index` is set, lying in wait (see the header: proximity).
func is_set(index: int) -> bool:
	return index >= 0 and index < _set.size() and is_instance_valid(_set[index])


## Move `index`'s set trap (null if it isn't set), for the HUD and tests.
func set_trap_of(index: int) -> HatsuSetTrap:
	return _set[index] if is_set(index) else null


## The move gathering a charge (-1 if none), for the HUD.
func charging_move() -> int:
	return _charge_move if _charging else -1


## The move whose press waits in the buffer (-1 if none), for the HUD.
func buffered_move() -> int:
	return int(_buffer.index) if not _buffer.is_empty() else -1


## The carrier of move `index` (null if it isn't made or can't be).
func carrier_of_move(index: int) -> HatsuCarrier:
	if index >= _carriers.size() or not is_instance_valid(_carriers[index]):
		return null
	return _carriers[index]


## Why move `index` can't be used ("" if it can).
func missing_reason(index: int) -> String:
	return _missing[index] if index < _missing.size() else ""


func _status_text() -> String:
	var move := current_move()
	if move.is_empty():
		return "No moves"
	var parts: Array[String] = []
	var label := HatsuParts.move_name(move)
	if move_count() > 1:
		label += " (%d/%d)" % [move_index + 1, move_count()]
	parts.append(label)
	if _flash_left > 0.0 and not _flash.is_empty():
		parts.append(_flash)
	else:
		var own := _move_state_text(move_index)
		if not own.is_empty():
			parts.append(own)
	# Other moves still doing something.
	for i in move_count():
		if i == move_index:
			continue
		var other := _move_state_text(i, true)
		if not other.is_empty():
			parts.append("%s: %s" % [HatsuParts.move_name(moves()[i]), other])
	return "  ·  ".join(parts)


func _move_state_text(index: int, only_busy := false) -> String:
	if not missing_reason(index).is_empty():
		return "" if only_busy else missing_reason(index)
	var move: Dictionary = moves()[index]
	var trigger := HatsuParts.trigger_of(move)
	if _charging and _charge_move == index:
		return "Gathered · let go" if _charge >= 1.0 else "Gathering %d%%" % roundi(_charge * 100.0)
	if is_armed(index):
		return "Armed · land a blow" if trigger == &"after_strike" else "Waiting for a blow"
	if fuse_left(index) >= 0.0:
		return "Fuse %.1f s" % _fuse[index]
	if is_set(index):
		return set_trap_of(index).status_text()
	var c := carrier_of_move(index)
	if c:
		var own := c.status_text()
		if not own.is_empty() and (not only_busy or c.is_active()):
			return own
		if c.is_active():
			return "Out"
	if only_busy:
		return ""
	match trigger:
		&"charge": return "Hold to gather"
		&"after_strike": return "Press to arm, then land a blow"
		&"on_hit": return "Press to arm, then take a blow"
		&"proximity": return "Press to set it where you aim" if HatsuParts.is_set_trap(move) and not HatsuParts.set_trap_on_user(move) else "Press to set it waiting"
		&"delay": return "Press to light the fuse"
		&"echo": return "Press: it answers twice"
	return "Ready"


# --- Design ------------------------------------------------------------------------

func on_design_changed() -> void:
	cancel()
	for c: Variant in _carriers:
		if is_instance_valid(c):
			(c as Node).queue_free()
	_carriers.clear()
	_missing.clear()
	_armed.clear()
	_fuse.clear()
	_cost_owed.clear()
	_set.clear()
	last_cost.clear()
	contacts_made = 0
	var count := move_count()
	for i in count:
		_carriers.append(null)
		_missing.append("")
		_armed.append(false)
		_fuse.append(-1.0)
		_cost_owed.append(false)
		_set.append(null)
		last_cost.append(-1.0)
	# A new design starts on its first move; the same one handed back keeps its place.
	if design != _design_seen:
		move_index = 0
	_design_seen = design
	move_index = clampi(move_index, 0, maxi(count - 1, 0))
	for i in count:
		_carrier(i)
	# What a take move (Puppet Line, Sentinel) could take, shown as you aim.
	TakeHighlight.sync(self)


## Move `index`'s carrier, made if it isn't there yet (null if it can't be).
func _carrier(index: int) -> HatsuCarrier:
	if index >= _carriers.size():
		return null
	if is_instance_valid(_carriers[index]):
		return _carriers[index]
	_carriers[index] = null
	var move: Dictionary = moves()[index]
	var id := HatsuParts.carrier_of(move)
	var path := HatsuParts.carrier_script_path(id)
	if not HatsuParts.CARRIERS.has(id):
		_missing[index] = "No such carrier: %s" % id
		return null
	if not ResourceLoader.exists(path):
		_missing[index] = "%s can't be formed yet" % HatsuParts.part_name(HatsuParts.KIND_CARRIER, id)
		return null
	var script := load(path) as Script
	if script == null or not script.can_instantiate():
		_missing[index] = "%s can't be formed yet" % HatsuParts.part_name(HatsuParts.KIND_CARRIER, id)
		return null
	var node: Variant = script.new()
	if not node is HatsuCarrier:
		if node is Node:
			(node as Node).free()
		_missing[index] = "%s is not a carrier" % id
		return null
	var c := node as HatsuCarrier
	c.player = player
	c.nen = nen
	c.move = HatsuParts.refined_move(move, mastery_of(index))
	c.property = HatsuParts.property_of(move)
	c.potency = _potencies(index).get(&"carrier", 1.0)
	c.tempo = HatsuParts.carrier_tempo(mastery_of(index))
	c.concealment = _cloak_for(index)
	c.name = "Move%d_%s" % [index + 1, id]
	add_child(c)
	c.contact.connect(_on_contact.bind(index))
	c.finished.connect(_on_finished.bind(c, index))
	if c.concealment > 0.0:
		c.on_concealment_changed()
	_carriers[index] = c
	_missing[index] = ""
	return c


## Effect id -> strength for move `index`, for this user now (at their mastery of it).
func _potencies(index: int) -> Dictionary:
	if design == null or index >= move_count():
		return {}
	var move: Dictionary = moves()[index]
	var out := HatsuParts.move_potencies(design, move, nen.nen_type if nen else category, mastery_of(index))
	# The fundamentals feed the Hatsu (see the header): the Ryu split leans
	# offence or defence effects, Shu strengthens a conjured carrier and all
	# it carries.
	var f := fundamentals()
	var shu := HatsuParts.shu_gain(HatsuParts.carrier_of(move), float(f.shu))
	out[&"carrier"] = float(out.get(&"carrier", 1.0)) * shu
	for e in HatsuParts.effects_of(move):
		var id := StringName(e.get("id", &""))
		if out.has(id):
			out[id] = float(out[id]) * shu * HatsuParts.ryu_gain(id, float(f.bias), float(f.ryu))
	return out


## What the user's fundamentals bring to their Hatsu right now:
## {"bias": Ryu split -1..1, "ryu": Ryu skill, "shu": Shu skill (0 unless
## learned), "in": In skill (0 unless learned)}. All 0 for a user without
## progress (a puppet, a test body): the move as written.
func fundamentals() -> Dictionary:
	var out := {"bias": 0.0, "ryu": 0.0, "shu": 0.0, "in": 0.0}
	if nen == null or not nen.has_method(&"skill") or not nen.has_method(&"knows"):
		return out
	var flow: Variant = nen.get(&"flow")
	if flow is AuraFlow and nen.call(&"knows", NenProgress.Technique.RYU):
		out.bias = (flow as AuraFlow).bias_applied
		out.ryu = float(nen.call(&"skill", NenProgress.Technique.RYU))
	if nen.call(&"knows", NenProgress.Technique.SHU):
		out.shu = float(nen.call(&"skill", NenProgress.Technique.SHU))
	if nen.call(&"knows", NenProgress.Technique.IN):
		out["in"] = float(nen.call(&"skill", NenProgress.Technique.IN))
	return out


## Signed share the Ryu lean adds to offence effects now (negative: to
## defence effects), for the HUD: bias × Ryu skill × RYU_HATSU_GAIN.
func ryu_lean() -> float:
	var f := fundamentals()
	return float(f.bias) * float(f.ryu) * HatsuParts.RYU_HATSU_GAIN


## What Shu adds to move `index` (1 if its carrier isn't a made thing).
func shu_boost(index: int) -> float:
	if index < 0 or index >= move_count():
		return 1.0
	return HatsuParts.shu_gain(HatsuParts.carrier_of(moves()[index]), float(fundamentals().shu))


## The concealment move `index`'s carrier wears: the In of the moment, and
## at least TRAP_CONCEALMENT for a trap (thin aura left lying).
func _cloak_for(index: int) -> float:
	if index >= 0 and index < move_count() and HatsuParts.is_trap(moves()[index]):
		return maxf(concealment, HatsuParts.TRAP_CONCEALMENT)
	return concealment


## 0..1 how well the user knows move `index` (HatsuParts.MASTERY_BASE without progress).
func mastery_of(index: int) -> float:
	if index < 0 or index >= move_count():
		return HatsuParts.MASTERY_BASE
	if mastery_override >= 0.0:
		return mastery_override
	var progress: Variant = nen.get(&"progress") if nen else null
	if progress is NenProgress:
		return (progress as NenProgress).move_mastery(moves()[index])
	return HatsuParts.MASTERY_BASE


## A move crossed a mastery milestone (NenController): its carrier takes the
## refined move, and the hands flare with it.
func on_move_refined(move: Dictionary, _milestone: int) -> void:
	for i in move_count():
		if NenProgress.move_key(moves()[i]) != NenProgress.move_key(move):
			continue
		var c := carrier_of_move(i)
		if c and not c.is_active():
			c.move = HatsuParts.refined_move(moves()[i], mastery_of(i))
		_refine_move = i
		_refine_glow = 1.0
		_puff_left = maxf(_puff_left, 0.6)
		if player and not player.remote:
			NenSfx.play(&"ko_full", player, -8.0, 0.8)
		if i == move_index:
			_show_banner()


## Runs `call` (a carrier call) and scales the aura it spent at once by the
## user's mastery of move `index` (a clumsy move pays more, a mastered less).
## Returns the AP it took in the end.
func _metered(index: int, call: Callable) -> float:
	var aura: AuraState = nen.aura if nen and nen.get(&"aura") is AuraState else null
	var before := aura.reserve if aura else 0.0
	call.call()
	if aura == null:
		return 0.0
	var spent := before - aura.reserve
	if spent <= 0.001:
		return maxf(spent, 0.0)
	var scale := HatsuParts.mastery_factor(mastery_of(index), &"cost")
	if scale < 1.0:
		aura.reserve = minf(aura.stats.reserve_max, aura.reserve + spent * (1.0 - scale))
	elif scale > 1.0:
		aura.spend(minf(spent * (scale - 1.0), aura.reserve))
	return maxf(0.0, before - aura.reserve)


# --- Choosing a move ---------------------------------------------------------------

## Makes move `index` the one the hatsu input uses (shows its name).
func select_move(index: int) -> void:
	if index < 0 or index >= move_count():
		return
	if index == move_index:
		_show_banner()
		return
	_let_go_of_input()
	move_index = index
	_show_banner()
	_puff_left = 0.22
	if player and not player.remote:
		NenSfx.play(&"ryu_whoosh", player, -4.0, 1.25 + 0.08 * index)
	move_changed.emit(index, current_move())
	net_used.emit(&"select", index, 0.0, null) # Multiplayer (see net_used).


func next_move() -> void:
	if move_count() > 1:
		select_move((move_index + 1) % move_count())


## The input stops reaching whatever it was driving (a held carrier is
## released, a gather fizzles).
func _let_go_of_input() -> void:
	if _input_move >= 0:
		var c := carrier_of_move(_input_move)
		if c:
			c.release()
		_input_move = -1
	if _charging:
		_fizzle()


# --- Input -----------------------------------------------------------------------

## Direct cast: the input of move `index` went down (keys 1..3, the pad's
## hatsu + face button chord). It becomes the selected move (the last one
## used) without a banner, and the press goes to it. NenController lets go
## of any other held Hatsu input first, and calls release() when this one
## comes up (cast_release is the same).
func cast_press(index: int) -> void:
	if index < 0 or index >= move_count():
		return
	if _feint_gesture():
		# Guard + a cast input: the tell alone. Its release reaches nothing.
		_swallow = true
		feint(index)
		return
	if index != move_index:
		move_index = index
		move_changed.emit(index, current_move())
	press()


func cast_release(_index: int) -> void:
	release()


func press() -> void:
	if _switch_gesture():
		_swallow = true
		next_move()
		return
	_swallow = false
	_press_msec = Time.get_ticks_msec()
	cast_pressed.emit(move_index)
	match _gate(move_index):
		Gate.WAIT:
			# Not yet (mid-strike, stunned, cooling down): it waits its turn.
			_buffer = {"index": move_index, "age": 0.0, "released": false}
			return
		Gate.CANCEL:
			_cancel_strike()
	_buffer = {}
	super.press()


func hold(delta: float) -> void:
	if _swallow or not _buffer.is_empty():
		return
	super.hold(delta)


## As HatsuTechnique.release(), except that a move which goes off later
## (armed for a blow, a lit fuse) pays what a use costs afterwards (Spent
## Nodes) when it goes off, not now.
func release() -> void:
	if _swallow:
		_swallow = false
		return
	if not _buffer.is_empty():
		# Let go before it could start: it still comes out (as a tap) if
		# its turn comes within the buffer.
		_buffer.released = true
		return
	if vows and not vows.end_press():
		return
	var pressed := _pressed_move
	_pressed_move = -1
	_release()
	if vows == null:
		return
	if pressed >= 0 and pressed < _cost_owed.size() and (is_armed(pressed) or fuse_left(pressed) >= 0.0 or is_set(pressed)):
		_cost_owed[pressed] = true
		vows.defer_after_use()
	else:
		vows.after_release()


## Guard held (any device): step to the next move instead of using one.
## Only for the plain Hatsu input (V, the pad's d-pad tap); guard + a direct
## cast input is a feint (_feint_gesture).
func _switch_gesture() -> bool:
	return move_count() >= 2 and player != null and not player.remote and Input.is_action_pressed(&"guard")


## Guard held with a direct cast input (keys 1..3, the pad's hatsu + face
## chord): a feint of that move instead of the move.
func _feint_gesture() -> bool:
	return player != null and not player.remote and Input.is_action_pressed(&"guard")


## A feint: move `index`'s cast tell (the flick of the hands, the puff in its
## colour, the whoosh) with no carrier behind it, for FEINT_COST AP. The
## intelligent fighter's bait: a reader who trusts tells flinches at nothing,
## and one fooled often enough learns to trust them less (KnowledgeWatch).
## Refused while a tell still plays (no machine-gun twitching), while the
## body can't act, or without the aura for it. Returns whether it played.
func feint(index: int) -> bool:
	if index < 0 or index >= move_count() or player == null or nen == null:
		return false
	if _tell_left > 0.0 or not nen.techniques_available:
		return false
	var fx := NenEffects.find(player)
	if fx and not fx.can_act():
		return false
	var aura: AuraState = nen.aura if nen.get(&"aura") is AuraState else null
	if aura:
		if aura.reserve < FEINT_COST:
			return false
		aura.spend(FEINT_COST)
	feints += 1
	_tell(index, 1.0, true)
	net_used.emit(&"feint", index, 0.0, null) # Multiplayer (see net_used).
	return true


## Whether move `index` may start now (see the header): arming (and standing
## down an armed move or a lit fuse) is never held up; a cast waits while
## the body can't act, the carrier cools down, or a strike is mid-swing,
## and cuts a strike short where its chain rules allow (CANCEL).
func _gate(index: int) -> int:
	if player == null or player.remote or index < 0 or index >= move_count():
		return Gate.OPEN
	var trigger := HatsuParts.trigger_of(moves()[index])
	if trigger == &"after_strike" or trigger == &"on_hit" or is_armed(index) or fuse_left(index) >= 0.0 or is_set(index):
		return Gate.OPEN
	var c := carrier_of_move(index)
	var fx := NenEffects.find(player)
	if fx and not fx.can_act():
		return Gate.WAIT
	if c and c.ready_in() > 0.0:
		return Gate.WAIT
	var combat: Object = player.get(&"combat")
	if combat and combat.has_method(&"hatsu_window"):
		match int(combat.call(&"hatsu_window")):
			1: return Gate.CANCEL # PlayerCombat.HatsuWindow.CANCEL
			2: return Gate.WAIT
	return Gate.OPEN


func _cancel_strike() -> void:
	var combat: Object = player.get(&"combat") if player else null
	if combat and combat.has_method(&"cancel_into_hatsu"):
		combat.call(&"cancel_into_hatsu")


## The buffered press starts as soon as its gate opens; it is dropped after
## CAST_BUFFER (CAST_HOLD_WAIT while the input is still held).
func _step_buffer(delta: float) -> void:
	if _buffer.is_empty():
		return
	_buffer.age = float(_buffer.age) + delta
	var index := int(_buffer.index)
	var gate := _gate(index) if index < move_count() else Gate.WAIT
	if gate == Gate.WAIT:
		var limit := HatsuParts.CAST_BUFFER if _buffer.released else HatsuParts.CAST_HOLD_WAIT
		if float(_buffer.age) > limit or index >= move_count():
			_buffer = {}
		return
	var released: bool = _buffer.released
	_buffer = {}
	if gate == Gate.CANCEL:
		_cancel_strike()
	move_index = index
	super.press()
	if released:
		release()


func _press() -> void:
	var move := current_move()
	if move.is_empty():
		return
	var i := move_index
	var c := _carrier(i)
	if c == null:
		_say(missing_reason(i))
		return
	_pressed_move = i
	net_used.emit(&"press", i, 0.0, null) # Multiplayer (see net_used).
	match HatsuParts.trigger_of(move):
		&"press":
			c.potency = _potencies(i).get(&"carrier", 1.0)
			c.tempo = HatsuParts.carrier_tempo(mastery_of(i))
			var spent := _metered(i, c.begin.bind(1.0))
			_input_move = i
			_on_cast(i, spent, true)
			move_fired.emit(i)
		&"charge":
			_charging = true
			_charge = 0.0
			_charge_move = i
			_charge_full_noted = false
			_tell(i, 0.5)
			HatsuSfx.play(&"charge_in", player)
		&"after_strike", &"on_hit":
			if _armed[i]:
				_armed[i] = false
				_say("Stood down")
			else:
				_armed[i] = true
				_tell(i, 0.7)
				HatsuSfx.play(&"armed_set", player)
		&"proximity":
			if not HatsuParts.is_set_trap(move):
				_go(i, 1.0, null, true)
			elif is_set(i):
				_clear_set(i)
				_say("Stood down")
			else:
				_lay_trap(i)
				_tell(i, 0.7)
				HatsuSfx.play(&"armed_set", player)
		&"echo":
			_go(i, 1.0, null, true)
			_echo_wait.append({"index": i, "left": HatsuParts.echo_lag(move)})
		&"delay":
			if _fuse[i] >= 0.0:
				_fuse[i] = -1.0
				_say("Fuse put out")
			else:
				_fuse[i] = HatsuParts.delay_seconds(move)
				_tell(i, 0.7)


func _hold(delta: float) -> void:
	if _input_move >= 0:
		var c := carrier_of_move(_input_move)
		if c:
			_metered(_input_move, c.hold.bind(delta))
	if _charging:
		var move: Dictionary = moves()[_charge_move]
		var rate := lerpf(0.6, 1.5, HatsuParts.param_value(move, HatsuParts.KIND_TRIGGER, &"gather"))
		rate *= HatsuParts.mastery_factor(mastery_of(_charge_move), &"form")
		rate *= lerpf(0.55, 1.0, clampf(_potencies(_charge_move).get(&"carrier", 1.0), 0.0, 1.0))
		_charge = minf(1.0, _charge + rate * delta / CHARGE_TIME)
		if _charge >= 1.0 and not _charge_full_noted:
			_charge_full_noted = true
			NenSfx.play(&"ko_full", player, -6.0, 1.1)
			player.camera_rig.kick_fov(0.8)


func _release() -> void:
	if _charging and _charge < MIN_CHARGE and Time.get_ticks_msec() - _press_msec <= int(TAP_TIME * 1000.0):
		_snap_charge()
	if _input_move >= 0 or _charging: # Multiplayer (see net_used).
		net_used.emit(&"release", _input_move if _input_move >= 0 else _charge_move, _charge, null)
	if _input_move >= 0:
		var c := carrier_of_move(_input_move)
		var released := _input_move
		_input_move = -1
		if c:
			# A tapped shot pays its snap here, after move_fired: add it to the
			# price so the bar (and the Hatsu range) show what the cast really took.
			var paid := _metered(released, c.release)
			if paid > 0.0 and released < last_cost.size():
				last_cost[released] = maxf(last_cost[released], 0.0) + paid
	if _charging:
		if _charge < MIN_CHARGE:
			_fizzle()
			return
		var eased := 1.0 - pow(1.0 - _charge, 2.0)
		var i := _charge_move
		_charging = false
		_charge = 0.0
		_charge_move = -1
		_go(i, eased, null, true)


## A Charged move only tapped: a user who knows it well enough snaps it out
## at once at HatsuParts.snap_charge (paying for that much gather in one
## go); a novice's tap still fizzles.
func _snap_charge() -> void:
	var snap := HatsuParts.snap_charge(mastery_of(_charge_move))
	if snap < MIN_CHARGE:
		return
	var aura: AuraState = nen.aura if nen and nen.get(&"aura") is AuraState else null
	if aura:
		var cost := CHARGE_COST * CHARGE_TIME * snap * HatsuParts.mastery_factor(mastery_of(_charge_move), &"cost")
		aura.spend(minf(cost, aura.reserve))
	_charge = maxf(_charge, snap)


## Sets move `index` off: begin(charge) and release() at once. `from_input`:
## the user's own cast (a tell, the follow-through), not a trap or fuse
## going off by itself.
func _go(index: int, amount: float, trigger_target: Node3D, from_input := false) -> void:
	var owed := index < _cost_owed.size() and _cost_owed[index]
	if owed:
		_cost_owed[index] = false
	if not nen.techniques_available:
		# The nodes are shut or the aura spent: what lay in wait is gone.
		_say("The aura gave out")
		return
	var c := _carrier(index)
	if c == null:
		_say(missing_reason(index))
		return
	if owed and vows:
		vows.pay_after_use.call_deferred()
	c.potency = _potencies(index).get(&"carrier", 1.0) * lerpf(0.6, 1.0, amount)
	c.tempo = HatsuParts.carrier_tempo(mastery_of(index))
	if trigger_target and is_instance_valid(trigger_target):
		c.set_meta(&"trigger_target", trigger_target)
	elif c.has_meta(&"trigger_target"):
		c.remove_meta(&"trigger_target")
	net_used.emit(&"go", index, amount, trigger_target if is_instance_valid(trigger_target) else null) # Multiplayer.
	var spent := _metered(index, func() -> void:
		c.begin(amount)
		c.release())
	_on_cast(index, spent, from_input)
	move_fired.emit(index)


## A cast went off: its tell, its price under In, the follow-through.
func _on_cast(index: int, spent: float, from_input: bool) -> void:
	since_cast = 0.0
	last_cast_hidden = concealment
	var extra := 0.0
	var aura: AuraState = nen.aura if nen and nen.get(&"aura") is AuraState else null
	if concealment > 0.05 and aura and player and not player.remote:
		# Hiding a technique as it forms costs on top (In skill makes it cheaper).
		extra = minf(HatsuParts.in_cast_cost(float(fundamentals()["in"])) * concealment, aura.reserve)
		aura.spend(extra)
	if index < last_cost.size():
		last_cost[index] = spent + extra
	if not from_input:
		return
	_tell(index, 1.0)
	var combat: Object = player.get(&"combat") if player and not player.remote else null
	if combat and &"hatsu_recovery" in combat:
		combat.set(&"hatsu_recovery", maxf(float(combat.get(&"hatsu_recovery")), HatsuParts.cast_recovery(mastery_of(index))))


## The cast tell: a flick of the hands and a puff of aura on them, as long
## as the user's mastery of move `index` makes it (see HatsuParts.cast_tell);
## `scale` < 1 for a quieter one (arming, lighting a fuse). Hidden by In like
## the gather (it fades with visibility()).
func _tell(index: int, scale := 1.0, feint := false) -> void:
	_tell_time = HatsuParts.cast_tell(mastery_of(index)) * clampf(scale, 0.3, 1.0)
	_tell_left = _tell_time
	_tell_index = index
	_puff_left = maxf(_puff_left, _tell_time)
	if player and not player.remote and visibility() > 0.3:
		NenSfx.play(&"ryu_whoosh", player, -6.0 - 8.0 * (1.0 - visibility()), 1.35)
	tell_started.emit(index, _tell_time, feint)


## Counts down pending echoes and casts them; ticks the echoes out in the world.
func _step_echoes(delta: float) -> void:
	for k in range(_echo_wait.size() - 1, -1, -1):
		var w: Dictionary = _echo_wait[k]
		w.left = float(w.left) - delta
		if float(w.left) <= 0.0:
			_echo_wait.remove_at(k)
			_cast_echo(int(w.index))
	for k in range(_echoes.size() - 1, -1, -1):
		var e: Dictionary = _echoes[k]
		if not is_instance_valid(e.carrier):
			_echoes.remove_at(k)
			continue
		var c := e.carrier as HatsuCarrier
		_metered_share(int(e.index), float(e.fidelity), c.tick.bind(delta))


## The echo of move `index`: a second instance of its carrier, weaker and
## fainter, cast from where the user stands now.
func _cast_echo(index: int) -> void:
	if index >= move_count() or nen == null or not nen.techniques_available:
		return
	var move: Dictionary = moves()[index]
	var script := load(HatsuParts.carrier_script_path(HatsuParts.carrier_of(move))) as Script
	if script == null or not script.can_instantiate():
		return
	var node: Variant = script.new()
	if not node is HatsuCarrier:
		if node is Node:
			(node as Node).free()
		return
	var fidelity := HatsuParts.echo_fidelity(move)
	var c := node as HatsuCarrier
	c.player = player
	c.nen = nen
	c.move = HatsuParts.refined_move(move, mastery_of(index))
	c.property = HatsuParts.property_of(move)
	c.potency = float(_potencies(index).get(&"carrier", 1.0)) * fidelity
	c.concealment = maxf(concealment, ECHO_CONCEALMENT)
	c.name = "Move%d_echo" % (index + 1)
	c.set_meta(&"hatsu_echo", fidelity) # Its sounds come fainter (HatsuSfx.hush_db).
	add_child(c)
	HatsuSfx.play(&"echo_return", player, NenSfx.strength_db(fidelity, 6.0))
	c.on_concealment_changed()
	c.contact.connect(_on_echo_contact.bind(index, fidelity))
	c.finished.connect(func() -> void:
		if is_instance_valid(c):
			c.queue_free())
	_echoes.append({"carrier": c, "index": index, "fidelity": fidelity})
	_metered_share(index, fidelity, func() -> void:
		c.begin(1.0)
		c.release())
	_puff_left = maxf(_puff_left, 0.2)


## Like _metered, and the echo pays only `share` of what its carrier spent.
func _metered_share(index: int, share: float, call: Callable) -> void:
	var aura: AuraState = nen.aura if nen and nen.get(&"aura") is AuraState else null
	var before := aura.reserve if aura else 0.0
	_metered(index, call)
	if aura == null:
		return
	var spent := before - aura.reserve
	if spent > 0.001:
		aura.reserve = minf(aura.stats.reserve_max, aura.reserve + spent * (1.0 - clampf(share, 0.0, 1.0)))


func _on_echo_contact(contact: HatsuContact, index: int, fidelity: float) -> void:
	if contact == null or design == null or index >= move_count():
		return
	_confirm_hit(contact)
	var potencies := _potencies(index)
	for key: Variant in potencies.keys():
		if key != &"mastery":
			potencies[key] = float(potencies[key]) * fidelity
	contact = _redirect_swap(contact, potencies)
	HatsuEffects.apply(contact, potencies)
	var property := HatsuParts.property_of(contact.move)
	if property != &"plain":
		HatsuProperty.apply_contact(contact, potencies.get(&"property", 1.0))
	contacts_made += 1
	_train_mastery(contact, index)
	contact_made.emit(contact, index)


func _fizzle() -> void:
	_charging = false
	_charge = 0.0
	_charge_move = -1
	_puff_left = 0.15
	NenSfx.play(&"shot_fizzle", player, -8.0, 1.2)


func _say(text: String) -> void:
	_flash = text
	_flash_left = FLASH_TIME


## A cast that found nothing to work on (no loose object in reach for a
## puppet line or a sentinel, no mark for a relay or a possession) says so
## on the status line instead of silently doing nothing: carriers that can
## miss offer cast_miss(), a one-shot reason ("" when nothing missed). It
## is polled each tick, so a miss on a later trigger (a fuse, a blow) shows
## too. The move missing is selected, so its status line is the one shown.
func _note_miss(c: HatsuCarrier, index: int) -> void:
	if not c.has_method(&"cast_miss"):
		return
	var why := String(c.call(&"cast_miss"))
	if why.is_empty():
		return
	if index != move_index and index < move_count():
		move_index = index
		move_changed.emit(index, current_move())
	_say(why)


# --- Lying in Wait: set traps (see the header: proximity) ---------------------------

## Sets move `index` lying in wait: its mark laid at the aim (or round the
## user), thin like every trap.
func _lay_trap(index: int) -> void:
	if player == null or not is_inside_tree():
		return
	_clear_set(index)
	var move: Dictionary = moves()[index]
	var trap := HatsuSetTrap.new()
	trap.player = player
	trap.nen = nen
	trap.move = move
	trap.property = HatsuParts.property_of(move)
	trap.on_user = HatsuParts.set_trap_on_user(move)
	trap.radius = HatsuParts.set_trap_radius(move)
	trap.point = player.global_position if trap.on_user else _set_point(move)
	trap.concealment = _cloak_for(index)
	trap.name = "Set%d" % (index + 1)
	add_child(trap)
	trap.on_concealment_changed()
	_set[index] = trap


## Lifts move `index`'s set trap without it going off (stood down, a design
## change, its time up). Quiet: the caller says why, if anyone should hear.
func _clear_set(index: int) -> void:
	if not is_set(index):
		return
	(_set[index] as HatsuSetTrap).lift()
	_set[index] = null


## Lifts a set trap by itself (its time up, the user too far): said on the
## status line, and told to the puppets (a press with a negative amount).
func _lift_set(index: int, why: String) -> void:
	_clear_set(index)
	_say(why)
	net_used.emit(&"press", index, -1.0, null) # Multiplayer (see remote_drive).


## Each tick: the marks breathe; on the owner's machine they thin away, come
## undone out of reach, or go off when someone steps in. A puppet's marks
## only wait for the owner's word ("go", or a press lifting them).
func _step_sets(delta: float) -> void:
	for i in _set.size():
		if not is_set(i):
			continue
		var trap := _set[i] as HatsuSetTrap
		trap.step(delta)
		if player == null or player.remote:
			if trap.age > trap.life + REMOTE_SET_GRACE:
				_clear_set(i)
			continue
		var label := HatsuParts.move_name(moves()[i])
		if trap.expired():
			_lift_set(i, "%s thinned away" % label)
			continue
		var reach := HatsuParts.set_trap_reach(moves()[i])
		if not trap.on_user and reach > 0.0 and player.global_position.distance_to(trap.point) > reach + 1.0:
			_lift_set(i, "%s came undone: you went too far from it" % label)
			continue
		var c := carrier_of_move(i)
		if c and c.is_active():
			continue # The last one still stands: it goes off once that is gone.
		var who := trap.intruder()
		if who:
			_spring(i, who)


## Someone stepped into move `index`'s set trap: the carrier goes off there.
func _spring(index: int, intruder: Node3D) -> void:
	var at := (_set[index] as HatsuSetTrap).point
	_clear_set(index)
	if not nen.techniques_available:
		_say("The aura gave out")
		net_used.emit(&"press", index, -1.0, null)
		return
	_aim_trap(index, at, intruder)
	_go(index, 1.0, intruder)


## Holds the user's aim on what a set trap of move `index` goes off at
## (HatsuParts.SET_TRAPS "aim": the ground under whoever stepped in, their
## body, or the mark itself) for
## TRAP_AIM_HOLD, through the aim override every carrier already honours,
## so the shape forms there and not where the user happens to look now.
func _aim_trap(index: int, point: Vector3, intruder: Node3D) -> void:
	if player == null:
		return
	var aim_mode: StringName = HatsuParts.SET_TRAPS.get(HatsuParts.carrier_of(moves()[index]), {}).get("aim", &"point")
	var current := HatsuCarrier.aim_override(player)
	if current != _trap_aim:
		_trap_aim_prev = current
	_trap_aim_point = point
	_trap_aim_body = intruder if aim_mode != &"point" and is_instance_valid(intruder) else null
	_trap_aim_feet = aim_mode == &"feet"
	_trap_aim_left = TRAP_AIM_HOLD
	HatsuCarrier.set_aim_override(player, _trap_aim)


## The aim override while a set trap goes off (see _aim_trap).
func _aim_at_trap(from: Vector3) -> Vector3:
	var at := _trap_aim_point
	if is_instance_valid(_trap_aim_body):
		# At the ground under them (the ray finds their feet or the floor
		# there), or at their body.
		at = _trap_aim_body.global_position + Vector3.UP * 0.05 if _trap_aim_feet else EcCarrier.aim_point_of(_trap_aim_body)
	var to := at - from
	return to.normalized() if to.length_squared() > 0.0001 else Vector3.ZERO


## Gives the aim back to what it was before a set trap went off.
func _end_trap_aim() -> void:
	_trap_aim_left = 0.0
	_trap_aim_body = null
	if player and is_instance_valid(player) and HatsuCarrier.aim_override(player) == _trap_aim:
		HatsuCarrier.set_aim_override(player, _trap_aim_prev)
	_trap_aim_prev = Callable()


## Where a set trap of `move` is laid: the ground where the aim falls (under
## whoever the aim is on), no farther from the user than its reach.
func _set_point(move: Dictionary) -> Vector3:
	var reach := maxf(HatsuParts.set_trap_reach(move), 1.5)
	var ray := _aim_ray_now()
	var origin: Vector3 = ray.origin
	var normal: Vector3 = ray.normal
	var home := player.global_position
	var length := origin.distance_to(home) + reach + 2.0
	var space := player.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + normal * length, 0xFFFFFFFF, [player.get_rid()]))
	var at: Vector3 = hit.position if not hit.is_empty() else origin + normal * length
	var flat := Vector3(at.x - home.x, 0.0, at.z - home.z)
	var most := maxf(reach - 0.5, 1.0)
	if flat.length() > most:
		at = Vector3(home.x, at.y, home.z) + flat.normalized() * most
	# The ground below that point, looking through bodies and loose things.
	var exclude: Array[RID] = [player.get_rid()]
	var from := at + Vector3.UP * 1.5
	for i in 6:
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0, 0xFFFFFFFF, exclude))
		if down.is_empty():
			break
		if EcCarrier.strike_target_of(down.collider) != null or down.collider is RigidBody3D:
			exclude.append(down.rid)
			continue
		return down.position
	return Vector3(at.x, home.y, at.z)


## The user's aim now as {origin, normal}: their aim override (lock-on,
## aim assist, a net puppet's, an AI's), a partner's own aim, else the
## camera through the screen centre, else the body's facing.
func _aim_ray_now() -> Dictionary:
	var eyes := player.global_position + Vector3.UP * 1.55
	var own := HatsuCarrier.user_aim(player, eyes)
	if own != Vector3.ZERO:
		return {"origin": eyes, "normal": own}
	if player.has_method(&"hatsu_aim_ray"):
		return player.call(&"hatsu_aim_ray")
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera:
		var centre := get_viewport().get_visible_rect().size * 0.5
		return {"origin": camera.project_ray_origin(centre), "normal": camera.project_ray_normal(centre)}
	var body: Variant = player.get(&"visual")
	return {"origin": eyes, "normal": (body as Node3D).global_basis.z if body is Node3D else player.global_basis.z}


# --- Every frame -------------------------------------------------------------------

func tick(delta: float) -> void:
	_bind_combat()
	_install_aim()
	_since_strike_start += delta
	since_cast += delta
	_tell_left = maxf(0.0, _tell_left - delta)
	_step_buffer(delta)
	_flash_left = maxf(0.0, _flash_left - delta)
	for i in _fuse.size():
		if _fuse[i] < 0.0:
			continue
		_fuse[i] -= delta
		if _fuse[i] <= 0.0:
			_fuse[i] = -1.0
			_go(i, 1.0, null)
	_step_sets(delta)
	if _trap_aim_left > 0.0:
		_trap_aim_left -= delta
		if _trap_aim_left <= 0.0:
			_end_trap_aim()
	_since_hurt += delta
	_refine_glow = maxf(0.0, _refine_glow - delta * 0.6)
	_step_echoes(delta)
	for i in _carriers.size():
		var c: Variant = _carriers[i]
		if is_instance_valid(c):
			_metered(i, (c as HatsuCarrier).tick.bind(delta))
			_note_miss(c as HatsuCarrier, i)
	if _charging:
		_face_aim()
	_step_look(delta)
	HatsuSfx.gather(self, player, _charge if _charging else -1.0, _any_armed(), HatsuParts.property_of(moves()[_charge_move]) if _charging and _charge_move >= 0 and _charge_move < move_count() else &"plain")


func cancel() -> void:
	net_used.emit(&"cancel", -1, 0.0, null) # Multiplayer (see net_used).
	_input_move = -1
	_charging = false
	_charge = 0.0
	_charge_move = -1
	_swallow = false
	_buffer = {}
	_tell_left = 0.0
	for i in _set.size():
		_clear_set(i)
	_end_trap_aim()
	_uninstall_aim()
	for i in _armed.size():
		_armed[i] = false
	for i in _fuse.size():
		_fuse[i] = -1.0
	for i in _cost_owed.size():
		_cost_owed[i] = false
	_pressed_move = -1
	for c: Variant in _carriers:
		if is_instance_valid(c):
			(c as HatsuCarrier).cancel()
	_echo_wait.clear()
	for e in _echoes:
		if is_instance_valid(e.carrier):
			(e.carrier as HatsuCarrier).cancel()
			(e.carrier as Node).queue_free()
	_echoes.clear()
	_w_charge = 0.0
	_puff_left = 0.0
	_set_overlay(false)
	_show_gather(false)


func is_active() -> bool:
	if _charging or _input_move >= 0:
		return true
	for i in _armed.size():
		if _armed[i] or _fuse[i] >= 0.0 or is_set(i):
			return true
	for c: Variant in _carriers:
		if is_instance_valid(c) and (c as HatsuCarrier).is_active():
			return true
	if not _echo_wait.is_empty():
		return true
	return false


func drain_per_second() -> float:
	var total := 0.0
	for i in _carriers.size():
		var c: Variant = _carriers[i]
		if is_instance_valid(c):
			total += (c as HatsuCarrier).drain_per_second() * HatsuParts.mastery_factor(mastery_of(i), &"cost")
	for e in _echoes:
		if is_instance_valid(e.carrier):
			total += (e.carrier as HatsuCarrier).drain_per_second() * float(e.fidelity) * HatsuParts.mastery_factor(mastery_of(int(e.index)), &"cost")
	for armed in _armed:
		if armed:
			total += ARMED_DRAIN
	if _charging:
		total += (CHARGE_HOLD_COST if _charge >= 1.0 else CHARGE_COST) * HatsuParts.mastery_factor(mastery_of(_charge_move), &"cost")
	return total


func strength_multiplier() -> float:
	return _carrier_product(&"strength_multiplier")


func speed_multiplier() -> float:
	# Gathering slows the walk; a user who knows the move moves more freely with it.
	var walk := HatsuParts.charge_walk(mastery_of(_charge_move if _charge_move >= 0 else move_index))
	return _carrier_product(&"speed_multiplier") * lerpf(1.0, walk, _w_charge)


func jump_multiplier() -> float:
	return _carrier_product(&"jump_multiplier")


## Carriers that change the body (the whole-body carrier's surge) say so
## with the HatsuTechnique multiplier methods; they multiply.
func _carrier_product(method: StringName) -> float:
	var total := 1.0
	for c: Variant in _carriers:
		if is_instance_valid(c) and (c as Object).has_method(method):
			total *= float((c as Object).call(method))
	return total


# --- Contacts ------------------------------------------------------------------------

func _on_contact(contact: HatsuContact, index: int) -> void:
	if contact == null or design == null or index >= move_count():
		return
	_confirm_hit(contact)
	if contact.move.is_empty():
		contact.move = moves()[index]
	var potencies := _potencies(index)
	# Multiplayer (see net_contact_hook).
	if net_contact_hook.is_valid() and net_contact_hook.call(self, contact, index, potencies):
		return
	contact = _redirect_swap(contact, potencies)
	HatsuEffects.apply(contact, potencies)
	var property := HatsuParts.property_of(contact.move)
	if property != &"plain":
		HatsuProperty.apply_contact(contact, potencies.get(&"property", 1.0))
	contacts_made += 1
	_train_mastery(contact, index)
	contact_made.emit(contact, index)


## Hit-confirm: a cast that reached someone ends its follow-through, so a
## strike pressed meanwhile comes out at once (Hatsu into a strike, on hit).
func _confirm_hit(contact: HatsuContact) -> void:
	if player == null or player.remote or contact.target == player or not NenTarget.is_person(contact.target):
		return
	var combat: Object = player.get(&"combat")
	if combat and &"hatsu_recovery" in combat:
		combat.set(&"hatsu_recovery", 0.0)


## Reports a contact that mattered to the user's progress (mastery of the
## move): a person reached (a prop or a slab barely counts), more under
## pressure (just struck, wounded) and near the limit (aura low, a full
## charge); thin air never reaches here. Lasting contacts count per pulse.
func _train_mastery(contact: HatsuContact, index: int) -> void:
	if nen == null or not nen.has_method(&"report_hatsu_move") or index >= move_count():
		return
	var target := contact.target
	var strain := 0.0
	if target == player:
		# Mending or hardening oneself matters while hurt or under fire.
		var h := NenTarget.health_of(player)
		var hurt := 1.0 - (h.x / h.y if h.y > 0.0 else 1.0)
		strain = 0.3 + 0.5 * clampf(hurt * 2.0, 0.0, 1.0)
	elif NenTarget.is_person(target):
		strain = 0.5
	else:
		strain = 0.25
	if _since_hurt < 4.0:
		strain += 0.2 * (1.0 - _since_hurt / 4.0)
	var h := NenTarget.health_of(player)
	if h.y > 0.0 and h.x / h.y < 0.5:
		strain += 0.1
	var aura: AuraState = nen.aura if nen.get(&"aura") is AuraState else null
	if aura and aura.reserve_ratio < 0.4:
		strain += 0.25 * (1.0 - aura.reserve_ratio / 0.4)
	strain *= lerpf(0.6, 1.0, clampf(contact.strength, 0.0, 1.0))
	var lasting := not contact.first or contact.dwell > 0.0
	var seconds := EcCarrier.PULSE if lasting else CONTACT_SECONDS
	if not lasting:
		var key := "%d|%d" % [index, target.get_instance_id() if target else 0]
		var now := Time.get_ticks_msec()
		if now - int(_trained_at.get(key, -100000)) < int(RETRAIN_GAP * 1000.0):
			return
		_trained_at[key] = now
	nen.call(&"report_hatsu_move", moves()[index], clampf(strain, 0.0, 1.0), seconds)


## A swap from the user's own body (Whole Body, target = the caster) trades
## places with the nearest body the user has marked: that becomes its own
## contact, and the rest of the move still works on the user.
func _redirect_swap(contact: HatsuContact, potencies: Dictionary) -> HatsuContact:
	if contact.target != player or not HatsuParts.has_effect(contact.move, &"swap"):
		return contact
	var rest := contact.move.duplicate()
	var rest_effects: Array[Dictionary] = []
	var swap_effects: Array[Dictionary] = []
	for e in HatsuParts.effects_of(contact.move):
		(swap_effects if StringName(e.get("id", &"")) == &"swap" else rest_effects).append(e)
	rest["effects"] = rest_effects
	var marked := _nearest_marked()
	if marked:
		var swap := HatsuContact.new()
		swap.target = marked
		swap.caster = player
		swap.point = marked.global_position
		swap.normal = Vector3.UP
		swap.direction = (marked.global_position - player.global_position).normalized()
		swap.strength = contact.strength
		swap.move = contact.move.duplicate()
		swap.move["effects"] = swap_effects
		swap.potency = contact.potency
		HatsuEffects.apply(swap, potencies)
	else:
		_say("Nothing marked to trade places with")
	contact.move = rest
	return contact


## The nearest body the user's aura has marked (null if none).
func _nearest_marked() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group(&"strike_target"):
		var body := node as Node3D
		if body == null or body == player:
			continue
		var effects := NenEffects.find(body)
		if effects == null or not effects.is_marked_by(player):
			continue
		var d := body.global_position.distance_squared_to(player.global_position)
		if d < best_d:
			best = body
			best_d = d
	return best


func _on_finished(c: HatsuCarrier, index: int) -> void:
	if index < _carriers.size() and _carriers[index] == c:
		_carriers[index] = null
		if _input_move == index:
			_input_move = -1
	if is_instance_valid(c):
		c.queue_free()


func _bind_combat() -> void:
	if _combat_bound or player == null or player.combat == null:
		return
	_combat_bound = true
	player.combat.strike_started.connect(_on_strike_started)
	player.combat.struck.connect(_on_struck)
	player.combat.hurt.connect(_on_hurt)


func _exit_tree() -> void:
	_set_overlay(false)
	_end_trap_aim()
	_uninstall_aim()
	if _combat_bound and player and player.combat:
		player.combat.strike_started.disconnect(_on_strike_started)
		player.combat.struck.disconnect(_on_struck)
		player.combat.hurt.disconnect(_on_hurt)
	_combat_bound = false


func _on_strike_started(_move: StrikeMove) -> void:
	_since_strike_start = 0.0


## A blow of ours landed: Follow-through moves go off (only for blows of the
## body, not for what a carrier reported as struck).
func _on_struck(target: Object, _result: DamageModel.Result) -> void:
	if _since_strike_start > STRIKE_WINDOW:
		return
	for i in _armed.size():
		if _armed[i] and HatsuParts.trigger_of(moves()[i]) == &"after_strike":
			_armed[i] = false
			_go(i, 1.0, target as Node3D)


## A blow landed on us: Riposte moves answer.
func _on_hurt(_result: DamageModel.Result) -> void:
	_since_hurt = 0.0
	var attacker := _nearest_in_front()
	for i in _armed.size():
		if _armed[i] and HatsuParts.trigger_of(moves()[i]) == &"on_hit":
			_armed[i] = false
			_go(i, 1.0, attacker)


## Whoever most likely struck us: the nearest strike target in front, close.
func _nearest_in_front() -> Node3D:
	var best: Node3D = null
	var best_d := RIPOSTE_REACH
	var forward := player.visual.global_basis.z if player.visual else Vector3.FORWARD
	for node in get_tree().get_nodes_in_group(&"strike_target"):
		var body := node as Node3D
		if body == null or body == player:
			continue
		var to := body.global_position - player.global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d and (d < 1.0 or to.normalized().dot(forward) > -0.2):
			best = body
			best_d = d
	return best


# --- Multiplayer: a puppet replaying its owner's use --------------------------------

## Replays a use the owner's composed Hatsu reported with net_used, on a
## remote player's puppet (scripts/net/net_hatsu.gd). Skips vows, costs and
## input gestures: the owner's machine already decided all that. Contacts of
## the puppet's carriers only show (net_contact_hook). Call `_hold(delta)`
## and `tick(delta)` every physics tick as well.
func remote_drive(kind: StringName, index: int, amount := 0.0, target: Node3D = null) -> void:
	if kind == &"cancel":
		cancel()
		return
	if index < 0 or index >= move_count():
		return
	match kind:
		&"select":
			select_move(index)
		&"feint":
			_tell(index, 1.0, true)
		&"press":
			move_index = index
			var c := _carrier(index)
			if c == null:
				return
			match HatsuParts.trigger_of(moves()[index]):
				&"press":
					c.potency = _potencies(index).get(&"carrier", 1.0)
					c.begin(1.0)
					_input_move = index
					_tell(index)
					move_fired.emit(index)
				&"charge":
					_charging = true
					_charge = 0.0
					_charge_move = index
					_charge_full_noted = false
				&"after_strike", &"on_hit":
					_armed[index] = not _armed[index]
					_puff_left = 0.3
				&"proximity":
					# A set trap mirrors its owner's: laid where the owner
					# aims now, lifted by a second press, or by a press
					# with a negative amount (thinned away, undone).
					if HatsuParts.is_set_trap(moves()[index]):
						if is_set(index) or amount < 0.0:
							_clear_set(index)
						else:
							_lay_trap(index)
							_tell(index, 0.7)
		&"release":
			if _input_move == index:
				_input_move = -1
				var c := carrier_of_move(index)
				if c:
					c.release()
			if _charging and _charge_move == index:
				if amount < MIN_CHARGE:
					_fizzle()
				else:
					_charging = false
					_charge = 0.0
					_charge_move = -1
		&"go":
			_armed[index] = false
			_fuse[index] = -1.0
			if _charging and _charge_move == index:
				_charging = false
				_charge = 0.0
				_charge_move = -1
			var c := _carrier(index)
			if c == null:
				return
			if HatsuParts.is_set_trap(moves()[index]):
				# The owner's set trap went off: at its mark here, or at
				# whoever the owner says stepped in.
				var at := set_trap_of(index).point if is_set(index) else (target.global_position if is_instance_valid(target) else player.global_position)
				_clear_set(index)
				_aim_trap(index, at, target)
			c.potency = _potencies(index).get(&"carrier", 1.0) * lerpf(0.6, 1.0, amount)
			if target and is_instance_valid(target):
				c.set_meta(&"trigger_target", target)
			elif c.has_meta(&"trigger_target"):
				c.remove_meta(&"trigger_target")
			c.begin(amount)
			c.release()
			_tell(index)
			move_fired.emit(index)
			if HatsuParts.trigger_of(moves()[index]) == &"echo":
				_echo_wait.append({"index": index, "left": HatsuParts.echo_lag(moves()[index])})


# --- In --------------------------------------------------------------------------------

func on_concealment_changed() -> void:
	super()
	for i in _carriers.size():
		var c: Variant = _carriers[i]
		if is_instance_valid(c):
			var carrier := c as HatsuCarrier
			if carrier.has_method(&"set_cloak"):
				carrier.set_cloak(_cloak_for(i))
			else:
				carrier.concealment = _cloak_for(i)
				carrier.on_concealment_changed()
	for i in _set.size():
		if is_set(i):
			(_set[i] as HatsuSetTrap).set_cloak(_cloak_for(i))


## Only the gather on the hands is this node's own to fade; every carrier
## hides itself (and joins "in_hidden" for Gyo).
func _apply_visibility(v: float) -> void:
	if is_instance_valid(_gather):
		fade_tree(_gather, v)


# --- The gather on the hands, and the pose ------------------------------------------

func _step_look(delta: float) -> void:
	var gathering := _charging or _puff_left > 0.0 or _any_armed() or _refine_glow > 0.0
	_puff_left = maxf(0.0, _puff_left - delta)
	_w_charge = lerpf(_w_charge, 1.0 if _charging else 0.0, 1.0 - exp(-(9.0 if _charging else 12.0) * delta))
	# The tell's flick: in fast, out over the rest of the tell.
	var tell_target := 1.0 if _tell_left > _tell_time * 0.55 else 0.0
	_w_tell = lerpf(_w_tell, tell_target, 1.0 - exp(-(30.0 if tell_target > 0.0 else 10.0) * delta))
	if _w_tell < 0.002 and tell_target == 0.0:
		_w_tell = 0.0
	if _charging or _w_tell > 0.0:
		_set_overlay(true)
	elif _overlay_on and _w_charge < 0.01:
		_set_overlay(false)
	if player.remote and not gathering:
		_show_gather(false)
		return
	if not gathering and not is_instance_valid(_gather):
		return
	_show_gather(gathering)
	if not is_instance_valid(_gather):
		return
	var hands := _hand_points()
	var c := _charge if _charging else 0.0
	var armed := 0.35 if _any_armed() else 0.0
	# The tell flashes the hands bright for a beat (a novice's longer).
	var tell := _tell_left / maxf(_tell_time, 0.01)
	armed += 0.6 * tell * tell
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
	# Mastery shows in the hands: a clumsy move gathers ragged and loose, a
	# mastered one draws in tight and clean; a milestone flares (refine).
	var m := mastery_of(_charge_move if _charging else move_index)
	var clean := smoothstep(0.45, 1.0, m)
	var ragged := 1.0 - smoothstep(0.0, 0.5, m)
	var flare := _refine_glow * _refine_glow
	for side in 2:
		var wisp := _gather_wisps[side]
		wisp.global_position = hands[side]
		var glow := _gather_glows[side]
		glow.global_position = hands[side]
		var size := 0.1 + 0.3 * c + 0.08 * armed + (0.07 * pulse if c >= 1.0 else 0.0) + 0.22 * flare
		glow.scale = Vector3.ONE * size * lerpf(1.0, 0.85, clean)
		var pm := wisp.process_material as ParticleProcessMaterial
		pm.emission_sphere_radius = lerpf(0.32, 0.14, c) * lerpf(1.0, 1.35, ragged) * lerpf(1.0, 0.75, clean) + 0.25 * flare
		pm.radial_accel_min = -lerpf(1.2, 3.5, c) * lerpf(1.0, 1.5, clean) + 2.5 * flare
		pm.radial_accel_max = -lerpf(1.8, 5.0, c) * lerpf(1.0, 1.5, clean) + 3.0 * flare
		pm.turbulence_noise_strength = lerpf(1.2, 2.6, ragged) * lerpf(1.0, 0.5, clean)
		pm.gravity = Vector3(0.0, 0.25 + 1.6 * flare, 0.0)
		wisp.amount_ratio = clampf(0.35 + c * 0.65 + (1.0 if _puff_left > 0.0 else 0.0) + armed + flare, 0.0, 1.0)
	_tint_gather(_charge_move if _charging else (_tell_index if _tell_left > 0.0 and _tell_index >= 0 else move_index))
	_gather_glow_mat.set_shader_parameter("strength", clampf(0.25 + 0.75 * c + armed + flare, 0.0, 1.0) * lerpf(0.8, 1.15, clean) * visibility())
	_gather_glow_mat.set_shader_parameter("roil", (0.3 + 0.5 * c) * lerpf(1.4, 0.6, clean) + ragged * 0.3)


## The gather and the tell in the move's own colour (HatsuTint): the glow
## takes the colour, the wisps its smoky haze. Re-applied only when the move
## (or its colour) changes.
func _tint_gather(index: int) -> void:
	if index < 0 or index >= move_count() or _gather_glow_mat == null:
		return
	var c := HatsuTint.of_move(moves()[index], design)
	if c == _gather_color:
		return
	_gather_color = c
	_gather_glow_mat.set_shader_parameter("color", Color(c.r, c.g, c.b))
	var haze := HatsuTint.haze(c)
	for wisp in _gather_wisps:
		if is_instance_valid(wisp) and wisp.process_material is ParticleProcessMaterial:
			(wisp.process_material as ParticleProcessMaterial).color = Color(haze.r, haze.g, haze.b, 1.0)


func _any_armed() -> bool:
	for armed in _armed:
		if armed:
			return true
	return false


func _show_gather(on: bool) -> void:
	if not on:
		if is_instance_valid(_gather):
			for wisp in _gather_wisps:
				wisp.emitting = false
			for glow in _gather_glows:
				glow.visible = false
		return
	if not is_instance_valid(_gather):
		_build_gather()
	for wisp in _gather_wisps:
		wisp.emitting = true
	for glow in _gather_glows:
		glow.visible = true


func _build_gather() -> void:
	_gather_color = Color(0, 0, 0, 0)
	_gather = Node3D.new()
	_gather.name = "Gather"
	_gather.top_level = true
	add_child(_gather)
	_gather_wisps.clear()
	_gather_glows.clear()
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = 0.3
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.1
	pm.gravity = Vector3(0.0, 0.25, 0.0)
	pm.radial_accel_min = -1.8
	pm.radial_accel_max = -1.2
	pm.damping_min = 0.8
	pm.damping_max = 1.6
	pm.scale_min = 0.5
	pm.scale_max = 1.1
	pm.scale_curve = _curve([Vector2(0, 0.6), Vector2(0.4, 1.0), Vector2(1, 0.15)])
	pm.color_ramp = _fade_ramp()
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 2.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	var wisp_mat := ShaderMaterial.new()
	wisp_mat.shader = WISP_SHADER
	wisp_mat.set_shader_parameter("energy", 1.6)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.13
	quad.material = wisp_mat
	_gather_glow_mat = ShaderMaterial.new()
	_gather_glow_mat.shader = GLOW_SHADER
	_gather_glow_mat.set_shader_parameter("energy", 3.0)
	_gather_glow_mat.set_shader_parameter("core", 0.16)
	_gather_glow_mat.set_shader_parameter("halo", 0.45)
	_gather_glow_mat.set_shader_parameter("pull", 0.7)
	var glow_quad := QuadMesh.new()
	glow_quad.size = Vector2.ONE
	glow_quad.material = _gather_glow_mat
	for side in 2:
		var wisp := GPUParticles3D.new()
		wisp.amount = 56
		wisp.lifetime = 0.55
		wisp.randomness = 0.4
		wisp.local_coords = false
		wisp.process_material = pm.duplicate() if side == 1 else pm
		wisp.draw_pass_1 = quad
		wisp.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
		wisp.emitting = false
		_gather.add_child(wisp)
		_gather_wisps.append(wisp)
		var glow := MeshInstance3D.new()
		glow.mesh = glow_quad
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glow.visible = false
		_gather.add_child(glow)
		_gather_glows.append(glow)
	if concealment > 0.0:
		fade_tree(_gather, visibility())


## World positions of the two hands (in front of the chest without a skeleton).
func _hand_points() -> Array[Vector3]:
	var fallback := player.global_position + Vector3.UP * 1.1
	var side := player.visual.global_basis.x if player.visual else Vector3.RIGHT
	var out: Array[Vector3] = [fallback + side * 0.25, fallback - side * 0.25]
	var pose: ProceduralPose = player.animator.pose if player.animator else null
	if pose == null or not pose.fists_ready:
		return out
	var skeleton := pose.get_skeleton()
	if skeleton == null:
		return out
	var xf := skeleton.get_global_transform_interpolated()
	out[0] = xf * pose.fists[0]
	out[1] = xf * pose.fists[1]
	return out


## While gathering, the body turns to where the cast will go (the lock-on
## target, else the crosshair: _aim_from).
func _face_aim() -> void:
	if player.remote:
		return
	var look := _aim_from(player.global_position + Vector3.UP * 1.3)
	if Vector2(look.x, look.z).length_squared() > 1e-4:
		player.aim_yaw = atan2(look.x, look.z)


func _set_overlay(on: bool) -> void:
	if on == _overlay_on or player == null or player.animator == null or player.animator.pose == null:
		return
	_overlay_on = on
	if on:
		player.animator.pose.add_overlay(_overlay)
	else:
		player.animator.pose.remove_overlay(_overlay)


## Gathering: the body sinks over its centre, elbows open, forearms level at
## the navel with the palms turned down as if pressing the aura into a
## shape; as it fills the shoulders rise and the hands quiver with it.
## Skeleton space: +X the character's left, +Y up, +Z forward.
func _pose_layer(pose: ProceduralPose, _delta: float) -> void:
	_pose_tell(pose)
	var w := _w_charge
	if w < 0.001:
		return
	var c := _charge
	var quiver := sin(Time.get_ticks_msec() * 0.047) * 1.6 * c * c * w
	pose.add_rotation("Spine", Vector3.RIGHT, 6.0 * w)
	pose.add_rotation("Spine2", Vector3.RIGHT, -3.0 * w - 4.0 * c * w)
	pose.add_rotation("Neck", Vector3.RIGHT, 8.0 * w - 3.0 * c * w)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "Shoulder", Vector3.BACK, (-4.0 - 5.0 * c) * s * w)
		pose.add_rotation(prefix + "Arm", Vector3.RIGHT, -22.0 * w)
		pose.add_rotation(prefix + "Arm", Vector3.BACK, (30.0 + 6.0 * c) * s * w)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, (-72.0 + quiver) * w)
		pose.add_rotation(prefix + "ForeArm", Vector3.UP, -38.0 * s * w)
		pose.add_rotation(prefix + "Hand", Vector3.RIGHT, (24.0 + quiver * 2.0) * w)
	pose.add_crouch((8.0 + 5.0 * c) * w)


## The tell: the hands snap forward from the chest, palms out, and the chest
## squares to it, a gesture an onlooker reads as "something is coming".
func _pose_tell(pose: ProceduralPose) -> void:
	var w := _w_tell * (1.0 - _w_charge)
	if w < 0.001:
		return
	pose.add_rotation("Spine2", Vector3.RIGHT, 4.0 * w)
	for side in 2:
		var s := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "Arm", Vector3.RIGHT, -38.0 * w)
		pose.add_rotation(prefix + "Arm", Vector3.BACK, 14.0 * s * w)
		pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -30.0 * w)
		pose.add_rotation(prefix + "Hand", Vector3.RIGHT, -28.0 * w)


# --- Aim (see the header) ----------------------------------------------------------

## The local player's casts aim through _aim_from while this is the selected
## technique (HatsuCarrier.set_aim_override; carriers already honour it).
func _install_aim() -> void:
	if _aim_installed or player == null or player.remote or not is_inside_tree():
		return
	HatsuCarrier.set_aim_override(player, _aim)
	_aim_installed = true


func _uninstall_aim() -> void:
	if not _aim_installed:
		return
	_aim_installed = false
	if player and is_instance_valid(player) and HatsuCarrier.aim_override(player) == _aim:
		HatsuCarrier.set_aim_override(player, Callable())


## Unit direction from `from` a cast takes: at the lock-on target if there
## is one; else at what the crosshair points at, bent toward a body close to
## it (HatsuParts.aim_assist: a wider cone and a firmer pull with mastery).
func _aim_from(from: Vector3) -> Vector3:
	if player == null or not player.is_inside_tree():
		return Vector3.FORWARD
	var combat: Object = player.get(&"combat")
	var lock: Variant = combat.get(&"lock") if combat else null
	if lock is LockOn and is_instance_valid((lock as LockOn).target):
		var to := LockOn.point_of((lock as LockOn).target) - from
		if to.length() > 0.4:
			return to.normalized()
	var forward: Vector3 = player.visual.global_basis.z if player.visual else Vector3.FORWARD
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return forward
	var centre := get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(centre)
	var normal := camera.project_ray_normal(centre)
	var point := origin + normal * EcCarrier.AIM_RANGE
	var query := PhysicsRayQueryParameters3D.create(origin, point)
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		point = hit.position
	var assist := HatsuParts.aim_assist(mastery_of(move_index))
	var best: Node3D = null
	var best_angle := deg_to_rad(assist.x)
	for body in LockOn.candidates(player):
		var at := LockOn.point_of(body)
		var off := at - origin
		if off.length() > EcCarrier.AIM_RANGE or off.dot(normal) <= 0.0:
			continue
		var angle := normal.angle_to(off.normalized())
		if angle < best_angle:
			best_angle = angle
			best = body
	if best:
		var at := LockOn.point_of(best)
		var along := origin + normal * (at - origin).length()
		point = along.lerp(at, assist.y)
	var direction := point - from
	if direction.length() < 1.0 or direction.dot(normal) <= 0.0:
		return normal
	return direction.normalized()


static func _fade_ramp() -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.25, Color(1, 1, 1, 0.9))
	gradient.add_point(0.7, Color(1, 1, 1, 0.5))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


static func _curve(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for p: Vector2 in points:
		curve.add_point(p)
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture


# --- The move's name, shown on a switch -----------------------------------------

func _show_banner() -> void:
	if player == null or player.remote or not is_inside_tree():
		return
	if not is_instance_valid(_banner):
		var layer := CanvasLayer.new()
		layer.name = "MoveBanner"
		layer.layer = 6
		add_child(layer)
		_banner = _MoveBanner.new()
		layer.add_child(_banner)
	var move := current_move()
	var line := ""
	var progress: Variant = nen.get(&"progress") if nen else null
	if progress is NenProgress:
		var m := mastery_of(move_index)
		line = HatsuParts.mastery_grade(m)
		if _refine_move == move_index and _refine_glow > 0.0:
			line = "%s  ·  %s" % [line, HatsuParts.milestone_line(move, HatsuParts.mastery_milestone(m))]
	_banner.show_move(HatsuParts.move_name(move), HatsuParts.effects_title(move),
		HatsuParts.part_name(HatsuParts.KIND_CARRIER, HatsuParts.carrier_of(move)), move_index, move_count(), line)


## A quiet line low on the screen: the move's name drawn out from a brush
## stroke, small pips for which of the moves it is, the parts beneath.
class _MoveBanner extends Control:
	var _name := ""
	var _detail := ""
	var _index := 0
	var _count := 1
	var _age := INF
	var _mastery := ""

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func show_move(move_name: String, effects: String, carrier: String, index: int, count: int, mastery := "") -> void:
		_name = move_name
		_mastery = mastery
		_detail = "%s  ·  %s" % [carrier, effects] if not effects.is_empty() else carrier
		_index = index
		_count = count
		_age = 0.0
		queue_redraw()

	func _process(delta: float) -> void:
		if _age > BANNER_TIME:
			return
		_age += delta
		queue_redraw()

	func _draw() -> void:
		if _age > BANNER_TIME:
			return
		var fade_in := smoothstep(0.0, 0.14, _age)
		var fade_out := 1.0 - smoothstep(BANNER_TIME - 0.5, BANNER_TIME, _age)
		var a := fade_in * fade_out
		if a <= 0.001:
			return
		var font := get_theme_default_font()
		var view := get_viewport_rect().size
		var centre := Vector2(view.x * 0.5, view.y * 0.23 - 6.0 * smoothstep(0.0, 0.3, _age))
		# A soft dark band behind it all, so it reads over sky and snow alike.
		var band_h := 74.0
		for k in 8:
			var u := float(k) / 7.0
			var half := lerpf(260.0, 120.0, u)
			draw_rect(Rect2(centre.x - half, centre.y - 46.0, half * 2.0, band_h), Color(0, 0, 0, 0.035 * a))
		# The stroke: drawn out from the middle, thick in the centre, thinning
		# to the ends, with a dry-brush second pass.
		var reach := 150.0 * (1.0 - pow(1.0 - smoothstep(0.0, 0.32, _age), 3.0))
		var y := centre.y + 10.0
		var steps := 24
		for i in steps:
			var u0 := float(i) / steps
			var u1 := float(i + 1) / steps
			var x0 := lerpf(-reach, reach, u0)
			var x1 := lerpf(-reach, reach, u1)
			var thick := 2.6 * (1.0 - absf(u0 * 2.0 - 1.0)) + 0.4
			draw_line(Vector2(centre.x + x0, y), Vector2(centre.x + x1, y), Color(1, 1, 1, 0.55 * a), thick, true)
			draw_line(Vector2(centre.x + x0, y + 2.5), Vector2(centre.x + x1, y + 2.5), Color(1, 1, 1, 0.16 * a * (1.0 - absf(u0 * 2.0 - 1.0))), 1.0, true)
		# The name, letter-spaced, settling as it appears.
		var size := 26
		var spacing := lerpf(6.0, 2.5, smoothstep(0.0, 0.4, _age))
		var width := 0.0
		for ch in _name:
			width += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing
		width -= spacing
		var x := centre.x - width * 0.5
		for ch in _name:
			draw_string(font, Vector2(x + 1.5, centre.y + 1.5), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.45 * a))
			draw_string(font, Vector2(x, centre.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(1, 1, 1, 0.95 * a))
			x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing
		# Which move: small diamonds above the name.
		if _count > 1:
			var gap := 16.0
			var left := centre.x - gap * (_count - 1) * 0.5
			for i in _count:
				var p := Vector2(left + gap * i, centre.y - size - 6.0)
				var r := 4.0 if i == _index else 2.6
				var points := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
				draw_colored_polygon(points, Color(1, 1, 1, (0.95 if i == _index else 0.35) * a))
		# The parts, small and grey.
		var detail_size := 13
		var dw := font.get_string_size(_detail, HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size).x
		draw_string(font, Vector2(centre.x - dw * 0.5, y + 20.0), _detail, HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size,
			Color(0.82, 0.86, 0.9, 0.7 * a))
		# How well it is known (mastery), and what a milestone just refined.
		if not _mastery.is_empty():
			var mw := font.get_string_size(_mastery, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string(font, Vector2(centre.x - mw * 0.5, y + 38.0), _mastery, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
				Color(1.0, 0.97, 0.9, 0.8 * a))
