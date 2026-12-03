extends HatsuTechnique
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


func technique_name() -> String:
	return "Foresight"


func status_text() -> String:
	if power() <= 0.0:
		return "Specialists only"
	if _active:
		return "Foresight %.1fs" % maxf(0.0, MAX_TIME - _elapsed)
	if _cooldown > 0.0:
		return "Recovering %.1fs" % _cooldown
	return "Hold to see what comes next"


func press() -> void:
	if _active or _cooldown > 0.0:
		return
	_active = true
	_elapsed = 0.0
	_pulse = 0.0
	_ensure_screen()
	player.camera_rig.kick_fov(3.0)


func release() -> void:
	if _active:
		_end()


func tick(delta: float) -> void:
	if not _active and _blend <= 0.0 and _cooldown <= 0.0:
		return
	var real := _real_delta(delta)
	_cooldown = maxf(0.0, _cooldown - real) if not _active else _cooldown
	if _active:
		_elapsed += real
		if _elapsed >= MAX_TIME:
			_end()
	var target := 1.0 if _active else 0.0
	_blend = move_toward(_blend, target, real / (EASE_IN if _active else EASE_OUT))
	_pulse = minf(1.0, _pulse + real / PULSE_TIME)
	var eased := smoothstep(0.0, 1.0, _blend)
	if eased > 0.0:
		TimeScaleCoordinator.request(TIME_KEY, lerpf(1.0, SLOW, eased))
		_apply_movement(eased)
	else:
		TimeScaleCoordinator.release(TIME_KEY)
		_restore_movement()
	for dummy in get_tree().get_nodes_in_group("training_dummy"):
		if dummy.has_method("set_foresight"):
			dummy.set_foresight(eased)
	_update_screen(eased)


func cancel() -> void:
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
	return _active or _blend > 0.0


## AP per game second such that COST is spent per real second.
func drain_per_second() -> float:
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
	_cooldown = lerpf(MIN_COOLDOWN, COOLDOWN, clampf(_elapsed / MAX_TIME, 0.0, 1.0))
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
	_material.set_shader_parameter("remaining", clampf(1.0 - _elapsed / MAX_TIME, 0.0, 1.0) if _active else 1.0)
