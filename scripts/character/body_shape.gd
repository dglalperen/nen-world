class_name BodyShape
extends SkeletonModifier3D
## The build an Appearance asks for, layered on the animated pose before every
## other modifier (ProceduralPose, leg IK), so their IK, fists and ledge reach
## work from the shaped body:
## - shoulders: the arm roots slide out along the collarbones (±2.6 cm a side),
## - hips: the leg roots slide out (±1.6 cm a side),
## - head: a per-axis scale of the head bone (its children are end bones, so
##   no skew reaches anything that animates).
## Only positions and a leaf scale change: no non-uniform scale is ever passed
## down a chain that bends. Height is the model's uniform scale (CharacterDresser).

var shoulder_factor := 1.0
var hip_factor := 1.0
var head_scale := Vector3.ONE

var _bones := {}


func configure(look: Appearance) -> void:
	shoulder_factor = 1.0 + (look.shoulders - 0.5) * 0.5
	hip_factor = 1.0 + (look.hips - 0.5) * 0.4
	head_scale = Appearance.HEADS[look.head][1]


func _validate_bone_names() -> void:
	_bones.clear()


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _bones.is_empty():
		for bone_name in ["LeftArm", "RightArm", "LeftUpLeg", "RightUpLeg", "Head"]:
			_bones[bone_name] = skeleton.find_bone("mixamorig_" + bone_name)
	for bone_name in ["LeftArm", "RightArm"]:
		var b: int = _bones[bone_name]
		if b >= 0 and not is_equal_approx(shoulder_factor, 1.0):
			skeleton.set_bone_pose_position(b, skeleton.get_bone_pose_position(b) * Vector3(shoulder_factor, 1.0, 1.0))
	for bone_name in ["LeftUpLeg", "RightUpLeg"]:
		var b: int = _bones[bone_name]
		if b >= 0 and not is_equal_approx(hip_factor, 1.0):
			var p := skeleton.get_bone_pose_position(b)
			skeleton.set_bone_pose_position(b, Vector3(p.x * hip_factor, p.y, p.z))
	var head: int = _bones["Head"]
	if head >= 0 and head_scale != Vector3.ONE:
		skeleton.set_bone_pose_scale(head, skeleton.get_bone_pose_scale(head) * head_scale)
