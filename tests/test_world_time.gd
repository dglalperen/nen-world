extends SceneTree
## Unit tests for the valley's day and night, weather and training sites:
## - the sun: high in the south at noon, setting in the western pass, night
##   far darker than day in DayLighting's palette, periods in order,
## - WorldTime.hold / release (story beats) and the settings presets,
## - WorldWeather's states and wind gain,
## - the new sites (spots, pool, stream, pond, trails) stay off every gameplay
##   footprint and inside the valley,
## - TrainingSpots: one spot of each kind, occupy / release, nearest().
## Run headless:
##   godot --headless --path . --script res://tests/test_world_time.gd
## Exits with code 1 if any check fails.
## The training spots read the Settings autoload, so they are loaded at run
## time (after the autoloads exist), not referenced by class name here.

const SPOTS_PATH := "res://scripts/world/training/training_spots.gd"
const STONE_PATH := "res://scripts/world/training/meditation_stone.gd"

var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame
	root.get_node("Settings").autotest = true
	_test_sun()
	_test_palette()
	_test_periods()
	await _test_clock()
	await _test_weather()
	_test_sites()
	await _test_spots()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL ", label, "  ", detail)


func _test_sun() -> void:
	var noon := WorldTime.sun_direction(12.0)
	_check("sun is high at noon", noon.y > 0.6, str(noon))
	var midnight := WorldTime.sun_direction(0.0)
	_check("sun is down at midnight", midnight.y < -0.3, str(midnight))
	var moon := WorldTime.moon_direction(0.0)
	_check("moon is up at midnight", moon.y > 0.5, str(moon))
	var set := WorldTime.sun_direction(WorldTime.sunset_hour())
	_check("sunset puts the sun on the horizon", absf(set.y) < 0.02, str(set))
	var angle := atan2(set.z, set.x)
	_check("the sun sets in the pass", absf(wrapf(angle - WorldTime.PASS_ANGLE, -PI, PI)) < 0.05, "%.3f vs %.3f" % [angle, WorldTime.PASS_ANGLE])
	var morning := WorldTime.sun_direction(8.0)
	var evening := WorldTime.sun_direction(16.0)
	_check("morning and evening sun on opposite sides", morning.x * evening.x < 0.0 or morning.z * evening.z < 0.0)
	_check("daylight full at noon, none at midnight", WorldTime.daylight(12.0) > 0.99 and WorldTime.daylight(0.0) < 0.01)
	_check("night amount full at midnight, none at noon", WorldTime.night_amount(0.0) > 0.99 and WorldTime.night_amount(12.0) < 0.01)
	_check("twilight glows around sunset", WorldTime.twilight_amount(WorldTime.sunset_hour() + 0.3) > 0.5 and WorldTime.twilight_amount(12.0) < 0.01)
	_check("the pole is up and to the north", WorldTime.pole_direction().y > 0.5)


func _test_palette() -> void:
	var noon := WorldTime.sun_direction(12.0)
	var night_sun := WorldTime.sun_direction(0.0)
	var day := DayLighting.palette(noon.y, WorldTime.moon_direction(12.0).y)
	var night := DayLighting.palette(night_sun.y, WorldTime.moon_direction(0.0).y)
	_check("day is lit by the sun, night by the moon", not day.light_is_moon and night.light_is_moon)
	_check("the moon is far dimmer than the sun", night.light_energy < day.light_energy * 0.5, "%s vs %s" % [night.light_energy, day.light_energy])
	_check("night ambient is darker", (night.ambient_color as Color).get_luminance() * night.ambient_energy < (day.ambient_color as Color).get_luminance() * day.ambient_energy)
	_check("stars only at night", night.stars > 0.8 and day.stars < 0.05)
	var rain := DayLighting.palette(noon.y, -0.5, 0.9, 0.8, 0.0)
	_check("rain dims the sun", rain.light_energy < day.light_energy, "%s vs %s" % [rain.light_energy, day.light_energy])
	_check("rain greys the sky", rain.overcast > day.overcast)
	var mist := DayLighting.palette(WorldTime.sun_direction(6.6).y, -0.5, 0.2, 0.0, 1.0)
	var dawn := DayLighting.palette(WorldTime.sun_direction(6.6).y, -0.5)
	_check("mist thickens the fog", mist.fog_density > dawn.fog_density)


func _test_periods() -> void:
	_check("preset dawn is dawn", WorldTime.period_at(WorldTime.PRESET_HOURS[1]) == WorldTime.Period.DAWN)
	_check("preset noon is day", WorldTime.period_at(WorldTime.PRESET_HOURS[2]) == WorldTime.Period.DAY)
	_check("preset dusk is dusk", WorldTime.period_at(WorldTime.PRESET_HOURS[3]) == WorldTime.Period.DUSK)
	_check("preset night is night", WorldTime.period_at(WorldTime.PRESET_HOURS[4]) == WorldTime.Period.NIGHT)
	_check("sunset is in the evening", WorldTime.sunset_hour() > 16.0 and WorldTime.sunset_hour() < 19.0, str(WorldTime.sunset_hour()))


func _test_clock() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.sky = Sky.new()
	env.environment.sky.sky_material = ProceduralSkyMaterial.new()
	holder.add_child(env)
	var clock := WorldTime.new()
	holder.add_child(clock)
	await process_frame
	_check("the clock registers itself", WorldTime.current == clock)
	_check("autotests start undriven (authored afternoon)", not clock.driving and is_equal_approx(WorldTime.now(), 15.5))
	clock.drive(true)
	clock.set_hour(9.0)
	_check("set_hour moves the clock", is_equal_approx(WorldTime.now(), 9.0))
	WorldTime.hold(22.0, 0.0)
	_check("hold at once jumps there", is_equal_approx(clock.hour, 22.0) and WorldTime.is_held())
	clock.running = true
	for i in 10:
		await process_frame
	_check("a hold keeps the hour", absf(clock.hour - 22.0) < 0.01, str(clock.hour))
	WorldTime.hold(6.0, 2.0)
	for i in 5:
		await process_frame
	_check("a blended hold eases toward the hour", clock.hour > 22.0 or clock.hour < 6.0, str(clock.hour))
	WorldTime.release()
	_check("release frees the clock", not WorldTime.is_held())
	holder.queue_free()
	await process_frame
	_check("the clock unregisters", WorldTime.current == null)
	_check("no clock: daylight", is_equal_approx(WorldTime.now(), 15.5))


func _test_weather() -> void:
	var weather := WorldWeather.new()
	root.add_child(weather)
	await process_frame
	_check("no driving: clear sky, calm gain", WorldWeather.sky_state().y == 0.0 and WorldWeather.wind_gain() == 1.0)
	weather.drive(true)
	weather.set_state(WorldWeather.State.RAIN, true)
	var s := WorldWeather.sky_state()
	_check("rain: clouds and rain", s.x > 0.6 and s.y > 0.5, str(s))
	weather.set_state(WorldWeather.State.MIST, true)
	s = WorldWeather.sky_state()
	_check("mist: mist, no rain", s.z > 0.5 and s.y < 0.05, str(s))
	weather.set_state(WorldWeather.State.CLEAR, true)
	s = WorldWeather.sky_state()
	_check("clear: little cloud", s.x < 0.3 and s.y == 0.0, str(s))
	_check("wind gain is sane", WorldWeather.wind_gain() > 0.2 and WorldWeather.wind_gain() < 3.0)
	weather.queue_free()
	await process_frame


func _test_sites() -> void:
	var points: Array[Vector2] = []
	for v: Vector3 in [WorldSites.MEDITATION, WorldSites.SHRINE, WorldSites.BOULDERS, WorldSites.FALLS_STAND, load(STONE_PATH).lantern_position()]:
		points.append(Vector2(v.x, v.z))
	points.append(WorldSites.POOL)
	points.append(WorldSites.POND)
	for p: Vector2 in WorldSites.STREAM:
		points.append(p)
	for trail: Array in WorldSites.TRAILS:
		for p: Vector2 in trail:
			points.append(p)
	var bad := []
	for p in points:
		if WorldLayout.blocked(p.x, p.y, 1.0):
			bad.append(p)
	_check("sites keep off the gameplay footprints and pillars", bad.is_empty(), str(bad))
	for pad: Array in WorldSites.PADS:
		var c: Vector2 = pad[0]
		var r: float = pad[1]
		var hit := []
		for i in 16:
			var q := c + Vector2.from_angle(TAU * i / 16.0) * r
			if WorldLayout.blocked(q.x, q.y):
				hit.append(q)
		_check("pad at %s keeps off the footprints" % c, hit.is_empty(), str(hit))
		_check("pad at %s is in the valley" % c, c.length() + r < WorldLayout.VALLEY_RADIUS)
	var far := Vector2(WorldSites.FALLS.x, WorldSites.FALLS.z).length()
	_check("the falls stand at the valley's edge", far > WorldLayout.LANDMARK_RING + 2.0 and far < WorldLayout.FOOTHILL_RADIUS, str(far))
	_check("the pool is water, the meadow is not", WorldSites.in_water(WorldSites.POOL.x, WorldSites.POOL.y) and not WorldSites.in_water(0.0, 0.0))
	_check("the stream is water", WorldSites.in_water(WorldSites.STREAM[4].x, WorldSites.STREAM[4].y))
	_check("spawn is not kept clear by the sites", not WorldSites.keeps_clear(0.0, 0.0))
	_check("the meditation pad is kept clear", WorldSites.keeps_clear(WorldSites.MEDITATION.x, WorldSites.MEDITATION.z))


func _test_spots() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var spots_script: GDScript = load(SPOTS_PATH)
	var spots: Node = spots_script.new()
	holder.add_child(spots)
	await process_frame
	for kind: StringName in spots_script.KINDS:
		var s: Node = spots_script.get_spot(kind)
		_check("a %s spot exists" % kind, s != null)
		if s:
			_check("%s has a title and reach" % kind, s.title != "" and s.reach > 0.5)
			var seat: Vector3 = s.seat().origin
			_check("%s seat is off the footprints" % kind, not WorldLayout.blocked(seat.x, seat.z), str(seat))
	var stone: Node = spots_script.get_spot(spots_script.KIND_MEDITATION)
	var near: Vector3 = stone.seat().origin + Vector3(1, 0, 0)
	_check("nearest finds the stone", spots_script.nearest(spots_script.KIND_MEDITATION, near) == stone)
	var who := Node3D.new()
	holder.add_child(who)
	_check("a free spot can be occupied", stone.is_free() and stone.occupy(who))
	_check("an occupied spot is not free", not stone.is_free())
	_check("nearest skips taken spots", spots_script.nearest(spots_script.KIND_MEDITATION, near) == null)
	_check("nearest can include taken spots", spots_script.nearest(spots_script.KIND_MEDITATION, near, false) == stone)
	var other := Node3D.new()
	holder.add_child(other)
	_check("a second visitor can't take it", not stone.occupy(other))
	stone.release(other)
	_check("only the occupant releases it", not stone.is_free())
	stone.release(who)
	_check("release frees it", stone.is_free())
	holder.queue_free()
	await process_frame
	_check("spots unregister", spots_script.all().is_empty())
