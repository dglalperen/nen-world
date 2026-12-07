extends Node
## CONTRACT (main agent; implemented by the island-core agent). Autoload
## "Island": the one door between the game and the island's rules.
##
## The world (slip sources, beasts, shrines), the UI (case, register) and AI
## rivals never touch IslandState directly; they call the request_* methods
## here and listen to the signals. Today the session *is* the host (single
## player: the island runs locally with AI rivals). A later multiplayer
## round makes it forward requests to the host and mirror replies, without
## changing this API. Offline costs nothing: no processing while not on an
## island.
##
## Travel: the island is its own scene (res://scenes/island.tscn, built by
## the island-world agent). go_to_island() saves the valley side and changes
## scene; return_to_valley() comes back to res://scenes/sandbox.tscn at the
## pier. Autoloads (Progress, Settings, Net, this) live through the change.
## One island per save slot for now: user://islands/<island_id>.cfg holds
## its IslandState; a barred visitor can't go back to that island and gets
## offered a fresh one.
##
## Saves: user://islands/index.cfg names the current island. In autotest
## mode (Settings.autotest) the real save folder is never read or written;
## tests point `save_dir` at their own folder and clean it with
## erase_save(), so a test can never touch the player's islands.

signal entered(island_id: String)
signal left(outcome: int) # IslandRules.Outcome
signal slip_gained(visitor: String, slip_id: StringName, source: StringName)
signal slip_lost(visitor: String, slip_id: StringName, why: StringName)
signal working_used(user: String, slip_id: StringName, target: String, result: Dictionary)
signal case_changed(visitor: String)
signal visitor_died(visitor: String)
signal island_won(visitor: String)
## A visitor was beaten and yielded (their loose slips are gone). Rivals
## stop pressing a yielded fighter; the HUD shows it.
signal visitor_yielded(visitor: String)
## A visitor arrived (or came back) and is in their arrival grace.
signal visitor_arrived(visitor: String)
## A visitor reached a place for the first time on this island.
signal place_visited(visitor: String, place: StringName)

const ISLAND_SCENE := "res://scenes/island.tscn"
const VALLEY_SCENE := "res://scenes/sandbox.tscn"
const DEFAULT_SAVE_DIR := "user://islands/"
## Seconds between autosaves while on the island.
const AUTOSAVE_EVERY := 30.0
## Seconds between the local player's death and the trip home: long enough
## for the death card and the fall to read.
const DEATH_BEAT := 3.0
## Seconds after the local player yields in which no blow can kill them: the
## bout-end beat (the winner's bow-out, the card). A yield ends the fight at
## once; only a fresh attack after the beat can kill, by the ordinary rule.
const YIELD_BEAT := 3.0

## The island being played (null when not on one).
var state: IslandState
## The local player's visitor id ("you" in single-player).
var local_id := "you"
var active := false
## Places a ferry or recall can take you: id -> {"name": String, "at": Transform3D}.
## Registered by the island world as it builds (the pier is &"pier").
var places := {}
## Bodies of visitors in the world, for reach checks (lift, glance, trace):
## visitor id -> Node3D. Registered by whoever spawns them.
var bodies := {}

## How the last island visit ended (IslandRules.Outcome) and a short line
## for the valley to show; NONE until the first return.
var last_outcome: int = IslandRules.Outcome.NONE
var last_reason := ""
## True from return_to_valley until the valley places the player at its
## pier (the valley side reads it, then clears it).
var arriving_from_island := false
## Tests turn this off: requests and returns run without changing scene.
var change_scenes := true
## Save folder ("" or DEFAULT_SAVE_DIR = the player's real islands).
var save_dir := DEFAULT_SAVE_DIR
## Seconds from the local death to return_to_valley(DIED).
var death_beat := DEATH_BEAT

var _autosave_left := AUTOSAVE_EVERY
## The local player is down (yielded) and hasn't got up yet: one yield per
## fall, not one per blow taken on the floor.
var _local_down := false
## Seconds left of the local player's yield beat (YIELD_BEAT): no lethal blows.
var _yield_beat_left := 0.0
## Bumped on every island entry/exit so a pending death return from an
## earlier visit never fires into a later one.
var _visit_serial := 0


func _ready() -> void:
	set_process(false)


func _process(delta: float) -> void:
	if not active or state == null:
		return
	state.step(delta)
	_yield_beat_left = maxf(0.0, _yield_beat_left - delta)
	_autosave_left -= delta
	if _autosave_left <= 0.0:
		_autosave_left = AUTOSAVE_EVERY
		save_now()


# --- Travel ---------------------------------------------------------------------------------

## Starts or resumes the island `island_id` ("" = the current one, or a new
## one if there is none or the player is barred there) and changes scene.
func go_to_island(island_id := "") -> void:
	if active:
		return
	var id := island_id if island_id != "" else _read_current()
	var s: IslandState = load_island(id) if id != "" else null
	if s and s.is_barred(local_id):
		s = null
		id = "" # Barred for good: the player is offered a fresh island.
	if s == null:
		if id == "" or is_barred_on(id):
			id = _fresh_id()
		s = IslandState.create(id, randi())
	_bind(s)
	_write_current(id)
	active = true
	places.clear()
	bodies.clear()
	_local_down = false
	_yield_beat_left = 0.0
	_visit_serial += 1
	_autosave_left = AUTOSAVE_EVERY
	arriving_from_island = false
	set_process(true)
	entered.emit(id)
	if change_scenes:
		get_tree().change_scene_to_file.call_deferred(ISLAND_SCENE)


## Back to the valley (pier) with `outcome`; saves the island.
func return_to_valley(outcome: int = IslandRules.Outcome.LEFT) -> void:
	if state == null:
		return
	if state.is_present(local_id):
		state.leave(local_id)
	save_now()
	last_outcome = outcome
	last_reason = _reason(outcome)
	arriving_from_island = true
	active = false
	set_process(false)
	_visit_serial += 1
	left.emit(outcome)
	_unbind()
	places.clear()
	bodies.clear()
	if change_scenes:
		get_tree().change_scene_to_file.call_deferred(VALLEY_SCENE)


func _reason(outcome: int) -> String:
	match outcome:
		IslandRules.Outcome.WON:
			return "The register is complete. Fudajima is yours."
		IslandRules.Outcome.DIED:
			return "You fell on Fudajima. The island will not take you back."
		IslandRules.Outcome.YIELDED:
			return "Beaten on Fudajima; your loose slips are gone."
		IslandRules.Outcome.LEFT:
			return "You took the ferry home. Your case waits on the island."
	return ""


func local_case() -> SlipCase:
	return state.case_of(local_id) if state else null


func register_place(id: StringName, display_name: String, at: Transform3D) -> void:
	places[id] = {"name": display_name, "at": at}


func register_body(visitor: String, body: Node3D) -> void:
	bodies[visitor] = body


# --- Requests (the host's door) ---------------------------------------------------------------

## A visitor (the player on scene load, or an AI rival "rival:<n>" as it
## spawns) arrives. False if barred or the island refuses them.
func request_arrive(visitor: String, display_name: String) -> bool:
	if state == null or not state.arrive(visitor, display_name):
		return false
	if visitor == local_id:
		_local_down = false
		_yield_beat_left = 0.0
	visitor_arrived.emit(visitor)
	case_changed.emit(visitor)
	return true


func request_leave(visitor: String) -> void:
	if state == null:
		return
	state.leave(visitor)
	bodies.erase(visitor)
	if visitor == local_id:
		save_now()


func request_grant(visitor: String, slip_id: StringName, source: StringName) -> bool:
	return state != null and state.grant(visitor, slip_id, source)


func request_pocket(visitor: String, loose_index: int) -> bool:
	if state == null or not state.pocket(visitor, loose_index):
		return false
	case_changed.emit(visitor)
	return true


func request_unpocket(visitor: String, pocket_index: int) -> bool:
	if state == null or not state.unpocket(visitor, pocket_index):
		return false
	case_changed.emit(visitor)
	return true


## A trade between two visitors (rivals bartering, a market swap later).
func request_transfer(from: String, to: String, slip_id: StringName) -> bool:
	return state != null and state.transfer(from, to, slip_id)


## A market swap (SlipSource stalls): `give_id` is spent, `take_id` made.
func request_trade(visitor: String, give_id: StringName, take_id: StringName, source: StringName) -> bool:
	if state == null or not state.trade(visitor, give_id, take_id, source):
		return false
	case_changed.emit(visitor)
	return true


## The world and rivals report arriving at a place (IslandLayout.PLACES id):
## ferry can only go where its user has been.
func request_visit(visitor: String, place: StringName) -> bool:
	if state == null or not state.visit(visitor, place):
		return false
	place_visited.emit(visitor, place)
	return true


## Same as request_visit (the brief's name for it).
func visit(visitor: String, place: StringName) -> bool:
	return request_visit(visitor, place)


## Uses a working; the result says what the world must do (move the user for
## ferry/recall, show a trace marker, open a glance card...). Positions for
## reach come from the registered bodies unless the caller passes them. On a
## ferry or recall the session moves the user's registered body itself.
func request_working(user: String, slip_id: StringName, target := "", context := {}) -> Dictionary:
	if state == null or not active:
		return {"ok": false, "why": "not on an island"}
	var ctx := context.duplicate()
	if not ctx.has("user_pos") and _body_ok(user):
		ctx.user_pos = (bodies[user] as Node3D).global_position
	if target != "" and not ctx.has("target_pos") and _body_ok(target):
		ctx.target_pos = (bodies[target] as Node3D).global_position
	var result := state.use_working(user, slip_id, target, ctx)
	if result.get("ok", false) and result.has("to"):
		var to: StringName = result.to
		_move_body(user, place_transform(to))
		state.visit(user, to)
	return result


## Where `place` is: its registered transform, else IslandLayout's point.
func place_transform(place: StringName) -> Transform3D:
	if places.has(place):
		return places[place].at
	return Transform3D(Basis.IDENTITY, IslandLayout.place_point(place))


func _body_ok(visitor: String) -> bool:
	return bodies.has(visitor) and is_instance_valid(bodies[visitor]) and (bodies[visitor] as Node3D).is_inside_tree()


## Ferry and recall: the body appears at the place, at rest, facing as it was.
func _move_body(visitor: String, at: Transform3D) -> void:
	if not _body_ok(visitor):
		return
	var body := bodies[visitor] as Node3D
	body.global_position = at.origin
	if body is CharacterBody3D:
		(body as CharacterBody3D).velocity = Vector3.ZERO
	elif body is RigidBody3D:
		(body as RigidBody3D).linear_velocity = Vector3.ZERO


func report_yield(visitor: String) -> void:
	if state:
		state.yielded(visitor)


## Death on the island (lethal blows are checked by the caller, grace here:
## a visitor in arrival grace yields instead). The local player goes home
## after DEATH_BEAT with Outcome.DIED.
func report_death(visitor: String) -> void:
	if state:
		state.died(visitor)


## True if `visitor` is still in the arrival grace (nothing can be taken
## from them, no lethal blows).
func in_grace(visitor: String) -> bool:
	return state != null and state.in_grace(visitor)


func is_barred(visitor: String) -> bool:
	return state != null and state.is_barred(visitor)


# --- Lethal blows (called by PlayerCombat) ---------------------------------------------------

## True if a landed blow is hard and clean enough to kill on the island
## (IslandRules.ISLAND_LETHAL): not blocked, doing damage, and a Ko, a heavy
## or a Kind.KO move, a Hatsu strike, or a moveless blow (Hatsu impact,
## aura shot, thrown object) of at least LETHAL_HIT_DAMAGE.
func is_lethal_blow(strike: Strike, result: DamageModel.Result) -> bool:
	if not IslandRules.ISLAND_LETHAL or strike == null or result == null:
		return false
	if result.blocked or result.damage <= 0.0:
		return false
	if strike.ko_charge > 0.0 or strike.kind == &"hatsu":
		return true
	if strike.move:
		return strike.move.heavy or strike.move.kind == StrikeMove.Kind.KO
	return result.damage >= IslandRules.LETHAL_HIT_DAMAGE


## The local player took damage on the island (PlayerCombat calls this after
## the blow lands, `strike` null for a wall splat). At 0 health a lethal blow
## kills; anything else yields, once per fall. Mercy: in the yield beat
## (YIELD_BEAT after any yield of theirs, this hook's or a rival's report)
## nothing kills, so a blow already in flight when the bout stopped, or a
## second hit on the floor, can't turn a yield into a death.
func local_struck(health: float, max_health: float, strike: Strike, result: DamageModel.Result) -> void:
	if not active or state == null or not state.is_present(local_id):
		return
	if health > max_health * IslandRules.YIELD_AT:
		_local_down = false
		return
	if in_yield_beat():
		return
	if is_lethal_blow(strike, result) and not state.in_grace(local_id):
		report_death(local_id)
		return
	if not _local_down:
		_local_down = true
		report_yield(local_id)


## True while the local player's yield beat lasts (see local_struck).
func in_yield_beat() -> bool:
	return _yield_beat_left > 0.0


# --- State signals --------------------------------------------------------------------------

func _bind(s: IslandState) -> void:
	_unbind()
	state = s
	s.slip_granted.connect(_on_granted)
	s.slip_lost.connect(_on_lost)
	s.working_used.connect(_on_working)
	s.visitor_died.connect(_on_died)
	s.visitor_yielded.connect(_on_yielded)
	s.island_won.connect(_on_won)


func _unbind() -> void:
	if state == null:
		return
	for pair in [[state.slip_granted, _on_granted], [state.slip_lost, _on_lost],
			[state.working_used, _on_working], [state.visitor_died, _on_died],
			[state.visitor_yielded, _on_yielded], [state.island_won, _on_won]]:
		var sig: Signal = pair[0]
		if sig.is_connected(pair[1]):
			sig.disconnect(pair[1])
	state = null


func _on_granted(visitor: String, slip_id: StringName, source: StringName) -> void:
	slip_gained.emit(visitor, slip_id, source)
	case_changed.emit(visitor)


func _on_lost(visitor: String, slip_id: StringName, why: StringName) -> void:
	slip_lost.emit(visitor, slip_id, why)
	case_changed.emit(visitor)


func _on_working(user: String, slip_id: StringName, target: String, result: Dictionary) -> void:
	working_used.emit(user, slip_id, target, result)


func _on_yielded(visitor: String) -> void:
	if visitor == local_id:
		# However the yield came (this hook, or a rival stopping the bout),
		# the fight is over: the beat starts before anyone hears of it.
		_local_down = true
		_yield_beat_left = YIELD_BEAT
	visitor_yielded.emit(visitor)


func _on_won(visitor: String) -> void:
	island_won.emit(visitor)
	save_now()


func _on_died(visitor: String) -> void:
	bodies.erase(visitor)
	visitor_died.emit(visitor)
	if visitor != local_id:
		return
	save_now() # The ban is written at once: quitting now can't undo it.
	var serial := _visit_serial
	if death_beat <= 0.0:
		_return_after_death.call_deferred(serial)
	else:
		get_tree().create_timer(death_beat).timeout.connect(_return_after_death.bind(serial))


func _return_after_death(serial: int) -> void:
	if serial == _visit_serial and state != null:
		return_to_valley(IslandRules.Outcome.DIED)


# --- Saves ----------------------------------------------------------------------------------

## The folder in use, with a trailing slash.
func _dir() -> String:
	var d := save_dir if save_dir != "" else DEFAULT_SAVE_DIR
	return d if d.ends_with("/") else d + "/"


## False when files must not be touched: autotest mode on the real folder.
func _store_ok() -> bool:
	if _dir() != DEFAULT_SAVE_DIR:
		return true
	var settings := get_node_or_null(^"/root/Settings")
	return not (settings and bool(settings.get(&"autotest")))


func save_path(island_id: String) -> String:
	return _dir() + island_id.validate_filename() + ".cfg"


## Writes the island being played. No-op off an island or when files are
## off limits (see _store_ok).
func save_now() -> bool:
	if state == null or not _store_ok():
		return false
	DirAccess.make_dir_recursive_absolute(_dir())
	var cfg := ConfigFile.new()
	cfg.set_value("island", "state", state.to_dict())
	return cfg.save(save_path(state.island_id)) == OK


## Reads an island from its save (null if none or files are off limits).
func load_island(island_id: String) -> IslandState:
	if island_id == "" or not _store_ok() or not FileAccess.file_exists(save_path(island_id)):
		return null
	var cfg := ConfigFile.new()
	if cfg.load(save_path(island_id)) != OK:
		return null
	var data: Variant = cfg.get_value("island", "state", {})
	return IslandState.from_dict(data) if data is Dictionary else null


## True if the local player is barred on the saved island `island_id`.
func is_barred_on(island_id: String) -> bool:
	var s := load_island(island_id)
	return s != null and s.is_barred(local_id)


## The current island's id ("" if none yet).
func current_island_id() -> String:
	return state.island_id if state else _read_current()


## Deletes an island's save (and the index entry if it pointed there). For
## tests and a future "abandon island" option.
func erase_save(island_id: String) -> void:
	if not _store_ok():
		return
	if FileAccess.file_exists(save_path(island_id)):
		DirAccess.remove_absolute(save_path(island_id))
	if _read_current() == island_id and FileAccess.file_exists(_dir() + "index.cfg"):
		DirAccess.remove_absolute(_dir() + "index.cfg")


func _read_current() -> String:
	if not _store_ok():
		return ""
	var cfg := ConfigFile.new()
	if cfg.load(_dir() + "index.cfg") != OK:
		return ""
	return str(cfg.get_value("islands", "current", ""))


func _write_current(island_id: String) -> void:
	if not _store_ok():
		return
	DirAccess.make_dir_recursive_absolute(_dir())
	var cfg := ConfigFile.new()
	cfg.load(_dir() + "index.cfg")
	cfg.set_value("islands", "current", island_id)
	cfg.save(_dir() + "index.cfg")


func _fresh_id() -> String:
	return "isle-%d-%04d" % [int(Time.get_unix_time_from_system()), randi() % 10000]
