class_name NenBuses
extends RefCounted
## Bus setup for Nen and combat audio, done from code at startup (Settings
## creates the base buses; this only adds to them):
## - "Combat" (into SFX): impacts and things in the world that strikes touch.
## - A limiter at the end of SFX, so stacked impacts and a Ren burst can't clip.
## - Foresight: a low-pass, a pitch drop and a small dip on the world's buses
##   (Ambience, Music, Foley, Combat), driven by `set_foresight(depth)`. The
##   Nen bus (the user's own aura and body) is left alone, so it stays clear
##   while everything else slows and muffles. Effects are bypassed at depth 0.
##
## Effects are found again by resource_name, so this survives other code
## reordering the bus layout.

const COMBAT_BUS := &"Combat"
const WORLD_BUSES: Array[StringName] = [&"Ambience", &"Music", &"Foley", &"Combat"]
const LIMITER := "nen_sfx_limiter"
const FX_LOWPASS := "nen_foresight_lowpass"
const FX_PITCH := "nen_foresight_pitch"
const FX_DIP := "nen_foresight_dip"
## At full Foresight: cutoff (Hz), pitch and level dip (dB) on the world buses.
const FORESIGHT_CUTOFF := 650.0
const FORESIGHT_PITCH := 0.74
const FORESIGHT_DIP_DB := -5.0

static var _depth := -1.0


static func setup() -> void:
	_ensure_bus(COMBAT_BUS, &"SFX")
	var sfx := AudioServer.get_bus_index(&"SFX")
	if sfx >= 0 and _find(sfx, LIMITER) < 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.resource_name = LIMITER
		limiter.ceiling_db = -0.5
		limiter.pre_gain_db = 0.0
		limiter.release = 0.12
		AudioServer.add_bus_effect(sfx, limiter)
	for bus in WORLD_BUSES:
		_ensure_foresight_fx(bus)
	_depth = -1.0
	set_foresight(0.0)


## 0 = normal time, 1 = deep in Foresight.
static func set_foresight(depth: float) -> void:
	depth = clampf(depth, 0.0, 1.0)
	if is_equal_approx(depth, _depth):
		return
	_depth = depth
	var on := depth > 0.002
	for bus in WORLD_BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			continue
		if on:
			_ensure_foresight_fx(bus)
		var lp := _find(index, FX_LOWPASS)
		var ps := _find(index, FX_PITCH)
		var dip := _find(index, FX_DIP)
		if lp >= 0:
			var e := AudioServer.get_bus_effect(index, lp) as AudioEffectLowPassFilter
			# Exponential sweep: the muffling is heard from the first moment.
			e.cutoff_hz = 20000.0 * pow(FORESIGHT_CUTOFF / 20000.0, depth)
			AudioServer.set_bus_effect_enabled(index, lp, on)
		if ps >= 0:
			var e := AudioServer.get_bus_effect(index, ps) as AudioEffectPitchShift
			e.pitch_scale = lerpf(1.0, FORESIGHT_PITCH, depth)
			AudioServer.set_bus_effect_enabled(index, ps, on and depth > 0.02)
		if dip >= 0:
			var e := AudioServer.get_bus_effect(index, dip) as AudioEffectAmplify
			e.volume_db = FORESIGHT_DIP_DB * depth
			AudioServer.set_bus_effect_enabled(index, dip, on)


static func foresight_depth() -> float:
	return maxf(_depth, 0.0)


## Current Foresight state of `bus`: {cutoff, pitch, enabled}; {} if absent.
static func foresight_state(bus: StringName) -> Dictionary:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return {}
	var lp := _find(index, FX_LOWPASS)
	var ps := _find(index, FX_PITCH)
	if lp < 0 or ps < 0:
		return {}
	return {
		"cutoff": (AudioServer.get_bus_effect(index, lp) as AudioEffectLowPassFilter).cutoff_hz,
		"pitch": (AudioServer.get_bus_effect(index, ps) as AudioEffectPitchShift).pitch_scale,
		"enabled": AudioServer.is_bus_effect_enabled(index, lp),
	}


static func has_limiter() -> bool:
	var sfx := AudioServer.get_bus_index(&"SFX")
	return sfx >= 0 and _find(sfx, LIMITER) >= 0


static func _ensure_bus(bus: StringName, send: StringName) -> void:
	if AudioServer.get_bus_index(bus) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus)
	AudioServer.set_bus_send(index, send)


static func _ensure_foresight_fx(bus: StringName) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	if _find(index, FX_LOWPASS) < 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.resource_name = FX_LOWPASS
		lp.cutoff_hz = 20000.0
		lp.resonance = 0.6
		AudioServer.add_bus_effect(index, lp)
		AudioServer.set_bus_effect_enabled(index, AudioServer.get_bus_effect_count(index) - 1, false)
	if _find(index, FX_PITCH) < 0:
		var ps := AudioEffectPitchShift.new()
		ps.resource_name = FX_PITCH
		ps.fft_size = AudioEffectPitchShift.FFT_SIZE_2048
		ps.oversampling = 4
		AudioServer.add_bus_effect(index, ps)
		AudioServer.set_bus_effect_enabled(index, AudioServer.get_bus_effect_count(index) - 1, false)
	if _find(index, FX_DIP) < 0:
		var dip := AudioEffectAmplify.new()
		dip.resource_name = FX_DIP
		AudioServer.add_bus_effect(index, dip)
		AudioServer.set_bus_effect_enabled(index, AudioServer.get_bus_effect_count(index) - 1, false)


static func _find(bus_index: int, effect_name: String) -> int:
	for i in AudioServer.get_bus_effect_count(bus_index):
		var effect := AudioServer.get_bus_effect(bus_index, i)
		if effect and effect.resource_name == effect_name:
			return i
	return -1
