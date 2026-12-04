class_name WorldWeather
extends Node
## The valley's weather: clear, overcast, light rain, a morning mist, and
## gusts of wind through all of them. Each state is a set of targets the live
## values ease toward over a minute or so; "changing" weather (Settings) moves
## on every few minutes, mist mostly around dawn, and burns off as the sun
## climbs. Rain wets the ground (the `world_wet` shader global darkens and
## glosses it, puddles gather) and it dries afterwards, faster in the sun.
##
## Read by DayLighting (sky_state), Vegetation (wind_gain), the ambience and
## the effects near the camera (WeatherFx). Autotests start clear and calm.

signal state_changed(state: int)

enum State { CLEAR, OVERCAST, RAIN, MIST }
const STATE_NAMES := ["clear", "overcast", "rain", "mist"]
## Settings.weather: 0 = changing, then fixed clear, overcast, rain, mist.
const SETTING_NAMES := ["Changing", "Clear", "Overcast", "Light rain", "Mist"]
## Per state: [cloud, rain, mist, base wind gain].
const TARGETS := {
	State.CLEAR: [0.06, 0.0, 0.0, 1.0],
	State.OVERCAST: [0.85, 0.0, 0.0, 1.35],
	State.RAIN: [1.0, 0.75, 0.15, 1.45],
	State.MIST: [0.35, 0.0, 1.0, 0.55],
}
## Seconds for the sky to turn over to a new state (about 63 % of the way).
const BLEND_TIME := 35.0
## Wetness: seconds of rain to soak, of dry weather to dry (in full sun).
const SOAK_TIME := 50.0
const DRY_TIME := 200.0

static var current: WorldWeather
static var _globals_added := false

var state := State.CLEAR
var changing := true
var cloud := 0.06
var rain := 0.0
var mist := 0.0
var wetness := 0.0
## Multiplier on the vegetation's and the ambience's wind (1 = a breezy day).
var wind := 1.0
## 0..1 a gust passing now.
var gust := 0.0
var driving := true
## Multiplayer: a client's weather follows the host's (Net, net_follow).
var net_following := false
var _base_wind := 1.0
var _next_change := 0.0
var _gust_t := -1.0
var _gust_len := 5.0
var _gust_peak := 1.0
var _next_gust := 20.0
var _rng := RandomNumberGenerator.new()


## Adds the weather's global shader uniforms (once per run, before any
## shader that reads them is built).
static func ensure_globals() -> void:
	if _globals_added:
		return
	_globals_added = true
	RenderingServer.global_shader_parameter_add(&"world_wet", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)


## (cloud, rain, mist, wind) now, for the light; clear if there is no weather.
static func sky_state() -> Vector4:
	if current == null or not current.driving:
		return Vector4(0.06, 0.0, 0.0, 1.0)
	return Vector4(current.cloud, current.rain, current.mist, current.wind)


## Multiplier on the wind's strength (vegetation, ambience).
static func wind_gain() -> float:
	return current.wind if current and current.driving else 1.0


func _enter_tree() -> void:
	current = self
	ensure_globals()


func _exit_tree() -> void:
	if current == self:
		current = null
	RenderingServer.global_shader_parameter_set(&"world_wet", 0.0)


func _ready() -> void:
	_rng.randomize()
	var settings := get_node_or_null(^"/root/Settings")
	if settings:
		driving = not settings.autotest
		settings.changed.connect(_apply_settings)
		if settings.autotest:
			_rng.seed = 2026
	_apply_settings()
	var fx := WeatherFx.new()
	fx.name = "WeatherFx"
	add_child(fx)


func _apply_settings() -> void:
	var settings := get_node_or_null(^"/root/Settings")
	if net_following:
		return
	var mode := int(settings.get(&"weather")) if settings else 0
	changing = mode == 0
	if not changing:
		set_state((mode - 1) as State)
	elif _next_change <= 0.0:
		_next_change = _rng.randf_range(150.0, 300.0)


## Multiplayer (Net): the host's state and [cloud, rain, mist, wetness].
## The state is taken over (and eased toward here as on the host); values
## far off are set, near ones nudged. Gusts stay this machine's own.
func net_follow(next: int, values: Array) -> void:
	net_following = true
	changing = false
	if next >= 0 and next < State.size() and next != state:
		set_state(next as State)
	if values.size() >= 4:
		var live := [cloud, rain, mist, wetness]
		for i in 4:
			var v := clampf(float(values[i]), 0.0, 1.0)
			live[i] = v if absf(v - float(live[i])) > 0.2 else lerpf(float(live[i]), v, 0.5)
		cloud = live[0]
		rain = live[1]
		mist = live[2]
		wetness = live[3]


func net_follow_end() -> void:
	if net_following:
		net_following = false
		_apply_settings()


## Turns toward `next` (eased; `instant` snaps every value there).
func set_state(next: State, instant := false) -> void:
	state = next
	var t: Array = TARGETS[next]
	_base_wind = t[3]
	if instant:
		cloud = t[0]
		rain = t[1]
		mist = t[2]
		wind = _base_wind
		wetness = 1.0 if next == State.RAIN else 0.0
	state_changed.emit(next)


func _process(delta: float) -> void:
	if not driving or delta <= 0.0:
		return
	if changing:
		_next_change -= delta
		if _next_change <= 0.0:
			set_state(_pick_next())
			_next_change = _rng.randf_range(180.0, 420.0)
	var t: Array = TARGETS[state]
	var k := 1.0 - exp(-delta / BLEND_TIME)
	var mist_target: float = t[2]
	if changing and state == State.MIST:
		# Mist belongs to the morning: it burns off as the sun climbs.
		var sun_y := WorldTime.sun_direction(WorldTime.now()).y
		mist_target *= 1.0 - smoothstep(0.35, 0.6, sun_y)
	cloud = lerpf(cloud, t[0], k)
	rain = lerpf(rain, t[1], k * 1.4)
	mist = lerpf(mist, mist_target, k)
	if rain > 0.15:
		wetness = minf(1.0, wetness + delta * rain / SOAK_TIME)
	else:
		var sun := WorldTime.daylight_now() * (1.0 - cloud * 0.7)
		wetness = maxf(0.0, wetness - delta * (0.25 + 0.75 * sun) / DRY_TIME)
	RenderingServer.global_shader_parameter_set(&"world_wet", wetness)
	_step_wind(delta)


func _step_wind(delta: float) -> void:
	_next_gust -= delta
	if _next_gust <= 0.0 and _gust_t < 0.0:
		_gust_t = 0.0
		_gust_len = _rng.randf_range(4.0, 9.0)
		_gust_peak = _rng.randf_range(0.6, 1.4) * (1.3 if state != State.MIST else 0.4)
		_next_gust = _rng.randf_range(25.0, 70.0)
	gust = 0.0
	if _gust_t >= 0.0:
		_gust_t += delta
		var u := _gust_t / _gust_len
		gust = sin(PI * clampf(u, 0.0, 1.0)) * _gust_peak
		if u >= 1.0:
			_gust_t = -1.0
	var target := _base_wind * (1.0 + gust)
	wind = lerpf(wind, target, 1.0 - exp(-1.5 * delta))


## The next state: clear most often, then cloud, rain after cloud; mist around dawn.
func _pick_next() -> State:
	var h := WorldTime.now()
	var dawn := h > 4.0 and h < 8.5
	var roll := _rng.randf()
	match state:
		State.CLEAR:
			if dawn and roll < 0.45:
				return State.MIST
			return State.OVERCAST if roll < 0.7 else State.CLEAR
		State.OVERCAST:
			return State.RAIN if roll < 0.45 else (State.CLEAR if roll < 0.85 else State.OVERCAST)
		State.RAIN:
			return State.OVERCAST if roll < 0.7 else State.CLEAR
		State.MIST:
			return State.CLEAR if roll < 0.75 else State.OVERCAST
	return State.CLEAR


## Suites: start or stop driving (stopping puts the calm clear day back).
func drive(on: bool) -> void:
	driving = on
	if not on:
		set_state(State.CLEAR, true)
		RenderingServer.global_shader_parameter_set(&"world_wet", 0.0)
