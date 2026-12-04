class_name WorldTime
extends Node
## The valley's clock. A day runs in `day_minutes` real minutes (Settings:
## "Time of day" cycle or a fixed dawn / noon / dusk / night, "Day length").
## The sun rises in the east-south-east, stands to the south at noon and sets
## through the pass in the west-south-west; a full moon rides opposite it.
## DayLighting (a child) turns the hour into light, sky and fog.
##
## Story beats can force a time: `WorldTime.hold(hour)` eases the clock to
## that hour and stops it there; `WorldTime.release()` hands it back to the
## settings. Pure helpers (sun_direction, daylight, period) are static, for
## tests and other systems (ambience, life, lanterns).
##
## Autotest runs start undriven: the scene keeps its authored afternoon light,
## so other suites' screenshots don't change. A suite calls `drive(true)`.

signal period_changed(period: int)
signal hour_changed(hour: float)

enum Period { DAWN, DAY, DUSK, NIGHT }
const PERIOD_NAMES := ["dawn", "day", "dusk", "night"]
## Settings.time_of_day: 0 = the clock runs, then fixed dawn, noon, dusk, night.
const PRESET_HOURS := [-1.0, 6.6, 12.5, 17.75, 23.0]
const PRESET_NAMES := ["Cycle", "Dawn", "Noon", "Dusk", "Night"]
## Settings.day_length: real minutes per day.
const DAY_LENGTHS := [12.0, 24.0, 48.0, 96.0]
const START_HOUR := 8.5
## Where the sun's path is pinned: the latitude, an autumn sun's declination.
const LATITUDE := 38.0
const DECLINATION := -9.0
## The pass in the western mountains (WorldLayout._PASS_ANGLE): sunset lines up.
const PASS_ANGLE := 2.62

static var current: WorldTime
static var _turn := NAN

var hour := START_HOUR
var day_minutes := 24.0
## False: the scene's authored light stays (autotests until a suite drives it).
var driving := true
## Ticks the clock (false while a preset or a hold fixes it).
var running := true
var lighting: DayLighting
## Multiplayer: a client's clock follows the host's (Net, net_follow) and
## ignores its own time settings until the session ends.
var net_following := false
var _held := false
var _hold_target := 0.0
var _hold_rate := 0.0
var _period := -1


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	lighting = DayLighting.new()
	lighting.name = "DayLighting"
	add_child(lighting)
	var settings := get_node_or_null(^"/root/Settings")
	if settings:
		driving = not settings.autotest
		settings.changed.connect(_apply_settings)
	_apply_settings()
	lighting.apply(true)


func _apply_settings() -> void:
	var settings := get_node_or_null(^"/root/Settings")
	if settings == null or _held or net_following:
		return
	day_minutes = DAY_LENGTHS[clampi(int(settings.get(&"day_length")), 0, DAY_LENGTHS.size() - 1)]
	var preset := clampi(int(settings.get(&"time_of_day")), 0, PRESET_HOURS.size() - 1)
	if preset == 0:
		running = true
	else:
		running = false
		hour = PRESET_HOURS[preset]
	if lighting:
		lighting.apply(true)


func _process(delta: float) -> void:
	if not driving:
		return
	if _held:
		var diff := wrapf(_hold_target - hour, -12.0, 12.0)
		var step := _hold_rate * delta
		hour = _hold_target if absf(diff) <= step else wrapf(hour + signf(diff) * step, 0.0, 24.0)
	elif running:
		hour = wrapf(hour + delta * 24.0 / (day_minutes * 60.0), 0.0, 24.0)
	var p := period_at(hour)
	if p != _period:
		_period = p
		period_changed.emit(p)
	hour_changed.emit(hour)


## Starts or stops driving the light (autotest suites).
func drive(on: bool) -> void:
	driving = on
	if on:
		lighting.apply(true)
	else:
		lighting.restore()


## Jumps to `h` (keeps running if the clock runs).
func set_hour(h: float) -> void:
	hour = wrapf(h, 0.0, 24.0)
	if _held:
		_hold_target = hour
	lighting.apply(true)


## Multiplayer (Net): the host's clock was `h` `late` seconds ago, running
## (or stopped) at `day` minutes a day. Far off it jumps; near, it closes half
## the gap (each update, every few seconds), so the sky never hops.
func net_follow(h: float, day: float, run: bool, late := 0.0) -> void:
	net_following = true
	day_minutes = clampf(day, 1.0, 1000.0)
	running = run
	var target := wrapf(h + (late * 24.0 / (day_minutes * 60.0) if run else 0.0), 0.0, 24.0)
	var diff := wrapf(target - hour, -12.0, 12.0)
	if absf(diff) > 0.25:
		hour = target
		if lighting:
			lighting.apply(true)
	else:
		hour = wrapf(hour + diff * 0.5, 0.0, 24.0)


## The session ended: back to this machine's own settings.
func net_follow_end() -> void:
	if net_following:
		net_following = false
		_apply_settings()


## Story: eases the clock to `h` over `blend` seconds (0 = at once) and holds it.
static func hold(h: float, blend := 6.0) -> void:
	if current == null:
		return
	current._held = true
	current._hold_target = wrapf(h, 0.0, 24.0)
	var span := absf(wrapf(current._hold_target - current.hour, -12.0, 12.0))
	current._hold_rate = span / blend if blend > 0.01 else 1000.0
	if blend <= 0.01:
		current.set_hour(h)


## Story: gives the clock back to the settings (cycle or fixed preset).
static func release() -> void:
	if current == null:
		return
	current._held = false
	current._apply_settings()


static func is_held() -> bool:
	return current != null and current._held


## The hour now (the authored afternoon if there is no clock).
static func now() -> float:
	return current.hour if current and current.driving else 15.5


## 0..1 daylight now (1 by day, 0 at night).
static func daylight_now() -> float:
	return daylight(now())


## 0..1 night now.
static func night_now() -> float:
	return night_amount(now())


# --- Sun and moon -------------------------------------------------------------------

## Direction toward the sun at `h` (Godot space: +X east, -Z north, +Y up).
static func sun_direction(h: float) -> Vector3:
	return _turned(_sky_direction(h, DECLINATION))


## Direction toward the (full) moon: opposite the sun in hour.
static func moon_direction(h: float) -> Vector3:
	return _turned(_sky_direction(h + 12.0, -DECLINATION))


## The north celestial pole (the stars turn about it).
static func pole_direction() -> Vector3:
	var phi := deg_to_rad(LATITUDE)
	return Basis(Vector3.UP, _turn_angle()) * Vector3(0.0, sin(phi), -cos(phi))


## 0..1: 1 with the sun well up, 0 once it is a few degrees under.
static func daylight(h: float) -> float:
	return smoothstep(-0.1, 0.16, sun_direction(h).y)


## 0..1: 1 from the end of nautical twilight.
static func night_amount(h: float) -> float:
	return smoothstep(-0.03, -0.2, sun_direction(h).y)


## 0..1 the glow of twilight: sun just around the horizon.
static func twilight_amount(h: float) -> float:
	var y := sun_direction(h).y
	return smoothstep(-0.24, -0.05, y) * (1.0 - smoothstep(0.02, 0.2, y))


static func period_at(h: float) -> int:
	var y := sun_direction(h).y
	if y > 0.14:
		return Period.DAY
	if y < -0.12:
		return Period.NIGHT
	return Period.DAWN if wrapf(h, 0.0, 24.0) < 12.0 else Period.DUSK


## Hour of sunset (sun's centre on the horizon), for tests and the ambience.
static func sunset_hour() -> float:
	var phi := deg_to_rad(LATITUDE)
	var delta := deg_to_rad(DECLINATION)
	return 12.0 + rad_to_deg(acos(-tan(phi) * tan(delta))) / 15.0


## The scene `node` lives in (the current scene, also while it is loading).
static func scene_root(node: Node) -> Node:
	var tree := node.get_tree()
	if tree.current_scene:
		return tree.current_scene
	var n := node
	while n.get_parent() and n.get_parent() != tree.root:
		n = n.get_parent()
	return n


static func _sky_direction(h: float, declination_deg: float) -> Vector3:
	var hour_angle := (h - 12.0) / 24.0 * TAU
	var phi := deg_to_rad(LATITUDE)
	var delta := deg_to_rad(declination_deg)
	var up := sin(phi) * sin(delta) + cos(phi) * cos(delta) * cos(hour_angle)
	var east := -cos(delta) * sin(hour_angle)
	var north := cos(phi) * sin(delta) - sin(phi) * cos(delta) * cos(hour_angle)
	return Vector3(east, up, -north).normalized()


static func _turned(v: Vector3) -> Vector3:
	return Basis(Vector3.UP, _turn_angle()) * v


## Turn about Y that puts the sunset in the pass.
static func _turn_angle() -> float:
	if is_nan(_turn):
		var dir := _sky_direction(sunset_hour(), DECLINATION)
		var want := Vector2(cos(PASS_ANGLE), sin(PASS_ANGLE))
		# Basis(UP, a) turns (x, z) by -a in the atan2(z, x) sense.
		_turn = atan2(dir.z, dir.x) - atan2(want.y, want.x)
	return _turn
