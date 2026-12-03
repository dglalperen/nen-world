class_name StorySounds
extends RefCounted
## The onboarding's own few sounds, synthesised once on first use (no files):
## typewriter ticks, the advance tok, a choice chime, a temple bell for a
## technique learned, the low boom and rumble of a master's Ren, a heartbeat
## for the forced awakening, breathing swells, wing flutters, a whoosh.
## Played through the Sfx autoload.

const RATE := 22050

static var _cache := {}


## Plays `name` non-positionally. Dialogue sounds go to the UI bus.
static func play(name: StringName, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := get_stream(name)
	if stream == null:
		return
	var bus := &"UI" if name in [&"type", &"advance", &"choose"] else &"SFX"
	Sfx.play_2d(stream, bus, volume_db, pitch, 0.04)


## Plays `name` at a world position.
static func play_at(name: StringName, position: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := get_stream(name)
	if stream:
		Sfx.play_at(stream, position, &"SFX", volume_db, pitch, 0.05, 4.0, 60.0)


static func get_stream(name: StringName) -> AudioStreamWAV:
	if _cache.has(name):
		return _cache[name]
	var samples := PackedFloat32Array()
	match name:
		&"type": samples = _tick()
		&"advance": samples = _tok(520.0, 0.09)
		&"choose": samples = _chime()
		&"bell": samples = _bell(392.0, 4.0)
		&"bell_small": samples = _bell(784.0, 1.8)
		&"boom": samples = _boom(1.6)
		&"rumble": samples = _rumble(3.0)
		&"heartbeat": samples = _heartbeat()
		&"breath_in": samples = _breath(2.2, true)
		&"breath_out": samples = _breath(2.6, false)
		&"flutter": samples = _flutter(0.9)
		&"whoosh": samples = _whoosh(0.8)
		&"chirp": samples = _chirp()
		_: return null
	var stream := _to_wav(samples)
	_cache[name] = stream
	return stream


# --- Synthesis --------------------------------------------------------------------

static func _buffer(seconds: float) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	buffer.resize(int(seconds * RATE))
	return buffer


static func _tick() -> PackedFloat32Array:
	var out := _buffer(0.03)
	var lp := 0.0
	for i in out.size():
		var t := float(i) / RATE
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.35)
		out[i] = (lp * 0.5 + sin(TAU * 2100.0 * t) * 0.25) * exp(-t * 180.0)
	return out


static func _tok(freq: float, seconds: float) -> PackedFloat32Array:
	var out := _buffer(seconds)
	for i in out.size():
		var t := float(i) / RATE
		out[i] = (sin(TAU * freq * t) + 0.3 * sin(TAU * freq * 2.7 * t)) * exp(-t * 45.0) * 0.6
	return out


static func _chime() -> PackedFloat32Array:
	var out := _buffer(0.7)
	for i in out.size():
		var t := float(i) / RATE
		var a := sin(TAU * 880.0 * t) * exp(-t * 7.0)
		var b := sin(TAU * 1318.5 * maxf(t - 0.07, 0.0)) * exp(-maxf(t - 0.07, 0.0) * 6.0) * (1.0 if t > 0.07 else 0.0)
		out[i] = (a + b) * 0.28
	return out


## A small temple bowl: inharmonic partials with a slow beat.
static func _bell(freq: float, seconds: float) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var partials := [[1.0, 1.0, 0.9], [2.76, 0.55, 1.6], [5.4, 0.3, 2.8], [8.93, 0.14, 4.5], [1.003, 0.6, 1.0]]
	for i in out.size():
		var t := float(i) / RATE
		var v := 0.0
		for p: Array in partials:
			v += sin(TAU * freq * p[0] * t) * p[1] * exp(-t * p[2])
		var strike := minf(t * 400.0, 1.0)
		out[i] = v * 0.3 * strike
	return out


## The pressure of a master's Ren arriving: a sub drop and a gust.
static func _boom(seconds: float) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var phase := 0.0
	var lp := 0.0
	var lp2 := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var freq := 38.0 + 60.0 * exp(-t * 6.0)
		phase += TAU * freq / RATE
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.08)
		lp2 = lerpf(lp2, lp, 0.1)
		var body := sin(phase) * exp(-t * 2.2)
		var gust := lp2 * 4.0 * exp(-t * 1.6) * minf(t * 30.0, 1.0)
		out[i] = clampf(body * 0.9 + gust * 0.6, -1.0, 1.0)
	return out


static func _rumble(seconds: float) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var lp := 0.0
	var lp2 := 0.0
	for i in out.size():
		var t := float(i) / RATE
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.03)
		lp2 = lerpf(lp2, lp, 0.05)
		var env := minf(t / 0.4, 1.0) * minf((seconds - t) / 0.8, 1.0)
		out[i] = (lp2 * 9.0 + sin(TAU * 41.0 * t) * 0.25) * env * 0.6
	return out


static func _heartbeat() -> PackedFloat32Array:
	var out := _buffer(0.8)
	for i in out.size():
		var t := float(i) / RATE
		var v := 0.0
		for beat: Array in [[0.0, 1.0], [0.22, 0.7]]:
			var u: float = t - beat[0]
			if u > 0.0:
				v += sin(TAU * (48.0 + 30.0 * exp(-u * 30.0)) * u) * exp(-u * 18.0) * beat[1]
		out[i] = v * 0.9
	return out


static func _breath(seconds: float, inhale: bool) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var lp := 0.0
	var hp := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var k := t / seconds
		var env := sin(PI * pow(k, 0.7 if inhale else 1.3))
		var n := randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.25 if inhale else 0.15)
		hp = lp - lerpf(hp, lp, 0.02)
		out[i] = hp * env * env * 0.35
	return out


static func _flutter(seconds: float) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var lp := 0.0
	for i in out.size():
		var t := float(i) / RATE
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.4)
		var flap := pow(0.5 + 0.5 * sin(TAU * 17.0 * t), 3.0)
		out[i] = lp * flap * exp(-t * 2.5) * 0.7
	return out


static func _whoosh(seconds: float) -> PackedFloat32Array:
	var out := _buffer(seconds)
	var lp := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var k := t / seconds
		lp = lerpf(lp, randf_range(-1.0, 1.0), lerpf(0.05, 0.4, sin(PI * k)))
		out[i] = lp * sin(PI * k) * 0.8
	return out


static func _chirp() -> PackedFloat32Array:
	var out := _buffer(0.25)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / RATE
		var freq := 3800.0 + 1400.0 * sin(TAU * 18.0 * t) - 2500.0 * t
		phase += TAU * freq / RATE
		var env := sin(PI * clampf(t / 0.09, 0.0, 1.0)) + 0.7 * sin(PI * clampf((t - 0.12) / 0.08, 0.0, 1.0))
		out[i] = sin(phase) * env * 0.18
	return out


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	return stream
