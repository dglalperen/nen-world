class_name AuraLoop
extends Node
## One continuous layer of aura sound: a looping stream whose level and pitch
## glide toward targets set every frame (`drive`). It starts itself when it
## becomes audible and stops when it has been silent for a moment, so idle
## layers cost no voice. Smoothing runs on real time, so a hit-stop or
## Foresight never freezes a fade.
##
## Positional (AudioStreamPlayer3D, follows `anchor` or stays where put) or
## not (AudioStreamPlayer, for the player's own body).

## Every live loop, for voice counts in tests.
static var live: Array[AuraLoop] = []

## Level (dB) at gain 1.
var base_db := 0.0
## Glide rates (1/s) up and down.
var rise := 6.0
var fall := 3.0
var pitch_rate := 5.0
## A 3D loop follows this node (if set).
var anchor: Node3D

var gain := 0.0
var pitch := 1.0
var _target_gain := 0.0
var _target_pitch := 1.0
var _silent_for := 0.0
var _player: Node
var _last_usec := 0


## `path` to an .ogg; `bus`; `positional` makes it 3D with `unit_size` (m).
static func create(parent: Node, path: String, bus: StringName, base_db_: float, positional := false,
		unit_size := 4.0, max_distance := 40.0) -> AuraLoop:
	var loop := AuraLoop.new()
	loop.base_db = base_db_
	var stream := load(path) as AudioStream
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	if positional:
		var p3 := AudioStreamPlayer3D.new()
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.unit_size = unit_size
		p3.max_distance = max_distance
		p3.top_level = true
		loop._player = p3
	else:
		loop._player = AudioStreamPlayer.new()
	loop._player.stream = stream
	loop._player.bus = bus
	loop.name = path.get_file().get_basename().to_pascal_case() + "Loop"
	loop.add_child(loop._player)
	parent.add_child(loop)
	return loop


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_last_usec = Time.get_ticks_usec()
	live.append(self)
	_apply()


func _exit_tree() -> void:
	live.erase(self)


## Targets for this frame: `target_gain` linear 0..~1.5, `target_pitch`.
func drive(target_gain: float, target_pitch := 1.0) -> void:
	_target_gain = maxf(0.0, target_gain)
	_target_pitch = clampf(target_pitch, 0.25, 3.0)


## Jumps straight to the target (no glide), e.g. a hard cut.
func snap() -> void:
	gain = _target_gain
	pitch = _target_pitch
	_apply()


var playing: bool:
	get: return _player != null and _player.playing


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var real := clampf((now - _last_usec) / 1000000.0, 0.0, 0.1)
	_last_usec = now
	var rate := rise if _target_gain > gain else fall
	gain = lerpf(gain, _target_gain, 1.0 - exp(-rate * real))
	pitch = lerpf(pitch, _target_pitch, 1.0 - exp(-pitch_rate * real))
	_apply()
	if gain > 0.002:
		_silent_for = 0.0
		if not _player.playing:
			# Start somewhere inside the loop so repeats never sound identical.
			var length: float = _player.stream.get_length() if _player.stream else 0.0
			_player.play(randf() * length if length > 0.0 else 0.0)
	else:
		_silent_for += real
		if _player.playing and _silent_for > 0.4:
			_player.stop()


func _apply() -> void:
	if _player == null:
		return
	_player.volume_db = base_db + linear_to_db(maxf(gain, 0.00001))
	_player.pitch_scale = pitch
	if anchor and is_instance_valid(anchor) and _player is AudioStreamPlayer3D:
		(_player as AudioStreamPlayer3D).global_position = anchor.global_position


## Moves a positional loop (when it has no anchor).
func place(at: Vector3) -> void:
	if _player is AudioStreamPlayer3D and _player.is_inside_tree():
		(_player as AudioStreamPlayer3D).global_position = at
