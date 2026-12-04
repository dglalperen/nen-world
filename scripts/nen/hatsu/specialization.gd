extends HostableTechnique
## Specialization's basic technique, "Foresight": a reflex state. Only a
## Specialist can do it at all (power() is 0 for everyone else).
##
## Hold V: the world slows to about a third of its speed while the user's
## own body keeps close to its normal pace in real time. Reading other Nen
## users becomes possible: every training dummy shows a ghost of the guard it
## is about to take (TrainingDummy.set_foresight), i.e. where its Ryu will go
## next, before its tell. The sight takes the colour out of the world
## (shaders/hatsu_specialization_foresight.gdshader, on a canvas layer below
## the HUD).
##
## It burns aura fast, ends by itself after MAX_TIME and needs a rest after.
## Every duration here is in real seconds, since the technique lives inside
## the time it slows. Time bending goes through TimeScaleCoordinator so a
## hit-stop inside Foresight composes with it.
##
## Forms (HatsuForms): "foresight" is the above, its depth and duration tuned
## by the design and deepened by its conditions. "rewind" winds the user's
## own body back along the path it took: the last few seconds are kept as a
## trace; holding V shows it (a smoke ribbon along the path and a ghost where
## it begins, RewindTrace), releasing pulls the body back along it in a rush
## and undoes the harm taken since.

## World time scale at full Foresight (never 0: physics interpolation).
const SLOW := 0.35
## Share of normal speed the user keeps, in real time.
const REFLEX := 0.8
## Real seconds the state can last.
const MAX_TIME := 3.0
## Real seconds of rest after a full use (shorter uses rest less).
const COOLDOWN := 4.0
const MIN_COOLDOWN := 1.5
## AP per real second.
const COST := 11.0
## Real seconds to sink into the state and to come out of it.
const EASE_IN := 0.18
const EASE_OUT := 0.25
## Seconds the entry ripple takes to cross the screen.
const PULSE_TIME := 0.55
const TIME_KEY := &"foresight"
const SCREEN_SHADER := preload("res://shaders/hatsu_specialization_foresight.gdshader")

var _active := false
var _blend := 0.0
var _elapsed := 0.0
var _cooldown := 0.0
var _pulse := 1.0
var _canvas: CanvasLayer
var _rect: ColorRect
var _material: ShaderMaterial
## The design's form and what it tunes (the constants without a design).
var _form := &"foresight"
var _slow := SLOW
var _max_time := MAX_TIME
## Rewind: seconds of the past kept, share of the harm undone.
var _span := REWIND_SPAN
var _restore := REWIND_RESTORE
## Samples of the body's recent past: {"p": Vector3, "yaw", "hp", "t" (real s)}.
var _history: Array[Dictionary] = []
var _clock := 0.0
var _sample_wait := 0.0
var _viewing := false
var _view_time := 0.0
## The path being travelled back (newest first) and how far along it (0..1).
var _travel: Array[Dictionary] = []
var _travel_t := -1.0
var _travel_hp := 0.0
var _trace: RewindTrace
var _move_callable := Callable(self, "_rewind_move")

## Rewind: seconds of the past it reaches, share of lost health it undoes,
## seconds the trip back takes, AP to wind back, AP/s while the trace is
## shown, rest afterwards (s).
const REWIND_SPAN := 3.0
const REWIND_RESTORE := 0.5
const REWIND_TRAVEL := 0.42
const REWIND_COST := 16.0
const REWIND_VIEW_COST := 3.0
const REWIND_COOLDOWN := 2.5
## Seconds between samples of the past.
const SAMPLE_EVERY := 0.05
## Farther than this (m) between two samples is a teleport, not a movement.
const MAX_SAMPLE_STEP := 3.0


func technique_name() -> String:
	return "Rewind" if _form == &"rewind" else "Foresight"


func on_design_changed() -> void:
	cancel()
	_cooldown = 0.0
	_form = form()
	var gain := design.condition_multiplier() if design else 1.0
	# Conditions deepen the state and lengthen it, with the floor the time
	# scale can never pass (physics interpolation needs time to move).
	_slow = maxf(tuned(&"depth", 0.5, 0.2, SLOW) / pow(gain, 0.35), TimeScaleCoordinator.MIN_SCALE + 0.05)
	_max_time = tuned(&"duration", 2.0, 4.0, MAX_TIME) * sqrt(gain)
	_span = tuned(&"span", 1.5, 4.5, REWIND_SPAN) * sqrt(gain)
	_restore = clampf(tuned(&"restore", 0.0, 1.0, REWIND_RESTORE) * gain, 0.0, 1.0)
	_history.clear()


func _status_text() -> String:
	if power() <= 0.0:
		return "Specialists only"
	if _form == &"rewind":
		if _travel_t >= 0.0:
			return "Rewinding"
		if _viewing:
			return "Release to return %.1f s back" % _reach_back()
		if _cooldown > 0.0:
			return "Recovering %.1fs" % _cooldown
		return "Hold to see where you were, release to return"
	if _active:
		return "Foresight %.1fs" % maxf(0.0, _max_time - _elapsed)
	if _cooldown > 0.0:
		return "Recovering %.1fs" % _cooldown
	return "Hold to see what comes next"


func _press() -> void:
	if _form == &"rewind":
		_rewind_press()
		return
	if _active or _cooldown > 0.0:
		return
	_active = true
	_elapsed = 0.0
	_pulse = 0.0
	_ensure_screen()
	player.camera_rig.kick_fov(3.0)


func _release() -> void:
	if _form == &"rewind":
		_rewind_release()
		return
	if _active:
		_end()


func tick(delta: float) -> void:
	if _form == &"rewind":
		_rewind_tick(delta)
		return
	if not _active and _blend <= 0.0 and _cooldown <= 0.0:
		return
	var real := _real_delta(delta)
	_cooldown = maxf(0.0, _cooldown - real) if not _active else _cooldown
	if _active:
		_elapsed += real
		if _elapsed >= _max_time:
			_end()
	var target := 1.0 if _active else 0.0
	_blend = move_toward(_blend, target, real / (EASE_IN if _active else EASE_OUT))
	_pulse = minf(1.0, _pulse + real / PULSE_TIME)
	var eased := smoothstep(0.0, 1.0, _blend)
	if eased > 0.0:
		TimeScaleCoordinator.request(TIME_KEY, lerpf(1.0, _slow, eased))
		_apply_movement(eased)
	else:
		TimeScaleCoordinator.release(TIME_KEY)
		_restore_movement()
	for dummy in get_tree().get_nodes_in_group("training_dummy"):
		if dummy.has_method("set_foresight"):
			dummy.set_foresight(eased)
	_update_screen(eased)


func cancel() -> void:
	_cancel_rewind()
	if _active:
		_cooldown = MIN_COOLDOWN
	_active = false
	_blend = 0.0
	TimeScaleCoordinator.release(TIME_KEY)
	_restore_movement()
	_update_screen(0.0)


func _exit_tree() -> void:
	TimeScaleCoordinator.release(TIME_KEY)
	_restore_movement()


func is_active() -> bool:
	if _form == &"rewind":
		return _viewing or _travel_t >= 0.0
	return _active or _blend > 0.0


## AP per game second such that COST is spent per real second.
func drain_per_second() -> float:
	if _form == &"rewind":
		return REWIND_VIEW_COST if _viewing else 0.0
	if not _active:
		return 0.0
	return COST / TimeScaleCoordinator.requested(TIME_KEY)


## Moves near normal speed in real time: top speed divided by the slow-down.
func speed_multiplier() -> float:
	return lerpf(1.0, REFLEX / _time_factor(), _eased())


## 0..1 how deep in the state (for tests and effects).
var depth: float:
	get: return _eased()


func _eased() -> float:
	return smoothstep(0.0, 1.0, _blend)


func _time_factor() -> float:
	return TimeScaleCoordinator.requested(TIME_KEY)


## The physics step is scaled by the engine's time scale; undo it.
func _real_delta(delta: float) -> float:
	return delta / maxf(Engine.time_scale, TimeScaleCoordinator.MIN_SCALE)


func _end() -> void:
	_active = false
	_cooldown = lerpf(MIN_COOLDOWN, COOLDOWN, clampf(_elapsed / _max_time, 0.0, 1.0))
	player.camera_rig.kick_fov(1.5)


## Accelerations and turns act in slowed time; Player.reflex scales them so
## starts, stops and turns stay crisp.
func _apply_movement(eased: float) -> void:
	player.reflex = lerpf(1.0, 1.0 / _time_factor(), eased)


func _restore_movement() -> void:
	if is_instance_valid(player):
		player.reflex = 1.0


func _ensure_screen() -> void:
	if _canvas:
		return
	_canvas = CanvasLayer.new()
	_canvas.layer = 0 # Below the HUD (layer 1), like Gyo's sight.
	_material = ShaderMaterial.new()
	_material.shader = SCREEN_SHADER
	_rect = ColorRect.new()
	_rect.material = _material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.visible = false
	_canvas.add_child(_rect)
	add_child(_canvas)


func _update_screen(eased: float) -> void:
	if _rect == null:
		return
	_rect.visible = eased > 0.002
	if not _rect.visible:
		return
	_material.set_shader_parameter("strength", eased)
	_material.set_shader_parameter("pulse", _pulse)
	_material.set_shader_parameter("remaining", clampf(1.0 - _elapsed / _max_time, 0.0, 1.0) if _active else 1.0)


# --- Rewind ----------------------------------------------------------------------

## Seconds back the path reaches right now (less than the span early on).
func _reach_back() -> float:
	if _history.is_empty():
		return 0.0
	return minf(_span, _clock - float(_history[0].t))


func _rewind_press() -> void:
	if _viewing or _travel_t >= 0.0 or _cooldown > 0.0:
		return
	_viewing = true
	_view_time = 0.0
	_ensure_trace()
	_trace.show_path(_path_back(), _view_strength())
	player.camera_rig.kick_fov(2.0)
	NenSfx.play(&"foresight_in", null, -4.0, 1.15)


func _rewind_release() -> void:
	if not _viewing:
		return
	_viewing = false
	var path := _path_back()
	if path.size() < 2 or nen.aura.reserve < REWIND_COST:
		_trace.hide_path()
		return
	nen.aura.spend(REWIND_COST)
	# Back along the way it came: newest first, ending at the oldest sample.
	_travel = path
	_travel_t = 0.0
	_travel_hp = float(path.back().hp)
	player.take_movement(_move_callable)
	_trace.begin_travel()
	_ensure_screen()
	_pulse = 0.0
	player.camera_rig.add_trauma(0.18)
	player.camera_rig.kick_fov(-5.0)
	NenSfx.play(&"foresight_out", null, -2.0, 0.8)


func _rewind_tick(delta: float) -> void:
	var real := _real_delta(delta)
	_clock += real
	if _travel_t < 0.0:
		_cooldown = maxf(0.0, _cooldown - real)
		_sample_wait -= real
		if _sample_wait <= 0.0:
			_sample_wait = SAMPLE_EVERY
			_record()
	if _viewing:
		_view_time += real
		_trace.show_path(_path_back(), _view_strength())
	var screen := 0.0
	if _travel_t >= 0.0:
		screen = sin(PI * clampf(_travel_t, 0.0, 1.0)) * 0.8
	_pulse = minf(1.0, _pulse + real / PULSE_TIME)
	_update_screen(screen)


## The past worth keeping: a sample every SAMPLE_EVERY, the span and a little.
func _record() -> void:
	var combat := player.combat
	# A jump no body could make between two samples (a teleport) cuts the
	# path: it can't be travelled back through.
	if not _history.is_empty() and player.global_position.distance_to(_history.back().p) > MAX_SAMPLE_STEP:
		_history.clear()
	_history.append({
		"p": player.global_position,
		"yaw": player.visual.rotation.y,
		"hp": combat.health if combat else 0.0,
		"t": _clock,
	})
	while _history.size() > 2 and _clock - float(_history[1].t) > _span:
		_history.pop_front()


## Samples from now back to the furthest point in reach (newest first).
func _path_back() -> Array[Dictionary]:
	var path: Array[Dictionary] = []
	for i in range(_history.size() - 1, -1, -1):
		var sample := _history[i]
		if _clock - float(sample.t) > _span + 0.001:
			break
		path.append(sample)
	return path


func _view_strength() -> float:
	return clampf(_view_time / 0.25, 0.0, 1.0) * clampf(potency(), 0.4, 1.2)


## Movement override while winding back: the body rushes along its own path,
## slowly at first, then all at once, landing where it stood.
func _rewind_move(delta: float) -> void:
	_travel_t = minf(1.0, _travel_t + _real_delta(delta) / REWIND_TRAVEL)
	var u := _travel_t * _travel_t * (3.0 - 2.0 * _travel_t)
	var f := u * float(_travel.size() - 1)
	var i := mini(int(f), _travel.size() - 2)
	var a: Dictionary = _travel[i]
	var b: Dictionary = _travel[i + 1]
	var k := f - float(i)
	player.global_position = (a.p as Vector3).lerp(b.p, k)
	player.face(lerp_angle(float(a.yaw), float(b.yaw), k))
	player.velocity = Vector3.ZERO
	_trace.travel(_travel_t, player.global_position)
	if _travel_t >= 1.0:
		_finish_rewind()


func _finish_rewind() -> void:
	var combat := player.combat
	if combat and _travel_hp > combat.health:
		combat.health = minf(combat.max_health, lerpf(combat.health, _travel_hp, _restore))
	player.release_movement(_move_callable)
	_travel_t = -1.0
	_travel.clear()
	_history.clear()
	_cooldown = REWIND_COOLDOWN
	_trace.arrive(player.global_position)
	player.camera_rig.add_trauma(0.12)
	player.camera_rig.kick_fov(3.0)


func _cancel_rewind() -> void:
	_viewing = false
	if _travel_t >= 0.0 and is_instance_valid(player):
		player.release_movement(_move_callable)
	_travel_t = -1.0
	_travel.clear()
	if _trace:
		_trace.clear()


func _ensure_trace() -> void:
	if _trace:
		return
	_trace = RewindTrace.new()
	_trace.player = player
	add_child(_trace)
