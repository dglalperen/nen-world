class_name OpponentAura
extends MentorAura
## The sparring partner's aura: MentorAura's silhouette flame, shell stack,
## licks, light and Ren burst, plus what a fighter's aura does that a teacher's demonstration
## didn't need:
## - Ryu: every skin bind belongs to its body region, and each region follows
##   the partner's AuraFlow with a root/tip lag (as AuraVisual does for the
##   player), so aura visibly runs down the striking arm into the fist, or
##   down a leg before a kick, and the rest of the body thins.
## - Focus wisps: a concentrated fist or foot spews dense, churning smoke.
## - In: with `in_hidden` 1 the drawn shroud is even (Ten everywhere) unless
##   someone looks with Gyo (`gyo_reveal`), which shows the real distribution.
## - Gyo of its own: two small points of aura burning at the eyes while it
##   looks (glow_point, as the player's GyoVisual).
## - Ryu split (AuraFlow.bias): reading the offence / defence lean takes Gyo.
##   The standing lean (AuraFlow.bias_profile) is drawn only as far as the
##   local player's Gyo reads this body (GyoReading.at, `split_read`): with
##   it, fists and legs visibly thicker than the torso (or the torso wrapped),
##   a little exaggerated so it reads at a glance; without it the regions
##   look even and a strong lean only brightens the whole shroud slightly.
##   Ryu in a strike still shows to anyone: that is the aura moving, not
##   the split. In hides the lean like the rest of the distribution.

const FOCUS_POINTS := [["LeftHand", "LeftHandMiddle1"], ["RightHand", "RightHandMiddle1"],
	["LeftFoot", "LeftToeBase"], ["RightFoot", "RightToeBase"]]
const FOCUS_REGIONS := [AuraFlow.Region.LEFT_ARM, AuraFlow.Region.RIGHT_ARM,
	AuraFlow.Region.LEFT_LEG, AuraFlow.Region.RIGHT_LEG]
const REGION_COUNT := 8
const FLOW_IN_ROOT := 12.0
const FLOW_IN_TIP := 5.0
const FLOW_OUT_ROOT := 5.0
const FLOW_OUT_TIP := 12.0

## The AuraFlow to draw (set by the owner).
var flow: AuraFlow
## 0..1 how much In hides the distribution, and how much Gyo sees through it.
var in_hidden := 0.0
var gyo_reveal := 0.0
## 0..1 its own Gyo (eye glow).
var eyes := 0.0
## 0..1 how clearly the local player's Gyo reads this body's Ryu split right
## now (eased; 0 without Gyo).
var split_read := 0.0
## How much a fully read split is exaggerated beyond the true profile.
const SPLIT_READ_GAIN := 1.6
## Brightening of the whole shroud at a full lean seen without Gyo.
const SPLIT_VAGUE_GLOW := 0.18

var _viewer: Player
## The fighter it belongs to (its parent), whose Hatsu colours the flame.
var _owner_body: Node3D
var _tint_read := 0.0

var _bone_region := PackedInt32Array()
var _bone_depth := PackedFloat32Array()
var _root := PackedFloat32Array()
var _tip := PackedFloat32Array()
var _sent_root := PackedFloat32Array()
var _sent_tip := PackedFloat32Array()
var _focus_material: ParticleProcessMaterial
var _focus: Array[GPUParticles3D] = []
var _focus_bones: Array[PackedInt32Array] = []
var _eye_glow: Array[MeshInstance3D] = []
var _eye_material: ShaderMaterial
var _head_bone := -1


func setup(model: Node3D) -> void:
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var ones := PackedFloat32Array()
	ones.resize(REGION_COUNT)
	ones.fill(1.0)
	_root = ones.duplicate()
	_tip = ones.duplicate()
	_sent_root = ones.duplicate()
	_sent_tip = ones.duplicate()
	_map_bones()
	super.setup(model)
	flame.density_of = _bone_density
	_build_focus()
	_build_eyes()


## Relative density drawn for a region (1 = its Ten share), after In.
func shown_density(region: int) -> float:
	return _tip[region] if region < _tip.size() else 1.0


func _process(delta: float) -> void:
	if skeleton == null:
		return
	_update_split_read(delta)
	# Without Gyo a strong lean is only a vaguely brighter aura. Applied for
	# this draw only: `intensity` is the owner's and is set again each frame.
	var owner_intensity := intensity
	var veiled := clampf(in_hidden * (1.0 - gyo_reveal), 0.0, 1.0)
	if flow:
		intensity *= 1.0 + SPLIT_VAGUE_GLOW * absf(flow.bias_applied) * (1.0 - split_read) * (1.0 - veiled)
	super._process(delta)
	intensity = owner_intensity
	_update_flow(delta)
	_update_hatsu_tint(delta)
	var shown := _shown + _boost
	var visible_aura := _sight_shown > 0.01
	# Wisps follow their region: a drained limb stops smoking.
	for i in _wisps.size():
		var region := _bone_region[_wisp_bones[i]]
		var presence := AuraVisual.presence_of(_tip[region])
		_wisps[i].emitting = visible_aura and shown * presence > 0.08
	_focus_material.color = Color(AURA_COLOR, clampf((0.35 + 0.2 * shown) * _sight_shown, 0.0, 0.8))
	_focus_material.gravity = Vector3(0.0, 0.8 + 0.5 * shown, 0.0)
	for i in _focus.size():
		var focus := AuraVisual.focus_of(_tip[FOCUS_REGIONS[i]] * minf(shown, 1.5))
		var wisp := _focus[i]
		wisp.emitting = visible_aura and focus > 0.08
		wisp.amount_ratio = clampf(focus * 1.15, 0.1, 1.0) * _wisp_share
		var bones := _focus_bones[i]
		wisp.global_position = _bone_position(bones[0]).lerp(_bone_position(bones[1]), 0.5)
	# Its own Gyo: two faint points of light where the eyes are.
	var eye_on := eyes * _sight_shown
	for glow in _eye_glow:
		glow.visible = eye_on > 0.02
	if eye_on > 0.02 and _head_bone >= 0:
		var head := skeleton.global_transform * skeleton.get_bone_global_pose(_head_bone)
		_eye_material.set_shader_parameter("strength", 0.85 * eye_on)
		for i in _eye_glow.size():
			var side := 1.0 if i == 0 else -1.0
			_eye_glow[i].global_position = head * Vector3(3.2 * side, 9.5, 9.0)


## The flame leans toward the fighter's Hatsu colour while a move is
## gathered or out (HatsuTint.activity, as AuraVisual does for the player),
## and while the name is spoken (its tell). A cast under In leans only as far
## as the local player's Gyo sees it (OpponentHatsu.shown_through_cloak).
func _update_hatsu_tint(delta: float) -> void:
	_tint_read -= delta
	if _tint_read > 0.0 or flame == null:
		return
	_tint_read = 0.1
	if _owner_body == null:
		_owner_body = get_parent() as Node3D
	var hatsu: Variant = _owner_body.get(&"hatsu") if _owner_body else null
	if not (hatsu is OpponentHatsu) or (hatsu as OpponentHatsu).design == null:
		flame.set_hatsu(AURA_COLOR, 0.0)
		return
	var h := hatsu as OpponentHatsu
	var act := HatsuTint.activity(_owner_body)
	var amount := float(act.get("amount", 0.0))
	var color: Color = act.get("color", HatsuTint.of_design(h.design))
	if _owner_body.has_method(&"hatsu_tell_progress"):
		var u := float(_owner_body.call(&"hatsu_tell_progress"))
		if u >= 0.0:
			amount = maxf(amount, 0.3 + 0.5 * u)
			color = HatsuTint.of_design(h.design)
	flame.set_hatsu(color, amount * h.shown_through_cloak())


## Relative density at a bone as drawn (root and tip blended by depth,
## gathered toward the tip when concentrated; as AuraVisual.bone_density).
func _bone_density(bone: int) -> float:
	var region := _bone_region[bone]
	var depth := _bone_depth[bone]
	var value := lerpf(_root[region], _tip[region], depth)
	var gather := clampf((value - 1.5) / 6.0, 0.0, 1.0)
	return value * lerpf(1.0, lerpf(0.12, 1.3, smoothstep(0.05, 0.7, depth)), gather)


## How well the local player's Gyo reads this body (distance and clarity).
func _update_split_read(delta: float) -> void:
	if _viewer == null or not is_instance_valid(_viewer):
		_viewer = get_tree().get_first_node_in_group("player") as Player if is_inside_tree() else null
	var read := 0.0
	if _viewer and _viewer.nen and _viewer.nen.flow and _viewer.nen.flow.gyo_strength > 0.01:
		var gyo := _viewer.nen.flow.gyo_strength
		read = GyoReading.at(gyo, _viewer.nen.aura.stats.gyo_clarity, _viewer.global_position.distance_to(global_position))
	split_read = lerpf(split_read, read, 1.0 - exp(-4.0 * delta))
	if split_read < 0.001 and read == 0.0:
		split_read = 0.0


func _update_flow(delta: float) -> void:
	if flow == null:
		return
	var veiled := clampf(in_hidden * (1.0 - gyo_reveal), 0.0, 1.0)
	var changed := false
	# The standing lean, per region, as drawn: hidden without Gyo, a little
	# exaggerated when read (see the header).
	var lean := flow.bias_applied
	var profile := AuraFlow.bias_profile(lean) if absf(lean) > 0.001 else {}
	var power := lerpf(0.0, SPLIT_READ_GAIN, split_read) - 1.0
	for region: int in AuraFlow.BASE_SHARE:
		var target: float = flow.share[region] / AuraFlow.BASE_SHARE[region]
		if not profile.is_empty() and flow.ko_charge <= flow.ryu_amount:
			var ratio: float = profile[region] / AuraFlow.BASE_SHARE[region]
			target *= pow(maxf(ratio, 0.01), power)
		# In: what an observer without Gyo sees is an even, quiet Ten.
		target = lerpf(target, 1.0, veiled)
		var rising := target > _root[region]
		_root[region] = lerpf(_root[region], target, 1.0 - exp(-(FLOW_IN_ROOT if rising else FLOW_OUT_ROOT) * delta))
		rising = target > _tip[region]
		_tip[region] = lerpf(_tip[region], target, 1.0 - exp(-(FLOW_IN_TIP if rising else FLOW_OUT_TIP) * delta))
		var limit := 0.004 * maxf(1.0, _tip[region])
		if absf(_root[region] - _sent_root[region]) > limit or absf(_tip[region] - _sent_tip[region]) > limit:
			changed = true
	if changed:
		_sent_root = _root.duplicate()
		_sent_tip = _tip.duplicate()
		for material in _shell_materials:
			material.set_shader_parameter("region_root", _sent_root)
			material.set_shader_parameter("region_tip", _sent_tip)


# --- Construction -------------------------------------------------------------

func _map_bones() -> void:
	var count := skeleton.get_bone_count()
	_bone_region.resize(count)
	_bone_depth.resize(count)
	var distance := PackedFloat32Array()
	distance.resize(count)
	var longest := {}
	for bone in count:
		var region := AuraFlow.region_for_bone(skeleton.get_bone_name(bone))
		_bone_region[bone] = region
		var root := bone
		while skeleton.get_bone_parent(root) >= 0 and AuraFlow.region_for_bone(skeleton.get_bone_name(skeleton.get_bone_parent(root))) == region:
			root = skeleton.get_bone_parent(root)
		distance[bone] = skeleton.get_bone_global_rest(bone).origin.distance_to(skeleton.get_bone_global_rest(root).origin)
		longest[region] = maxf(longest.get(region, 0.0), distance[bone])
	for bone in count:
		var region := _bone_region[bone]
		var span: float = longest[region]
		_bone_depth[bone] = 0.0 if region == AuraFlow.Region.TORSO or span <= 0.0 else distance[bone] / span
	_head_bone = skeleton.find_bone("mixamorig_Head")


## Shell layers and wisps follow the aura detail through MentorAura's
## _apply_quality (GraphicsQuality), run at the end of setup and on
## Settings.changed.
func _build_shells(model: Node3D) -> void:
	for source: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if source.skin == null:
			continue
		var regions := PackedInt32Array()
		var depths := PackedFloat32Array()
		regions.resize(128)
		depths.resize(128)
		regions.fill(AuraFlow.Region.TORSO)
		for b in mini(source.skin.get_bind_count(), 128):
			var bone := source.skin.get_bind_bone(b)
			if bone < 0:
				bone = skeleton.find_bone(source.skin.get_bind_name(b))
			if bone >= 0:
				regions[b] = _bone_region[bone]
				depths[b] = _bone_depth[bone]
		for i in SHELL_LAYERS:
			var material := ShaderMaterial.new()
			material.shader = SHELL_SHADER
			material.render_priority = i
			material.set_shader_parameter("noise_tex", noise)
			material.set_shader_parameter("aura_color", AURA_COLOR)
			material.set_shader_parameter("ren_ceiling", ren_ceiling)
			material.set_shader_parameter("bind_region", regions)
			material.set_shader_parameter("bind_depth", depths)
			material.set_shader_parameter("region_root", _root)
			material.set_shader_parameter("region_tip", _tip)
			material.set_shader_parameter("layer", float(i) / (SHELL_LAYERS - 1))
			var shell := MeshInstance3D.new()
			shell.name = "%sAura%d" % [source.name, i]
			shell.mesh = source.mesh
			shell.skin = source.skin
			shell.transform = source.transform
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shell.material_override = material
			shell.visible = false
			source.get_parent().add_child(shell)
			shell.skeleton = shell.get_path_to(skeleton)
			_shell_materials.append(material)
			_shells.append(shell)


# GPUParticles3D stay unnamed (naming one before add_child leaks its shader).
func _build_focus() -> void:
	_focus_material = AuraVisual.focus_process_material()
	var draw := AuraVisual.lick_quad(Vector2(0.06, 0.26), 2.0)
	for pair: Array in FOCUS_POINTS:
		var a := skeleton.find_bone("mixamorig_" + pair[0])
		var b := skeleton.find_bone("mixamorig_" + pair[1])
		var wisp := GPUParticles3D.new()
		wisp.amount = 24
		wisp.lifetime = 0.65
		wisp.randomness = 0.5
		wisp.local_coords = false
		wisp.emitting = false
		wisp.process_material = _focus_material
		wisp.draw_pass_1 = draw
		wisp.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
		wisp.top_level = true
		add_child(wisp)
		_focus.append(wisp)
		_focus_bones.append(PackedInt32Array([a, b if b >= 0 else a]))


func _build_eyes() -> void:
	_eye_material = ShaderMaterial.new()
	_eye_material.shader = preload("res://shaders/glow_point.gdshader")
	_eye_material.set_shader_parameter("color", AURA_COLOR)
	_eye_material.set_shader_parameter("energy", 6.0)
	_eye_material.set_shader_parameter("core", 0.2)
	_eye_material.set_shader_parameter("halo", 0.5)
	_eye_material.set_shader_parameter("roil", 0.25)
	_eye_material.set_shader_parameter("roil_speed", 4.0)
	_eye_material.set_shader_parameter("pull", 0.02)
	_eye_material.set_shader_parameter("lift", 0.3)
	_eye_material.set_shader_parameter("noise_tex", noise)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	for i in 2:
		var glow := MeshInstance3D.new()
		glow.name = "EyeGlow%d" % i
		glow.mesh = quad
		glow.material_override = _eye_material
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glow.top_level = true
		glow.visible = false
		add_child(glow)
		_eye_glow.append(glow)
