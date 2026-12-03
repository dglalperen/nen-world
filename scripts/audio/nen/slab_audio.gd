class_name SlabAudio
extends Node
## A conjured slab's life in sound, read from its phase: smoke gathering and
## a crackle that tightens as it condenses, a dense set when it turns solid,
## faint crackles while it falters near the end, and a crumbling hiss as it
## dissolves (fast when it is pushed out by a newer one or cancelled).

var slab: Node3D
var _phase := -1
var _falter_wait := 0.0
var _frames := 0


static func attach(slab_: Node3D) -> SlabAudio:
	var node := SlabAudio.new()
	node.name = "SlabAudio"
	node.slab = slab_
	slab_.add_child(node)
	return node


func _physics_process(delta: float) -> void:
	if slab == null:
		return
	# The body's transform reaches the node a physics step after it is set.
	_frames += 1
	if _frames < 2:
		return
	var phase: int = slab.get(&"phase")
	if phase != _phase:
		match phase:
			ConjuredSlab.Phase.CONDENSING:
				NenSfx.play(&"slab_condense", slab)
			ConjuredSlab.Phase.SOLID:
				NenSfx.play(&"slab_set", slab.global_position)
			ConjuredSlab.Phase.DISSOLVING:
				var fast: bool = float(slab.get(&"_dissolve_time")) < ConjuredSlab.DISSOLVE_TIME
				NenSfx.play(&"slab_dissolve_fast" if fast else &"slab_dissolve", slab.global_position)
		_phase = phase
	if phase == ConjuredSlab.Phase.SOLID and slab.has_method(&"remaining"):
		if slab.remaining() < ConjuredSlab.WEAR_TIME:
			_falter_wait -= delta
			if _falter_wait <= 0.0:
				NenSfx.play(&"slab_falter", slab.global_position, randf_range(-6.0, 0.0))
				_falter_wait = randf_range(0.25, 0.55)
