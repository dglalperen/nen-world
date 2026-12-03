class_name WorldAudioBuses
## Effects on the audio buses for the world's sound, added once from code
## (Settings creates the buses themselves):
##   - DojoRoom: a short, dark room reverb (wet only) fed by the pavilion's
##     Area3D, sending into SFX;
##   - Ambience: a low-pass that closes when the game is paused (the world
##     goes muffled behind the menu);
##   - Music: a compressor keyed by the Nen bus, so the music steps back
##     under intense aura moments;
##   - Master: a gentle limiter, if nothing else has put one there.

const ROOM_BUS := &"DojoRoom"

static var ambience_filter: AudioEffectLowPassFilter
static var _done := false


static func ensure() -> void:
	if _done:
		return
	_done = true
	if AudioServer.get_bus_index(ROOM_BUS) < 0:
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, ROOM_BUS)
		AudioServer.set_bus_send(index, &"SFX")
		var reverb := AudioEffectReverb.new()
		reverb.predelay_msec = 14.0
		reverb.predelay_feedback = 0.3
		reverb.room_size = 0.32
		reverb.damping = 0.6
		reverb.spread = 0.7
		reverb.hipass = 0.12
		reverb.dry = 0.0
		reverb.wet = 0.55
		AudioServer.add_bus_effect(index, reverb)
	var ambience := AudioServer.get_bus_index(&"Ambience")
	if ambience >= 0:
		ambience_filter = AudioEffectLowPassFilter.new()
		ambience_filter.cutoff_hz = 20000.0
		ambience_filter.resonance = 0.5
		AudioServer.add_bus_effect(ambience, ambience_filter)
	var music := AudioServer.get_bus_index(&"Music")
	if music >= 0 and AudioServer.get_bus_index(&"Nen") >= 0:
		var duck := AudioEffectCompressor.new()
		duck.sidechain = &"Nen"
		duck.threshold = -30.0
		duck.ratio = 8.0
		duck.attack_us = 20000.0
		duck.release_ms = 900.0
		duck.gain = 0.0
		AudioServer.add_bus_effect(music, duck)
	for i in AudioServer.get_bus_effect_count(0):
		var effect := AudioServer.get_bus_effect(0, i)
		if effect is AudioEffectHardLimiter or effect is AudioEffectLimiter:
			return
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	limiter.pre_gain_db = 0.0
	AudioServer.add_bus_effect(0, limiter)
