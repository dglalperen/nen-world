class_name MusicDirector
extends Node
## Sparse music: one calm, meditative piece ("Self Discipline", CC0) on the
## Music bus, played now and then with minutes of silence between, so the
## valley's own sound carries most of the time. It fades in, and steps back
## under intense moments: the Music bus is compressed by the Nen bus (see
## WorldAudioBuses), and anything can ask for a duck with `duck()`.

const TRACK := "res://assets/audio/music/self_discipline.ogg"
const LEVEL_DB := -9.0
## Seconds before the first play, and the silence between plays.
const FIRST_DELAY := Vector2(50.0, 90.0)
const GAP := Vector2(200.0, 380.0)

static var _duck_until := 0.0
static var _duck_db := 0.0

var _player: AudioStreamPlayer
var _wait := 0.0
var _fade := 0.0


## Lowers the music by `db` for `seconds` (the deepest request wins).
static func duck(db: float, seconds: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if now > _duck_until or db < _duck_db:
		_duck_db = db
	_duck_until = maxf(_duck_until, now + seconds)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.bus = &"Music"
	_player.stream = load(TRACK)
	_player.volume_db = -80.0
	add_child(_player)
	_player.finished.connect(func() -> void: _wait = randf_range(GAP.x, GAP.y))
	_wait = randf_range(FIRST_DELAY.x, FIRST_DELAY.y)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	if not _player.playing:
		if get_tree().paused:
			return
		_wait -= delta
		if _wait <= 0.0:
			_fade = 0.0
			_player.play()
			WorldAudioLog.add("music", "self_discipline", "", LEVEL_DB)
		return
	_fade = minf(1.0, _fade + delta / 6.0)
	var now := Time.get_ticks_msec() * 0.001
	var ducked := _duck_db if now < _duck_until else 0.0
	var target := LEVEL_DB + linear_to_db(maxf(_fade, 0.001)) + ducked
	_player.volume_db = move_toward(_player.volume_db, target, delta * 20.0)
