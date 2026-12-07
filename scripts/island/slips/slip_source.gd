class_name SlipSource
extends Node3D
## CONTRACT (main agent; implemented by the slip-gameplay agent). One place
## a slip can be taken from: a hidden slip, a buried box, a sealed shrine
## door, a market stall, a drifting slip. Both the player and AI rivals take
## through this API, so a slip is never taken twice and every grant goes
## through Island (copy limits stay true).
##
## In group "slip_source". `source` is a SlipCatalog.SOURCES id; `place` an
## IslandLayout place id. A source shows its slip only while `available()`;
## after a take it refills later (a fresh slip id from the spawner, if the
## island can still make one).
##
## `skills` describes what the taker is doing right now, the same shape for
## the player and rivals: {"gyo": bool, "en": bool, "ko": bool, "ren": bool,
## "zetsu": bool, "in": bool, "power": float 0..1 (their Nen level)}. A
## hidden slip needs gyo, a felt one en, a sealed one ko, and so on.
## (IslandSkills.base() / of_player() build it; the optional keys "visitor",
## "offer", "ko_charge", "en_radius", "ryu_bias", "shu" refine it.)
##
## How each kind plays (the Nen rule it follows):
## - hidden: the island's master hid it with In. Plain sight passes over it;
##   Gyo condenses it out of the air (SlipInHidden, the game's In reveal).
##   Takes need gyo.
## - felt: buried under turned earth. En (aura spread round the body feels
##   what is inside it) answers with a faint pulse ring on the ground; dig
##   it up with interact while the feel is fresh (EN_MEMORY s). Takes need
##   en, or a visitor who sensed it moments ago.
## - sealed: a chest under a paper seal. Only a Ko blow (all the aura in one
##   limb) tears it: the seal burns away, the lid jumps, the slip rises. A
##   plain blow just rings off it. Rivals pass {"ko": true} with enough
##   power. Once torn anyone can take it, until the seal re-forms.
## - market: a stall that swaps one of your spare slips (a working, a
##   non-register treasure, or a second copy of a register one) for its own.
## - task: the notice board or the inn post: an original task (TASKS);
##   reading it accepts it, and the slip is granted on completion.
## - trial: a girded stone: a Nen trial (TRIALS: hold Ren, hold a Ryu lean,
##   a Shu-coated strike); standing in its circle starts it.
## - drift: blown about the island on the wind, then settles; catch it.
##
## Rivals: tasks and trials keep progress per visitor; call
## `report(visitor, skills, delta, at)` while working on one (the slip is
## granted when it completes). Everything else is can_take / take.

signal taken(visitor: String, slip_id: StringName)
## A task's or trial's progress for `visitor` changed (0..1).
signal progressed(visitor: String, progress: float)

## Interact reach (m, flat) for the player.
const REACH := 2.4
## Beyond this the source doesn't look at the local player at all.
const PERCEIVE := 30.0
## A hidden slip counts as seen above this Gyo reveal.
const SEEN_REVEAL := 0.35
## Seconds an En reading of a buried slip stays good for digging.
const EN_MEMORY := 12.0
## Seconds a dig takes.
const DIG_TIME := 1.2
## Seconds a torn seal stays open before it re-forms (slip still inside).
const SEAL_REFORM := 45.0
## Radius (m) of a trial's circle.
const TRIAL_RADIUS := 2.4

## Notice-board tasks: data, so a designer adds rows. Kinds: zetsu_at /
## ren_at (hold the state within the place's radius + 4 m for `need` s),
## hold_source (own any slip found by `source`), visits (`need` places).
const TASKS := [
	{"id": &"quiet_shrine", "text": "Sit in Zetsu by the forest shrine for 20 s", "kind": &"zetsu_at", "place": &"forest_shrine", "need": 20.0},
	{"id": &"proof_en", "text": "Show the board a slip that En found", "kind": &"hold_source", "source": &"felt", "need": 1.0},
	{"id": &"proof_gyo", "text": "Show the board a slip that only Gyo could see", "kind": &"hold_source", "source": &"hidden", "need": 1.0},
	{"id": &"walk_round", "text": "Set foot in four places on the island", "kind": &"visits", "need": 4.0},
	{"id": &"pier_watch", "text": "Hold Ren at the end of the pier for 12 s", "kind": &"ren_at", "place": &"pier", "need": 12.0},
	{"id": &"tower_quiet", "text": "Sit in Zetsu beneath the old watchtower for 15 s", "kind": &"zetsu_at", "place": &"watchtower", "need": 15.0},
]

## Shrine trials. `need` grows with the slip's rarity (need + per_rarity × r).
const TRIALS := {
	&"ren": {"text": "Hold Ren inside the circle for %d s", "need": 8.0, "per_rarity": 3.0},
	&"ryu": {"text": "Hold a 70 / 30 Ryu lean inside the circle for %d s", "need": 5.0, "per_rarity": 2.0, "bias": 0.4},
	&"shu": {"text": "Strike the stone with a Shu-coated stave", "need": 1.0, "per_rarity": 0.0},
	&"hatsu": {"text": "Show the stone your Hatsu inside the circle, %d times", "need": 3.0, "per_rarity": 0.0},
}

## The legendary notice-board prize: every errand, not one.
const ERRANDS_TASK := {"id": &"all_errands", "text": "Finish three errands from the board and the inn", "kind": &"errands", "need": 3.0}

## Errands finished per visitor (task completions anywhere on the island).
static var errands_done := {}

## The slip waiting here (&"" while empty).
var slip_id: StringName = &""
var source: StringName = &"hidden"
var place: StringName = &""

## The session to grant through; null = the "Island" autoload. Tests inject
## a stand-in with the same members.
var session: Object
## Optional id -> entry lookup (tests); default SlipCatalog.entry.
var catalog: Callable
## Task row (TASKS) or trial id (TRIALS keys) for those kinds; the spawner
## picks them from the island seed.
var task: Dictionary = {}
var trial: StringName = &"ren"
## Sealed: the seal is whole.
var sealed := true
## Drift: settled on the ground (after its flight).
var settled := false

var _fuda: SlipFuda
var _veil: SlipInHidden
var _dressing: Node3D
var _prompt: IslandPrompt
var _ring: MeshInstance3D
var _smoke: MeshInstance3D
var _built := false
var _time := 0.0
var _progress := {}
var _done := {}
var _accepted := {}
var _sensed := {}
var _seal_reform := 0.0
var _seal_burn := 0.0
var _lid_open := 0.0
var _ring_strength := 0.0
var _pulse := -1.0
var _digging := -1.0
var _claim := INF
var _offer_text := ""
## The key cap shown before the offer ("" for a plain hint).
var _offer_key := ""
var _seen_marked := false
var _drift_velocity := Vector3.ZERO
var _drift_left := 0.0
var _drift_rng := RandomNumberGenerator.new()
## Drift: its flight is over and it is coming down. Without this, a slip
## whose sideways drift died out before it reached the ground (it comes
## down at 0.6 m/s from up to 4 m, the drift stops after ~4.7 s) took off on
## a fresh flight instead of settling.
var _drift_falling := false
var _hatsu_was := {}


func _ready() -> void:
	add_to_group(&"slip_source")
	_build()


# --- Contract ----------------------------------------------------------------------

func available() -> bool:
	return slip_id != &""


## True if a taker doing `skills` could take it now (perception, seals...).
func can_take(skills: Dictionary) -> bool:
	if not available():
		return false
	var visitor := str(skills.get("visitor", ""))
	match source:
		&"hidden":
			return bool(skills.get("gyo", false))
		&"felt":
			return bool(skills.get("en", false)) or _sensed_recently(visitor)
		&"sealed":
			if not sealed:
				return true
			return bool(skills.get("ko", false)) and float(skills.get("power", 0.0)) >= seal_power()
		&"market":
			return is_tradable(skills.get("offer", &""), _case_of(visitor), _lookup())
		&"task", &"trial":
			return _done.has(visitor)
		&"drift", &"beast":
			return true
	return false


## Takes the slip for `visitor` (Island.request_grant). True on success.
func take(visitor: String, skills: Dictionary) -> bool:
	var s := skills.duplicate()
	if not s.has("visitor") or str(s.visitor).is_empty():
		s.visitor = visitor
	if not can_take(s):
		return false
	var island := _island()
	if island == null:
		return false
	var id := slip_id
	var ok := false
	if source == &"market":
		ok = _trade(island, visitor, StringName(s.get("offer", &"")))
	else:
		ok = bool(island.request_grant(visitor, id, source))
	if not ok:
		# The island can't make it any more (copy limit, closed): it fades.
		var state: Variant = island.get(&"state")
		if state and state.has_method(&"can_make") and not state.can_make(id):
			_vanish()
		return false
	if source == &"sealed" and sealed:
		_break_seal(false)
	slip_id = &""
	_done.erase(visitor)
	_progress.erase(visitor)
	_accepted.erase(visitor)
	_send_fuda_to(visitor)
	taken.emit(visitor, id)
	return true


# --- Setup (spawner) -------------------------------------------------------------------

## Puts slip `id` here (a fill or refill) and resets the kind's state: the
## seal re-forms, the task and trial progress clears.
func set_slip(id: StringName) -> void:
	slip_id = id
	_progress.clear()
	_done.clear()
	_sensed.clear()
	_seen_marked = false
	if _digging >= 0.0:
		_digging = -1.0
		_reset_mound()
	if source == &"sealed":
		sealed = true
	if source == &"drift":
		settled = false
		_drift_left = 0.0
		_drift_falling = false
	if source == &"trial" and id != &"":
		trial = trial_for(_entry(id))
	if source == &"task" and id != &"" and int(_entry(id).get("rarity", 0)) >= 3:
		task = ERRANDS_TASK
	if _built:
		_show_slip()


func entry() -> Dictionary:
	return _entry(slip_id)


func rarity() -> int:
	return int(entry().get("rarity", 0))


## The trial a slip is won in, read from its catalog line ("won in a Ryu
## trial ..."); params "trial" wins if the catalog sets one. Ren otherwise.
static func trial_for(e: Dictionary) -> StringName:
	var p: Dictionary = e.get("params", {})
	if p.has("trial"):
		return StringName(str(p.trial))
	var found := str(e.get("found", "")) + " " + str(e.get("text", ""))
	for key: String in ["Hatsu", "Ryu", "Shu", "Ren"]:
		if found.contains(key + " trial"):
			return StringName(key.to_lower())
	return &"ren"


## Nen level a seal of this rarity asks of a rival's Ko (0.1 .. 0.7).
func seal_power() -> float:
	return 0.1 + 0.2 * rarity()


## Ko charge a blow must carry to tear this seal.
func ko_needed() -> float:
	return 0.2 + 0.1 * rarity()


## Seconds (or count) a task or trial asks.
func need() -> float:
	if source == &"task":
		return float(task.get("need", 1.0))
	var t: Dictionary = TRIALS.get(trial, TRIALS[&"ren"])
	return float(t.need) + float(t.per_rarity) * rarity()


## The task's or trial's line, for prompts and the HUD.
func goal_text() -> String:
	if source == &"task":
		return str(task.get("text", "A notice, too weathered to read"))
	if source == &"trial":
		var t: Dictionary = TRIALS.get(trial, TRIALS[&"ren"])
		return str(t.text) % int(need()) if str(t.text).contains("%d") else str(t.text)
	return ""


func progress_of(visitor: String) -> float:
	if _done.has(visitor):
		return 1.0
	return clampf(float(_progress.get(visitor, 0.0)) / maxf(need(), 0.001), 0.0, 1.0)


func accepted(visitor: String) -> bool:
	return _accepted.has(visitor) or source == &"trial"


# --- Tasks and trials (player and rivals) -------------------------------------------------

## Advances `visitor`'s task or trial by `delta` seconds of what they are
## doing (`skills`, standing at `at`). Completion grants the slip.
func report(visitor: String, skills: Dictionary, delta: float, at := Vector3.INF) -> void:
	if not available() or _done.has(visitor) or (source != &"task" and source != &"trial"):
		return
	if source == &"task":
		_accepted[visitor] = true
	var before := float(_progress.get(visitor, 0.0))
	var now := before
	var where := at if at != Vector3.INF else global_position
	if source == &"task":
		match StringName(task.get("kind", &"")):
			&"zetsu_at":
				now = _hold(before, bool(skills.get("zetsu", false)) and _near_place(where, task.get("place", &"")), delta)
			&"ren_at":
				now = _hold(before, bool(skills.get("ren", false)) and _near_place(where, task.get("place", &"")), delta)
			&"hold_source":
				now = need() if _holds_from(visitor, task.get("source", &"")) else 0.0
			&"visits":
				now = float(_visited(visitor))
			&"errands":
				now = float(errands_done.get(visitor, 0))
	else:
		var inside := _flat(where).distance_to(_flat(global_position)) <= TRIAL_RADIUS
		match trial:
			&"ren":
				now = _hold(before, inside and bool(skills.get("ren", false)), delta)
			&"ryu":
				var lean := absf(float(skills.get("ryu_bias", 0.0))) >= float(TRIALS[&"ryu"].bias) - 0.01
				now = _hold(before, inside and lean, delta)
			&"shu":
				pass # Only a coated strike on the stone counts (take_strike).
			&"hatsu":
				# Each new use counts (the rising edge), not holding it.
				var using := inside and bool(skills.get("hatsu", false))
				if using and not _hatsu_was.get(visitor, false):
					now = before + 1.0
				_hatsu_was[visitor] = using
	now = clampf(now, 0.0, need())
	if not is_equal_approx(now, before):
		_progress[visitor] = now
		progressed.emit(visitor, progress_of(visitor))
	if now >= need() - 0.0001:
		_complete(visitor, skills)


func _hold(value: float, holding: bool, delta: float) -> float:
	# Holding builds it; letting go drains it back, quicker than it grew.
	return value + delta if holding else maxf(0.0, value - delta * 1.5)


func _complete(visitor: String, skills: Dictionary) -> void:
	_done[visitor] = true
	if source == &"task" and task.get("kind", &"") != &"errands":
		errands_done[visitor] = int(errands_done.get(visitor, 0)) + 1
	progressed.emit(visitor, 1.0)
	var s := skills.duplicate()
	s.visitor = visitor
	take(visitor, s)


func _near_place(at: Vector3, place_id: Variant) -> bool:
	# "The end of the pier": the whole deck counts, not only the quay end.
	if StringName(str(place_id)) == &"pier" and IslandLayout.PIER_RECT.grow(1.0).has_point(_flat(at)):
		return true
	var p := IslandLayout.place(StringName(str(place_id)))
	if p.is_empty():
		return _flat(at).distance_to(_flat(global_position)) <= 6.0
	var c: Vector3 = p.at
	return _flat(at).distance_to(Vector2(c.x, c.z)) <= float(p.radius) + 4.0


func _holds_from(visitor: String, from: Variant) -> bool:
	var case := _case_of(visitor)
	if case == null:
		return false
	var ids: Array = []
	ids.append_array(case.pockets)
	for l: Dictionary in case.loose:
		ids.append(l.id)
	for id: StringName in ids:
		if id != &"" and _entry(id).get("source", &"") == StringName(str(from)):
			return true
	return false


func _visited(visitor: String) -> int:
	var island := _island()
	var state: Variant = island.get(&"state") if island else null
	if state == null or not state.visitors.has(visitor):
		return 0
	var v: Dictionary = state.visitors[visitor]
	return (v.get("visited", []) as Array).size()


# --- Market ----------------------------------------------------------------------------

## True if `id` is something a stall takes in trade: a working, a treasure
## outside the register, or a register treasure held twice (a spare). With
## no case to check, register treasures are refused.
static func is_tradable(id: Variant, case: SlipCase, lookup := Callable()) -> bool:
	var sid := StringName(str(id)) if id != null else &""
	if sid == &"":
		return false
	var e: Dictionary = lookup.call(sid) if lookup.is_valid() else SlipCatalog.entry(sid)
	if e.is_empty():
		return false
	if e.kind == SlipCatalog.Kind.WORKING:
		return true
	if e.kind == SlipCatalog.Kind.TREASURE:
		if not e.get("register", false):
			return true
		return case != null and case.count(sid) > 1
	return false


## What a visitor with `case` would offer at a stall: the commonest spare,
## loose slips first (they would dissolve anyway). &"" if nothing.
static func offer_for(case: SlipCase, lookup := Callable()) -> StringName:
	if case == null:
		return &""
	var best: StringName = &""
	var best_score := INF
	var ids: Array = []
	for l: Dictionary in case.loose:
		ids.append([l.id, 0])
	for id: StringName in case.pockets:
		if id != &"":
			ids.append([id, 10])
	for pair: Array in ids:
		var id: StringName = pair[0]
		if not is_tradable(id, case, lookup):
			continue
		var e: Dictionary = lookup.call(id) if lookup.is_valid() else SlipCatalog.entry(id)
		var score := float(pair[1]) + float(e.get("rarity", 0)) * 2.0
		if score < best_score:
			best_score = score
			best = id
	return best


## The stall's own visitor id: what it takes in trade is handed to it
## (Island.request_transfer) and, never pocketed, dissolves under the
## island's loose rule after LOOSE_LIFE, freeing the copy. No body, so no
## working with reach can touch it; the HUD leaves it out of target lists.
const MARKET_VISITOR := "market"


## The swap: Island.request_trade when the core offers it; otherwise the
## offer goes to the stall (request_transfer) and the stall's slip is granted
## (request_grant). A refused grant hands the offer back.
func _trade(island: Object, visitor: String, offer: StringName) -> bool:
	var state: Variant = island.get(&"state")
	var case := _case_of(visitor)
	if state == null or case == null or not is_tradable(offer, case, _lookup()):
		return false
	if island.has_method(&"request_trade"):
		return bool(island.call(&"request_trade", visitor, offer, slip_id, source))
	if not state.can_make(slip_id):
		return false
	if not state.visitors.has(MARKET_VISITOR) and island.has_method(&"request_arrive"):
		island.request_arrive(MARKET_VISITOR, "The Market")
	if not bool(island.request_transfer(visitor, MARKET_VISITOR, offer)):
		return false
	if bool(island.request_grant(visitor, slip_id, source)):
		return true
	island.request_transfer(MARKET_VISITOR, visitor, offer)
	return false


# --- Strikes (sealed chest, Shu stone) -------------------------------------------------------

## A blow on the chest or the trial stone (PlayerCombat and Hatsu find this
## by walking up from the collider). A Ko blow with enough charge tears a
## seal; a coated stave completes a Shu trial; anything else rings off.
func take_strike(strike: Strike) -> DamageModel.Result:
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density, 2.0, strike.strength)
	var by := IslandSkills.visitor_of(strike.attacker)
	var root := get_tree().current_scene if is_inside_tree() else null
	if source == &"sealed" and sealed and available():
		if strike.ko_charge * maxf(strike.strength, 0.5) >= ko_needed():
			_break_seal(true)
			result.damage = 18.0
			if root:
				DamageNumber.caption(root, strike.point, "SEAL BROKEN")
		else:
			result.damage = 0.0
			result.blocked = true
			_flash_seal()
			if root:
				DamageNumber.caption(root, strike.point, "SEALED · KO")
		return result
	if source == &"trial" and trial == &"shu" and available():
		if _coated(strike) and not by.is_empty():
			_progress[by] = need()
			result.damage = 12.0
			if root:
				DamageNumber.caption(root, strike.point, "SHU")
			_complete(by, IslandSkills.base(by))
		else:
			result.damage = 0.0
			result.blocked = true
			if root:
				DamageNumber.caption(root, strike.point, "COAT IT · SHU")
		return result
	result.damage = 0.0
	result.blocked = true
	return result


## The blow came from a held object coated with Shu.
static func _coated(strike: Strike) -> bool:
	if strike.caption.contains("SHU"):
		return true
	var attacker := strike.attacker
	var combat: Variant = attacker.get(&"combat") if attacker else null
	var hands: Variant = combat.get(&"hands") if combat else null
	return hands != null and bool(hands.holding) and float(hands.coat) > 0.4


func _break_seal(by_blow: bool) -> void:
	if not sealed:
		return
	sealed = false
	_seal_reform = SEAL_REFORM
	NenSfx.play(&"ko_impact" if by_blow else &"cal_seal", global_position + Vector3.UP * 0.4, -4.0, 1.1)
	NenSfx.play(&"cal_unroll", global_position + Vector3.UP * 0.4, -8.0, 1.0)
	_puff(Vector3(0, 0.45, 0.3), 1.2)


func _flash_seal() -> void:
	NenSfx.play(&"hit_blocked", global_position + Vector3.UP * 0.4, -6.0, 0.8)
	var seal := _dressing.get_node_or_null(^"Seal") if _dressing else null
	if seal:
		var t := create_tween()
		t.tween_property(seal, ^"scale", Vector3.ONE * 1.12, 0.06)
		t.tween_property(seal, ^"scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_SINE)


# --- Building ----------------------------------------------------------------------------

func _build() -> void:
	_built = true
	var seed_value := int(hash(global_position.snapped(Vector3.ONE * 0.1)))
	match source:
		&"felt":
			_dressing = SlipDressing.soil_patch(seed_value)
			_ring = SlipFx.ground_ring(1.3)
			add_child(_ring)
		&"sealed":
			_dressing = SlipDressing.chest()
			add_to_group(&"strike_target")
		&"market":
			_dressing = SlipDressing.stall()
		&"task":
			_dressing = SlipDressing.notice_board(place == &"inn")
		&"trial":
			_dressing = SlipDressing.trial_stone()
			_ring = SlipFx.ground_ring(TRIAL_RADIUS)
			add_child(_ring)
		&"hidden":
			_veil = SlipInHidden.new()
			_veil.position = Vector3(0, 1.0, 0)
			add_child(_veil)
	if _dressing:
		add_child(_dressing)
	if source == &"sealed" or source == &"felt":
		# A faint breath of aura over something shut away: enough for an eye
		# that knows to look, nothing like the slip itself.
		var mat := SlipFx.material(&"smoke")
		mat.set_shader_parameter(&"strength", 0.0)
		mat.set_shader_parameter(&"speed", 0.2)
		_smoke = SlipFx.billboard(mat, Vector2(0.7, 1.1))
		_smoke.position = Vector3(0, 0.75 if source == &"sealed" else 0.4, 0)
		add_child(_smoke)
	_drift_rng.seed = seed_value
	_show_slip()


## The Shu trial needs something to coat: a stave leans by the stone unless
## one is already lying close.
func _place_stave() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"holdable"):
		if node is Node3D and (node as Node3D).global_position.distance_to(global_position) < 6.0:
			return
	var stave := HeldObject.new()
	stave.kind = HeldObject.Kind.STICK
	get_parent().add_child(stave)
	stave.global_position = global_position + global_basis.x * 1.1 + Vector3.UP * 0.4
	stave.rotation = Vector3(0.0, 0.3, PI * 0.5)


## Builds (or clears) the slip's paper for the current slip id.
func _show_slip() -> void:
	if source == &"trial":
		# The Shu trial's stone takes blows (and wants a stave beside it).
		if trial == &"shu" and available():
			add_to_group(&"strike_target")
			_place_stave.call_deferred()
		elif is_in_group(&"strike_target"):
			remove_from_group(&"strike_target")
	_clear_fuda()
	if not available():
		return
	var e := entry()
	_fuda = SlipFuda.make(str(e.get("kanji", "札")), int(e.get("rarity", 0)))
	match source:
		&"hidden":
			_veil.set_fuda(_fuda)
		&"felt":
			_fuda.hovering = false
			_fuda.position = Vector3(0, -0.3, 0)
			_fuda.rotation.x = -PI * 0.5
			_fuda.presence = 0.0
			add_child(_fuda)
		&"sealed":
			_fuda.position = Vector3(0, 0.25, 0)
			_fuda.presence = 0.0
			add_child(_fuda)
		&"market":
			var hang := _dressing.get_node(^"Hang") as Node3D
			_fuda.hovering = false
			hang.add_child(_fuda)
		&"task":
			var pin := _dressing.get_node(^"Pin") as Node3D
			_fuda.hovering = false
			pin.add_child(_fuda)
		&"trial":
			_fuda.position = Vector3(0, 2.2, 0)
			_fuda.presence = 0.35
			add_child(_fuda)
		&"drift":
			# On the wind it reads from across a meadow: larger, a trail of
			# aura smoke, a glint now and then (SlipFuda.set_drift).
			_fuda.position = Vector3(0, 0.0 if settled else 1.0, 0)
			add_child(_fuda)
			if settled:
				_fuda.hovering = false
				_fuda.rotation = Vector3(-PI * 0.5, 0, 0)
			_fuda.set_drift(SlipFuda.Drift.SETTLED if settled else SlipFuda.Drift.FLYING)
		_:
			_fuda.position = Vector3(0, 1.0, 0)
			add_child(_fuda)


func _clear_fuda() -> void:
	if _fuda and is_instance_valid(_fuda):
		if source == &"hidden" and _veil:
			_veil.set_fuda(null)
		else:
			_fuda.queue_free()
	_fuda = null


## The slip flies into the taker's hand (the paper leaves the source).
func _send_fuda_to(visitor: String) -> void:
	if _fuda == null or not is_instance_valid(_fuda):
		return
	var fuda := _fuda
	_fuda = null
	if _veil:
		_veil._aura_nodes.erase(fuda)
		_veil.fuda = null
	fuda.presence = 1.0
	fuda.hovering = false
	var body := _body_of(visitor)
	var scene := get_tree().current_scene if is_inside_tree() else null
	if scene and fuda.is_inside_tree():
		fuda.reparent(scene)
	fuda.fly_to(body)
	NenSfx.play(&"cal_seal", global_position + Vector3.UP, -10.0, 1.2)


## The slip can't exist any more: it frays away and the source is empty.
func _vanish() -> void:
	slip_id = &""
	if _fuda and is_instance_valid(_fuda):
		if _veil:
			_veil._aura_nodes.erase(_fuda)
			_veil.fuda = null
		_fuda.dissolve()
	_fuda = null


func _puff(at: Vector3, size: float) -> void:
	var mat := SlipFx.material(&"smoke")
	mat.set_shader_parameter(&"speed", 0.9)
	mat.set_shader_parameter(&"seed", randf())
	var puff := SlipFx.billboard(mat, Vector2(0.8, 1.2) * size)
	puff.position = at
	add_child(puff)
	var t := puff.create_tween()
	t.set_parallel(true)
	t.tween_method(func(v: float) -> void: mat.set_shader_parameter(&"strength", v), 0.9, 0.0, 1.4).set_ease(Tween.EASE_OUT)
	t.tween_property(puff, ^"scale", Vector3.ONE * 2.2, 1.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(puff, ^"position", at + Vector3.UP * 0.6, 1.4)
	t.chain().tween_callback(puff.queue_free)


# --- Frame -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	_step_kind(delta)
	var player := _local_player()
	var near := player != null and _flat(player.global_position).distance_to(_flat(global_position)) < PERCEIVE
	_offer_text = ""
	_offer_key = ""
	_claim = INF
	if near and available():
		_step_local(player, delta)
	elif player != null and source == &"task" and available() and StringName(task.get("kind", &"")) in [&"zetsu_at", &"ren_at", &"visits"] \
			and _accepted.has(IslandSkills.visitor_of(player)):
		# An accepted errand keeps counting away from the board: it is done
		# elsewhere (Zetsu at the shrine, Ren on the pier, places walked).
		# "Show the board a slip" still means coming back to the board.
		report(IslandSkills.visitor_of(player), IslandSkills.of_player(player), delta, player.global_position)
	_update_prompt(player)


## What happens whether anyone is near: seals re-forming, the chest lid,
## the drift's flight, ring and smoke fades.
func _step_kind(delta: float) -> void:
	match source:
		&"sealed":
			if not sealed and available():
				_seal_reform -= delta
				if _seal_reform <= 0.0:
					sealed = true
			var want_burn := 0.0 if (sealed and available()) else 1.2
			_seal_burn = move_toward(_seal_burn, want_burn, delta * (1.5 if want_burn > _seal_burn else 0.4))
			var seal := _dressing.get_node_or_null(^"Seal/Paper") as MeshInstance3D
			if seal:
				(seal.material_override as ShaderMaterial).set_shader_parameter(&"burn", _seal_burn)
			var ink := _dressing.get_node_or_null(^"Seal/Ink") as Label3D
			if ink:
				ink.modulate.a = 1.0 - clampf(_seal_burn, 0.0, 1.0)
			var open := 0.0 if sealed or not available() else 1.0
			_lid_open = move_toward(_lid_open, open, delta * (6.0 if open > _lid_open else 1.2))
			var lid := _dressing.get_node_or_null(^"Lid") as Node3D
			if lid:
				lid.rotation.x = -0.75 * UiStyle.smooth(_lid_open)
			if _fuda and is_instance_valid(_fuda):
				_fuda.presence = move_toward(_fuda.presence, _lid_open, delta * 2.0)
				_fuda.position.y = lerpf(0.25, 0.85, UiStyle.smooth(_lid_open))
			_set_smoke(0.22 if sealed and available() else 0.0, delta)
		&"felt":
			_set_smoke(0.1 if available() else 0.0, delta)
		&"drift":
			_step_drift(delta)
	if _ring:
		var mat := _ring.material_override as ShaderMaterial
		if source == &"felt":
			if _pulse >= 0.0:
				_pulse += delta * 0.7
				if _pulse > 1.0:
					_pulse = 0.0 if _ring_strength > 0.3 else -1.0
			mat.set_shader_parameter(&"pulse", _pulse)
			mat.set_shader_parameter(&"fill", 1.0)
			_ring_strength = move_toward(_ring_strength, 0.0, delta / EN_MEMORY)
			mat.set_shader_parameter(&"strength", _ring_strength * 0.8)
			_ring.visible = _ring_strength > 0.003
		else:
			_ring.visible = available()


func _set_smoke(target: float, delta: float) -> void:
	if _smoke == null:
		return
	var mat := _smoke.material_override as ShaderMaterial
	var now := float(mat.get_shader_parameter(&"strength"))
	now = move_toward(now, target, delta * 0.5)
	mat.set_shader_parameter(&"strength", now)
	_smoke.visible = now > 0.002 and SlipFx.detail() >= GraphicsQuality.LOW


## The local player near an available slip: perception, progress, the offer.
func _step_local(player: Node3D, delta: float) -> void:
	var skills := IslandSkills.of_player(player)
	var visitor: String = skills.visitor
	var dist := _flat(player.global_position).distance_to(_flat(global_position))
	match source:
		&"hidden":
			var seen := _veil != null and _veil.reveal >= SEEN_REVEAL
			if seen:
				_mark_seen()
			if seen and dist <= REACH and skills.gyo:
				_offer("take the slip", dist)
		&"felt":
			var en_r := float(skills.en_radius)
			if skills.en and player.global_position.distance_to(global_position) <= en_r + 0.3:
				if not _sensed_recently(visitor):
					NenSfx.play(&"en_ping", global_position, -10.0, 0.9)
				_sensed[visitor] = _time
				_ring_strength = 1.0
				if _pulse < 0.0:
					_pulse = 0.0
				_mark_seen()
			if _digging >= 0.0:
				_step_dig(player, skills, dist, delta)
			elif dist <= REACH and can_take(skills):
				_offer("dig", dist)
		&"sealed":
			if dist <= REACH + 1.0:
				_mark_seen()
				if sealed:
					_offer_key = Settings.hint(&"ko")
					_offer_text = "sealed · a Ko strike tears it"
					_claim = dist + 100.0 # A hint, never the interact target.
				else:
					_offer("take the slip", dist)
		&"market":
			if dist <= REACH + 0.6:
				_mark_seen()
				var e := entry()
				if skills.offer != &"":
					_offer("trade %s for %s" % [_name_of(skills.offer), str(e.get("name", "a slip"))], dist)
				else:
					_offer_text = "%s · bring a working or a spare slip to trade" % str(e.get("name", "A slip"))
					_claim = dist + 100.0
		&"task":
			if _accepted.has(visitor):
				report(visitor, skills, delta, player.global_position)
			if dist <= REACH + 0.6:
				if not _accepted.has(visitor):
					_offer("read the notice", dist)
				else:
					_offer_text = "%s · %d%%" % [goal_text(), roundi(progress_of(visitor) * 100.0)]
					_claim = dist + 100.0
		&"trial":
			report(visitor, skills, delta, player.global_position)
			if _ring:
				(_ring.material_override as ShaderMaterial).set_shader_parameter(&"fill", progress_of(visitor))
				(_ring.material_override as ShaderMaterial).set_shader_parameter(&"strength", 0.55 + 0.45 * progress_of(visitor))
			if _fuda and is_instance_valid(_fuda):
				_fuda.presence = 0.35 + 0.65 * progress_of(visitor)
			if dist <= TRIAL_RADIUS + 1.0:
				_mark_seen()
				_offer_text = "%s · %d%%" % [goal_text(), roundi(progress_of(visitor) * 100.0)]
				_claim = dist + 100.0
		&"drift":
			if player.global_position.distance_to(_fuda_point()) <= REACH + 0.2:
				_mark_seen()
				_offer("catch the slip", dist)


func _offer(verb: String, dist: float) -> void:
	_offer_key = Settings.hint(&"interact")
	_offer_text = verb
	_claim = dist


func _mark_seen() -> void:
	if _seen_marked or not available():
		return
	_seen_marked = true
	IslandGuide.mark(slip_id)


func _sensed_recently(visitor: String) -> bool:
	return _sensed.has(visitor) and _time - float(_sensed[visitor]) <= EN_MEMORY


func _step_dig(player: Node3D, skills: Dictionary, dist: float, delta: float) -> void:
	if dist > REACH + 0.5:
		_digging = -1.0
		_reset_mound()
		return
	_digging += delta
	var k := clampf(_digging / DIG_TIME, 0.0, 1.0)
	var mound := _dressing.get_node_or_null(^"Mound") as Node3D
	if mound:
		mound.scale = Vector3(1.0 + 0.15 * k, 1.0 - 0.8 * k, 1.0 + 0.15 * k)
	if _fuda and is_instance_valid(_fuda):
		_fuda.presence = k
		_fuda.position.y = lerpf(-0.3, 0.5, UiStyle.smooth(k))
		_fuda.rotation.x = lerpf(-PI * 0.5, 0.0, UiStyle.smooth(k))
	if fmod(_digging, 0.4) < delta:
		NenSfx.play(&"kick_land", global_position, -16.0, 0.65)
	_offer_text = "digging…"
	_claim = dist
	if k >= 1.0:
		_digging = -1.0
		var visitor: String = skills.visitor
		if not take(visitor, skills):
			_reset_mound()
		else:
			_puff(Vector3(0, 0.1, 0), 0.7)


func _reset_mound() -> void:
	var mound := _dressing.get_node_or_null(^"Mound") as Node3D if _dressing else null
	if mound:
		create_tween().tween_property(mound, ^"scale", Vector3.ONE, 0.6)
	if _fuda and is_instance_valid(_fuda):
		_fuda.presence = 0.0
		_fuda.position.y = -0.3


## Wanders on the wind at a few metres, turning lazily, then drifts down and
## settles on the ground (a slip on the wind is caught where it lands, or
## mid-air by someone who can jump for it).
func _step_drift(delta: float) -> void:
	if not available() or settled:
		return
	if _drift_left <= 0.0 and _drift_velocity == Vector3.ZERO and not _drift_falling:
		_drift_left = _drift_rng.randf_range(40.0, 80.0)
		_drift_velocity = Vector3(_drift_rng.randf_range(-1, 1), 0, _drift_rng.randf_range(-1, 1)).normalized() * 1.4
	_drift_left -= delta
	var turn := sin(_time * 0.23 + _drift_rng.seed % 7) * 0.4
	_drift_velocity = _drift_velocity.rotated(Vector3.UP, turn * delta)
	var ground := IslandLayout.height_at(global_position.x, global_position.z)
	var cruise := ground + 3.0 + sin(_time * 0.7) * 1.2
	var p := global_position + _drift_velocity * delta
	if Vector2(p.x, p.z).length() > IslandLayout.ISLAND_RADIUS - 25.0:
		_drift_velocity = _drift_velocity.lerp(-Vector3(p.x, 0, p.z).normalized() * 1.4, 0.05)
	if _drift_left > 0.0:
		p.y = lerpf(p.y, cruise, 1.0 - exp(-0.8 * delta))
	else:
		_drift_falling = true
		_drift_velocity = _drift_velocity.move_toward(Vector3.ZERO, delta * 0.3)
		p.y = move_toward(p.y, ground + 0.08, delta * 0.6)
		if p.y <= ground + 0.09:
			settled = true
			_drift_velocity = Vector3.ZERO
			if _fuda and is_instance_valid(_fuda):
				_fuda.hovering = false
				create_tween().tween_property(_fuda, ^"rotation", Vector3(-PI * 0.5, _fuda.rotation.y, 0), 0.8)
				_fuda.position.y = 0.0
				_fuda.set_drift(SlipFuda.Drift.SETTLED)
	global_position = p
	if _fuda and is_instance_valid(_fuda) and not settled:
		_fuda.rotation.z = sin(_time * 3.1) * 0.5
		_fuda.rotation.x = sin(_time * 2.3) * 0.4


func _fuda_point() -> Vector3:
	return _fuda.global_position if _fuda and is_instance_valid(_fuda) and _fuda.is_inside_tree() else global_position


# --- Prompt and interact ---------------------------------------------------------------

## The offer as a screen-space prompt (IslandPrompt): HUD-sized with the
## interact key on a cap, the same as every island prompt, so "take the
## slip" or "catch the slip" reads from a few metres and never balloons with
## the camera close. It fades in and out by itself.
func _update_prompt(player: Node3D) -> void:
	var show := not _offer_text.is_empty() and player != null and _is_nearest_claim(player)
	if show and _prompt == null:
		_prompt = IslandPrompt.prompt(self, 0.0)
	if _prompt:
		_prompt.visible = show
		if show:
			_prompt.offer(_offer_key, _offer_text)
			_prompt.global_position = _prompt_point()


func _prompt_point() -> Vector3:
	match source:
		&"market", &"task":
			return global_position + Vector3.UP * 2.5
		&"trial":
			return global_position + Vector3.UP * 2.7
		&"drift":
			return _fuda_point() + Vector3.UP * 0.5
	return global_position + Vector3.UP * 1.7


## This source is the closest offering one to the player (prompts and the
## interact key go to one thing at a time), and nothing else holds interact.
func _is_nearest_claim(player: Node3D) -> bool:
	if _claim == INF:
		return false
	var combat: Variant = player.get(&"combat")
	var hands: Variant = combat.get(&"hands") if combat else null
	if _claim < 100.0 and hands and (bool(hands.holding) or hands.get(&"_focus") != null):
		return false
	for other in get_tree().get_nodes_in_group(&"slip_source"):
		if other != self and other is SlipSource and (other as SlipSource)._claim < _claim:
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact") or event.is_echo():
		return
	var player := _local_player()
	if player == null or _claim >= 100.0 or not _is_nearest_claim(player):
		return
	if player.has_method(&"has_movement_override") and player.has_movement_override():
		return
	get_viewport().set_input_as_handled()
	var skills := IslandSkills.of_player(player)
	var visitor: String = skills.visitor
	match source:
		&"felt":
			if _digging < 0.0:
				_digging = 0.0
		&"task":
			if not _accepted.has(visitor):
				_accepted[visitor] = true
				NenSfx.play(&"cal_unroll", global_position + Vector3.UP * 1.5, -8.0, 1.0)
				IslandGuide.hear_rumours(3)
				var hud := get_tree().get_first_node_in_group(&"island_hud")
				if hud and hud.has_method(&"show_note"):
					hud.show_note("Notice", goal_text())
				report(visitor, skills, 0.0, player.global_position)
		_:
			take(visitor, skills)


# --- Helpers -----------------------------------------------------------------------------

func _island() -> Object:
	if session:
		return session
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Island") if tree else null


func _lookup() -> Callable:
	return catalog if catalog.is_valid() else Callable()


func _entry(id: StringName) -> Dictionary:
	if id == &"":
		return {}
	return catalog.call(id) if catalog.is_valid() else SlipCatalog.entry(id)


func _name_of(id: StringName) -> String:
	return str(_entry(id).get("name", String(id)))


func _case_of(visitor: String) -> SlipCase:
	var island := _island()
	var state: Variant = island.get(&"state") if island else null
	return state.case_of(visitor) if state else null


func _body_of(visitor: String) -> Node3D:
	var island := _island()
	var bodies: Variant = island.get(&"bodies") if island else null
	if bodies is Dictionary and (bodies as Dictionary).has(visitor):
		var b: Variant = bodies[visitor]
		if b is Node3D and is_instance_valid(b):
			return b
	var player := _local_player()
	if player and IslandSkills.visitor_of(player) == visitor:
		return player
	return null


func _local_player() -> Node3D:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group(&"player") as Node3D


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
