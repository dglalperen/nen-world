extends Node3D
## The player's body sounds: footsteps by surface, jumps, landings, ledge
## grabs and climbs, cloth.
##
## Footsteps follow the feet, not a timer: every frame the ankle bones of the
## animated skeleton are read, and a step plays when a foot comes down (low,
## and no longer moving over the ground). Walk, run and sprint pick the set
## and level; the surface comes from a ground probe at the moment of the step
## (see FootSurface). Stopping hard and sharp turns scuff, a jump pushes off,
## landings thump by impact speed, grabbing a ledge slaps the hands on it.
##
## On start it also brings up the world's sound (ambience, physics props,
## music) once per scene, since the player is in every playable scene.

signal stepped(foot: int, surface: String, intensity: String)

const DIR := "res://assets/audio/foley/"
const BONES := ["mixamorig_LeftFoot", "mixamorig_RightFoot"]

## Gait speed (m/s) above which steps use the run set, and above which they
## count as a sprint.
const RUN_SPEED := 2.6
const SPRINT_SPEED := 5.8
## Levels (dB) per intensity, and per surface on top.
const INTENSITY_DB := {"walk": -9.0, "run": -4.5, "sprint": -2.0}
const SURFACE_DB := {"grass": -1.5, "earth": 0.0, "gravel": 0.5, "stone": -1.5, "rock": -1.0, "wood": 0.0, "tatami": -3.0}
## Zetsu hides the body's presence: the feet go softer too.
const ZETSU_DB := -7.0

## Heel strike: a swinging foot (lifted above REARM_LIFT) comes back down
## below CONTACT_LIFT and its descent brakes to under CONTACT_BRAKE of the
## fastest it fell in that swing (or it is right on the ground).
const REARM_LIFT := 0.06
const CONTACT_LIFT := 0.08
const CONTACT_BRAKE := 0.3
const GROUNDED_LIFT := 0.012
const MIN_STEP_GAP := 0.12
const MIN_SAME_FOOT := 0.24

var _player: Player
var _skeleton: Skeleton3D
var _bones := [-1, -1]
var _rel_prev: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _rel_prev_h := [0.0, 0.0]
var _floor_h := [0.1, 0.1]
var _armed := [false, false]
var _descent := [0.0, 0.0]
var _last_plant := [-10.0, -10.0]
var _last_step := -10.0
var _have_prev := false
var _time := 0.0
var _step_count := 0
var _suppress_until := 0.0

## Latest ankle heights (above the soles' lowest point) and ground speeds,
## for tests.
var foot_heights := PackedFloat32Array([0.0, 0.0])
var foot_speeds := PackedFloat32Array([0.0, 0.0])

var _probe_at := Vector3.INF
var _probe_time := -10.0
var _surface := FootSurface.DEFAULT
var _surface_collider: Object

var _ledge_state := LedgeClimber.State.NONE
var _speed_history: Array[Vector3] = []
var _scuff_cooldown := 0.0
var _was_sprinting := false
var _cloth_cooldown := 0.0


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		set_process(false)
		set_physics_process(false)
		return
	var model := _player.get_node_or_null("Visual/LeanPivot/Model")
	if model:
		var skeletons := model.find_children("*", "Skeleton3D", true, false)
		if not skeletons.is_empty():
			_skeleton = skeletons[0]
			for i in 2:
				_bones[i] = _skeleton.find_bone(BONES[i])
	_player.jumped.connect(_on_jumped)
	_player.landed.connect(_on_landed)
	_spawn_world_audio.call_deferred()


func _spawn_world_audio() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		scene = _player.get_parent()
	if scene == null or not get_tree().get_nodes_in_group(&"world_audio").is_empty():
		return
	for node: Node in [WorldAmbience.new(), PropImpacts.new(), MusicDirector.new()]:
		node.add_to_group(&"world_audio")
		scene.add_child(node)


# --- Footsteps ----------------------------------------------------------------

func _process(delta: float) -> void:
	if delta <= 0.0 or _skeleton == null or _bones[0] < 0 or _bones[1] < 0:
		return
	_time += delta
	var grounded := _player.is_on_floor() and not _player.ledge.is_busy() and not _player.has_movement_override()
	var body_velocity := _player.planar_velocity
	var body_speed := body_velocity.length()
	var gait := maxf(0.0, body_speed - _player.combat.lunge_speed()) if _player.combat else body_speed
	var skeleton_xform := _skeleton.global_transform
	for i in 2:
		var world := skeleton_xform * _skeleton.get_bone_global_pose(_bones[i]).origin
		var rel := world - _player.global_position
		var foot_velocity := body_velocity
		if _have_prev:
			var moved := (rel - _rel_prev[i]) / delta
			foot_velocity += Vector3(moved.x, 0.0, moved.z)
		_rel_prev[i] = rel
		# Height above the feet, without the model's own offsets (step smoothing, landing dip).
		var h := rel.y - _player.visual.position.y
		# The lowest the ankle gets, creeping back up slowly so changes of
		# stance (crouch, landing dip) do not leave it stale.
		_floor_h[i] = minf(_floor_h[i] + 0.02 * delta, h)
		var lift: float = h - _floor_h[i]
		var fall := 0.0
		if _have_prev:
			fall = (_rel_prev_h[i] - h) / delta
		_rel_prev_h[i] = h
		var ground_speed := foot_velocity.length()
		foot_heights[i] = lift
		foot_speeds[i] = ground_speed
		if not grounded or gait < 0.4:
			_armed[i] = false
			continue
		if not _armed[i]:
			if lift > REARM_LIFT:
				_armed[i] = true
				_descent[i] = 0.0
			continue
		_descent[i] = maxf(_descent[i], fall)
		var braked: bool = _descent[i] > 0.3 and fall < CONTACT_BRAKE * _descent[i]
		var contact: bool = lift < CONTACT_LIFT and (braked or lift < GROUNDED_LIFT)
		if contact and _time - _last_step > MIN_STEP_GAP and _time - _last_plant[i] > MIN_SAME_FOOT:
			_armed[i] = false
			_last_plant[i] = _time
			_last_step = _time
			if _time >= _suppress_until:
				_footstep(i, world, gait)
	_have_prev = true


func _footstep(foot: int, at: Vector3, gait: float) -> void:
	var intensity := "walk"
	if gait >= SPRINT_SPEED:
		intensity = "sprint"
	elif gait >= RUN_SPEED:
		intensity = "run"
	var surface := FootSurface.step_set(_surface_under(at))
	var db: float = INTENSITY_DB[intensity] + SURFACE_DB.get(surface, 0.0) + _zetsu_db()
	var set_name := "%s_%s" % [surface, "walk" if intensity == "walk" else "run"]
	var pos := Vector3(at.x, _player.global_position.y + 0.03, at.z)
	var pitch := 0.97 if intensity == "sprint" else 1.0
	Sfx.play_at(DIR + "steps/" + set_name, pos, &"Body", db, pitch, 0.04, 2.5, 40.0)
	WorldAudioLog.add("step", set_name, surface, db, pos)
	_step_count += 1
	if intensity == "sprint" and _step_count % 2 == 0:
		_cloth("swish", -13.0)
	stepped.emit(foot, surface, intensity)


func _zetsu_db() -> float:
	if _player.nen and _player.nen.aura and _player.nen.aura.mode == AuraState.Mode.ZETSU:
		return ZETSU_DB
	return 0.0


## The surface under `at`, from one ray straight down (cached while the body
## stays near the last probe).
func _surface_under(at: Vector3) -> String:
	var flat := Vector3(at.x, 0.0, at.z)
	if _time - _probe_time < 0.15 and flat.distance_to(_probe_at) < 0.35:
		return _surface
	_probe_time = _time
	_probe_at = flat
	var from := Vector3(at.x, _player.global_position.y + 0.4, at.z)
	var hit := _ray(from, from + Vector3.DOWN * 1.0)
	if hit.is_empty():
		_surface_collider = null
		_surface = FootSurface.DEFAULT
	else:
		_surface_collider = hit.collider
		_surface = FootSurface.of(hit.collider, hit.position, hit.normal)
	return _surface


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, _player.collision_mask, [_player.get_rid()])
	return _player.get_world_3d().direct_space_state.intersect_ray(query)


func _feet() -> Vector3:
	return _player.global_position + Vector3.UP * 0.03


# --- Body: jumps, landings, scuffs, ledges, cloth ---------------------------

func _physics_process(delta: float) -> void:
	if delta <= 0.0:
		return
	_scuff_cooldown -= delta
	_cloth_cooldown -= delta
	_watch_ledge()
	_watch_motion()


func _on_jumped() -> void:
	var surface := FootSurface.step_set(_surface_under(_player.global_position))
	var db := _zetsu_db()
	Sfx.play_at(DIR + "scuff/" + surface, _feet(), &"Body", -9.0 + db, 1.08, 0.05, 2.5, 40.0)
	Sfx.play_at(DIR + "steps/%s_run" % surface, _feet(), &"Body", -6.0 + db, 1.0, 0.05, 2.5, 40.0)
	_cloth("swish", -10.0)
	WorldAudioLog.add("jump", "scuff+step", surface, -6.0 + db, _feet())
	_suppress_until = _time + 0.1


func _on_landed(impact: float) -> void:
	if _player.ledge.is_busy():
		return
	var surface := FootSurface.step_set(_surface_under(_player.global_position))
	var db := _zetsu_db()
	if impact < 1.8:
		# Barely a drop (a step down): an ordinary footstep.
		if impact > 0.6:
			Sfx.play_at(DIR + "steps/%s_walk" % surface, _feet(), &"Body", -10.0 + db, 1.0, 0.04, 2.5, 40.0)
			WorldAudioLog.add("land", "step", surface, -10.0 + db, _feet())
		return
	# -14 dB for a hop down, 0 dB for a full jump's landing (about 9 m/s) and up.
	var t := clampf((impact - 1.8) / 7.2, 0.0, 1.0)
	var land_db := lerpf(-14.0, 0.0, sqrt(t)) + db
	Sfx.play_at(DIR + "land/" + surface, _feet(), &"Body", land_db, lerpf(1.06, 0.97, t), 0.04, 3.0, 50.0)
	WorldAudioLog.add("land", "land", surface, land_db, _feet())
	if impact > 11.0:
		var heavy := minf(0.0, -6.0 + (impact - 11.0) * 0.8) + db
		Sfx.play_at(DIR + "body/thump", _feet(), &"Body", heavy, 1.0, 0.04, 3.0, 60.0)
		WorldAudioLog.add("land", "thump", surface, heavy, _feet())
	if impact > 5.0:
		_cloth("heavy" if impact > 10.0 else "light", lerpf(-16.0, -9.0, t))
	# The feet are down already: the gait's next plant is not a new step.
	_suppress_until = _time + 0.16
	for i in 2:
		_armed[i] = false


## Scuffs when stopping hard or turning sharply; cloth when breaking into a sprint.
func _watch_motion() -> void:
	var v := _player.planar_velocity
	_speed_history.append(v)
	if _speed_history.size() > 12:
		_speed_history.pop_front()
	var grounded := _player.is_on_floor() and not _player.ledge.is_busy() and not _player.has_movement_override()
	var speed := v.length()
	var sprinting := grounded and speed > SPRINT_SPEED
	if sprinting and not _was_sprinting:
		_cloth("swish", -11.0)
	_was_sprinting = sprinting
	if not grounded or _scuff_cooldown > 0.0 or _speed_history.size() < 12:
		return
	var before: Vector3 = _speed_history[0]
	var before_speed := before.length()
	var kind := ""
	var strength := 0.0
	if before_speed > 3.2 and speed < 0.8:
		kind = "stop"
		strength = clampf((before_speed - 3.2) / 4.0, 0.0, 1.0)
	elif before_speed > 2.8 and speed > 2.8 and before.angle_to(v) > deg_to_rad(65.0):
		kind = "turn"
		strength = clampf((before_speed + speed) * 0.5 / SPRINT_SPEED, 0.0, 1.0) * clampf(before.angle_to(v) / PI, 0.4, 1.0)
	if kind.is_empty():
		return
	_scuff_cooldown = 0.45
	var surface := FootSurface.step_set(_surface_under(_player.global_position))
	var db := lerpf(-12.0, -4.0, strength) + _zetsu_db()
	Sfx.play_at(DIR + "scuff/" + surface, _feet(), &"Body", db, 1.0, 0.06, 2.5, 40.0)
	WorldAudioLog.add("scuff", kind, surface, db, _feet())
	if strength > 0.4:
		_cloth("swish", -14.0)


func _watch_ledge() -> void:
	var state := _player.ledge.state
	if state == _ledge_state:
		return
	var was := _ledge_state
	_ledge_state = state
	var forward := Vector3(sin(_player.visual.rotation.y), 0.0, cos(_player.visual.rotation.y))
	match state:
		LedgeClimber.State.HANGING:
			_hands(forward, 1.95)
			_cloth("heavy", -10.0)
		LedgeClimber.State.CLIMBING:
			if was == LedgeClimber.State.NONE:
				_hands(forward, 1.25)  # A mantle: the hands land on the top as it starts.
			var surface := _wall_surface(forward, 1.2)
			var at := _player.global_position + forward * 0.3 + Vector3.UP * 1.0
			Sfx.play_at(DIR + "scuff/" + FootSurface.step_set(surface), at, &"Body", -10.0, 0.82, 0.05, 2.5, 40.0)
			_cloth("heavy", -8.0)
			WorldAudioLog.add("climb", "effort", surface, -8.0, at)
		LedgeClimber.State.NONE:
			if was == LedgeClimber.State.CLIMBING:
				var surface := FootSurface.step_set(_surface_under(_player.global_position))
				Sfx.play_at(DIR + "steps/%s_run" % surface, _feet(), &"Body", -6.0, 1.0, 0.04, 2.5, 40.0)
				WorldAudioLog.add("climb", "top", surface, -6.0, _feet())
				_suppress_until = _time + 0.2
			elif was == LedgeClimber.State.HANGING:
				_cloth("light", -14.0)
				WorldAudioLog.add("climb", "drop", "", -14.0, _feet())


func _hands(forward: Vector3, height: float) -> void:
	var surface := _wall_surface(forward, minf(height - 0.25, 1.6))
	var at := _player.global_position + Vector3.UP * height + forward * 0.35
	var db := -3.0 + _zetsu_db()
	Sfx.play_at(DIR + "hands/" + FootSurface.hand_set(surface), at, &"Body", db, 1.0, 0.05, 2.5, 40.0)
	WorldAudioLog.add("grab", FootSurface.hand_set(surface), surface, db, at)


## The surface of the wall in front of the body (one ray, at the moment of a grab).
func _wall_surface(forward: Vector3, height: float) -> String:
	var from := _player.global_position + Vector3.UP * height
	var hit := _ray(from, from + forward * 1.2)
	if hit.is_empty():
		return "stone"
	return FootSurface.of(hit.collider, hit.position, hit.normal)


func _cloth(kind: String, db: float) -> void:
	if _cloth_cooldown > 0.0 and kind != "heavy":
		return
	_cloth_cooldown = 0.18
	Sfx.play_on(DIR + "cloth/" + kind, _player, &"Body", db + _zetsu_db() * 0.5, 1.0, 0.06, 2.0, 30.0)
	WorldAudioLog.add("cloth", kind, "", db, _player.global_position)
