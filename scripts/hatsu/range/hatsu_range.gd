class_name HatsuRange
extends Node
## The Hatsu range (free training only): every preset, a random design per
## type and the player's own sealed ability, one key away, with targets to
## try them on and the numbers behind every cast.
##
## A session starts with the first thing done from the panel (a design
## applied, "Go to the range", "Call Tsumugi") or a [ / ] step, and ends with
## "Leave the range", with the journal or the builder opening, with the
## player leaving free training (Progress.replaced) or joining a multiplayer
## session. While it runs:
## - The design in hand is worn, not kept (NenController.apply_design with
##   persist false, the builder's "Try it" path). What was worn before, the
##   type and whether it was known, and the technique selected are put back
##   when it ends. The saved design (NenProgress.hatsu_design) is never
##   written; a vow broken on a range design would save the penalty with it
##   (HatsuVows._persist), so the range watches the saved design and puts it
##   back (and the mastery a lost ability would take with it).
## - The type follows the design (NenController.set_nen_type, as F2, and it
##   is revealed) unless "Keep my type" is on: then the distance penalty of a
##   foreign category shows in every number.
## - The mastery slider performs every move at one mastery
##   (ComposedHatsu.mastery_override; HatsuRangeCatalog.MASTERY_STOPS),
##   never written into NenProgress.hatsu_mastery. Mastery a move really
##   gains while trying is kept for moves the player owns; keys only the
##   presets brought in are dropped when the session ends.
## - "Endless aura" refills the reserve every frame, so a test is never cut
##   short; the AP each cast takes is still measured (HatsuRangeStats).
## - HatsuRangeGrounds stands on the open ground east of the dojo with its
##   targets; Tsumugi can be called in for a bout (SparringPartner.start_bout).
## - HatsuRangeReadout shows the numbers, fed from the technique's signals
##   (cast_pressed, move_fired, contact_made), the targets' hit_taken,
##   PlayerCombat.struck (to tell a fist from a Hatsu) and the targets'
##   NenEffects (ended: how long each effect really held).
##
## Keys (InputSetup): hatsu_range (F3) opens the panel, hatsu_range_prev /
## _next ([ / ]) step designs without it, hatsu_range_reset (Backspace)
## clears the numbers. One instance under the root (ensure()), made by
## NenController for the local player.

signal session_changed(active: bool)
signal applied(entry: Dictionary)

## Seconds a note stays up (panel and readout).
const NOTE_TIME := 4.0
## Beyond this distance from the stand a session's end leaves the user where
## they walked to instead of putting them back.
const PUT_BACK_RADIUS := 30.0
## Calling Tsumugi from further than this first takes the user to the range.
const CALL_RADIUS := 15.0
const FADE_OUT := 0.18
const FADE_IN := 0.35
## How long after a contact the body's travel counts as knockback (s).
const KNOCK_WINDOW := 1.6

var active := false
var panel: HatsuRangePanel
var readout: HatsuRangeReadout
var grounds: HatsuRangeGrounds
var stats := HatsuRangeStats.new()
var entries: Array[Dictionary] = []
var entry_index := -1
var entry: Dictionary = {}
## The design in hand (a copy; never the one the player owns).
var design: HatsuDesign
var keep_type := false
var mastery_stop := 0
var endless := true
var note := ""
var note_left := 0.0

# What a session puts back.
var _progress: NenProgress
var _saved_design: HatsuDesign
var _saved_dict := {}
var _saved_mastery := {}
var _saved_type := 0
var _saved_known := false
var _saved_category := 0
var _went := false
var _return_at := Vector3.ZERO
var _return_facing := 0.0
var _return_view := Vector2.ZERO
var _partner: Node3D
var _rng := RandomNumberGenerator.new()

# Live hooks.
var _technique: Object
var _combat: Object
var _watched: Array[Node] = []
var _fx_watched: Array[NenEffects] = []
## [{fx, id, entry}] lasting effects being timed.
var _live_effects: Array[Dictionary] = []
## [{target, start, contact, left}] bodies whose travel is being measured.
var _knock: Array[Dictionary] = []
## target instance id -> {"frame", "results": [DamageModel.Result]}
var _pending := {}
## {index, seen}: the newest cast's price as last read from last_cost. A
## tapped shot pays its snap on release, after move_fired, so the price is
## read again each frame and any rise goes to that cast.
var _cost_watch := {}
var _clock := 0.0
var _fade_layer: CanvasLayer
var _fade: ColorRect
var _fading := false


## The one range, created under the root on first use.
static func ensure(tree: SceneTree) -> HatsuRange:
	var existing := tree.root.get_node_or_null(^"HatsuRange") as HatsuRange
	if existing:
		return existing
	var hatsu_range := HatsuRange.new()
	hatsu_range.name = "HatsuRange"
	tree.root.add_child(hatsu_range)
	return hatsu_range


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	panel = HatsuRangePanel.new()
	panel.name = "Panel"
	panel.owner_range = self
	add_child(panel)
	readout = HatsuRangeReadout.new()
	readout.name = "Readout"
	readout.owner_range = self
	add_child(readout)
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "Fade"
	_fade_layer.layer = 95
	add_child(_fade_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.02, 0.02, 0.03, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade)
	var store := get_node_or_null(^"/root/Progress")
	if store and store.has_signal(&"replaced"):
		store.connect(&"replaced", _on_progress_replaced)


# --- Who and whether -----------------------------------------------------------------

func _player() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D if is_inside_tree() else null


func _nen() -> NenController:
	var player := _player()
	if player == null or not is_instance_valid(player):
		return null
	var nen: Variant = player.get(&"nen")
	return nen as NenController if nen is NenController and (nen as NenController).progress else null


## Why the range can't open now ("" if it can): free training only, alone,
## with the scroll and the journal closed and no draft out on the mat.
func refusal() -> String:
	var nen := _nen()
	if nen == null:
		return "No one here to train."
	if not nen.progress.sandbox:
		return "The range is for free training."
	if not nen.progress.awakened:
		return "Open your nodes first."
	var net := get_node_or_null(^"/root/Net")
	if net and int(net.get(&"state")) != 0:
		return "The range is for training alone."
	var builder := get_tree().root.get_node_or_null(^"HatsuBuilder")
	if builder and ((builder.has_method(&"is_open") and builder.call(&"is_open")) or (builder.has_method(&"is_trying") and builder.call(&"is_trying"))):
		return "Close the Hatsu scroll first."
	return ""


func available() -> bool:
	return refusal().is_empty()


func say(text: String) -> void:
	note = text
	note_left = NOTE_TIME


# --- The list --------------------------------------------------------------------------

## Re-reads the list (My Hatsu comes and goes with the player's own design).
func refresh_entries() -> void:
	var own := _saved_design if active else (_nen().design if _nen() else null)
	var had := entry
	entries = HatsuRangeCatalog.entries(own != null and own.is_composed())
	entry_index = -1
	if not had.is_empty():
		for i in entries.size():
			if int(entries[i].kind) == int(had.kind) and entries[i].id == had.id and int(entries[i].type) == int(had.type):
				entry_index = i


# --- Session -----------------------------------------------------------------------------

## Starts a session (snapshots what it will put back, lays the range out).
## False (with a note) if the range can't open.
func begin() -> bool:
	if active:
		return true
	var why := refusal()
	if not why.is_empty():
		say(why)
		return false
	var nen := _nen()
	_progress = nen.progress
	_saved_design = nen.design
	_saved_dict = nen.progress.hatsu_design.duplicate(true)
	_saved_mastery = nen.progress.hatsu_mastery.duplicate(true)
	_saved_type = nen.nen_type
	_saved_known = nen.type_known
	_saved_category = nen.hatsu_category
	_went = false
	_partner = null
	active = true
	stats.reset()
	refresh_entries()
	_spawn_grounds()
	_watch_targets()
	session_changed.emit(true)
	print("[range] session started")
	return true


## Ends the session and puts everything back (see the header). `put_back`:
## return the user to where they stood before "Go to the range" (if they
## are still near it).
func end(put_back := true) -> void:
	if not active:
		return
	active = false
	_cost_watch = {}
	var nen := _nen()
	var player := _player()
	_unbind_technique()
	_unwatch_targets()
	_clear_override()
	if _partner and is_instance_valid(_partner):
		if _partner.get(&"in_bout") and _partner.has_method(&"reset_to"):
			_partner.call(&"reset_to", _partner.get(&"home"), float(_partner.get(&"home_yaw")))
	_partner = null
	if nen:
		var same := nen.progress == _progress
		nen.set_nen_type(_saved_type)
		if same:
			nen.apply_design(_saved_design, false)
			if _saved_design == null or _saved_design.category != _saved_category:
				nen.select_hatsu(_saved_category)
			_guard_saved()
			_prune_mastery()
		nen.type_known = _saved_known
		if put_back and same and _went and player and player.global_position.distance_to(HatsuRangeGrounds.STAND) < PUT_BACK_RADIUS:
			_soft_teleport(_return_at, _return_facing, _return_view)
	if grounds and is_instance_valid(grounds):
		grounds.teardown()
	grounds = null
	design = null
	entry = {}
	entry_index = -1
	_live_effects.clear()
	_knock.clear()
	_pending.clear()
	_progress = null
	_saved_design = null
	session_changed.emit(false)
	print("[range] session ended")


func _on_progress_replaced(_data: NenProgress) -> void:
	if active:
		end(false)
	if panel and panel.is_open():
		panel.close()


## Puts a design in the player's hands: entry `index` of the list.
func apply_entry(index: int) -> void:
	if not begin():
		return
	refresh_entries()
	if entries.is_empty():
		return
	index = clampi(index, 0, entries.size() - 1)
	var e: Dictionary = entries[index]
	var made := HatsuRangeCatalog.design_for(e, _saved_design, _rng)
	if made == null:
		say("You have no Hatsu of your own yet.")
		return
	entry = e
	entry_index = index
	_wear(made)
	applied.emit(e)
	StorySounds.play(&"breath_in", -16.0)
	print("[range] %s (%s)" % [made.ability_name, NenType.USER_NAMES[_nen().nen_type]])


## Steps to the previous / next design ([ / ]).
func step(direction: int) -> void:
	if not begin():
		return
	refresh_entries()
	apply_entry(HatsuRangeCatalog.step(entry_index, entries.size(), direction))


## Wears `made`: the type first (potencies are read as carriers form), then
## the design, then the range's mastery.
func _wear(made: HatsuDesign) -> void:
	var nen := _nen()
	design = made
	var want := _saved_type if keep_type else HatsuRangeCatalog.type_for(entry, _saved_type)
	nen.set_nen_type(want)
	if not keep_type:
		nen.reveal_type()
	nen.apply_design(made, false)
	_apply_override()
	_bind_technique()
	if made.category == NenType.Type.SPECIALIST and want != NenType.Type.SPECIALIST:
		say("Specialization is sealed to a %s: it won't form." % NenType.USER_NAMES[want])
	else:
		var fit := HatsuRangeCatalog.fit(made, want)
		say("%s as a %s  ·  fit %d%%" % [made.ability_name, NenType.USER_NAMES[want], roundi(fit * 100.0)])


func set_keep_type(on: bool) -> void:
	keep_type = on
	if active and design:
		_wear(HatsuDesign.from_dict(design.to_dict()))


func set_mastery_stop(stop: int) -> void:
	mastery_stop = clampi(stop, 0, HatsuRangeCatalog.MASTERY_STOPS.size() - 1)
	if active:
		_apply_override()


func set_endless(on: bool) -> void:
	endless = on


func reset_stats() -> void:
	stats.reset()
	_live_effects.clear()
	_knock.clear()
	_cost_watch = {}
	say("Numbers cleared.")


## The mastery every move is performed at now (-1: the user's own).
func mastery_override() -> float:
	return HatsuRangeCatalog.mastery_at(mastery_stop) if active else -1.0


# --- Mastery override ---------------------------------------------------------------

## The composed techniques on the player (any category may hold one).
func _composed_techniques() -> Array[Node]:
	var out: Array[Node] = []
	var player := _player()
	if player == null:
		return out
	for child in player.get_children():
		if &"mastery_override" in child and child.has_method(&"on_design_changed"):
			out.append(child)
	return out


func _apply_override() -> void:
	var m := HatsuRangeCatalog.mastery_at(mastery_stop)
	for t in _composed_techniques():
		if not is_equal_approx(float(t.get(&"mastery_override")), m):
			t.set(&"mastery_override", m)
			t.call(&"on_design_changed") # Carriers re-form at the new mastery.


func _clear_override() -> void:
	for t in _composed_techniques():
		t.set(&"mastery_override", -1.0)


## The saved design and mastery as they were (see the header: a vow broken
## on a range design saves itself). Saved again only if something changed.
func _guard_saved() -> void:
	var nen := _nen()
	if nen == null or nen.progress != _progress:
		return
	var changed := false
	if nen.progress.hatsu_design != _saved_dict:
		nen.progress.hatsu_design = _saved_dict.duplicate(true)
		changed = true
	for key: String in _saved_mastery:
		if not nen.progress.hatsu_mastery.has(key):
			nen.progress.hatsu_mastery[key] = _saved_mastery[key]
			changed = true
	if changed:
		var store := get_node_or_null(^"/root/Progress")
		if store and store.get(&"data") == nen.progress and store.has_method(&"save_progress"):
			store.call(&"save_progress")
		if active:
			say("A vow broke on a range design: nothing of it was kept.")


## Drops mastery keys only the range's designs brought in (the player's own
## moves keep what they really learned while trying).
func _prune_mastery() -> void:
	var nen := _nen()
	if nen == null or nen.progress != _progress:
		return
	var own := {}
	if _saved_design:
		for m: Dictionary in _saved_design.moves:
			own[NenProgress.move_key(m)] = true
	for key: String in nen.progress.hatsu_mastery.keys():
		if not _saved_mastery.has(key) and not own.has(key):
			nen.progress.hatsu_mastery.erase(key)


# --- Going there ---------------------------------------------------------------------

## Sets the user down at the stand facing down the lane, behind a short fade
## (the way "Try it" sets them on the mat).
func go_to_range() -> void:
	if not begin():
		return
	var player := _player()
	if player == null:
		return
	if not _went:
		_went = true
		_return_at = player.global_position
		var visual: Variant = player.get(&"visual")
		_return_facing = (visual as Node3D).rotation.y if visual is Node3D else 0.0
		var rig: Variant = player.get(&"camera_rig")
		_return_view = Vector2(float(rig.get(&"yaw")), float(rig.get(&"pitch"))) if rig is Object else Vector2.ZERO
	_soft_teleport(HatsuRangeGrounds.STAND, HatsuRangeGrounds.stand_facing(),
		Vector2(HatsuRangeGrounds.camera_yaw(), deg_to_rad(-10.0)))
	say("At the range. Targets ahead; crates and staves to your left.")


func _soft_teleport(at: Vector3, facing: float, view: Vector2, then := Callable()) -> void:
	if _fading:
		return
	_fading = true
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_fade, "color:a", 1.0, FADE_OUT)
	tween.tween_callback(func() -> void:
		var player := _player()
		if player and player.has_method(&"teleport"):
			player.call(&"teleport", at, facing)
			var rig: Variant = player.get(&"camera_rig")
			if rig is Object and (rig as Object).has_method(&"set_view"):
				rig.call(&"set_view", view.x, view.y)
		if then.is_valid():
			then.call())
	tween.tween_property(_fade, "color:a", 0.0, FADE_IN)
	tween.tween_callback(func() -> void: _fading = false)


## Brings Tsumugi to the range for a bout, through her own bout entry.
func call_partner() -> void:
	if not begin():
		return
	var partner := get_tree().get_first_node_in_group(&"sparring_partner") as Node3D
	if partner == null or not partner.has_method(&"start_bout"):
		say("Tsumugi isn't here.")
		return
	if partner.get(&"in_bout"):
		say("Tsumugi is already sparring.")
		return
	var player := _player()
	if player and player.global_position.distance_to(HatsuRangeGrounds.STAND) > CALL_RADIUS:
		go_to_range()
		get_tree().create_timer(FADE_OUT + 0.05, true).timeout.connect(_bring_partner.bind(partner))
	else:
		_bring_partner(partner)


func _bring_partner(partner: Node3D) -> void:
	if not active or not is_instance_valid(partner):
		return
	var to := HatsuRangeGrounds.STAND - HatsuRangeGrounds.PARTNER_AT
	partner.call(&"reset_to", HatsuRangeGrounds.PARTNER_AT, atan2(to.x, to.z))
	partner.call(&"start_bout", _player())
	_partner = partner
	_watch(partner)
	say("Tsumugi bows in.")


# --- Grounds and targets -------------------------------------------------------------

func _spawn_grounds() -> void:
	var scene := get_tree().current_scene
	if scene == null or not (scene is Node3D):
		return
	grounds = HatsuRangeGrounds.new()
	scene.add_child(grounds)


## Listens to the damage every target takes (the range's, the dojo's, Tsumugi).
func _watch_targets() -> void:
	if grounds:
		for t in grounds.targets():
			_watch(t)
	for group: StringName in [&"training_dummy", &"sparring_partner"]:
		for node in get_tree().get_nodes_in_group(group):
			_watch(node)
	var player := _player()
	_combat = player.get(&"combat") if player else null
	if _combat and _combat.has_signal(&"struck") and not _combat.is_connected(&"struck", _on_fist):
		_combat.connect(&"struck", _on_fist)


func _watch(node: Node) -> void:
	if node == null or node in _watched or not node.has_signal(&"hit_taken"):
		return
	node.connect(&"hit_taken", _on_hit_taken.bind(node))
	_watched.append(node)


func _unwatch_targets() -> void:
	for node in _watched:
		if is_instance_valid(node) and node.is_connected(&"hit_taken", _on_hit_taken):
			node.disconnect(&"hit_taken", _on_hit_taken)
	_watched.clear()
	for fx in _fx_watched:
		if is_instance_valid(fx) and fx.ended.is_connected(_on_effect_ended):
			fx.ended.disconnect(_on_effect_ended)
	_fx_watched.clear()
	if _combat and is_instance_valid(_combat) and _combat.is_connected(&"struck", _on_fist):
		_combat.disconnect(&"struck", _on_fist)
	_combat = null


## A target took a blow: held for this frame until a contact claims it (a
## Hatsu) or the player's own strike does (a fist).
func _on_hit_taken(result: DamageModel.Result, node: Node) -> void:
	if result == null:
		return
	var key := node.get_instance_id()
	var frame := Engine.get_physics_frames()
	var held: Dictionary = _pending.get(key, {})
	if held.is_empty() or int(held.frame) != frame:
		held = {"frame": frame, "node": node, "results": []}
		_pending[key] = held
	(held.results as Array).append(result)


func _on_fist(target: Object, result: DamageModel.Result) -> void:
	if target == null or not is_instance_valid(target):
		return
	var held: Dictionary = _pending.get(target.get_instance_id(), {})
	if not held.is_empty():
		(held.results as Array).erase(result)


func _claim_damage(target: Node) -> float:
	var key := target.get_instance_id()
	var held: Dictionary = _pending.get(key, {})
	if held.is_empty() or int(held.frame) != Engine.get_physics_frames():
		return 0.0
	_pending.erase(key)
	var total := 0.0
	for r: DamageModel.Result in held.results:
		total += r.damage
	return total


## Unclaimed blows from frames past: a fist (already taken out) or a Hatsu
## still working on the body (barbs, a pact's toll): those count, the rest
## (a thrown stone, a dummy's own) don't.
func _flush_pending() -> void:
	var frame := Engine.get_physics_frames()
	var player := _player()
	for key: int in _pending.keys():
		var held: Dictionary = _pending[key]
		if int(held.frame) == frame:
			continue
		_pending.erase(key)
		var node: Node = held.node
		if not is_instance_valid(node) or (held.results as Array).is_empty():
			continue
		var fx := NenEffects.find(node)
		var ours := false
		if fx:
			for id: StringName in fx.active:
				if fx.source_of(id) == player:
					ours = true
		if not ours:
			continue
		var total := 0.0
		for r: DamageModel.Result in held.results:
			total += r.damage
		var shown := stats.last_contact
		stats.add_damage(shown if not shown.is_empty() and int(shown.target_key) == key else {}, total)


# --- The technique's signals --------------------------------------------------------

func _bind_technique() -> void:
	var nen := _nen()
	var t: Object = nen.hatsu if nen and nen.hatsu and is_instance_valid(nen.hatsu) else null
	if t == _technique:
		return
	_unbind_technique()
	if t == null or not t.has_signal(&"contact_made"):
		return
	_technique = t
	t.connect(&"cast_pressed", _on_cast_pressed)
	t.connect(&"move_fired", _on_move_fired)
	t.connect(&"contact_made", _on_contact)


func _unbind_technique() -> void:
	if _technique and is_instance_valid(_technique):
		for pair: Array in [[&"cast_pressed", _on_cast_pressed], [&"move_fired", _on_move_fired], [&"contact_made", _on_contact]]:
			if _technique.is_connected(pair[0], pair[1]):
				_technique.disconnect(pair[0], pair[1])
	_technique = null


func _moves() -> Array:
	return _technique.call(&"moves") if _technique and is_instance_valid(_technique) else []


func _on_cast_pressed(_index: int) -> void:
	stats.press()


func _on_move_fired(index: int) -> void:
	var moves := _moves()
	if index < 0 or index >= moves.size():
		return
	var move: Dictionary = moves[index]
	var costs: Array = _technique.get(&"last_cost")
	var lump: float = float(costs[index]) if index < costs.size() else 0.0
	var hidden := float(_technique.get(&"last_cast_hidden"))
	stats.cast(index, HatsuParts.move_name(move), HatsuParts.part_name(HatsuParts.KIND_TRIGGER, HatsuParts.trigger_of(move)),
		lump, hidden, _clock)
	_cost_watch = {"index": index, "seen": maxf(lump, 0.0)}


func _on_contact(contact: HatsuContact, index: int) -> void:
	if contact == null or not NenTarget.alive(contact.target):
		return
	var target := contact.target
	var player := _player()
	var on_self := target == player
	var c := stats.contact(index, target.get_instance_id(), target_name(target), on_self, _claim_damage(target), _clock)
	var fx := NenEffects.find(target)
	if fx and not fx in _fx_watched:
		fx.ended.connect(_on_effect_ended.bind(fx))
		_fx_watched.append(fx)
	for e: Dictionary in HatsuParts.effects_of(contact.move):
		var id := StringName(e.get("id", &""))
		var level := int(e.get("level", HatsuParts.DEFAULT_LEVEL))
		if id in NenEffects.LASTING and fx and fx.has(id):
			var live := _live_entry(fx, id)
			if live.is_empty():
				live = stats.effect_on(c, id, level, fx.time_left(id), _clock)
				_live_effects.append({"fx": fx, "id": id, "entry": live})
			elif not (c.effects as Array).has(live):
				(c.effects as Array).append(live)
		else:
			stats.effect_once(c, id, level, _clock)
	if not on_self and _moves_freely(target):
		for k: Dictionary in _knock:
			if k.target == target:
				k.contact = c
				k.left = KNOCK_WINDOW
				return
		_knock.append({"target": target, "start": target.global_position, "contact": c, "left": KNOCK_WINDOW})


func _live_entry(fx: NenEffects, id: StringName) -> Dictionary:
	for l: Dictionary in _live_effects:
		if l.fx == fx and l.id == id:
			return l.entry
	return {}


func _on_effect_ended(effect: StringName, fx: NenEffects) -> void:
	for i in range(_live_effects.size() - 1, -1, -1):
		var l: Dictionary = _live_effects[i]
		if l.fx == fx and l.id == effect:
			HatsuRangeStats.effect_off(l.entry, _clock)
			_live_effects.remove_at(i)


## Bodies that really travel when shoved (a bolted dummy only rocks).
func _moves_freely(target: Node) -> bool:
	if target.has_method(&"knockback_offset"):
		return true
	var kind := NenTarget.kind(target)
	return kind == NenTarget.Kind.PARTNER or kind == NenTarget.Kind.RIGID


## A word for what a contact reached, for the readout.
func target_name(target: Node) -> String:
	if target == _player():
		return "yourself"
	if target is HatsuRangeStrafer:
		return "moving target"
	if target is HatsuRangeGuard:
		return "guard"
	if target is HeldObject:
		return String((target as HeldObject).noun)
	match NenTarget.kind(target):
		NenTarget.Kind.PARTNER:
			return "Tsumugi" if target.is_in_group(&"sparring_partner") else "partner"
		NenTarget.Kind.DUMMY:
			return "dummy"
		NenTarget.Kind.RIGID:
			return "crate" if String(target.name).begins_with("RangeCrate") else "prop"
	return String(target.name).to_lower()


# --- Frame ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not active:
		return
	_clock += delta
	var nen := _nen()
	if nen == null:
		end(false)
		return
	if nen.hatsu != _technique:
		_bind_technique()
		_apply_override()
	if _technique and is_instance_valid(_technique) and not get_tree().paused:
		stats.add_ap(float(_technique.call(&"drain_per_second")) * delta)
	if endless and not get_tree().paused:
		nen.aura.reserve = nen.aura.stats.reserve_max
	_watch_cost()
	_guard_saved()
	_flush_pending()
	_step_knockback(delta)


## Adds a late rise of the newest cast's last_cost (the snap of a tapped
## shot, paid on release) to that cast.
func _watch_cost() -> void:
	if _cost_watch.is_empty() or _technique == null or not is_instance_valid(_technique):
		return
	var costs: Array = _technique.get(&"last_cost")
	var i := int(_cost_watch.index)
	if i >= costs.size():
		return
	var now := float(costs[i])
	if now > float(_cost_watch.seen) + 0.001:
		stats.add_lump(i, now - float(_cost_watch.seen))
		_cost_watch.seen = now


func _step_knockback(delta: float) -> void:
	for i in range(_knock.size() - 1, -1, -1):
		var k: Dictionary = _knock[i]
		var target: Node3D = k.target
		k.left = float(k.left) - delta
		if not is_instance_valid(target) or float(k.left) <= 0.0:
			_knock.remove_at(i)
			continue
		var d := 0.0
		if target.has_method(&"knockback_offset"):
			d = float(target.call(&"knockback_offset"))
		else:
			var start: Vector3 = k.start
			d = Vector2(target.global_position.x - start.x, target.global_position.z - start.z).length()
		HatsuRangeStats.knocked(k.contact, d)


func _process(delta: float) -> void:
	note_left = maxf(0.0, note_left - delta)
	if not active:
		return
	# The journal (and the scroll behind it) reads the design the player
	# really has: the range closes first.
	var journal := get_tree().root.get_node_or_null(^"NenJournal")
	if journal and journal.has_method(&"is_open") and journal.call(&"is_open"):
		end(false)
		return
	if not available():
		end(false)


## Seconds into the session (the readout times effects with it).
func now() -> float:
	return _clock


# --- Keys ----------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed() or panel.is_open() or get_tree().paused:
		return
	if event.is_action_pressed(&"hatsu_range"):
		get_viewport().set_input_as_handled()
		if available():
			panel.open()
		return
	if not available():
		return
	if event.is_action_pressed(&"hatsu_range_prev"):
		get_viewport().set_input_as_handled()
		step(-1)
	elif event.is_action_pressed(&"hatsu_range_next"):
		get_viewport().set_input_as_handled()
		step(1)
	elif active and event.is_action_pressed(&"hatsu_range_reset"):
		get_viewport().set_input_as_handled()
		reset_stats()
