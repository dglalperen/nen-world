class_name IslandLights
extends Node3D
## The island's lanterns come alight at dusk (as the valley's NightLights
## do): every "island_lantern" point the builders left (stone lanterns, the
## inn's red lanterns, the ferry's stern lantern, the shrine's) gets a small
## warm light, lit one after another as the light fails and put out in the
## morning, with a gentle flicker; the shared paper-glow material brightens
## with them. Low effects pull the lights' fade distance in.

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
	_collect.call_deferred()


func _collect() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2718
	var fade := 40.0 if GraphicsQuality.level(&"effects") == GraphicsQuality.LOW else 75.0
	for node in get_tree().get_nodes_in_group(&"island_lantern"):
		var marker := node as Node3D
		var light := OmniLight3D.new()
		light.light_color = marker.get_meta("color", Color(1.0, 0.68, 0.36))
		light.light_energy = 0.0
		light.omni_range = float(marker.get_meta("reach", 7.0))
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		light.light_specular = 0.4
		light.visible = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = fade
		light.distance_fade_length = 20.0
		add_child(light)
		light.global_position = marker.global_position
		lights.append(light)
		_base.append(float(marker.get_meta("energy", 1.0)))
		_thresholds.append(rng.randf_range(0.12, 0.5))
		_phase.append(rng.randf() * 100.0)
	_paper = ArchMaterials.get_material("paper_glow") as StandardMaterial3D


func lit_amount() -> float:
	return _lit


func _process(delta: float) -> void:
	_time += delta
	var time := WorldTime.current
	var dark := 0.0
	if time and time.driving:
		dark = 1.0 - WorldTime.daylight(time.hour)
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
			light.light_energy = _base[i] * on * (0.92 + 0.05 * sin(t) + 0.03 * sin(t * 2.7 + 1.3))
	if _paper:
		_paper.emission_energy_multiplier = lerpf(PAPER_DAY, PAPER_NIGHT, paper / maxf(lights.size(), 1))
