extends Node3D
## The player's Nen and combat sounds: the aura's states and techniques,
## strikes and the Hatsu.
##
## Aura is heard as pressure, not as a machine: a field around the body that
## breathes. Continuous layers (AuraLoop) follow the nen state every frame:
## - Ten: a barely-there hum close to the body, breathing; you notice it when
##   it stops. It thins and flickers when the reserve runs low.
## - Leaking: an unsettled, airy drift in place of the hum.
## - Ren: a low rumble and sub-bass with air being displaced, then a roaring
##   gale on top as intensity climbs.
## - Gyo: a fine shimmer while the eyes hold aura. En: a soft field whose
##   pitch drops as the sphere grows. Ko: a tightening crackle and a growl of
##   pressure, rising with the charge.
## - Hatsu: Surge's body under pressure, the Aura Shot's whirl between the
##   palms, the slab's shaping hum, the puppet thread's taut whine, and
##   Foresight's slow heartbeat (while the world's buses slow and muffle, see
##   NenBuses; the Nen bus stays clear).
## Events come from signals (mode changes, Ren burst, exhaustion, strikes,
## hurt, En's `sensed`) and from watching state edges (Gyo, En, Ko full or
## fizzling, Ryu moving between regions, guard, strike timing). One-shots go
## through NenSfx, which also hosts the hooks other scripts call.
##
## Levels: loops are mastered to the same loudness; `base_db` below is the mix.
##
## Positional mode (`positional`, set before the node enters the tree): for
## a body that is not the listener's own (a remote player's puppet). Every
## loop becomes 3D on the body, one-shots play on the body, and what only
## the local player has is left out: Foresight on the buses, En pings and
## Gyo reveals (the listener's own senses), strike swishes, hurt and the Ren
## burst (the puppet's driver plays those from the owner's events).

const LOOPS := "res://assets/audio/nen/loops/"
const R := AuraFlow.Region
const T := NenType.Type
## World time scale at full Foresight (Specialization.SLOW).
const FORESIGHT_SLOW := 0.35
## Seconds between two En pings at most (a sphere sweeping over a crowd).
const PING_GAP := 0.07

var player: Player
var nen: NenController
## 3D on the body instead of "my own body" (remote players). Local: false.
var positional := false
## Where positional loops sit (the chest).
var _body_anchor: Node3D

var _ten: AuraLoop
var _leak: AuraLoop
var _ren_low: AuraLoop
var _ren_high: AuraLoop
var _gyo: AuraLoop
var _en: AuraLoop
var _ko_crackle: AuraLoop
var _ko_tension: AuraLoop
var _surge: AuraLoop
var _shot_gather: AuraLoop
var _slab_shape: AuraLoop
var _foresight: AuraLoop
var _puppet: AuraLoop

var _connected := false
var _exhausted := false
var _flicker := 0.0
var _was_gyo := false
var _was_en := false
var _was_guard := false
var _prev_ko := 0.0
var _ko_fizzled := false
var _ko_peak := 0.0
var _ryu_region := -1
var _swish_move: StrikeMove = null
var _swish_done := true
var _fs_in := false
var _fs_out := false
var _prev_depth := 0.0
var _en_sense: Node
var _ping_wait := 0.0
var _revealed := {}
var _reveal_wait := 0.0
var _gather_was := false
## Highest number of simultaneous Nen/combat voices seen (tests read it).
var max_voices := 0


func _ready() -> void:
	player = get_parent() as Player
	nen = player.get_node(^"Nen") as NenController
	if positional:
		_body_anchor = Node3D.new()
		_body_anchor.name = "AuraVoiceAnchor"
		_body_anchor.position = Vector3.UP * 1.1
		add_child(_body_anchor)
	else:
		NenBuses.setup()
	var settings := get_node_or_null(^"/root/Settings")
	NenSfx.log_enabled = settings != null and settings.get(&"autotest") == true and NenSfx.verbose_requested()
	_ten = _loop("ten_hum.ogg", -8.0)
	_ten.rise = 2.5
	_ten.fall = 4.0
	_leak = _loop("leak_drift.ogg", -9.0)
	_leak.rise = 1.5
	_leak.fall = 2.5
	_ren_low = _loop("ren_low.ogg", -3.0)
	_ren_low.rise = 5.0
	_ren_high = _loop("ren_high.ogg", -6.0)
	_ren_high.rise = 4.0
	_gyo = _loop("gyo_shimmer.ogg", -9.0)
	_en = _loop("en_field.ogg", -6.0)
	_en.rise = 2.0
	_ko_crackle = _loop("ko_crackle.ogg", -8.0)
	_ko_tension = _loop("ko_tension.ogg", -5.0)
	_surge = _loop("surge_body.ogg", -5.0)
	_surge.fall = 6.0
	_shot_gather = _loop("shot_gather.ogg", -6.0)
	_shot_gather.rise = 10.0
	_shot_gather.fall = 12.0
	_slab_shape = _loop("slab_shape.ogg", -7.0)
	_foresight = _loop("foresight_pulse.ogg", -3.0)
	_foresight.rise = 8.0
	_puppet = AuraLoop.create(self, LOOPS + "puppet_thread.ogg", &"Nen", -8.0, true, 5.0, 35.0)
	_connect.call_deferred()


func _exit_tree() -> void:
	if not positional:
		NenBuses.set_foresight(0.0)


func _loop(file: String, base_db: float) -> AuraLoop:
	if not positional:
		return AuraLoop.create(self, LOOPS + file, &"Nen", base_db)
	var loop := AuraLoop.create(self, LOOPS + file, &"Nen", base_db, true, 3.5, 35.0)
	loop.anchor = _body_anchor
	return loop


## Where a one-shot of this body plays: its own (non-positional) for the
## local player, on the body for a puppet.
func _where() -> Variant:
	return player if positional else null


func _connect() -> void:
	if _connected or nen == null or nen.aura == null:
		return
	_connected = true
	nen.aura.mode_changed.connect(_on_mode_changed)
	nen.aura.exhausted.connect(_on_exhausted)
	if positional:
		return # Ren burst, swishes and hurt come from the puppet's driver.
	nen.ren_burst.connect(_on_ren_burst)
	if player.combat:
		player.combat.strike_started.connect(_on_strike_started)
		player.combat.hurt.connect(_on_hurt)


func _process(delta: float) -> void:
	if nen == null or nen.aura == null:
		return
	if not _connected:
		_connect()
	if not positional:
		NenSfx.tick(delta)
	var aura := nen.aura
	var flow := nen.flow
	var intensity := aura.intensity
	var ren_t := clampf((intensity - 1.0) / maxf(aura.stats.ren_ceiling - 1.0, 0.01), 0.0, 1.0)
	var held := aura.mode == AuraState.Mode.TEN or aura.mode == AuraState.Mode.REN

	# Ten: present while the shroud is held, fading with it into Zetsu. With
	# the reserve nearly gone it thins and gutters.
	var ten := clampf(intensity, 0.0, 1.0) if held else clampf(intensity, 0.0, 1.0) * 0.25
	ten *= 1.0 - 0.55 * ren_t
	if held and aura.reserve_ratio < 0.18:
		_flicker = lerpf(_flicker, randf(), 1.0 - exp(-18.0 * delta))
		ten *= lerpf(1.0, 0.35 + 0.65 * _flicker, 1.0 - aura.reserve_ratio / 0.18)
	_ten.drive(ten, 1.0 + 0.03 * ren_t)
	var leak := smoothstep(0.0, aura.stats.leak_intensity, intensity) if aura.mode == AuraState.Mode.LEAK else 0.0
	_leak.drive(leak, 0.97 + 0.06 * leak)
	# A calm Ren that isn't pushed outward (the divination ceremony) is a
	# steady pressure: the rumble stays low and the roar never comes up, so
	# the water can be heard.
	var calm := aura.ren_cost_scale < 0.99
	_ren_low.drive(smoothstep(0.0, 0.45, ren_t) * (0.4 if calm else 1.0), 0.85 + 0.25 * ren_t)
	_ren_high.drive(smoothstep(0.35, 1.0, ren_t) * (0.0 if calm else 0.9), 0.9 + 0.18 * ren_t)

	# Gyo, En, Ko.
	_gyo.drive(flow.gyo_strength, 1.0)
	if flow.gyo and not _was_gyo:
		NenSfx.play(&"gyo_on", _where())
	elif not flow.gyo and _was_gyo and flow.gyo_strength > 0.2:
		NenSfx.play(&"gyo_off", _where())
	_was_gyo = flow.gyo
	var en_ratio := clampf(flow.en_radius / maxf(flow.stats.en_max_radius, 0.1), 0.0, 1.0)
	_en.drive(smoothstep(0.0, 0.12, en_ratio) * (0.55 + 0.45 * en_ratio), 1.15 - 0.3 * en_ratio)
	if flow.en_held and not _was_en and nen.techniques_available:
		NenSfx.play(&"en_open", _where())
	_was_en = flow.en_held
	_step_ko(flow.ko_charge)
	_step_ryu()
	_step_hatsu(delta)
	if not positional:
		_step_foresight()
		_step_en_sense(delta)
		_step_reveals(delta)
	_count_voices()


func _physics_process(_delta: float) -> void:
	if positional:
		return
	var combat := player.combat if player else null
	if combat == null:
		return
	# Swish: timed so the air peaks as the fist snaps out.
	if not _swish_done and combat.seq.current == _swish_move and _swish_move:
		var m := _swish_move
		var peak := 0.06 if m.kind == StrikeMove.Kind.JAB else (0.085 if m.kind == StrikeMove.Kind.CROSS else 0.11)
		if combat.seq.time >= maxf(0.0, m.windup + m.extend * 0.5 - peak):
			_swish_done = true
			var strength := clampf((nen.strength_multiplier - 1.0) * 0.5, 0.0, 1.0)
			match m.kind:
				StrikeMove.Kind.JAB: NenSfx.play(&"swish_jab", player, 2.0 * strength, 1.0 - 0.05 * strength)
				StrikeMove.Kind.CROSS: NenSfx.play(&"swish_cross", player, 2.0 * strength, 1.0 - 0.05 * strength)
				StrikeMove.Kind.KO: NenSfx.play(&"swish_ko", player)
				StrikeMove.Kind.HOOK: NenSfx.play(&"swish_cross", player, 1.0 + 2.0 * strength, 0.9 - 0.05 * strength)
				StrikeMove.Kind.HEAVY: NenSfx.play(&"swish_ko", player, -1.0 + 2.0 * strength, 0.88)
				StrikeMove.Kind.UPPERCUT: NenSfx.play(&"swish_ko", player, -2.0 + 2.0 * strength, 1.08)
				StrikeMove.Kind.LOW_KICK: NenSfx.play(&"swish_kick", player, 2.0 * strength, 1.12)
				StrikeMove.Kind.ROUNDHOUSE: NenSfx.play(&"swish_kick", player, 1.0 + 2.0 * strength, 0.96)
				StrikeMove.Kind.AXE_KICK, StrikeMove.Kind.STOMP: NenSfx.play(&"swish_kick", player, 2.0 * strength, 0.82)
				StrikeMove.Kind.DASH, StrikeMove.Kind.AIR: NenSfx.play(&"swish_cross", player, 1.0 + 2.0 * strength, 0.95)
	elif combat.seq.current != _swish_move:
		_swish_done = true
	if combat.guarding and not _was_guard and not combat.striking:
		NenSfx.play(&"guard_up", player)
	_was_guard = combat.guarding


# --- Signals ---------------------------------------------------------------------

func _on_mode_changed(previous: AuraState.Mode, current: AuraState.Mode) -> void:
	const M := AuraState.Mode
	var aura := nen.aura
	match current:
		M.ZETSU:
			if not aura.is_exhausted:
				NenSfx.play(&"zetsu_close", _where())
		M.TEN:
			if previous == M.ZETSU:
				if _exhausted:
					_exhausted = false
					NenSfx.play(&"recover", _where())
				else:
					NenSfx.play(&"zetsu_open", _where())
			elif previous == M.LEAK:
				NenSfx.play(&"leak_gather", _where())
			elif previous == M.REN:
				NenSfx.play(&"ren_release", _where(), NenSfx.strength_db(aura.ren_power, 10.0))
		M.LEAK:
			NenSfx.play(&"leak_start", _where())


func _on_exhausted() -> void:
	_exhausted = true
	NenSfx.play(&"exhaust", _where())
	# The hum gutters out with the exhaust sound rather than gliding away.
	_ten.drive(0.0)
	_ren_low.drive(0.0)
	_ren_high.drive(0.0)
	_ren_high.snap()


## Synced with AuraVisual's shockwave: both start on this same signal.
func _on_ren_burst(strength: float) -> void:
	NenSfx.play(&"ren_burst", null, NenSfx.strength_db(strength, 8.0), 1.06 - 0.1 * strength)


func _on_strike_started(move: StrikeMove) -> void:
	_swish_move = move
	_swish_done = false


func _on_hurt(result: DamageModel.Result) -> void:
	var chest := player.global_position + Vector3.UP * 1.2
	var p := clampf(result.damage / 30.0, 0.0, 1.0)
	NenSfx.play(&"hit_blocked" if result.blocked else &"hit_taken", chest, NenSfx.strength_db(p, 9.0))


# --- Per-frame helpers -----------------------------------------------------------

func _step_ko(charge: float) -> void:
	_ko_crackle.drive(pow(charge, 0.7), 0.8 + 0.55 * charge)
	_ko_tension.drive(charge, 0.85 + 0.35 * charge)
	if charge >= 0.999 and _prev_ko < 0.999:
		NenSfx.play(&"ko_full", player)
	# Charge bleeding away without a strike (Ko let go, or the nodes shut).
	var combat := player.combat
	var striking_ko := combat != null and combat.striking and combat.seq.current.kind == StrikeMove.Kind.KO
	# Fizzle only once it has clearly drained (a strike thrown just after
	# letting go of Ko must not fizzle first).
	if nen.flow.ko_held or charge <= 0.0:
		_ko_fizzled = false
		_ko_peak = charge
	elif charge < _ko_peak - 0.2 and not striking_ko and _ko_peak > 0.3 and not _ko_fizzled:
		_ko_fizzled = true
		NenSfx.play(&"ko_fizzle", player, NenSfx.strength_db(_ko_peak, 8.0))
	if striking_ko:
		_ko_peak = 0.0
	_prev_ko = charge


func _step_ryu() -> void:
	var region := nen.flow.ryu_region
	if region == _ryu_region:
		return
	var combat := player.combat
	var striking := combat != null and combat.striking
	if not striking and nen.techniques_available:
		var pitch := 1.0
		match region:
			R.LEFT_LEG, R.RIGHT_LEG: pitch = 0.85
			R.HEAD, R.EYES: pitch = 1.15
		NenSfx.play(&"ryu_whoosh", player, 0.0 if region >= 0 else -6.0, pitch)
	_ryu_region = region


## A technique's number field, or `fallback` when it has none (a composed
## Hatsu doesn't carry the classic techniques' private state).
static func _num(h: Object, field: StringName, fallback := 0.0) -> float:
	var v: Variant = h.get(field)
	return float(v) if v is float or v is int or v is bool else fallback


func _step_hatsu(_delta: float) -> void:
	var h := nen.hatsu
	var surge := 0.0
	var gather := 0.0
	var gather_pitch := 1.0
	var shaping := 0.0
	var thread := 0.0
	var thread_pitch := 1.0
	if h and is_instance_valid(h):
		match h.category:
			T.ENHANCER:
				surge = _num(h, &"surge") * h.power()
			T.EMITTER:
				# A composed Hatsu's charge is HatsuSfx's (any category).
				if int(_num(h, &"_state", -1.0)) == 1 and not h.has_method(&"carrier_of_move"): # GATHERING
					var c := _num(h, &"charge")
					gather = 0.35 + 0.65 * c
					gather_pitch = 0.72 + 0.58 * c
			T.CONJURER:
				if h.get(&"_shaping") == true:
					var plan: Dictionary = h.get(&"_plan") if h.get(&"_plan") is Dictionary else {}
					shaping = 1.0 if plan.get("valid", false) else 0.45
			T.MANIPULATOR:
				var state := int(_num(h, &"_state", -1.0))
				var body := h.call(&"controlled_body") as RigidBody3D if h.has_method(&"controlled_body") else null
				if body and is_instance_valid(body) and (state == 2 or state == 3): # CHARGING, CONTROLLING
					_puppet.anchor = body
					var charge := _num(h, &"_charge")
					var limit: float = h.call(&"_lift_limit")
					var strain := clampf(body.mass / maxf(limit, 0.1), 0.0, 1.0)
					var speed := clampf(body.linear_velocity.length() / 6.0, 0.0, 1.0)
					thread = (0.3 + 0.7 * charge) if state == 2 else (0.55 + 0.3 * speed + 0.25 * strain)
					thread_pitch = 0.9 + 0.25 * strain + 0.2 * speed
	_surge.drive(surge, 0.92 + 0.12 * surge)
	_shot_gather.drive(gather, gather_pitch)
	_slab_shape.drive(shaping, 1.0)
	_puppet.drive(thread, thread_pitch)
	if gather > 0.0 and not _gather_was:
		_shot_gather.gain = 0.2
	_gather_was = gather > 0.0


func _step_foresight() -> void:
	var requested := TimeScaleCoordinator.requested(&"foresight")
	var depth := clampf((1.0 - requested) / (1.0 - FORESIGHT_SLOW), 0.0, 1.0)
	NenBuses.set_foresight(depth)
	_foresight.drive(depth, 1.0)
	if depth > 0.001 and not _fs_in:
		_fs_in = true
		_fs_out = false
		NenSfx.play(&"foresight_in")
	elif _fs_in and not _fs_out and depth < _prev_depth - 0.0001:
		_fs_out = true
		NenSfx.play(&"foresight_out")
	if depth <= 0.0:
		_fs_in = false
	_prev_depth = depth


func _step_en_sense(delta: float) -> void:
	_ping_wait -= delta
	if _en_sense == null or not is_instance_valid(_en_sense):
		_en_sense = null
		for node in get_tree().get_nodes_in_group(&"en_sense"):
			var visual: Variant = node.get(&"visual")
			if visual and is_instance_valid(visual) and visual.get(&"player") == player:
				_en_sense = node
				node.connect(&"sensed", _on_sensed)
				break


func _on_sensed(node: Node3D) -> void:
	if _ping_wait > 0.0 or not is_instance_valid(node):
		return
	_ping_wait = PING_GAP
	var is_user := node.is_in_group(&"nen_user")
	NenSfx.play(&"en_ping_nen" if is_user else &"en_ping", node.global_position, 0.0, randf_range(0.95, 1.05))


## Hidden aura condensing into view under Gyo: a faint glassy tone, once per
## piece each time it is found.
func _step_reveals(delta: float) -> void:
	_reveal_wait -= delta
	if nen.flow.gyo_strength <= 0.01 and _revealed.is_empty():
		return
	for node in get_tree().get_nodes_in_group(&"in_hidden"):
		if not node is InHiddenPiece:
			continue
		var piece := node as InHiddenPiece
		var id := piece.get_instance_id()
		var shown := piece.reveal
		if shown > 0.55 and nen.flow.gyo and not _revealed.has(id) and _reveal_wait <= 0.0:
			_revealed[id] = true
			_reveal_wait = 0.18
			NenSfx.play(&"gyo_reveal", piece.global_position, NenSfx.strength_db(shown, 6.0))
		elif shown < 0.1 and _revealed.has(id):
			_revealed.erase(id)


## Only test runs (`--autotest=`) count voices: a scan of every pooled
## player each frame that nothing in play reads.
static var _track_voices := -1


func _count_voices() -> void:
	if _track_voices < 0:
		_track_voices = 0
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--autotest"):
				_track_voices = 1
	if _track_voices == 1:
		max_voices = maxi(max_voices, voices())


## Nen/combat voices playing right now: this node's loops plus pooled
## one-shots on the Nen and Combat buses.
func voices() -> int:
	var n := 0
	for loop in AuraLoop.live:
		if loop.playing:
			n += 1
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx:
		for pool_name in [&"_pool_3d", &"_pool_2d"]:
			for p in sfx.get(pool_name):
				if is_instance_valid(p) and p.playing and (p.bus == &"Nen" or p.bus == &"Combat"):
					n += 1
	return n


## Current loop levels, for tests and debugging.
func loop_levels() -> Dictionary:
	return {
		"ten": _ten.gain, "leak": _leak.gain, "ren_low": _ren_low.gain, "ren_high": _ren_high.gain,
		"gyo": _gyo.gain, "en": _en.gain, "ko_crackle": _ko_crackle.gain, "ko_tension": _ko_tension.gain,
		"surge": _surge.gain, "shot_gather": _shot_gather.gain, "slab_shape": _slab_shape.gain,
		"foresight": _foresight.gain, "puppet": _puppet.gain,
	}
