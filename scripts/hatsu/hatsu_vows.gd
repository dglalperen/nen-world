class_name HatsuVows
extends Node
## Enforces a design's conditions and vows in play. Owned by its
## HatsuTechnique (one per technique, idle without a design), which routes
## the hatsu input through it:
##
## - begin_press(): a seal or an unmet precondition refuses the use (a short
##   reason on the status line); "Spoken Name" starts the chant instead, and
##   the technique only starts once the name has been spoken in full.
## - Starting pays the costs (health, one of the day's uses) and judges the
##   Oath of Answer.
## - after_release(): "Spent Nodes" forces Zetsu for its time.
## - Every physics frame the vows are watched while the ability is in use;
##   breaking one carries out the penalty sworn, with a shudder through the
##   body, the aura snapping shut and a hit to the camera.
##
## It runs in its own physics step rather than the technique's tick, so a
## forced Zetsu or a chant can't be dodged by selecting another category.

const C = preload("res://scripts/hatsu/hatsu_conditions.gd")

signal vow_broken(id: StringName)
## A use was refused (shown in status_text for a moment).
signal refused(reason: String)

## Seconds a refusal stays on the status line.
const REFUSAL_TIME := 1.8
## Seconds of forced Zetsu when a vow breaks and the aura snaps shut (a seal;
## a burn-out swears its own, much longer).
const SNAP_ZETSU := 2.5
const LOSS_ZETSU := 8.0
## How long the shudder runs through the body (s).
const SHUDDER_TIME := 1.3
## Height of the chanted name above the feet (m).
const CHANT_HEIGHT := 2.2

## Uses per design this session, kept across a player respawn.
static var _session_uses := {}

var technique: HatsuTechnique

var _since_strike := INF
var _since_struck := INF
var _combat_bound := false
var _in_use := false
var _chanting := false
var _chant_time := 0.0
var _chant_needed := 0.0
var _refusal := ""
var _refusal_left := 0.0
var _zetsu_left := 0.0
var _zetsu_total := 0.0
var _conceal_refresh := 0.0
var _design_seen: HatsuDesign
var _shudder := 0.0
var _w_chant := 0.0
var _overlay := Callable(self, "_pose_layer")
var _overlay_on := false
var _label: Label3D
var _label_fade := 0.0
var _label_text := ""
var _label_vow := false


func _physics_process(delta: float) -> void:
	if technique == null or technique.player == null:
		return
	_bind_combat()
	_since_strike += delta
	_since_struck += delta
	_refusal_left = maxf(0.0, _refusal_left - delta)
	var design := technique.design
	if design != _design_seen:
		_design_seen = design
		_reset_runtime()
	_step_forced_zetsu(delta)
	if technique.concealment > 0.001:
		_conceal_refresh -= delta
		if _conceal_refresh <= 0.0:
			_conceal_refresh = 0.15
			technique.refresh_concealment()
	if design:
		_check_seal_expiry(design)
		if _chanting:
			_step_chant(delta)
		_watch(design)
	_step_label(delta)
	_shudder = maxf(0.0, _shudder - delta)
	_set_overlay(_shudder > 0.0 or _chanting or _w_chant > 0.01)


func _exit_tree() -> void:
	_set_overlay(false)


# --- Called by HatsuTechnique ------------------------------------------------------

## The input was pressed. True if the technique may start now; false if it
## was refused or a chant began instead.
func begin_press() -> bool:
	var design := technique.design
	if design == null:
		_in_use = true
		return true
	if is_sealed():
		_refuse("Sealed %s" % _clock(_seal_left()))
		return false
	var state := live_state()
	for c in design.conditions:
		var id := StringName(c.get("id", &""))
		if id == &"chant":
			continue
		var reason := C.refusal(id, int(c.get("level", 0)), state)
		if not reason.is_empty():
			_refuse(reason)
			return false
	var chant := design.condition_level(&"chant")
	if chant >= 0:
		_chanting = true
		_chant_time = 0.0
		_chant_needed = C.level_value(&"chant", chant)
		_label_vow = false
		return false
	return _start_use()


## True once the technique has started for the current press (hold and
## release reach it only then).
func in_use() -> bool:
	return technique.design == null or _in_use


## The input was released. True if the technique should hear it.
func end_press() -> bool:
	if _chanting:
		# Broken off mid-chant: the words trail away, nothing is paid.
		_chanting = false
		_refuse("The chant was broken off")
		return false
	return in_use()


## After the technique has heard the release: what a use costs afterwards.
func after_release() -> void:
	var design := technique.design
	var was_used := _in_use
	_in_use = false
	if design == null or not was_used:
		return
	var level := design.condition_level(&"zetsu_after")
	if level >= 0:
		force_zetsu(C.level_value(&"zetsu_after", level))


## What a use costs once it has happened, whatever the input did: for
## composed moves that go off later than their release (armed for a blow, a
## fuse), ComposedHatsu calls this when they go off instead of letting
## after_release() charge it at the arming.
func pay_after_use() -> void:
	var design := technique.design
	if design == null:
		return
	var level := design.condition_level(&"zetsu_after")
	if level >= 0:
		force_zetsu(C.level_value(&"zetsu_after", level))


## Ends the current use without what it costs afterwards (paid later
## through pay_after_use()).
func defer_after_use() -> void:
	_in_use = false


# --- State ---------------------------------------------------------------------------

## The live state the condition checks read (see HatsuConditions).
func live_state() -> Dictionary:
	var player := technique.player
	var nen := technique.nen
	var combat := player.combat
	var design := technique.design
	return {
		"since_strike": _since_strike,
		"since_struck": _since_struck,
		"planar_speed": Vector2(player.velocity.x, player.velocity.z).length(),
		"aura_ratio": nen.aura.reserve_ratio,
		"health": combat.health if combat else INF,
		"uses": int(_session_uses.get(_use_key(design), 0)) if design else 0,
		"chanted": _chant_time if _chanting else 0.0,
		"active": technique.is_active() and nen.hatsu == technique,
		"gyo": nen.flow.gyo,
		"ren": nen.aura.mode == AuraState.Mode.REN,
		"starting": false,
	}


func is_sealed() -> bool:
	return _seal_left() > 0.0


func is_chanting() -> bool:
	return _chanting


## 0..1 of the name spoken (for the HUD and tests).
func chant_progress() -> float:
	return clampf(_chant_time / maxf(_chant_needed, 0.01), 0.0, 1.0) if _chanting else 0.0


## Seconds of forced Zetsu left.
func zetsu_left() -> float:
	return _zetsu_left


## Uses of the current design so far this session.
func uses() -> int:
	return int(_session_uses.get(_use_key(technique.design), 0)) if technique.design else 0


## Lines for the HUD, most pressing first: "Sealed 3:12", "Chant 0.4 s",
## "Nodes shut 7 s", a refusal, "2 of 3 uses left".
func status_text() -> Array[String]:
	var lines: Array[String] = []
	if is_sealed():
		lines.append("Sealed %s" % _clock(_seal_left()))
		return lines
	if _chanting:
		lines.append("Chant %.1f s" % maxf(0.0, _chant_needed - _chant_time))
	if _zetsu_left > 0.0:
		lines.append("Nodes shut %d s" % ceili(_zetsu_left))
	if _refusal_left > 0.0 and not _refusal.is_empty():
		lines.append(_refusal)
	var design := technique.design
	if design:
		var level := design.condition_level(&"session_uses")
		if level >= 0:
			var total := int(C.level_value(&"session_uses", level))
			lines.append("%d of %d uses left" % [maxi(0, total - uses()), total])
	return lines


# --- Forced Zetsu ------------------------------------------------------------------

## Shuts the nodes for `seconds` (the longer of this and what is left).
func force_zetsu(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_zetsu_left = maxf(_zetsu_left, seconds)
	_zetsu_total = maxf(_zetsu_total, _zetsu_left)
	_hold_zetsu()


func _step_forced_zetsu(delta: float) -> void:
	if _zetsu_left <= 0.0:
		return
	_zetsu_left = maxf(0.0, _zetsu_left - delta)
	if _zetsu_left > 0.0:
		_hold_zetsu()
		return
	_zetsu_total = 0.0
	var aura := technique.nen.aura
	if aura.mode == AuraState.Mode.ZETSU and not aura.is_exhausted:
		aura.set_mode(aura.rest_mode)


## Keeps the body in Zetsu, whatever the input asked for this frame.
func _hold_zetsu() -> void:
	var aura := technique.nen.aura
	if aura.mode != AuraState.Mode.ZETSU:
		aura.force_mode(AuraState.Mode.ZETSU)


# --- Using ---------------------------------------------------------------------------

## Pays for a use and judges the vows sworn about starting. True if the
## technique may start.
func _start_use() -> bool:
	var design := technique.design
	var state := live_state()
	state["starting"] = true
	for c in design.conditions:
		var id := StringName(c.get("id", &""))
		if C.is_broken(id, int(c.get("level", 0)), state):
			_break(id, int(c.get("level", 0)))
			return false
	var price := design.condition_level(&"blood_price")
	var combat := technique.player.combat
	if price >= 0 and combat:
		combat.health = maxf(1.0, combat.health - C.level_value(&"blood_price", price))
		# The price is felt: a jolt and a flinch, as from a blow.
		technique.player.camera_rig.add_trauma(0.18)
		_shudder = maxf(_shudder, 0.35)
	if design.condition_level(&"session_uses") >= 0:
		var key := _use_key(design)
		_session_uses[key] = int(_session_uses.get(key, 0)) + 1
	_in_use = true
	return true


func _step_chant(delta: float) -> void:
	var nen := technique.nen
	if nen.hatsu != technique or not nen.techniques_available:
		_chanting = false
		return
	_chant_time += delta
	if _chant_time < _chant_needed:
		return
	_chanting = false
	# Spoken: the other conditions still have to hold now.
	var state := live_state()
	for c in technique.design.conditions:
		var id := StringName(c.get("id", &""))
		if id == &"chant":
			continue
		var reason := C.refusal(id, int(c.get("level", 0)), state)
		if not reason.is_empty():
			_refuse(reason)
			return
	_label_fade = 1.0
	technique.player.camera_rig.kick_fov(1.5)
	if _start_use():
		technique._press()


func _watch(design: HatsuDesign) -> void:
	var state := live_state()
	if not state.active:
		return
	for c in design.conditions:
		var id := StringName(c.get("id", &""))
		var level := int(c.get("level", 0))
		if C.is_broken(id, level, state):
			_break(id, level)
			return
		if C.ends_when_unmet(id, level) and not C.refusal(id, level, state).is_empty():
			_refuse("Moved: it ends")
			_stop_technique()
			return


func _stop_technique() -> void:
	var nen := technique.nen
	if nen.hatsu == technique:
		nen.hatsu_release()
	technique.cancel()
	_in_use = false
	_chanting = false


# --- Breaking a vow ------------------------------------------------------------------

## Carries out the penalty sworn for vow `id` at `level`.
func _break(id: StringName, level: int) -> void:
	var design := technique.design
	var sworn := C.penalty(id, level)
	var kind: int = sworn.penalty
	var amount: float = sworn.amount
	var now := int(Time.get_unix_time_from_system())
	_stop_technique()
	var severity := 0.7
	match kind:
		C.Penalty.SEAL:
			design.broken = {"id": String(id), "penalty": kind, "until": now + int(amount)}
			force_zetsu(SNAP_ZETSU)
		C.Penalty.BURNOUT:
			design.broken = {"id": String(id), "penalty": kind, "at": now}
			technique.nen.aura.reserve = 0.0
			force_zetsu(amount)
			severity = 1.0
		C.Penalty.LOSS:
			force_zetsu(LOSS_ZETSU)
			severity = 1.25
	_feedback(id, severity)
	vow_broken.emit(id)
	if kind == C.Penalty.LOSS:
		# The ability is gone from the mind: the design is cleared.
		technique.nen.apply_design.call_deferred(null)
	else:
		_persist(design)


## The body answers the broken vow: a shudder, the aura slamming shut, a hit
## to the camera, the sound of the aura giving out and the vow's name flaring
## over the head.
func _feedback(id: StringName, severity: float) -> void:
	var player := technique.player
	_shudder = SHUDDER_TIME
	VowBreakEffect.spawn(player, severity)
	player.camera_rig.add_trauma(0.45 + 0.25 * severity)
	player.camera_rig.kick_fov(-4.0 * severity)
	HatsuSfx.play(&"vow_break", player, NenSfx.strength_db(severity, 6.0), 1.04 - 0.08 * clampf(severity, 0.0, 1.25))
	_label_text = "%s broken" % C.condition_name(id)
	_label_vow = true
	_label_fade = 1.0


func _check_seal_expiry(design: HatsuDesign) -> void:
	if design.broken.is_empty() or int(design.broken.get("penalty", 0)) != C.Penalty.SEAL:
		return
	if _seal_left() <= 0.0:
		design.broken = {}
		_persist(design)


func _seal_left() -> float:
	var design := technique.design
	if design == null or design.broken.is_empty() or int(design.broken.get("penalty", 0)) != C.Penalty.SEAL:
		return 0.0
	return maxf(0.0, float(design.broken.get("until", 0)) - Time.get_unix_time_from_system())


## Saves what the penalty left on the design with the user's progress.
func _persist(design: HatsuDesign) -> void:
	var nen := technique.nen
	if nen.design != design or nen.progress == null:
		return
	nen.progress.hatsu_design = design.to_dict()
	var store := get_node_or_null(^"/root/Progress")
	if store and store.data == nen.progress:
		store.save_progress()


func _refuse(reason: String) -> void:
	_refusal = reason
	_refusal_left = REFUSAL_TIME
	refused.emit(reason)


func _reset_runtime() -> void:
	_chanting = false
	_in_use = false
	_refusal_left = 0.0


func _use_key(design: HatsuDesign) -> String:
	return "%d:%s:%s" % [design.category, design.form, design.ability_name]


func _bind_combat() -> void:
	if _combat_bound or technique.player.combat == null:
		return
	_combat_bound = true
	technique.player.combat.struck.connect(func(_target: Object, _result: DamageModel.Result) -> void:
		_since_strike = 0.0)
	technique.player.combat.hurt.connect(func(_result: DamageModel.Result) -> void:
		_since_struck = 0.0)


static func _clock(seconds: float) -> String:
	var s := ceili(seconds)
	return "%d:%02d" % [s / 60, s % 60]


# --- The chant and the shudder, seen -------------------------------------------

## The name written in the air over the head as it is spoken, letter by
## letter; a broken vow's name flares there instead.
func _step_label(delta: float) -> void:
	var showing := _chanting
	if showing:
		var name := technique.display_name()
		var count := ceili(name.length() * chant_progress())
		_label_text = name.substr(0, maxi(count, 1))
		_label_vow = false
		_label_fade = 1.0
	elif _label_fade > 0.0:
		_label_fade = maxf(0.0, _label_fade - delta / (1.6 if _label_vow else 0.7))
	if _label_fade <= 0.0 and not showing:
		if _label:
			_label.visible = false
		return
	if _label == null:
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.font_size = 56
		_label.outline_size = 14
		_label.pixel_size = 0.0042
		_label.no_depth_test = true
		_label.fixed_size = false
		_label.top_level = true
		_label.shaded = false
		add_child(_label)
	_label.visible = true
	_label.text = _label_text
	_label.global_position = technique.player.global_position + Vector3.UP * (CHANT_HEIGHT + (1.0 - _label_fade) * 0.25)
	var flicker := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.023)
	if _label_vow:
		_label.modulate = Color(1.0, 0.86, 0.82, _label_fade)
		_label.outline_modulate = Color(0.35, 0.05, 0.05, 0.8 * _label_fade)
	else:
		_label.modulate = Color(1.0, 1.0, 1.0, _label_fade * flicker)
		_label.outline_modulate = Color(0.55, 0.62, 0.7, 0.45 * _label_fade)


func _set_overlay(on: bool) -> void:
	if on == _overlay_on:
		return
	var pose: ProceduralPose = technique.player.animator.pose if technique.player.animator else null
	if pose == null:
		return
	_overlay_on = on
	if on:
		pose.add_overlay(_overlay)
	else:
		pose.remove_overlay(_overlay)
		_w_chant = 0.0


## Chanting: palms pressed together before the chest, head bowed over them.
## A broken vow: a violent shudder that dies away, the knees giving a little.
## Skeleton space: +X the character's left, +Y up, +Z forward.
func _pose_layer(pose: ProceduralPose, delta: float) -> void:
	_w_chant = lerpf(_w_chant, 1.0 if _chanting else 0.0, 1.0 - exp(-10.0 * delta))
	var c := _w_chant
	if c > 0.001:
		var murmur := sin(Time.get_ticks_msec() * 0.011) * 1.2 * c
		pose.add_rotation("Spine2", Vector3.RIGHT, 3.0 * c)
		pose.add_rotation("Neck", Vector3.RIGHT, 9.0 * c + murmur)
		pose.add_rotation("Head", Vector3.RIGHT, 6.0 * c)
		for side in 2:
			var s := 1.0 if side == 0 else -1.0
			var prefix := "Left" if side == 0 else "Right"
			pose.add_rotation(prefix + "Arm", Vector3.RIGHT, -14.0 * c)
			pose.add_rotation(prefix + "Arm", Vector3.BACK, 18.0 * s * c)
			pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -108.0 * c)
			pose.add_rotation(prefix + "ForeArm", Vector3.UP, -60.0 * s * c)
			pose.add_rotation(prefix + "Hand", Vector3.RIGHT, -8.0 * c)
		pose.add_crouch(4.0 * c)
	if _shudder > 0.0:
		var w := pow(_shudder / SHUDDER_TIME, 1.5)
		var t := Time.get_ticks_msec() * 0.001
		var jolt := (sin(t * 53.0) + 0.7 * sin(t * 79.0 + 0.6)) * 7.0 * w
		var sway := sin(t * 23.0) * 4.0 * w
		# The first instant snaps the head and chest back, as from a blow.
		var snap := smoothstep(SHUDDER_TIME - 0.25, SHUDDER_TIME, _shudder) * 14.0
		pose.add_rotation("Spine1", Vector3.RIGHT, -snap * 0.5 + jolt * 0.4)
		pose.add_rotation("Spine2", Vector3.RIGHT, -snap + jolt)
		pose.add_rotation("Spine2", Vector3.BACK, sway)
		pose.add_rotation("Neck", Vector3.RIGHT, -snap * 0.6 - jolt * 0.6)
		pose.add_rotation("Head", Vector3.BACK, -sway * 0.8)
		for side in 2:
			var s := 1.0 if side == 0 else -1.0
			var prefix := "Left" if side == 0 else "Right"
			pose.add_rotation(prefix + "Arm", Vector3.BACK, (10.0 * w + jolt * 0.5) * s)
			pose.add_rotation(prefix + "ForeArm", Vector3.RIGHT, -25.0 * w + jolt * s)
		pose.add_crouch(12.0 * w)
