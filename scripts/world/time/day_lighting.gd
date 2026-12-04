class_name DayLighting
extends Node
## Turns WorldTime's hour and WorldWeather's sky into light: the one
## directional light is the sun by day and the moon by night (it fades out
## around the horizon and swaps), the sky shader's twilight, stars and moon,
## the ambient light, the fog (and the morning mist's ground fog) and the
## exposure. Values come from `palette()` (pure, tested).
##
## The sky's radiance map is rebuilt whenever its inputs change, so the
## light is pushed a few times a second (each frame while it moves fast,
## during a hold's blend) and the sky updates incrementally.

const UPDATE_EVERY := 0.25
## Smallest change worth re-rendering the sky's radiance for.
const SKY_EPSILON := 0.004
## Moon light, by night (cool, faint).
const MOON_COLOR := Color(0.62, 0.72, 1.0)
const MOON_ENERGY := 0.42

var environment: Environment
var sun: DirectionalLight3D
var sky_material: ShaderMaterial
var _authored := {}
var _wait := 0.0
var _last_hour := -100.0
var _last_weather := Vector4(-1, -1, -1, -1)
var _sent := {}
## Last palette applied (for suites and the night lights).
var last := {}


func _ready() -> void:
	var scene := WorldTime.scene_root(self)
	if scene == null:
		return
	var env_node := scene.get_node_or_null(^"WorldEnvironment") as WorldEnvironment
	if env_node:
		environment = env_node.environment
		if environment and environment.sky:
			sky_material = environment.sky.sky_material as ShaderMaterial
	sun = scene.get_node_or_null(^"Sun") as DirectionalLight3D
	_save_authored()


func _process(delta: float) -> void:
	var time := get_parent() as WorldTime
	if time == null or not time.driving:
		return
	_wait -= delta
	var weather := WorldWeather.sky_state()
	var moved := absf(wrapf(time.hour - _last_hour, -12.0, 12.0))
	# Fast moves (a hold blending, a jump) update every frame.
	if _wait <= 0.0 or moved > 0.05 or Vector3(weather.x, weather.y, weather.z).distance_to(Vector3(_last_weather.x, _last_weather.y, _last_weather.z)) > 0.02:
		_wait = UPDATE_EVERY
		apply(false)


func _save_authored() -> void:
	if environment:
		for key: String in ["ambient_light_energy", "ambient_light_sky_contribution", "ambient_light_color", "fog_light_color",
				"fog_density", "fog_height", "fog_height_density", "fog_sun_scatter", "tonemap_exposure", "fog_aerial_perspective", "fog_sky_affect"]:
			_authored[key] = environment.get(key)
	if sun:
		_authored["sun_transform"] = sun.transform
		_authored["sun_color"] = sun.light_color
		_authored["sun_energy"] = sun.light_energy
	if sky_material:
		for key: String in ["exposure", "warm_tint", "warm_amount", "haze_color", "haze_amount", "ground_color", "highlight_knee"]:
			_authored["sky_" + key] = sky_material.get_shader_parameter(key)
		if environment and environment.sky:
			_authored["sky_process"] = environment.sky.process_mode


## Puts the authored afternoon back (WorldTime.drive(false)).
func restore() -> void:
	if environment:
		for key: String in _authored:
			if not key.begins_with("sun_") and not key.begins_with("sky_"):
				environment.set(key, _authored[key])
		if environment.sky and _authored.has("sky_process"):
			environment.sky.process_mode = _authored["sky_process"]
	if sun and _authored.has("sun_transform"):
		sun.transform = _authored["sun_transform"]
		sun.light_color = _authored["sun_color"]
		sun.light_energy = _authored["sun_energy"]
	if sky_material:
		sky_material.set_shader_parameter("driven", false)
		for key: String in _authored:
			if key.begins_with("sky_") and key != "sky_process":
				sky_material.set_shader_parameter(key.substr(4), _authored[key])
	_last_hour = -100.0
	_sent.clear()


## Pushes the current hour and weather into the scene.
func apply(_force: bool) -> void:
	var time := get_parent() as WorldTime
	if time == null or not time.driving:
		return
	var h := time.hour
	_last_hour = h
	var weather := WorldWeather.sky_state()
	_last_weather = weather
	var sun_dir := WorldTime.sun_direction(h)
	var moon_dir := WorldTime.moon_direction(h)
	var p := palette(sun_dir.y, moon_dir.y, weather.x, weather.y, weather.z)
	last = p
	if environment and environment.sky and environment.sky.process_mode != Sky.PROCESS_MODE_INCREMENTAL:
		environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	if sun:
		var by_moon: bool = p.light_is_moon
		var to_light := moon_dir if by_moon else sun_dir
		# Keep the light a little above the horizon while it fades (shadows
		# stay sane); its energy is ~0 there anyway.
		to_light.y = maxf(to_light.y, 0.06)
		to_light = to_light.normalized()
		var basis := Basis.looking_at(-to_light, Vector3.UP if absf(to_light.y) < 0.99 else Vector3.FORWARD)
		sun.global_transform = Transform3D(basis, sun.global_position)
		sun.light_color = p.light_color
		sun.light_energy = p.light_energy
		sun.shadow_enabled = p.light_energy > 0.015
	if environment:
		environment.ambient_light_energy = p.ambient_energy
		environment.ambient_light_sky_contribution = p.ambient_sky
		environment.ambient_light_color = p.ambient_color
		environment.fog_light_color = p.fog_color
		environment.fog_density = p.fog_density
		environment.fog_sun_scatter = p.fog_sun_scatter
		environment.fog_height = p.fog_height
		environment.fog_height_density = p.fog_height_density
		environment.fog_aerial_perspective = p.fog_aerial
		environment.fog_sky_affect = p.fog_sky_affect
		environment.tonemap_exposure = p.exposure
	if sky_material:
		# Every change to the sky material re-renders its radiance map, so
		# only values that have really moved are sent.
		_sky("driven", true)
		_sky("sun_dir", sun_dir)
		_sky("moon_dir", moon_dir)
		_sky("exposure", p.sky_exposure)
		_sky("night", p.night)
		_sky("twilight", p.twilight)
		_sky("stars", p.stars)
		_sky("moon_light", p.moon_light)
		_sky("overcast", p.overcast)
		_sky("warm_tint", p.warm_tint)
		_sky("warm_amount", p.warm_amount)
		_sky("haze_color", p.haze_color)
		_sky("haze_amount", p.haze_amount)
		_sky("ground_color", p.ground_color)
		_sky("pole", WorldTime.pole_direction())
		_sky("star_turn", h / 24.0 * TAU)


func _sky(key: String, value: Variant) -> void:
	if _sent.has(key):
		var was: Variant = _sent[key]
		var same := false
		match typeof(value):
			TYPE_FLOAT:
				same = absf(float(value) - float(was)) < SKY_EPSILON
			TYPE_VECTOR3:
				same = (value as Vector3).distance_to(was) < SKY_EPSILON
			TYPE_COLOR:
				var a := value as Color
				var b := was as Color
				same = absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < SKY_EPSILON * 2.0
			_:
				same = value == was
		if same:
			return
	_sent[key] = value
	sky_material.set_shader_parameter(key, value)


# --- The palette ------------------------------------------------------------------

## Light, sky and fog for a sun height `sun_y` and moon height `moon_y`
## (sin of the elevation), under `cloud` (0 clear .. 1 overcast), `rain` and
## `mist` (0..1).
static func palette(sun_y: float, moon_y: float, cloud := 0.0, rain := 0.0, mist := 0.0) -> Dictionary:
	var elev := rad_to_deg(asin(clampf(sun_y, -1.0, 1.0)))
	var night := smoothstep(-2.0, -12.0, elev)
	var twilight := smoothstep(-14.0, -3.0, elev) * (1.0 - smoothstep(1.0, 12.0, elev))
	var golden := smoothstep(-1.0, 3.0, elev) * (1.0 - smoothstep(6.0, 22.0, elev))
	var p := {}

	# Sun: white-gold high up, amber low, red on the horizon.
	var sun_color := _ramp(elev, [[0.0, Color(1.0, 0.42, 0.2)], [3.0, Color(1.0, 0.55, 0.3)], [10.0, Color(1.0, 0.72, 0.48)],
		[25.0, Color(1.0, 0.86, 0.7)], [45.0, Color(1.0, 0.94, 0.86)]])
	var sun_energy := _ramp_f(elev, [[-1.5, 0.0], [0.0, 0.25], [3.0, 1.0], [10.0, 1.9], [25.0, 2.6], [45.0, 2.9]])
	var moon_elev := rad_to_deg(asin(clampf(moon_y, -1.0, 1.0)))
	var moon_up := smoothstep(-1.0, 12.0, moon_elev)
	var clear := 1.0 - 0.82 * cloud
	clear *= 1.0 - 0.6 * rain
	p.light_is_moon = sun_energy <= 0.001 and night > 0.2
	if p.light_is_moon:
		p.light_color = MOON_COLOR
		p.light_energy = MOON_ENERGY * moon_up * smoothstep(0.2, 0.6, night) * (1.0 - 0.75 * cloud)
	else:
		p.light_color = sun_color.lerp(Color(0.86, 0.9, 1.0), cloud * 0.5)
		p.light_energy = sun_energy * clear
	p.night = night
	p.twilight = twilight
	p.moon_light = moon_up * (1.0 - 0.6 * cloud)
	p.stars = night * (1.0 - cloud)
	p.overcast = clampf(cloud * 0.95 + rain * 0.05, 0.0, 1.0)

	# Sky brightness: the photograph dims through twilight into the night.
	p.sky_exposure = _ramp_f(elev, [[-14.0, 0.0], [-8.0, 0.05], [-4.0, 0.16], [0.0, 0.42], [6.0, 0.8], [15.0, 1.0]]) * (1.0 - 0.3 * rain)
	p.warm_tint = Color(1.0, 0.86, 0.68).lerp(Color(1.0, 0.62, 0.42), golden)
	p.warm_amount = lerpf(0.18, 0.35, smoothstep(50.0, 25.0, elev)) + 0.35 * golden * (1.0 - cloud)

	# Fog and haze: blue-grey by day, amber at sunset, slate at dusk, ink at night.
	var fog := Color(0.62, 0.67, 0.75)
	fog = fog.lerp(Color(0.86, 0.66, 0.5), golden * 0.8)
	fog = fog.lerp(Color(0.34, 0.33, 0.45), smoothstep(1.0, -6.0, elev) * (1.0 - night))
	fog = fog.lerp(Color(0.045, 0.06, 0.1), night)
	var grey := Color(0.56, 0.59, 0.63).lerp(Color(0.05, 0.06, 0.08), night)
	fog = fog.lerp(grey, cloud * 0.8)
	fog = fog.lerp(Color(0.74, 0.77, 0.8).lerp(Color(0.1, 0.12, 0.16), night), mist * 0.6)
	p.fog_color = fog
	p.haze_color = fog
	p.haze_amount = lerpf(0.55, 0.8, maxf(cloud, mist))
	p.fog_density = 0.0017 + 0.0035 * cloud + 0.007 * rain + 0.008 * mist
	# Far peaks take their haze from the sky (aerial perspective) on a clear
	# day; in mist, cloud and at night they fade into the fog's own colour,
	# and mist greys the sky itself.
	p.fog_aerial = 0.6 * (1.0 - maxf(mist, 0.7 * cloud)) * (1.0 - 0.8 * night)
	p.fog_sky_affect = 0.75 * mist
	p.fog_sun_scatter = 0.1 * (1.0 - cloud) * (1.0 - night)
	p.fog_height = 1.5 + 2.0 * mist
	p.fog_height_density = 0.35 * mist
	p.ground_color = Color(0.16, 0.17, 0.14).lerp(Color(0.012, 0.016, 0.024), night)

	# Ambient: the sky's light by day; by night a faint blue that keeps shapes
	# readable (and lets the white aura stand out).
	p.ambient_sky = lerpf(1.0, 0.25, night)
	p.ambient_color = Color(0.16, 0.2, 0.32)
	p.ambient_energy = lerpf(1.0, 0.55, night) * (1.0 + 0.2 * cloud * (1.0 - night))
	p.exposure = lerpf(1.0, 1.35, night) * (1.0 + 0.12 * cloud * (1.0 - night))
	return p


static func _ramp(x: float, keys: Array) -> Color:
	if x <= keys[0][0]:
		return keys[0][1]
	for i in keys.size() - 1:
		if x <= keys[i + 1][0]:
			var t: float = (x - keys[i][0]) / (keys[i + 1][0] - keys[i][0])
			return (keys[i][1] as Color).lerp(keys[i + 1][1], t)
	return keys[keys.size() - 1][1]


static func _ramp_f(x: float, keys: Array) -> float:
	if x <= keys[0][0]:
		return keys[0][1]
	for i in keys.size() - 1:
		if x <= keys[i + 1][0]:
			var t: float = (x - keys[i][0]) / (keys[i + 1][0] - keys[i][0])
			return lerpf(keys[i][1], keys[i + 1][1], t)
	return keys[keys.size() - 1][1]
