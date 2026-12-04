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
## - Mixing for busy fights (three users, many layers): a gentle glue
##   compressor at the head of Nen and of SFX (before its limiter), a hard
##   limiter on Master if nothing else put one there, and a duck on the
##   world's buses (Ambience, Music, Foley) that big moments push down
##   (HatsuSfx.duck -> HatsuLoopBank -> set_duck).
##
## Effects are found again by resource_name, so this survives other code
## reordering the bus layout.

const COMBAT_BUS := &"Combat"
const WORLD_BUSES: Array[StringName] = [&"Ambience", &"Music", &"Foley", &"Combat"]
const LIMITER := "nen_sfx_limiter"
const FX_LOWPASS := "nen_foresight_lowpass"
const FX_PITCH := "nen_foresight_pitch"
const FX_DIP := "nen_foresight_dip"
const NEN_GLUE := "nen_glue"
const SFX_GLUE := "sfx_glue"
const MASTER_LIMITER := "master_limiter"
const FX_DUCK := "hatsu_duck"
const DUCK_BUSES: Array[StringName] = [&"Ambience", &"Music", &"Foley"]
## At full Foresight: cutoff (Hz), pitch and level dip (dB) on the world buses.
const FORESIGHT_CUTOFF := 650.0
const FORESIGHT_PITCH := 0.74
const FORESIGHT_DIP_DB := -5.0

static var _depth := -1.0
static var _duck_db := 0.0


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
	_ensure_mix()
	_depth = -1.0
	set_foresight(0.0)


## Glue compressors, the Master limiter and the duck's amplifiers (once).
static func _ensure_mix() -> void:
	var nen := AudioServer.get_bus_index(&"Nen")
	if nen >= 0 and _find(nen, NEN_GLUE) < 0:
		var glue := AudioEffectCompressor.new()
		glue.resource_name = NEN_GLUE
		glue.threshold = -16.0
		glue.ratio = 2.5
		glue.attack_us = 3000.0
		glue.release_ms = 160.0
		glue.gain = 0.0
		AudioServer.add_bus_effect(nen, glue, 0)
	var sfx := AudioServer.get_bus_index(&"SFX")
	if sfx >= 0 and _find(sfx, SFX_GLUE) < 0:
		var glue := AudioEffectCompressor.new()
		glue.resource_name = SFX_GLUE
		glue.threshold = -12.0
		glue.ratio = 3.0
		glue.attack_us = 2000.0
		glue.release_ms = 200.0
		glue.gain = 0.0
		AudioServer.add_bus_effect(sfx, glue, 0)
	if not has_master_limiter():
		var limiter := AudioEffectHardLimiter.new()
		limiter.resource_name = MASTER_LIMITER
		limiter.ceiling_db = -0.3
		limiter.pre_gain_db = 0.0
		limiter.release = 0.1
		AudioServer.add_bus_effect(0, limiter)
	for bus in DUCK_BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index >= 0 and _find(index, FX_DUCK) < 0:
			var amp := AudioEffectAmplify.new()
			amp.resource_name = FX_DUCK
			AudioServer.add_bus_effect(index, amp)
			AudioServer.set_bus_effect_enabled(index, AudioServer.get_bus_effect_count(index) - 1, false)


## The world's buses `db` down (<= 0) for a big moment; 0 lets them back.
static func set_duck(db: float) -> void:
	db = minf(db, 0.0)
	if is_equal_approx(db, _duck_db):
		return
	_duck_db = db
	for bus in DUCK_BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			continue
		var at := _find(index, FX_DUCK)
		if at < 0:
			_ensure_mix()
			at = _find(index, FX_DUCK)
			if at < 0:
				continue
		(AudioServer.get_bus_effect(index, at) as AudioEffectAmplify).volume_db = db
		AudioServer.set_bus_effect_enabled(index, at, db < -0.05)


static func duck_db() -> float:
	return _duck_db


static func has_master_limiter() -> bool:
	for i in AudioServer.get_bus_effect_count(0):
		var effect := AudioServer.get_bus_effect(0, i)
		if effect is AudioEffectHardLimiter or effect is AudioEffectLimiter:
			return true
	return false


## 0 = normal time, 1 = deep in Foresight.
static func set_foresight(depth: float) -> void:
	depth = clampf(depth, 0.0, 1.0)
	# Below the point where the effects switch off it is off, exactly: the
	# ease-out's last steps are tiny, and is_equal_approx (a 1e-5 floor)
	# would otherwise keep a last 3e-6 forever and the buses never read as
	# released.
	if depth <= 0.002:
		depth = 0.0
	if depth == _depth or (depth > 0.0 and is_equal_approx(depth, _depth)):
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
