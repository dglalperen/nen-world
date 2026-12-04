class_name NatureAmbience
extends Node3D
## The valley's water, weather and night, alongside WorldAmbience (the wind,
## the birds by day, the meadow's insects): the roar of the falls (swelling
## when they surge), the stream babbling along its course, rain, crickets in
## the grass at night and an owl calling now and then from the trees.
## Synthesised beds from tools/audio/gen_nature.py.

const DIR := "res://assets/audio/ambience/"

var _falls: AudioStreamPlayer3D
var _streams: Array[AudioStreamPlayer3D] = []
var _rain: AudioStreamPlayer
var _crickets: AudioStreamPlayer
var _rain_level := 0.0
var _cricket_level := 0.0
var _next_owl := 30.0
var _time := 0.0
var _surging := false


func _ready() -> void:
	WorldAudioBuses.ensure()
	_falls = _emitter("Falls", "water/waterfall.ogg", WorldSites.FALLS + WorldSites.FALLS_FACING * 1.6 + Vector3.UP * 2.0, 7.0, 110.0)
	_falls.volume_db = -2.0
	var pts: Array = WorldSites.STREAM
	for i in [1, 3, 5, 7]:
		var p: Vector2 = pts[i]
		var e := _emitter("Stream%d" % i, "water/stream.ogg", Vector3(p.x, 0.2, p.y), 1.4, 26.0)
		e.volume_db = -8.0
		e.pitch_scale = 0.94 + 0.04 * i * 0.25
		_streams.append(e)
	_rain = _bed("Rain", "weather/rain.ogg")
	_crickets = _bed("Crickets", "night/crickets.ogg")


func _loop(path: String) -> AudioStream:
	var stream := load(DIR + path) as AudioStream
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	return stream


func _emitter(node_name: String, file: String, at: Vector3, unit: float, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.bus = &"Ambience"
	p.stream = _loop(file)
	p.unit_size = unit
	p.max_distance = reach
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.position = at
	add_child(p)
	p.play(randf() * p.stream.get_length())
	return p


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
	if delta <= 0.0 or get_tree().paused:
		return
	_time += delta
	var w := WorldWeather.sky_state()
	var night := WorldTime.night_now()
	var spot := TrainingSpots.get_spot(TrainingSpots.KIND_WATERFALL) as WaterfallSpot
	if spot:
		var surge := clampf((spot.pressure - WaterfallSpot.BASE) / (WaterfallSpot.SURGE.y - WaterfallSpot.BASE), 0.0, 1.0)
		_falls.volume_db = lerpf(_falls.volume_db, -2.0 + 5.0 * surge, 1.0 - exp(-4.0 * delta))
		if surge > 0.35 and not _surging:
			Sfx.play_at(DIR + "water/surge.wav", _falls.global_position, &"Ambience", 0.0, randf_range(0.94, 1.04), 0.03, 8.0, 80.0)
		_surging = surge > 0.25
	_rain_level = lerpf(_rain_level, w.y, 1.0 - exp(-1.0 * delta))
	_set_level(_rain, _rain_level, -3.0)
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var high := 0.0
	if player:
		high = smoothstep(4.0, 20.0, player.global_position.y)
	_cricket_level = lerpf(_cricket_level, night * (1.0 - w.y) * (1.0 - 0.5 * w.z) * (1.0 - high), 1.0 - exp(-0.5 * delta))
	_set_level(_crickets, _cricket_level, -7.0)
	if night > 0.6 and w.y < 0.3 and player:
		_next_owl -= delta
		if _next_owl <= 0.0:
			_next_owl = randf_range(28.0, 70.0)
			var dir := Vector2.from_angle(randf() * TAU)
			var at := player.global_position + Vector3(dir.x, 0, dir.y) * randf_range(35.0, 70.0)
			at.y = maxf(WorldLayout.height_at(at.x, at.z), 0.0) + randf_range(6.0, 12.0)
			Sfx.play_at(DIR + "night/owl", at, &"Ambience", 2.0, randf_range(0.95, 1.04), 0.02, 18.0, 160.0)
			WorldAudioLog.add("bird", "owl", "", 2.0, at)


func _set_level(p: AudioStreamPlayer, linear: float, base_db: float) -> void:
	if linear < 0.003:
		p.stream_paused = true
		p.volume_db = -60.0
		return
	p.stream_paused = false
	p.volume_db = base_db + linear_to_db(linear)
