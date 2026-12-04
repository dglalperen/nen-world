class_name WorldSystems
extends Node3D
## The living valley, added after the land, the vegetation and the compound:
## the clock and its light (WorldTime, NightLights), the weather, the water
## (the falls, the pool, the stream and the pond), the training spots, the
## small life (birds, butterflies by day, fireflies by night, fish), and the
## sounds of all of it (NatureAmbience).
## `--no-world` after the `--` leaves it all out (to measure what it costs),
## `--no-world=life,water,...` only the named parts.

var time: WorldTime
var weather: WorldWeather
var water: ValleyWater
var lights: NightLights
var spots: TrainingSpots
var life: WorldLife
var ambience: NatureAmbience


func _ready() -> void:
	var started := Time.get_ticks_msec()
	var skip := ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--no-world":
			return
		if arg.begins_with("--no-world="):
			skip = arg.get_slice("=", 1)
	weather = WorldWeather.new()
	weather.name = "Weather"
	add_child(weather)
	time = WorldTime.new()
	time.name = "WorldTime"
	add_child(time)
	if not "lights" in skip:
		lights = NightLights.new()
		lights.name = "NightLights"
		add_child(lights)
	if not "water" in skip:
		water = ValleyWater.new()
		water.name = "Water"
		add_child(water)
	if not "spots" in skip:
		spots = TrainingSpots.new()
		spots.name = "TrainingSpots"
		add_child(spots)
	if not "life" in skip:
		life = WorldLife.new()
		life.name = "Life"
		add_child(life)
	if not "ambience" in skip:
		ambience = NatureAmbience.new()
		ambience.name = "NatureAmbience"
		add_child(ambience)
	print("[world] systems built in %d ms" % (Time.get_ticks_msec() - started))
