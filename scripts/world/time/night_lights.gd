class_name NightLights
extends Node3D
## The compound's lanterns come alight at dusk: the stone lanterns
## (CompoundDressing.LANTERNS) and the lantern chambers of the twelve landmark
## towers. Their paper glows brighter (the shared "paper_glow" material) and
## each gets a small warm light, lit one after another as the light fails and
## put out again in the morning. A gentle flicker, as of a flame behind paper.

const LANTERN_HEIGHT := 1.25
const TOWER_HEIGHT := 6.82
const WARM := Color(1.0, 0.68, 0.36)
## Paper glow (emission energy) by day and fully lit.
const PAPER_DAY := 0.9
const PAPER_NIGHT := 5.5

var lights: Array[OmniLight3D] = []
var _base: Array[float] = []
var _thresholds: Array[float] = []
var _phase: Array[float] = []
var _lit := 0.0
var _time := 0.0
var _paper: StandardMaterial3D


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 818
	for l: Vector3 in CompoundDressing.LANTERNS:
		_add(Vector3(l.x, LANTERN_HEIGHT, l.y), 1.1, 7.5, rng)
	for i in 12:
		var angle := TAU * i / 12.0
		var at := Vector3(cos(angle), 0, sin(angle)) * WorldLayout.LANDMARK_RING
		_add(at + Vector3.UP * TOWER_HEIGHT, 1.6, 9.0, rng)
	# The stone lantern by the meditation stone.
	var m := MeditationStone.lantern_position()
	_add(Vector3(m.x, maxf(WorldLayout.height_at(m.x, m.z), 0.0) + LANTERN_HEIGHT, m.z), 0.9, 6.5, rng)
	_paper = ArchMaterials.get_material("paper_glow") as StandardMaterial3D


func _add(at: Vector3, energy: float, reach: float, rng: RandomNumberGenerator) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = WARM
	light.light_energy = 0.0
	light.omni_range = reach
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.light_specular = 0.4
	light.visible = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 70.0
	light.distance_fade_length = 20.0
	add_child(light)
	lights.append(light)
	_base.append(energy)
	_thresholds.append(rng.randf_range(0.12, 0.5))
	_phase.append(rng.randf() * 100.0)


## 0..1 how lit the lanterns are (for suites).
func lit_amount() -> float:
	return _lit


func _process(delta: float) -> void:
	_time += delta
	var time := WorldTime.current
	var dark := 0.0
	if time and time.driving:
		dark = 1.0 - WorldTime.daylight(time.hour)
		# A dark, rainy day lights them a little earlier.
		dark = clampf(dark + 0.25 * WorldWeather.sky_state().x * (1.0 - dark), 0.0, 1.0)
	_lit = lerpf(_lit, dark, 1.0 - exp(-1.5 * delta))
	var paper := 0.0
	for i in lights.size():
		var on := smoothstep(_thresholds[i], _thresholds[i] + 0.15, _lit)
		paper += on
		var light := lights[i]
		light.visible = on > 0.01
		if light.visible:
			var t := _time * 7.0 + _phase[i]
			var flicker := 0.92 + 0.05 * sin(t) + 0.03 * sin(t * 2.7 + 1.3)
			light.light_energy = _base[i] * on * flicker
	if _paper:
		_paper.emission_energy_multiplier = lerpf(PAPER_DAY, PAPER_NIGHT, paper / maxf(lights.size(), 1))
