extends SceneTree
## Measures the ground speed each locomotion clip was authored at, by tracking
## how fast a planted foot moves backward. Feed the result into PlayerAnimator
## so clips play at the speed that removes foot sliding.
##   godot --headless --path . --script res://tools/measure_clip_speed.gd

const MODEL := "res://assets/characters/xbot/xbot.glb"
const CLIPS := ["walk", "run"]
const SAMPLES := 300
const CONTACT_TOLERANCE := 0.025


func _initialize() -> void:
	var model: Node3D = load(MODEL).instantiate()
	root.add_child(model)
	_measure.call_deferred(model)


func _measure(model: Node3D) -> void:
	var player: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]

	var feet: Array[int] = []
	var head := -1
	var hips := -1
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		if bone.ends_with("LeftToeBase") or bone.ends_with("RightToeBase"):
			feet.append(i)
		elif bone.ends_with("HeadTop_End"):
			head = i
		elif bone.ends_with("Hips"):
			hips = i
	print("bones=%d feet=%s" % [skeleton.get_bone_count(), feet.map(skeleton.get_bone_name)])
	print("animations=%s" % [player.get_animation_list()])

	player.play("idle")
	player.seek(0.0, true)
	print("standing height: %.3f m" % _bone_world(skeleton, head).y)

	for clip: String in CLIPS:
		var animation := player.get_animation(clip)
		player.play(clip)
		var speeds: Array[float] = []
		var hips_start := Vector3.ZERO
		var hips_end := Vector3.ZERO
		for foot in feet:
			var positions: Array[Vector3] = []
			for s in SAMPLES + 1:
				player.seek(animation.length * s / SAMPLES, true)
				positions.append(_bone_world(skeleton, foot))
				if s == 0:
					hips_start = _bone_world(skeleton, hips)
				hips_end = _bone_world(skeleton, hips)
			var floor_y: float = positions.map(func(p: Vector3) -> float: return p.y).min()
			var dt := animation.length / SAMPLES
			for s in SAMPLES:
				var a := positions[s]
				var b := positions[s + 1]
				if a.y < floor_y + CONTACT_TOLERANCE and b.y < floor_y + CONTACT_TOLERANCE:
					speeds.append(Vector2(b.x - a.x, b.z - a.z).length() / dt)
		speeds.sort()
		var median := speeds[speeds.size() / 2] if not speeds.is_empty() else 0.0
		print("%s: length=%.3fs planted-foot speed (median)=%.2f m/s samples=%d hips drift=%s" % [
			clip, animation.length, median, speeds.size(), hips_end - hips_start])
	quit()


func _bone_world(skeleton: Skeleton3D, bone: int) -> Vector3:
	return (skeleton.global_transform * skeleton.get_bone_global_pose(bone)).origin
