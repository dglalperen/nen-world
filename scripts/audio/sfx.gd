extends Node
## Autoload "Sfx": one place to fire one-shot sounds.
##
## A `sound` argument may be:
##   - an AudioStream,
##   - an Array of AudioStreams (variants: one is picked at random, never the
##     same one twice in a row),
##   - a String path to a file, or to a folder (every .wav/.ogg/.mp3 in it
##     becomes the variants). Loads are cached.
## Every play gets a little pitch and volume jitter so repeats don't sound
## mechanical. Looping sounds (a held aura hum, wind) are not for this: the
## system that owns them keeps its own AudioStreamPlayer(3D) and fades it.
##
## Buses (created by Settings): Master > Music, SFX > (Nen, Foley), Ambience, UI.

## Three Nen users fighting with composed Hatsu (a carrier's sound, its
## property layer, effect onsets, impacts) need more than one user's worth.
const POOL_3D := 56
const POOL_2D := 10
## Same sound at (almost) the same moment is played once (seconds).
const REPEAT_GUARD := 0.03
## How long the exit path waits for the mixer to retire stopped playbacks
## (ms): a few mixer periods (~12 ms each at 512 frames, 44.1 kHz).
const HUSH_WAIT_MSEC := 80

var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_2d: Array[AudioStreamPlayer] = []
var _next_3d := 0
var _next_2d := 0
var _cache := {}
var _last_pick := {}
var _last_time := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_3D:
		var player := AudioStreamPlayer3D.new()
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(player)
		_pool_3d.append(player)
	for i in POOL_2D:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_pool_2d.append(player)
	# First-use loads (sounds, carrier scripts, burst shaders) in the
	# background while the world builds (res://scripts/core/warmup.gd).
	load("res://scripts/core/warmup.gd").call(&"start", get_tree())


## A positional one-shot at `position`. Returns the player (null if skipped).
## `unit_size` is the distance (m) at which it sounds at full volume.
func play_at(sound: Variant, position: Vector3, bus := &"SFX", volume_db := 0.0, pitch := 1.0,
		jitter := 0.06, unit_size := 3.0, max_distance := 60.0) -> AudioStreamPlayer3D:
	var stream := pick(sound)
	if stream == null or _repeated(stream):
		return null
	var player := _free_3d()
	player.stop()
	if player.get_parent() != self:
		player.reparent(self)
	player.stream = stream
	player.bus = bus
	player.global_position = position
	player.unit_size = unit_size
	player.max_distance = max_distance
	player.volume_db = volume_db + randf_range(-1.5, 1.5) * jitter * 10.0
	player.pitch_scale = maxf(0.05, pitch * (1.0 + randf_range(-jitter, jitter)))
	player.play()
	return player


## A positional one-shot that follows `node` while it plays.
func play_on(sound: Variant, node: Node3D, bus := &"SFX", volume_db := 0.0, pitch := 1.0,
		jitter := 0.06, unit_size := 3.0, max_distance := 60.0) -> AudioStreamPlayer3D:
	var player := play_at(sound, node.global_position, bus, volume_db, pitch, jitter, unit_size, max_distance)
	if player:
		player.reparent(node, false)
		player.position = Vector3.ZERO
		if not player.finished.is_connected(_return_home.bind(player)):
			player.finished.connect(_return_home.bind(player), CONNECT_ONE_SHOT)
	return player


## A non-positional one-shot (UI, the player's own body, stingers).
func play_2d(sound: Variant, bus := &"UI", volume_db := 0.0, pitch := 1.0, jitter := 0.0) -> AudioStreamPlayer:
	var stream := pick(sound)
	if stream == null or _repeated(stream):
		return null
	var player := _pool_2d[_next_2d]
	_next_2d = (_next_2d + 1) % _pool_2d.size()
	player.stop()
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db
	player.pitch_scale = maxf(0.05, pitch * (1.0 + randf_range(-jitter, jitter)))
	player.play()
	return player


## Pooled 3D players playing right now (HatsuSfx drops its layers when busy).
func busy_3d() -> int:
	var n := 0
	for player in _pool_3d:
		if is_instance_valid(player) and player.playing:
			n += 1
	return n


## The stream `sound` resolves to this time (a random variant for sets).
func pick(sound: Variant) -> AudioStream:
	if sound is AudioStream:
		return sound
	var variants: Array = []
	var key: Variant = sound
	if sound is String or sound is StringName:
		variants = load_variants(str(sound))
	elif sound is Array:
		variants = sound
		key = sound.hash()
	if variants.is_empty():
		return null
	if variants.size() == 1:
		return variants[0]
	var last: int = _last_pick.get(key, -1)
	var index := randi() % variants.size()
	if index == last:
		index = (index + 1) % variants.size()
	_last_pick[key] = index
	return variants[index]


## The streams behind a path: one file, or every audio file in a folder (sorted).
func load_variants(path: String) -> Array:
	if _cache.has(path):
		return _cache[path]
	var result: Array = []
	if ResourceLoader.exists(path):
		result.append(load(path))
	elif DirAccess.dir_exists_absolute(path):
		var files := ResourceLoader.list_directory(path)
		files.sort()
		for file in files:
			var ext := file.get_extension().to_lower()
			if ext in ["wav", "ogg", "mp3"]:
				result.append(load(path.path_join(file)))
	if result.is_empty():
		push_warning("Sfx: no audio at %s" % path)
	_cache[path] = result
	return result


func _repeated(stream: AudioStream) -> bool:
	var now := Time.get_ticks_msec() * 0.001
	var id := stream.get_instance_id()
	if now - float(_last_time.get(id, -1.0)) < REPEAT_GUARD:
		return true
	_last_time[id] = now
	return false


## The next pool player that isn't busy, else the one that started longest ago.
func _free_3d() -> AudioStreamPlayer3D:
	# A player lent to a node that was freed went with it: replace it.
	for i in _pool_3d.size():
		if not is_instance_valid(_pool_3d[i]):
			var fresh := AudioStreamPlayer3D.new()
			fresh.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			add_child(fresh)
			_pool_3d[i] = fresh
	for i in _pool_3d.size():
		var index := (_next_3d + i) % _pool_3d.size()
		var player := _pool_3d[index]
		if not player.playing and player.get_parent() == self:
			_next_3d = (index + 1) % _pool_3d.size()
			return player
	var player := _pool_3d[_next_3d]
	_next_3d = (_next_3d + 1) % _pool_3d.size()
	if player.get_parent() != self:
		player.reparent(self)
	return player


## Let go of every stream at exit, so none is still referenced when the
## engine checks for leaks (players lent to nodes may outlive the pool).
## Sfx is the last autoload with sound to leave the tree at exit (children
## of the root exit in reverse order: the scene, Net and Progress before it),
## so it also hushes every other player still attached, the world's loops
## included (hush_all), then gives the mixer time to retire them.
func _exit_tree() -> void:
	for player in _pool_3d:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	for player in _pool_2d:
		player.stop()
		player.stream = null
	if is_inside_tree():
		hush_all()
	# Always wait: players freed while sounding a frame or two before quit
	# (a test tearing down its world, a scene change) are no longer in the
	# tree to hush, but their playbacks still wait on the mixer.
	OS.delay_msec(HUSH_WAIT_MSEC)
	_cache.clear()
	_last_pick.clear()


## Stops every audio player under the root and lets go of its stream, so no
## playback is left with the audio server at exit. Returns how many were
## sounding. Why it matters: a player freed while playing only asks the
## mixer to drop its playback; the mixer (its own thread) retires it on its
## next steps, and the engine quits without waiting. If quit wins the race
## (about one run in three under `--quit-after`), each looping stream (the
## Ten hum, the ambience beds) is reported as ~68 leaked instances and ~27
## resources still in use. `wait_for_mixer` blocks the main thread a few
## mixer periods so the drops are retired before the tree is freed (the exit
## path has no frames left; a scripted quit can instead await a short
## timer). Players are matched by exact class: find_children's type filter
## takes no wildcards.
func hush_all(wait_for_mixer := false) -> int:
	var tree := get_tree()
	if tree == null:
		return 0
	var sounding := 0
	for type: String in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for node: Node in tree.root.find_children("*", type, true, false):
			if node.call(&"has_stream_playback"):
				sounding += 1
			node.call(&"stop")
			node.set(&"stream", null)
	if wait_for_mixer and sounding > 0:
		OS.delay_msec(HUSH_WAIT_MSEC)
	return sounding


func _return_home(player: AudioStreamPlayer3D) -> void:
	if is_instance_valid(player) and player.get_parent() != self:
		player.reparent(self)
