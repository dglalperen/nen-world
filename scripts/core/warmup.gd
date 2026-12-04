class_name Warmup
extends Node
## Takes first-use costs off the first fight, a little each frame while the
## title shows (Sfx starts it; one per run, at /root/Warmup):
## - audio: every one-shot under the Nen / Hatsu / combat / foley / UI folders
##   loads, a few milliseconds a frame, and is kept, so a first play
##   (Sfx.load_variants) hits the resource cache instead of the disk mid-fight;
## - scripts: each carrier and effect-visual script, one per frame on the main
##   thread once the scene has settled (they are otherwise compiled on the
##   first apply or the first effect);
## - effects: one of each Hatsu burst and shot burst is spawned for a few
##   frames out of sight (in front of the camera, under the valley floor), so
##   their particle and spatial shaders are built and drawn once; the
##   particle process materials are kept, so those shaders are never freed and
##   rebuilt between one burst and the next.
## Nothing here changes how anything plays. `--no-warmup` skips it (to measure).

const AUDIO_DIRS := ["res://assets/audio/hatsu", "res://assets/audio/nen", "res://assets/audio/combat",
	"res://assets/audio/foley", "res://assets/audio/ui"]
const AUDIO_EXTS := ["wav", "ogg", "mp3"]
## Main-thread time spent loading sounds per frame (microseconds).
const AUDIO_BUDGET_USEC := 2000
## Frames to wait after the scene is ready before the main-thread stages.
const SETTLE_FRAMES := 20
## Frames the warm effects stay out before they are freed.
const SHOW_FRAMES := 4
const BURST_KINDS := [&"heal", &"knockback", &"swap", &"reveal", &"slash", &"jolt", &"thud"]

## True once every stage is done.
static var done := false

## Everything warmed, kept for the run (streams, scripts, process materials).
## Held by this node (it stays, idle, under the root) so it all goes with
## the tree at exit.
var kept: Array = []

var _queue: PackedStringArray = []
var _scripts: PackedStringArray = []
var _frames := 0
var _stage := 0
var _effects: Node3D
var _bursts: Array[Node] = []
var _shown := 0
var _started_usec := 0


## Adds the warm-up under the root (once).
static func start(tree: SceneTree) -> void:
	if tree == null or "--no-warmup" in OS.get_cmdline_user_args() or tree.root.has_node(^"Warmup"):
		return
	var w := Warmup.new()
	w.name = "Warmup"
	tree.root.add_child.call_deferred(w)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_started_usec = Time.get_ticks_usec()
	for dir: String in AUDIO_DIRS:
		_collect_audio(dir)
	for id: StringName in HatsuParts.CARRIERS:
		_scripts.append(HatsuParts.carrier_script_path(id))
	for file in ResourceLoader.list_directory("res://scripts/hatsu/compose/effects"):
		if file.get_extension() == "gd":
			_scripts.append("res://scripts/hatsu/compose/effects".path_join(file))


func _exit_tree() -> void:
	kept.clear()


func _collect_audio(dir: String) -> void:
	for entry in ResourceLoader.list_directory(dir):
		if entry.ends_with("/"):
			_collect_audio(dir.path_join(entry.trim_suffix("/")))
		elif entry.get_extension().to_lower() in AUDIO_EXTS:
			_queue.append(dir.path_join(entry))


func _process(_delta: float) -> void:
	_frames += 1
	_step_audio()
	if _frames < SETTLE_FRAMES:
		return
	match _stage:
		0:
			# One script a frame: each costs a few ms to compile at most.
			if _scripts.is_empty():
				_stage = 1
			else:
				var path := _scripts[0]
				_scripts.remove_at(0)
				if ResourceLoader.exists(path):
					kept.append(load(path))
		1:
			if _spawn_effects():
				_stage = 2
		2:
			_shown += 1
			if _shown >= SHOW_FRAMES:
				_keep_process_materials(_effects)
				for burst in _bursts:
					if is_instance_valid(burst):
						_keep_process_materials(burst)
				_bursts.clear()
				_effects.queue_free()
				_effects = null
				_stage = 3
		3:
			if _queue.is_empty():
				done = true
				if OS.is_debug_build() and "--warmup-log" in OS.get_cmdline_user_args():
					print("[warmup] done in %.0f ms: %d kept" % [(Time.get_ticks_usec() - _started_usec) / 1000.0, kept.size()])
				set_process(false)


## Loads queued sounds on the main thread, a couple of milliseconds' worth a
## frame (threaded loads racing the game's own load() of the same file can
## stall; a sound is small).
func _step_audio() -> void:
	var until := Time.get_ticks_usec() + AUDIO_BUDGET_USEC
	while not _queue.is_empty() and Time.get_ticks_usec() < until:
		var path := _queue[_queue.size() - 1]
		_queue.remove_at(_queue.size() - 1)
		var stream := load(path)
		if stream:
			kept.append(stream)


## One of each burst, under the valley floor in front of the camera: drawn
## (depth-hidden), so their shaders are made. False until there is a camera.
func _spawn_effects() -> bool:
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport else null
	var scene := get_tree().current_scene
	if camera == null or scene == null:
		return false
	var forward := -camera.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 1e-4 else Vector3.FORWARD
	var at := camera.global_position + forward * 40.0
	at.y = -12.0
	_effects = Node3D.new()
	_effects.name = "WarmEffects"
	scene.add_child(_effects)
	var x := 0.0
	for kind: StringName in BURST_KINDS:
		var burst := NenEffectBurst.spawn(_effects, kind, at + Vector3(x, 0, 0), NenFx.AURA_WHITE, 1.0, forward,
			{"point_b": at + Vector3(x, 0, 2)})
		if burst:
			_bursts.append(burst)
		x += 1.0
	for kind: int in [AuraShotBurst.Kind.TARGET, AuraShotBurst.Kind.SURFACE, AuraShotBurst.Kind.FIZZLE]:
		AuraShotBurst.spawn(_effects, at + Vector3(x, 0, 0), Vector3.UP, 0.6, kind, 1.0)
		x += 1.0
	return true


## The process materials of every particle system under `node`, kept so
## their (shared, reference-counted) shaders stay built.
func _keep_process_materials(node: Node) -> void:
	if node == null:
		return
	for p in node.find_children("*", "GPUParticles3D", true, false):
		var material := (p as GPUParticles3D).process_material
		if material:
			kept.append(material)
