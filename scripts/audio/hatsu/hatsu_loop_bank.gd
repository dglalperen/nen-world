class_name HatsuLoopBank
extends Node
## Positional loops of composed Hatsu (and of any body's lasting effects),
## kept apart from the nodes that drive them so they can fade out properly
## when those go away. Lives under the Sfx autoload ("HatsuLoops").
##
## A loop is keyed by (owner, key): the owner (a carrier, an effect's visual,
## a technique) drives it every frame through HatsuSfx.loop(); once nobody
## has driven it for UNDRIVEN seconds it glides to silence, and some time
## after that it is freed. It follows its anchor (a Node3D) and stays where
## it last was if the anchor is freed. Smoothing runs in real time (AuraLoop),
## so hit-stop and Foresight never freeze a fade.
##
## Also owns the duck: big moments push the world's buses (Ambience, Music,
## Foley) down for a beat through NenBuses.set_duck().

## Seconds without a drive before a loop starts fading.
const UNDRIVEN := 0.12
## Seconds a silent, undriven loop is kept before it is freed.
const LINGER := 1.2
## Most loops alive at once (oldest-quietest give way first).
const MAX_LOOPS := 28
## Duck: dB at full depth, attack and release rates (1/s, real time).
const DUCK_DB := -7.0
const DUCK_ATTACK := 30.0
const DUCK_RELEASE := 2.2

## key String -> {loop: AuraLoop, owner: WeakRef, id, driven (usec), peak, logged}
var _loops := {}
var _duck := 0.0
var _duck_target := 0.0
var _duck_hold := 0.0
var _last_usec := 0
## Most loops alive at once so far (tests).
var max_live := 0


## The bank under the Sfx autoload (made on first use; null without Sfx).
static func get_bank() -> HatsuLoopBank:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var sfx := tree.root.get_node_or_null(^"Sfx")
	if sfx == null:
		return null
	var bank := sfx.get_node_or_null(^"HatsuLoops") as HatsuLoopBank
	if bank == null:
		bank = HatsuLoopBank.new()
		bank.name = "HatsuLoops"
		sfx.add_child(bank)
	return bank


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_usec = Time.get_ticks_usec()


func drive(owner: Object, key: StringName, loop_id: StringName, anchor: Variant, gain: float, pitch: float) -> void:
	var k := "%d:%s" % [owner.get_instance_id(), key]
	var entry: Dictionary = _loops.get(k, {})
	if entry.is_empty() or not is_instance_valid(entry.loop) or entry.id != loop_id:
		if gain <= 0.002:
			return
		if not entry.is_empty() and is_instance_valid(entry.loop):
			entry.loop.queue_free()
		if _loops.size() >= MAX_LOOPS and not _make_room():
			return
		var row: Array = HatsuSfx.LOOPS[loop_id]
		var loop := AuraLoop.create(self, row[0], row[1], row[2], true, row[3], row[4])
		loop.rise = row[5]
		loop.fall = row[6]
		entry = {"loop": loop, "owner": weakref(owner), "id": loop_id, "driven": 0, "peak": 0.0, "logged": false,
			"pitch": pitch}
		_loops[k] = entry
		max_live = maxi(max_live, _loops.size())
	var l: AuraLoop = entry.loop
	if anchor is Node3D and is_instance_valid(anchor):
		l.anchor = anchor
	elif anchor is Vector3:
		l.anchor = null
		l.place(anchor)
	l.drive(gain, pitch)
	entry.driven = Time.get_ticks_usec()
	entry.pitch = pitch


## Loops of `owner` right now: {key: gain} (tests and debugging).
func levels_of(owner: Object) -> Dictionary:
	var out := {}
	var prefix := "%d:" % owner.get_instance_id()
	for k: String in _loops:
		if k.begins_with(prefix) and is_instance_valid(_loops[k].loop):
			out[k.substr(prefix.length())] = (_loops[k].loop as AuraLoop).gain
	return out


## Every live loop: {"<loop id>": gain, ...} summed by id (tests).
func levels() -> Dictionary:
	var out := {}
	for k: String in _loops:
		var e: Dictionary = _loops[k]
		if is_instance_valid(e.loop):
			out[e.id] = float(out.get(e.id, 0.0)) + (e.loop as AuraLoop).gain
	return out


func live_count() -> int:
	return _loops.size()


func duck(depth: float, hold: float) -> void:
	_duck_target = maxf(_duck_target, clampf(depth, 0.0, 1.0))
	_duck_hold = maxf(_duck_hold, hold)


func duck_level() -> float:
	return _duck


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var real := clampf((now - _last_usec) / 1000000.0, 0.0, 0.1)
	_last_usec = now
	for k: String in _loops.keys():
		var e: Dictionary = _loops[k]
		var l: AuraLoop = e.loop
		if not is_instance_valid(l):
			_loops.erase(k)
			continue
		var idle := (now - int(e.driven)) / 1000000.0
		if idle > UNDRIVEN or e.owner.get_ref() == null:
			l.drive(0.0, float(e.pitch))
		e.peak = maxf(float(e.peak), l.gain)
		if not e.logged and l.gain > 0.05:
			e.logged = true
			_log(e, "on", l)
		if idle > UNDRIVEN and l.gain < 0.003 and idle > LINGER:
			if e.logged:
				_log(e, "off", l)
			l.queue_free()
			_loops.erase(k)
	# The duck: fast down, held, then a slow return.
	if _duck_hold > 0.0:
		_duck_hold -= real
	else:
		_duck_target = 0.0
	var rate := DUCK_ATTACK if _duck_target > _duck else DUCK_RELEASE
	var was := _duck
	_duck = lerpf(_duck, _duck_target, 1.0 - exp(-rate * real))
	if _duck < 0.001 and _duck_target <= 0.0:
		_duck = 0.0
	if not is_equal_approx(was, _duck):
		NenBuses.set_duck(DUCK_DB * _duck)


## Frees the quietest undriven loop to make room (false if none can go).
func _make_room() -> bool:
	var best := ""
	var best_gain := INF
	var now := Time.get_ticks_usec()
	for k: String in _loops:
		var e: Dictionary = _loops[k]
		var g: float = (e.loop as AuraLoop).gain if is_instance_valid(e.loop) else 0.0
		if (now - int(e.driven)) / 1000000.0 > UNDRIVEN and g < best_gain:
			best = k
			best_gain = g
	if best == "":
		return false
	if is_instance_valid(_loops[best].loop):
		_loops[best].loop.queue_free()
	_loops.erase(best)
	return true


func _log(e: Dictionary, what: String, l: AuraLoop) -> void:
	var g := float(e.peak) if what == "off" else l.gain
	var row: Array = HatsuSfx.LOOPS[e.id]
	var at: Variant = l.anchor.global_position if l.anchor and is_instance_valid(l.anchor) else null
	NenSfx._record(StringName("loop/%s/%s" % [e.id, what]), at, float(row[2]) + linear_to_db(maxf(g, 0.00001)),
		float(e.pitch), true)


func _exit_tree() -> void:
	# The bank lives under the Sfx autoload, so this is the game quitting:
	# leave the buses alone (nothing to restore, and the AudioServer is
	# about to go).
	_loops.clear()
