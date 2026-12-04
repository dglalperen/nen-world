class_name WorldAmbience
extends Node3D
## The valley's air: wind, the forest, the meadow, water and cloth.
##
## - Wind: three looping beds (a low body, a high airy layer, the roar of the
##   conifers) mixed by where the player is. Open ground and height (the
##   foothills) bring it up, the forest trades open wind for canopy roar, the
##   dojo pavilion's roof shelters. Gusts are patches of noise travelling
##   downwind like the grass shader's, so the wind swells as a gust passes.
## - Life: a meadow-insect bed, a faint forest bed, and songbirds perched in
##   real trees of the forest (each sings a few phrases from its tree, then
##   moves on), an occasional bird of prey calling high and far off, and trunks
##   creaking near the player in the gusts.
## - Places: the water basin trickles from its spout, the banners flap with
##   the wind at their poles, and under the pavilion's roof a quiet room tone
##   fades in while an Area3D sends every sound made there to a short reverb.
## - Pausing muffles the world behind the menu.
##
## Beds are long loops of different lengths, started at random points and
## always moving in level, so they never line up into an obvious repeat.

const DIR := "res://assets/audio/ambience/"
const DOJO_CENTRE := Vector3(13.0, 0.0, 10.0)
const BASIN_SPOUT := Vector3(5.18, 0.62, 7.0)
## Bed name -> [file, level (dB) at full mix].
const BEDS := {
	"wind_low": ["wind/wind_low.ogg", -6.0],
	"wind_high": ["wind/wind_high.ogg", -5.0],
	"forest_wind": ["wind/forest_wind.ogg", -4.0],
	"forest_birds": ["beds/forest_birds.ogg", -1.0],
	"insects": ["beds/insects.ogg", -1.0],
	"room_tone": ["beds/room_tone.ogg", 0.0],
}
const SONGBIRDS := {"chaffinch": Vector2(7.0, 14.0), "chiffchaff": Vector2(5.0, 10.0), "chirp": Vector2(6.0, 14.0)}
const SINGERS := 4
## Wind like vegetation.gd's: base direction, gust travel speed (m/s).
const WIND_GUST_SPEED := 5.5
const TREE_CELL := 16.0

var _player: Node3D
var _beds := {}
var _levels := {}
var _water: AudioStreamPlayer3D
var _banners: Array[AudioStreamPlayer3D] = []
var _gust_noise := FastNoiseLite.new()
var _time := 0.0
var _env_timer := 0.0
var _targets := {}
var _banner_targets: Array[float] = []

## The environment around the listener, 0..1 (refreshed a few times a second).
var openness := 0.5
var forest_near := 0.0
var dojo := 0.0
var gust := 0.0

var _trees := {}  # Vector2i cell -> PackedVector3Array of trunk bases
var _trees_ready := false
var _singers: Array[Dictionary] = []
var _next_raptor := 0.0
var _next_creak := 0.0
var _cutoff := 20000.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	WorldAudioBuses.ensure()
	_gust_noise.seed = 77
	_gust_noise.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	_gust_noise.frequency = 1.0
	_gust_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	for bed: String in BEDS:
		var p := AudioStreamPlayer.new()
		p.name = bed
		p.bus = &"Ambience"
		p.stream = _loop(DIR + BEDS[bed][0])
		p.volume_db = -80.0
		add_child(p)
		_beds[bed] = p
		_levels[bed] = 0.0
		_targets[bed] = 0.0
	_water = _emitter("Water", "water/basin_trickle.ogg", BASIN_SPOUT, 1.1, 30.0)
	_water.volume_db = -3.0
	for b: Array in CompoundDressing.BANNERS:
		var at: Vector3 = b[0]
		var yaw: float = b[1]
		var cloth := at + Basis(Vector3.UP, yaw) * Vector3(0.39, 2.74, 0.0)
		var p := _emitter("Banner%d" % _banners.size(), "cloth/banner_flap.ogg", cloth, 2.2, 40.0)
		p.pitch_scale = randf_range(0.9, 1.1)
		_banners.append(p)
		_banner_targets.append(-60.0)
	_build_room()
	_next_raptor = randf_range(25.0, 60.0)
	_next_creak = randf_range(4.0, 10.0)
	for bed: String in _beds:
		var p: AudioStreamPlayer = _beds[bed]
		p.play(randf() * p.stream.get_length())


func _loop(path: String) -> AudioStream:
	var stream := load(path) as AudioStream
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	return stream


func _emitter(node_name: String, file: String, at: Vector3, unit: float, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.bus = &"Ambience"
	p.stream = _loop(DIR + file)
	p.unit_size = unit
	p.max_distance = reach
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.position = at
	add_child(p)
	p.play(randf() * p.stream.get_length())
	return p


## The pavilion's roofed space: an Area3D whose sounds go to the room reverb.
func _build_room() -> void:
	var area := Area3D.new()
	area.name = "DojoRoom"
	area.monitoring = false
	area.collision_mask = 0
	area.reverb_bus_enabled = true
	area.reverb_bus_name = WorldAudioBuses.ROOM_BUS
	area.reverb_bus_amount = 0.5
	area.reverb_bus_uniformity = 0.4
	area.position = DOJO_CENTRE + Vector3.UP * 2.6
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(DojoPavilion.SPAN * 2.0 + 0.6, 5.2, DojoPavilion.SPAN * 2.0 + 0.6)
	shape.shape = box
	area.add_child(shape)
	add_child(area)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var paused := get_tree().paused
	_cutoff = exp(lerpf(log(_cutoff), log(900.0 if paused else 20000.0), 1.0 - exp(-5.0 * delta)))
	if WorldAudioBuses.ambience_filter:
		WorldAudioBuses.ambience_filter.cutoff_hz = _cutoff
	if paused:
		return
	_time += delta
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player == null:
			return
	_env_timer -= delta
	if _env_timer <= 0.0:
		_env_timer = 0.08
		_update_environment()
	for bed: String in _beds:
		var level: float = _levels[bed]
		level = lerpf(level, _targets[bed], 1.0 - exp(-2.5 * delta))
		_levels[bed] = level
		_set_level(_beds[bed], level, BEDS[bed][1])
	for i in _banners.size():
		_banners[i].volume_db = lerpf(_banners[i].volume_db, _banner_targets[i], 1.0 - exp(-3.0 * delta))
	_schedule_life()


## Plays at `linear` (0..1) of a bed's level; a silent bed pauses its voice.
func _set_level(p: AudioStreamPlayer, linear: float, base_db: float) -> void:
	if linear < 0.002:
		p.stream_paused = true
		p.volume_db = -60.0
		return
	p.stream_paused = false
	p.volume_db = base_db + linear_to_db(linear)


# --- Environment ------------------------------------------------------------------

## Wind direction like vegetation.gd's: veers slowly around -35 degrees.
func wind_direction() -> Vector2:
	var angle := deg_to_rad(-35.0) + 0.35 * sin(_time * 0.031) + 0.15 * sin(_time * 0.11)
	return Vector2(cos(angle), sin(angle))


## 0..1 gust at (x, z): broad patches of noise travelling downwind.
func gust_at(x: float, z: float) -> float:
	var q := Vector2(x, z) - wind_direction() * _time * WIND_GUST_SPEED
	var n := 0.5 + 0.5 * (_gust_noise.get_noise_2d(q.x * 0.035, q.y * 0.035) * 0.65 + _gust_noise.get_noise_2d(q.x * 0.09 + 7.1, q.y * 0.09 + 3.3) * 0.35)
	return smoothstep(0.3, 0.8, n)


func _update_environment() -> void:
	var p := _player.global_position
	var r := Vector2(p.x, p.z).length()
	_ensure_trees()
	forest_near = clampf(_trees_within(p, 22.0).size() / 18.0, 0.0, 1.0)
	var room := maxf(absf(p.x - DOJO_CENTRE.x), absf(p.z - DOJO_CENTRE.z))
	dojo = (1.0 - smoothstep(DojoPavilion.SPAN + 0.2, DojoPavilion.EAVE_D + 0.4, room)) * (1.0 - smoothstep(4.0, 6.0, p.y))
	var height := smoothstep(0.0, 16.0, p.y)
	var strength := 0.8 + 0.2 * sin(_time * 0.07) + 0.1 * sin(_time * 0.23)
	gust = gust_at(p.x, p.z)
	openness = clampf(0.5 + 0.45 * height + 0.15 * smoothstep(WorldLayout.VALLEY_RADIUS, 90.0, r) - 0.4 * forest_near, 0.15, 1.0)
	var shelter := 1.0 - 0.6 * dojo
	_targets["wind_low"] = openness * (0.55 + 0.45 * gust) * strength * shelter
	_targets["wind_high"] = pow(openness, 1.5) * (0.12 + 0.88 * pow(gust, 1.5)) * strength * (1.0 - 0.85 * dojo)
	_targets["forest_wind"] = clampf(forest_near * (0.45 + 0.55 * gust) + 0.12 * gust * smoothstep(20.0, 34.0, r), 0.0, 1.0) * shelter
	var edge := smoothstep(18.0, 40.0, r)
	var above_trees := 1.0 - smoothstep(VegetationField.TREE_LINE.x, VegetationField.TREE_LINE.y + 10.0, p.y)
	_targets["forest_birds"] = clampf(0.25 + 0.35 * edge + 0.5 * forest_near, 0.0, 1.0) * above_trees * (1.0 - 0.4 * dojo)
	_targets["insects"] = (1.0 - 0.75 * forest_near) * (1.0 - smoothstep(8.0, 30.0, p.y)) * (1.0 - 0.6 * dojo) * (0.7 + 0.3 * (1.0 - gust))
	_targets["room_tone"] = dojo
	# Day and night, weather (WorldTime / WorldWeather): the birds' chorus
	# fades with the light and in rain, the meadow's daytime insects give way
	# to NatureAmbience's crickets, and the wind follows the weather's gusts.
	var day := WorldTime.daylight_now()
	var sky := WorldWeather.sky_state()
	var wind_gain := WorldWeather.wind_gain()
	_targets["forest_birds"] *= smoothstep(0.05, 0.45, day) * (1.0 - 0.8 * sky.y)
	_targets["insects"] *= smoothstep(0.1, 0.5, day) * (1.0 - 0.9 * sky.y)
	_targets["wind_low"] *= clampf(wind_gain, 0.4, 1.8)
	_targets["wind_high"] *= clampf(wind_gain, 0.3, 2.0)
	_targets["forest_wind"] *= clampf(wind_gain, 0.4, 1.8)
	for i in _banners.size():
		var b := _banners[i].global_position
		var g := gust_at(b.x, b.z)
		_banner_targets[i] = -6.0 + linear_to_db(0.06 + 0.94 * pow(g, 1.3) * strength)


# --- Trees ----------------------------------------------------------------------

## Trunk positions of the forest's trees near the valley, on a coarse grid.
func _ensure_trees() -> void:
	if _trees_ready:
		return
	_trees_ready = true
	var vegetation := get_tree().current_scene.get_node_or_null("Vegetation") if get_tree().current_scene else null
	if vegetation == null or not ("forest" in vegetation) or vegetation.forest == null:
		return
	for entry: Array in vegetation.forest.trees:
		if str(entry[0]).contains("bush"):
			continue
		var at: Vector3 = (entry[1] as Transform3D).origin
		if Vector2(at.x, at.z).length() > 160.0:
			continue
		var cell := Vector2i(floori(at.x / TREE_CELL), floori(at.z / TREE_CELL))
		if not _trees.has(cell):
			_trees[cell] = PackedVector3Array()
		_trees[cell].append(at)


func _trees_within(p: Vector3, radius: float, min_radius := 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	var span := ceili(radius / TREE_CELL)
	var c := Vector2i(floori(p.x / TREE_CELL), floori(p.z / TREE_CELL))
	for j in range(-span, span + 1):
		for i in range(-span, span + 1):
			var cell := c + Vector2i(i, j)
			if not _trees.has(cell):
				continue
			for t: Vector3 in _trees[cell]:
				var d := Vector2(t.x - p.x, t.z - p.z).length()
				if d <= radius and d >= min_radius:
					out.append(t)
	return out


# --- Birds and trees --------------------------------------------------------

func _schedule_life() -> void:
	var p := _player.global_position
	while _singers.size() < SINGERS:
		_singers.append(_new_singer(p, randf_range(0.5, 12.0)))
	for i in _singers.size():
		var s: Dictionary = _singers[i]
		var perch: Vector3 = s.pos
		if Vector2(perch.x - p.x, perch.z - p.z).length() > 120.0:
			_singers[i] = _new_singer(p, randf_range(3.0, 10.0))
			continue
		if _time < s.next:
			continue
		if s.left <= 0:
			_singers[i] = _new_singer(p, randf_range(8.0, 25.0))
			continue
		# Birds hold back in a strong gust (and sleep at night, shelter in rain).
		if (gust > 0.75 and randf() < 0.6) or randf() > WorldTime.daylight_now() * 1.6 - 0.2 or randf() < WorldWeather.sky_state().y:
			s.next = _time + randf_range(1.5, 4.0)
			continue
		var range_: Vector2 = SONGBIRDS[s.species]
		s.next = _time + randf_range(range_.x, range_.y)
		s.left -= 1
		var db := 3.0 if s.species != "chirp" else 0.0
		Sfx.play_at(DIR + "birds/" + s.species, perch, &"Ambience", db, s.pitch, 0.02, 9.0, 140.0)
		WorldAudioLog.add("bird", s.species, "", db, perch)
	if _time >= _next_raptor and WorldTime.daylight_now() < 0.4:
		_next_raptor = _time + randf_range(55.0, 140.0)
	if _time >= _next_raptor:
		_next_raptor = _time + randf_range(55.0, 140.0)
		var dir := Vector2.from_angle(randf() * TAU)
		var at := p + Vector3(dir.x, 0.0, dir.y) * randf_range(90.0, 160.0) + Vector3.UP * randf_range(45.0, 80.0)
		var pitch := randf_range(0.92, 1.04)
		Sfx.play_at(DIR + "birds/raptor", at, &"Ambience", 6.0, pitch, 0.02, 30.0, 300.0)
		WorldAudioLog.add("bird", "raptor", "", 6.0, at)
		if randf() < 0.5:
			get_tree().create_timer(randf_range(2.5, 5.0)).timeout.connect(func() -> void:
				Sfx.play_at(DIR + "birds/raptor", at + Vector3(4, 0, 2), &"Ambience", 4.0, pitch, 0.02, 30.0, 300.0))
	if _time >= _next_creak:
		_next_creak = _time + lerpf(18.0, 5.0, gust) * randf_range(0.6, 1.4)
		var near := _trees_within(p, 32.0, 6.0)
		if not near.is_empty() and gust > 0.25:
			var trunk := near[randi() % near.size()] + Vector3.UP * randf_range(3.0, 7.0)
			var db := -4.0 + 8.0 * gust
			Sfx.play_at(DIR + "creaks", trunk, &"Ambience", db, randf_range(0.85, 1.1), 0.03, 4.0, 55.0)
			WorldAudioLog.add("creak", "creak", "", db, trunk)


## A songbird on a tree 18-80 m away (or on the valley's edge without a forest).
func _new_singer(p: Vector3, delay: float) -> Dictionary:
	var trees := _trees_within(p, 80.0, 18.0)
	var at: Vector3
	if trees.is_empty():
		var dir := Vector2.from_angle(randf() * TAU)
		at = Vector3(dir.x, 0.0, dir.y) * randf_range(WorldLayout.TREE_FREE_RADIUS + 4.0, WorldLayout.VALLEY_RADIUS + 10.0)
		at.y = WorldLayout.height_at(at.x, at.z)
	else:
		at = trees[randi() % trees.size()]
	at += Vector3.UP * randf_range(4.0, 10.0)
	# The two songsters (eight phrases each) more often than the plain chirps (two).
	var roll := randf()
	var species := "chaffinch" if roll < 0.42 else ("chiffchaff" if roll < 0.84 else "chirp")
	return {"pos": at, "species": species, "pitch": randf_range(0.95, 1.05), "next": _time + delay, "left": randi_range(3, 9)}
