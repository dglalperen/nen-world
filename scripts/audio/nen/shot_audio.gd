class_name ShotAudio
extends AudioStreamPlayer3D
## The Aura Shot's voice in flight: a churning roar that rides the ball,
## thins as the ball loses density over distance (AuraShot's retention) and
## shifts pitch with its motion relative to the listener (Doppler at the speed
## of sound), so a shot tearing past sounds like it. Cut quickly when the
## ball lands or comes apart; it goes with the ball's node.

const LOOP := "res://assets/audio/nen/loops/shot_flight.ogg"
const BASE_DB := -6.0
const SPEED_OF_SOUND := 343.0

var shot: Node3D
var force := 1.0
var _level := 0.0
var _prev := Vector3.INF


static func attach(shot_: Node3D, force_: float) -> ShotAudio:
	var voice := ShotAudio.new()
	voice.shot = shot_
	voice.force = clampf(force_, 0.0, 1.0)
	shot_.add_child(voice)
	return voice


func _ready() -> void:
	var stream := load(LOOP) as AudioStreamOggVorbis
	stream.loop = true
	self.stream = stream
	bus = &"Nen"
	unit_size = 5.0
	max_distance = 90.0
	attenuation_model = ATTENUATION_INVERSE_DISTANCE
	volume_db = -60.0
	play(randf() * stream.get_length())


func _process(delta: float) -> void:
	if shot == null or not is_instance_valid(shot):
		return
	var flying: bool = shot.get(&"phase") == AuraShot.Phase.FLYING
	var fade: float = shot.get(&"_fade") if shot.get(&"_fade") != null else 1.0
	var target := (0.45 + 0.55 * force) * fade if flying else 0.0
	var rate := 25.0 if target > _level else 30.0
	_level = lerpf(_level, target, 1.0 - exp(-rate * maxf(delta, 0.001)))
	volume_db = BASE_DB + linear_to_db(maxf(_level, 0.00001))
	if not flying and _level < 0.003:
		stop()
		set_process(false)
		return
	# Doppler: velocity toward the listener raises pitch.
	var at := shot.global_position
	var camera := get_viewport().get_camera_3d()
	if camera and _prev.is_finite() and delta > 0.0:
		var velocity := (at - _prev) / delta
		var to_ear := (camera.global_position - at).normalized()
		var closing := clampf(velocity.dot(to_ear), -120.0, 120.0)
		pitch_scale = clampf(SPEED_OF_SOUND / (SPEED_OF_SOUND - closing), 0.7, 1.5) * (1.1 - 0.2 * force)
	_prev = at
