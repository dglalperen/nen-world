class_name AuraFlame
extends MeshInstance3D
## The aura's silhouette flame (shaders/aura_flame.gdshader), shared by the
## player's AuraVisual, the mentor's and the sparring partner's aura: one
## camera-facing sheet behind the body that draws a smooth outline of rising
## flame around a set of bone capsules. Positions and per-capsule density are
## sent each frame; the shader does the rest.
##
## Owners call `setup(skeleton, noise, color)` once, then each frame set the
## look (`intensity`, `opacity`, ...) and call `update(delta)`. A
## `density_of` Callable (bone index -> relative density, 1 = Ten share) lets
## Ryu thin and thicken the flame limb by limb.

const SHADER := preload("res://shaders/aura_flame.gdshader")
const MAX_CAPSULES := 20
## Enhancement's warm white (SurgeVisual.TINT).
const SURGE_TINT := Color(1.0, 0.93, 0.8)
## [from bone, to bone, radius (m), density bone]. Radii are a touch generous:
## the hugging layer then starts at the skin, not short of it.
const CAPSULES := [
	["Hips", "Spine2", 0.15, "Spine1"],
	["LeftUpLeg", "RightUpLeg", 0.11, "Hips"],
	["Spine2", "Neck", 0.14, "Spine2"],
	["Neck", "Head", 0.06, "Neck"],
	["Head", "HeadTop_End", 0.095, "Head"],
	["Spine2", "LeftArm", 0.07, "LeftShoulder"],
	["Spine2", "RightArm", 0.07, "RightShoulder"],
	["LeftArm", "LeftForeArm", 0.058, "LeftArm"],
	["RightArm", "RightForeArm", 0.058, "RightArm"],
	["LeftForeArm", "LeftHand", 0.048, "LeftForeArm"],
	["RightForeArm", "RightHand", 0.048, "RightForeArm"],
	["LeftHand", "LeftHandMiddle2", 0.05, "LeftHand"],
	["RightHand", "RightHandMiddle2", 0.05, "RightHand"],
	["LeftUpLeg", "LeftLeg", 0.085, "LeftUpLeg"],
	["RightUpLeg", "RightLeg", 0.085, "RightUpLeg"],
	["LeftLeg", "LeftFoot", 0.065, "LeftLeg"],
	["RightLeg", "RightFoot", 0.065, "RightLeg"],
	["LeftFoot", "LeftToeBase", 0.055, "LeftFoot"],
	["RightFoot", "RightToeBase", 0.055, "RightFoot"],
]

## Shroud as in AuraState: 0 none, 1 Ten, `ren_ceiling` full Ren.
var intensity := 1.0
var ren_ceiling := 3.5
## 0..1 how much shows (sight, In).
var opacity := 1.0
## Bone index -> relative density (1 = Ten share). Empty: even everywhere.
var density_of: Callable
## 0..1: Ken's dense, steady, close look.
var ken := 0.0
## 0..1: held close and quiet (a calm Ren poured into something).
var calm := 0.0
## 0..1: a Ren burst swelling the flame outward (eased by the owner).
var burst := 0.0
## 0..1: an Enhancement Surge (SurgeVisual) pulls the flame in tight to the
## skin, denser, brighter and a little warm.
var surge := 0.0
## 0..1: aura nobody is holding steady (an awakening's gush, a novice's
## guttering Ten): taller, faster, ragged tongues that sway wide.
var wild := 0.0
## The Hatsu colour the outer smoke leans toward while a move is gathered
## or out, and how far (0..1). Owners set `hatsu_target` / `hatsu_color`
## each frame (set_hatsu); the flame eases toward it so the colour flows in
## and drains back to white, never snaps.
var hatsu_color := Color(0.92, 0.96, 1.0)
var hatsu_target := 0.0
## Shown blend (eased toward hatsu_target in update()).
var hatsu_shown := 0.0

var rig: Skeleton3D
var flame_material: ShaderMaterial
var _bones: Array[PackedInt32Array] = []
var _radius := PackedFloat32Array()
var _a := PackedVector4Array()
var _b := PackedVector4Array()
var _drift := Vector3.ZERO
var _last_hips := Vector3.ZERO
var _sent_ken := -1.0
var _sent_surge := -1.0
var _sent_wild := -1.0
var _sent_hatsu := -1.0
var _sent_hatsu_color := Color(-1, -1, -1)
## Seconds for the Hatsu colour to flow in, and to drain back to white.
const HATSU_IN := 0.12
const HATSU_OUT := 0.45
var _color := Color(0.92, 0.96, 1.0)
var _hips := -1
var _hips_at := Vector3.ZERO


func setup(source_skeleton: Skeleton3D, noise: Texture3D, color: Color) -> void:
	rig = source_skeleton
	_color = color
	for entry: Array in CAPSULES:
		var a := _find(entry[0])
		var b := _find(entry[1])
		var d := _find(entry[3])
		if a < 0 or b < 0:
			continue
		_bones.append(PackedInt32Array([a, b, d if d >= 0 else a]))
		_radius.append(entry[2])
		if _bones.size() >= MAX_CAPSULES:
			break
	_hips = _find("Hips")
	_a.resize(MAX_CAPSULES)
	_b.resize(MAX_CAPSULES)
	_a.fill(Vector4.ZERO)
	_b.fill(Vector4.ZERO)
	flame_material = ShaderMaterial.new()
	flame_material.shader = SHADER
	flame_material.set_shader_parameter("noise_tex", noise)
	flame_material.set_shader_parameter("aura_color", color)
	flame_material.set_shader_parameter("cap_count", _bones.size())
	var quad := QuadMesh.new()
	# The sheet is centred on the hips: room for tongues well above the head.
	quad.size = Vector2(2.8, 3.8)
	quad.center_offset = Vector3(0.0, 0.75, 0.0)
	mesh = quad
	material_override = flame_material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2.2, -2.2, -2.2), Vector3(4.4, 5.2, 4.4))
	top_level = true
	# Placed from the drawn (interpolated) skeleton each frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	rig.skeleton_updated.connect(_on_skeleton_updated)


## Eases the shown Hatsu lean: in quickly (the tell reads at once), out
## slowly (the colour drains from the smoke). Snaps to exactly 0 at the end
## (is_equal_approx's 1e-5 floor would otherwise leave it hanging).
func _ease_hatsu(delta: float) -> void:
	var rate := 1.0 / (HATSU_IN if hatsu_target > hatsu_shown else HATSU_OUT)
	hatsu_shown = lerpf(hatsu_shown, hatsu_target, 1.0 - exp(-rate * delta))
	if hatsu_shown < 0.002 and hatsu_target <= 0.0:
		hatsu_shown = 0.0


## The Hatsu colour to lean toward (`amount` 0..1; 0 lets it drain to white).
func set_hatsu(color: Color, amount: float) -> void:
	hatsu_color = Color(color.r, color.g, color.b)
	hatsu_target = clampf(amount, 0.0, 1.0)


func _find(bone_name: String) -> int:
	return rig.find_bone("mixamorig_" + bone_name)


## The look for this frame (bone positions follow in _on_skeleton_updated).
func update(delta: float) -> void:
	_ease_hatsu(delta)
	if rig == null:
		return
	var shows := intensity * opacity > 0.004
	visible = shows
	# Moving through the air leaves the flames streaming behind.
	var velocity := (_hips_at - _last_hips) / maxf(delta, 0.001)
	_last_hips = _hips_at
	if velocity.length() > 20.0:
		velocity = Vector3.ZERO  # A teleport, not a run.
	var target := -velocity * 0.11
	target.y = clampf(target.y, -0.5, 0.3)
	_drift = _drift.lerp(target.limit_length(0.9), 1.0 - exp(-5.0 * delta))
	if not shows:
		return
	var m := flame_material
	if absf(hatsu_shown - _sent_hatsu) > 0.003 or (hatsu_shown > 0.0 and hatsu_color != _sent_hatsu_color):
		_sent_hatsu = hatsu_shown
		_sent_hatsu_color = hatsu_color
		m.set_shader_parameter("hatsu_mix", hatsu_shown)
		m.set_shader_parameter("hatsu_color", hatsu_color)
	m.set_shader_parameter("intensity", intensity)
	m.set_shader_parameter("ren_ceiling", ren_ceiling)
	m.set_shader_parameter("opacity", opacity)
	m.set_shader_parameter("drift", _drift)
	m.set_shader_parameter("burst", burst)
	var hold := maxf(ken, calm)
	if absf(hold - _sent_ken) > 0.004 or absf(surge - _sent_surge) > 0.004 or absf(wild - _sent_wild) > 0.004:
		_sent_ken = hold
		_sent_surge = surge
		_sent_wild = wild
		_send_shape(hold)


## The flame's shape uniforms for Ken / calm (`hold`), Surge and `wild`.
func _send_shape(hold: float) -> void:
	var m := flame_material
	var held_ken := ken > calm
	# Ken and calm: dense and steady, tongues kept short, slow flow.
	var ren_reach := lerpf(0.75, 0.14, hold)
	var ten_reach := lerpf(0.07, 0.05, hold)
	var ren_thickness := lerpf(0.11, 0.085, hold)
	var ten_thickness := lerpf(0.035, 0.05 if held_ken else 0.035, hold)
	var ten_alpha := lerpf(0.32, 0.5 if held_ken else 0.3, hold)
	var ren_alpha := 0.6
	var rise_speed := lerpf(1.0, 0.4, hold)
	var sway := lerpf(0.12, 0.03, hold)
	# Ken's held shroud: a firmer, even contour; calm only goes quiet.
	var edge := lerpf(0.0, 0.55 if held_ken else 0.15, hold)
	var ripple := lerpf(1.0, 0.3, hold)
	# Surge (Enhancement): the aura is pulled in to the skin and burns
	# denser and brighter there, quick and tight, a little warm.
	var s := surge
	if s > 0.0:
		ren_reach *= lerpf(1.0, 0.3, s)
		ten_reach *= lerpf(1.0, 0.6, s)
		ren_thickness *= lerpf(1.0, 0.62, s)
		ten_thickness *= lerpf(1.0, 0.85, s)
		ren_alpha *= lerpf(1.0, 1.35, s)
		ten_alpha *= lerpf(1.0, 1.45, s)
		rise_speed *= lerpf(1.0, 1.7, s)
		sway *= lerpf(1.0, 0.5, s)
		edge = lerpf(edge, maxf(edge, 0.4), s)
		ripple *= lerpf(1.0, 0.6, s)
	var w := wild
	if w > 0.0:
		ren_reach *= 1.0 + 0.6 * w
		ten_reach *= 1.0 + 1.5 * w
		ren_thickness *= 1.0 + 0.3 * w
		rise_speed *= 1.0 + 0.9 * w
		sway *= 1.0 + 1.5 * w
		ripple *= 1.0 + 0.8 * w
	m.set_shader_parameter("ren_reach", ren_reach)
	m.set_shader_parameter("ten_reach", ten_reach)
	m.set_shader_parameter("ren_thickness", ren_thickness)
	m.set_shader_parameter("ten_thickness", ten_thickness)
	m.set_shader_parameter("ten_alpha", ten_alpha)
	m.set_shader_parameter("ren_alpha", ren_alpha)
	m.set_shader_parameter("rise_speed", rise_speed)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("edge_hardness", edge)
	m.set_shader_parameter("ripple", ripple)
	m.set_shader_parameter("aura_color", _color.lerp(SURGE_TINT, 0.3 * s))


## Bone poses are only final (animation, IK, ProceduralPose) while the
## skeleton reports itself updated: read the capsules here, where they match
## the drawn body, and where the body is drawn (interpolated) this frame.
func _on_skeleton_updated() -> void:
	# A scene change (the island crossing) frees the old scene while its
	# skeletons still report: out of the tree there is no transform to read.
	if not is_inside_tree() or not rig.is_inside_tree():
		return
	var xf := rig.get_global_transform_interpolated()
	_hips_at = xf * rig.get_bone_global_pose(_hips).origin
	if not visible:
		return
	global_position = _hips_at
	# A dressed body (CharacterDresser) is wider and taller than the bare rig:
	# the flame wraps the clothes, not the mannequin under them.
	var fit := CharacterDresser.appearance_scale(rig) * CharacterDresser.height_of(rig)
	for i in _bones.size():
		var bones := _bones[i]
		var a := xf * rig.get_bone_global_pose(bones[0]).origin
		var b := xf * rig.get_bone_global_pose(bones[1]).origin
		var density := 1.0 if not density_of.is_valid() else float(density_of.call(bones[2]))
		_a[i] = Vector4(a.x, a.y, a.z, _radius[i] * fit)
		_b[i] = Vector4(b.x, b.y, b.z, density)
	flame_material.set_shader_parameter("cap_a", _a)
	flame_material.set_shader_parameter("cap_b", _b)
