class_name IslandSystems
extends Node3D
## The living island, added after the land and the buildings: the valley's
## clock and its light (WorldTime, which drives the scene's Sun and
## WorldEnvironment) and weather (WorldWeather), the island's lanterns
## (IslandLights), the lift that keeps the forest navigable at dusk
## (IslandForestLight), and its sounds: the sea washing on the shores (the
## valley's water recordings, slowed to a distant surf, swelling and
## falling), rain and the night's crickets. `--no-world` after the `--`
## leaves it all out, as in the valley.

const DIR := "res://assets/audio/ambience/"
## Shore points the surf is heard from.
const SURF := [Vector2(0.0, -150.0), Vector2(-120.0, -88.0), Vector2(-150.0, 30.0), Vector2(-90.0, 120.0),
	Vector2(60.0, 140.0), Vector2(146.0, 40.0), Vector2(150.0, -50.0), Vector2(90.0, -125.0)]

var time: WorldTime
var weather: WorldWeather
var lights: IslandLights
var forest_light: IslandForestLight
var _surf: Array[AudioStreamPlayer3D] = []
var _rain: AudioStreamPlayer
var _crickets: AudioStreamPlayer
var _rain_level := 0.0
var _cricket_level := 0.0
var _time := 0.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--no-world":
			return
	weather = WorldWeather.new()
	weather.name = "Weather"
	add_child(weather)
	time = WorldTime.new()
	time.name = "WorldTime"
	add_child(time)
	lights = IslandLights.new()
	lights.name = "IslandLights"
	add_child(lights)
	forest_light = IslandForestLight.new()
	forest_light.name = "ForestLight"
	add_child(forest_light)
	_build_audio()


func _loop(path: String) -> AudioStream:
	var stream := load(DIR + path) as AudioStream
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	return stream


func _build_audio() -> void:
	WorldAudioBuses.ensure()
	for i in SURF.size():
		var p: Vector2 = SURF[i]
		var e := AudioStreamPlayer3D.new()
		e.name = "Surf%d" % i
		e.bus = &"Ambience"
		e.stream = _loop("water/waterfall.ogg")
		e.pitch_scale = 0.42 + 0.03 * (i % 3)
		e.unit_size = 14.0
		e.max_distance = 140.0
		e.volume_db = -14.0
		e.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		e.position = Vector3(p.x, 0.5, p.y)
		add_child(e)
		e.play(randf() * e.stream.get_length())
		_surf.append(e)
	_rain = _bed("Rain", "weather/rain.ogg")
	_crickets = _bed("Crickets", "night/crickets.ogg")


func _bed(node_name: String, file: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = &"Ambience"
	p.stream = _loop(file)
	p.volume_db = -80.0
	add_child(p)
	p.play(randf() * p.stream.get_length())
	p.stream_paused = true
	return p


func _process(delta: float) -> void:
	if delta <= 0.0 or get_tree().paused or weather == null:
		return
	_time += delta
	# Each stretch of shore swells and draws back on its own slow beat.
	for i in _surf.size():
		var swell := 0.5 + 0.5 * sin(_time * (0.31 + 0.04 * i) + i * 1.7)
		_surf[i].volume_db = -17.0 + 6.0 * swell
	var w := WorldWeather.sky_state()
	_rain_level = lerpf(_rain_level, w.y, 1.0 - exp(-1.0 * delta))
	_set_level(_rain, _rain_level, -3.0)
	_cricket_level = lerpf(_cricket_level, WorldTime.night_now() * (1.0 - w.y), 1.0 - exp(-0.5 * delta))
	_set_level(_crickets, _cricket_level, -8.0)


func _set_level(p: AudioStreamPlayer, linear: float, base_db: float) -> void:
	if linear < 0.003:
		p.stream_paused = true
		p.volume_db = -60.0
		return
	p.stream_paused = false
	p.volume_db = base_db + linear_to_db(linear)
