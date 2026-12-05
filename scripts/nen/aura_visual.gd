class_name AuraVisual
extends Node3D
## Draws a character's aura from its NenController.
##
## - Silhouette flame (AuraFlame, shaders/aura_flame.gdshader): one sheet
##   behind the body drawing a smooth, continuous outline of rising white
##   flame around the bones, as the anime draws aura: a luminous layer at the
##   skin thinning outward, tongues that rise and sway, streaming behind when
##   the body moves.
## - Shells: a few copies of every skinned mesh, pushed out layer by layer and
##   softly modulated by rising flow noise (shaders/aura_shell.gdshader): the
##   aura over the front of the body and the Ryu shading per vertex.
## - Wisps: a few long, soft licks of aura that peel off key bones and thin
##   away as they drift up (shaders/aura_lick.gdshader).
## - A soft light that brightens the surroundings as output rises.
## - Ren burst: shell spike, ring of light on the ground, dust thrown outward,
##   pressure-wave distortion, camera kick.
## - Sustained Ren: dust lifting at the feet and a low camera rumble.
## - Ryu: the shroud follows AuraFlow region by region. Each region has a
##   density at the limb's root and at its tip that follow the flow at
##   different speeds, so aura visibly runs down an arm into the fist and
##   drains back the same way. Concentrated regions churn, glow and spew
##   wisps; bare regions go quiet.
## - Progression: a DORMANT body (nodes never opened) shows no shroud, only
##   now and then a barely-there thread of aura drifting off, unnoticed. A
##   novice's Ten (stats.ten_stability below 1) won't hold still: the shroud
##   flickers and gutters, more under strain, and frays into stray wisps.
##   The nodes opening (NenController.awakened) bloom the shroud out from
##   nothing; a forced awakening gushes, a slow one wells up.
## - Ken (AuraState.ken): the shroud is dense, even and steady instead of
##   flaring. It hugs the body (little lift), rises slowly, shows over the
##   front of the body as well as the silhouette, and wisps stay close. As
##   the endurance runs out it starts to flicker and gutter. KenVisual adds
##   the stance, the settling pulse and the sounds.
## - In (NenController.veil): the drawn shroud, wisps, light and the
##   technique visuals that scale with it are thinned to what eyes without
##   Gyo would see. Whoever looks reads it back with their Gyo (viewer_gyo):
##   the user's own for their own body, the local player's for a remote
##   player's puppet (NenController.visibility_to). En uses `en_visibility`.
## - Ryu split (AuraFlow.bias): the shares already lean, so the smoke
##   thickens around fists and legs under offence and wraps the torso under
##   defence, flowing like any Ryu shift. Offence also lets the fists and
##   feet shed a few dense focus licks (SPLIT_FOCUS), and each step of the
##   split gives a soft whoosh. Another player's puppet draws its lean only
##   as far as the local player's Gyo reads it (as OpponentAura does).
## - A Hatsu in its colour (HatsuTint.activity): while a move is gathered
##   (charge) or out, and in a short flare as it is cast, the outer smoke
##   leans toward the ability's colour in rising bands (AuraFlame.set_hatsu)
##   and the wisps, focus licks and body light follow; the skin-near core
##   stays light. It drains back to the white aura as the move ends. A cast
##   hidden under In shows its colour only as far as the looker's Gyo reads.
## - Children for the techniques: KoVisual (fist), GyoVisual (eyes), EnSense
##   (the sphere and what it feels) and KenVisual.

const SHELL_SHADER := preload("res://shaders/aura_shell.gdshader")
const WISP_SHADER := preload("res://shaders/aura_wisp.gdshader")
const LICK_SHADER := preload("res://shaders/aura_lick.gdshader")
const SHOCKWAVE_SHADER := preload("res://shaders/shockwave.gdshader")
const GROUND_RING_SHADER := preload("res://shaders/ground_ring.gdshader")
const MAX_BINDS := 128
const SHELL_LAYERS := 4
const WISP_BONES := [
	"Hips", "Spine2", "Head", "LeftHand", "RightHand", "LeftForeArm", "RightForeArm",
	"LeftLeg", "RightLeg", "LeftFoot", "RightFoot",
]
## Extremities that get an extra, denser wisp emitter when aura concentrates
## there: [bone, second bone]; the emitter sits between the two (fist / foot centre).
const FOCUS_POINTS := [
	["RightHand", "RightHandMiddle1"], ["LeftHand", "LeftHandMiddle1"],
	["RightFoot", "RightToeBase"], ["LeftFoot", "LeftToeBase"],
]
const SHOCKWAVE_DURATION := 0.42
const SHOCKWAVE_RADIUS := 6.0
const REGION_COUNT := 8
## Focus licks a full offence lean adds at the fists (feet get 70%).
const SPLIT_FOCUS := 0.22
## How much a puppet's lean, fully read by Gyo, is exaggerated (OpponentAura).
const SPLIT_READ_GAIN := 1.6

@export_group("Ryu flow")
## How fast aura arriving in a region reaches its root (shoulder, hip, neck) and
## its tip (fist, foot, crown). Root faster than tip = aura travels down the limb.
@export var flow_in_root := 12.0
@export var flow_in_tip := 5.0
## Leaving a region, the tip empties first.
@export var flow_out_root := 5.0
@export var flow_out_tip := 12.0
## Extra relative density on the head at full Gyo (a faint denser hood).
@export var gyo_head_boost := 0.45
## Shell uniforms are only re-sent when a region moves more than this.
@export var upload_threshold := 0.004

@export var model_path: NodePath = ^"../Visual/LeanPivot/Model"
@export var nen_path: NodePath = ^"../Nen"
@export var aura_color := Color(0.92, 0.96, 1.0)
@export var dust_color := Color(0.66, 0.6, 0.54, 0.55)

var nen: NenController
var player: Player
var skeleton: Skeleton3D
## Shared 3D noise for every aura shader.
var noise: NoiseTexture3D
var ko_visual: KoVisual
var gyo_visual: GyoVisual
var en_sense: EnSense
var ken_visual: KenVisual
## The silhouette flame around the body.
var flame: AuraFlame
## 0..1 how much of the shroud shows through In to the user's own eyes.
var in_visibility := 1.0
## 0..1 how visible the En sphere is (In hides it unless Gyo reads it).
var en_visibility := 1.0
## 0..1 eased: how far the shroud has settled into Ken's look.
var ken_look := 0.0
var _ken_sent := -1.0

## Per skeleton bone: body region and depth along its limb (0 root .. 1 tip).
var _bone_region := PackedInt32Array()
var _bone_depth := PackedFloat32Array()
## Smoothed relative density per region (1 = its share in a steady Ten), at the
## limb root and at the tip, and what the shells last received.
var _region_root := PackedFloat32Array()
var _region_tip := PackedFloat32Array()
var _sent_root := PackedFloat32Array()
var _sent_tip := PackedFloat32Array()
var _shell_materials: Array[ShaderMaterial] = []
## The shell instances and their layer index (0 .. SHELL_LAYERS - 1).
var _shells: Array[MeshInstance3D] = []
var _shell_layer := PackedInt32Array()
## Settings' aura detail (0 Low .. 3 Ultra): how many shell layers draw and
## how many wisps peel off.
var _quality := -1
var _wisp_scale := 1.0
var _wisp_material: ParticleProcessMaterial
var _wisps: Array[GPUParticles3D] = []
var _wisp_bones: PackedInt32Array = []
var _focus_material: ParticleProcessMaterial
var _focus_wisps: Array[GPUParticles3D] = []
var _focus_bones: Array[PackedInt32Array] = []
var _light: OmniLight3D
var _dust_ring: GPUParticles3D
var _ground_dust: GPUParticles3D
var _shockwave: MeshInstance3D
var _shockwave_material: ShaderMaterial
var _shockwave_time := -1.0
var _ground_ring: MeshInstance3D
var _ground_ring_material: ShaderMaterial
var _shown_intensity := 1.0
var _burst_boost := 0.0
## Shroud intensity as currently drawn (smoothed, including a Ren burst's spike).
var shown_intensity := 1.0
## 0..1: a calm, inward Ren (poured into something rather than pushed out)
## draws closer and fainter. Set by whoever asks for it (the divination glass).
var calm := 0.0
## How far a full calm thins the drawn shroud above Ten.
const CALM_FLOOR := 0.3
var _calm_shown := 0.0
var _time := 0.0
## 0..1: how unsteady the drawn Ten is right now (eased).
var _unsteady := 0.0
var _awaken_time := -1.0
## 0..1 eased: how much of the Ryu split the eyes looking at this body read.
var _split_seen := 1.0
var _bias_heard := 0.0
var _awaken_strength := 0.0
## The Hatsu colour the smoke leans toward now, how far (eased), and the
## timer that re-reads it (10 Hz: it changes with the move, not per frame).
var hatsu_tint := Color(0.92, 0.96, 1.0)
var hatsu_lean := 0.0
var _hatsu_target := 0.0
var _hatsu_read := 0.0
## Most the wisps and light take of the colour (the flame takes it all).
const HATSU_WISP_SHARE := 0.6


func _ready() -> void:
	player = get_parent() as Player
	nen = get_node(nen_path)
	var model := get_node(model_path)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	# Packed arrays are values in GDScript: fill one and copy it.
	var ones := PackedFloat32Array()
	ones.resize(REGION_COUNT)
	ones.fill(1.0)
	_region_root = ones.duplicate()
	_region_tip = ones.duplicate()
	_sent_root = ones.duplicate()
	_sent_tip = ones.duplicate()
	_map_bones()
	noise = _make_noise()
	_build_shells(model)
	_build_flame()
	_build_wisps()
	_build_light()
	_build_burst_effects()
	_apply_quality()
	var settings := get_node_or_null(^"/root/Settings")
	if settings:
		settings.changed.connect(_apply_quality)
	nen.ren_burst.connect(_on_ren_burst)
	nen.stats_changed.connect(_on_stats_changed)
	nen.awakened.connect(_on_awakened)
	nen.in_changed.connect(_on_in_changed)
	nen.ryu_bias_changed.connect(_on_ryu_bias_changed)

	ko_visual = KoVisual.new()
	ko_visual.name = "KoVisual"
	ko_visual.visual = self
	add_child(ko_visual)
	gyo_visual = GyoVisual.new()
	gyo_visual.name = "GyoVisual"
	gyo_visual.visual = self
	add_child(gyo_visual)
	en_sense = EnSense.new()
	en_sense.name = "EnSense"
	en_sense.visual = self
	add_child(en_sense)
	ken_visual = KenVisual.new()
	ken_visual.name = "KenVisual"
	ken_visual.visual = self
	add_child(ken_visual)


func _process(delta: float) -> void:
	var aura := nen.aura
	_time += delta
	_update_flow(delta)
	_burst_boost = lerpf(_burst_boost, 0.0, 1.0 - exp(-5.0 * delta))
	_shown_intensity = lerpf(_shown_intensity, aura.intensity, 1.0 - exp(-14.0 * delta))
	var shown := _shown_intensity + _burst_boost
	shown = _unstable_ten(shown, delta)
	shown += _awakening_bloom(delta)
	shown = _ken_hold(shown, delta)
	shown *= _in_veil(delta)
	shown_intensity = shown
	# Calm keeps Ten's sheath but holds whatever is above it close to the skin.
	_calm_shown = lerpf(_calm_shown, calm, 1.0 - exp(-4.0 * delta))
	if _calm_shown > 0.001 and shown > 1.0:
		shown = 1.0 + (shown - 1.0) * lerpf(1.0, CALM_FLOOR, _calm_shown)
	var ceiling := aura.stats.ren_ceiling

	for material in _shell_materials:
		material.set_shader_parameter("intensity", shown)
	flame.intensity = shown
	flame.ren_ceiling = ceiling
	flame.ken = ken_look
	flame.calm = _calm_shown
	flame.burst = clampf(_burst_boost / 1.6, 0.0, 1.0)
	# A novice's unsteady Ten won't hold a clean outline: it frays.
	flame.wild = clampf(_unsteady * 1.2, 0.0, 0.8)
	# Leaking aura isn't held in a sheath: only a faint, ragged outline.
	flame.opacity = 0.4 if aura.mode == AuraState.Mode.LEAK else 1.0
	_update_hatsu_tint(delta)
	flame.set_hatsu(hatsu_tint, _hatsu_target)
	flame.update(delta)
	hatsu_lean = flame.hatsu_shown
	var smoke_color := aura_color.lerp(hatsu_tint, hatsu_lean * HATSU_WISP_SHARE)

	var output := clampf(shown / ceiling, 0.0, 1.0)
	# Leaking aura isn't held: it wanders off in every direction instead of rising in a sheath.
	var leaking := aura.mode == AuraState.Mode.LEAK
	var dormant := aura.mode == AuraState.Mode.DORMANT
	if dormant:
		_update_dormant_seep()
	else:
		# Licks stay near the flame that sheds them: they thin away within a
		# tongue's height instead of floating off above it.
		_wisp_material.gravity = Vector3(0.0, 0.15 if leaking else 0.4 + 0.25 * shown, 0.0)
		# An unsteady Ten frays: wisps escape sideways like a slow leak.
		_wisp_material.spread = 160.0 if leaking else lerpf(15.0, 110.0, _unsteady)
		_wisp_material.initial_velocity_max = 0.6 if leaking else lerpf(0.35, 0.55, _unsteady)
		_wisp_material.color = Color(smoke_color, 0.4 if leaking else clampf(shown * 0.06, 0.0, 0.15))
		if ken_look > 0.01:
			# Ken holds its aura close: slow, short-lived, hugging the body.
			_wisp_material.gravity = _wisp_material.gravity.lerp(Vector3(0.0, 0.35, 0.0), ken_look)
			_wisp_material.spread = lerpf(_wisp_material.spread, 25.0, ken_look)
			_wisp_material.initial_velocity_max = lerpf(_wisp_material.initial_velocity_max, 0.28, ken_look)
		# Each wisp follows its bone's share: a bare region stops emitting.
		for i in _wisps.size():
			var wisp := _wisps[i]
			var share := minf(presence_of(bone_density(_wisp_bones[i])), 1.3)
			wisp.emitting = shown * share > 0.08 and in_visibility > 0.2
			var amount := 0.7 if leaking else 0.08 + output * 0.92 + _unsteady * 0.45
			wisp.amount_ratio = clampf(amount * share * pow(in_visibility, 1.5) * _wisp_scale, 0.0, 1.0)
			wisp.global_position = bone_position(_wisp_bones[i])

	# A concentrated fist or foot spews dense, churning aura.
	_focus_material.color = Color(smoke_color, clampf(0.35 + 0.2 * shown, 0.0, 0.8))
	_focus_material.gravity = Vector3(0.0, 0.8 + 0.5 * shown, 0.0)
	var offence := maxf(nen.flow.bias_applied, 0.0) * _split_seen
	for i in _focus_wisps.size():
		var bones := _focus_bones[i]
		var focus := focus_of(bone_density(bones[0]) * minf(shown, 1.5))
		# FOCUS_POINTS: two fists, then two feet.
		focus += SPLIT_FOCUS * offence * (1.0 if i < 2 else 0.7) * clampf(shown, 0.0, 1.5)
		var wisp := _focus_wisps[i]
		wisp.emitting = focus > 0.08 and not leaking and in_visibility > 0.25
		wisp.amount_ratio = clampf(focus * 1.15 * in_visibility, 0.1, 1.0)
		wisp.global_position = bone_position(bones[0]).lerp(bone_position(bones[1]), 0.5)

	# The body light dims with the torso's share (Ko pulls it into the fist).
	_light.light_energy = maxf(0.0, shown - 0.7) * 0.6 * clampf(_region_tip[AuraFlow.Region.TORSO], 0.0, 1.0) * in_visibility
	_light.global_position = bone_position(_wisp_bones[1])
	_light.light_color = smoke_color

	var ren_power := aura.ren_power if aura.mode == AuraState.Mode.REN else 0.0
	_ground_dust.emitting = shown > 2.0 and player.is_on_floor() and not aura.ken
	_ground_dust.global_position = player.global_position
	player.camera_rig.sustained_shake = ren_power * clampf((shown - 1.5) / 2.0, 0.0, 1.0) * 0.35

	_update_shockwave(delta)


## Shown relative density of a region at its tip (1 = a steady Ten share).
## Smoothed like the shroud, so effects tied to it rise and fall with it.
func region_density(region: int) -> float:
	return _region_tip[region]


## Shown relative density at a skeleton bone, as the shell shader computes it:
## root and tip blended by the bone's depth, gathered toward the tip when
## concentrated.
func bone_density(bone: int) -> float:
	var region := _bone_region[bone]
	var depth := _bone_depth[bone]
	var value := lerpf(_region_root[region], _region_tip[region], depth)
	var gather := clampf((value - 1.5) / 6.0, 0.0, 1.0)
	return value * lerpf(1.0, lerpf(0.12, 1.3, smoothstep(0.05, 0.7, depth)), gather)


## How much shroud a relative density leaves (matches the shell shader): a
## drained region thins faster than its share.
static func presence_of(density: float) -> float:
	return pow(clampf(density, 0.0, 1.0), 1.6) * maxf(density, 1.0)


## 0..1 concentration for a relative density (matches the shell shader).
static func focus_of(density: float) -> float:
	return clampf(log(maxf(density, 1.0)) / log(11.0), 0.0, 1.0)


func bone_position(bone: int) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin


## Follows AuraFlow's shares with a root/tip lag and sends them to the shells
## when they've moved enough to matter.
func _update_flow(delta: float) -> void:
	var flow := nen.flow
	var changed := false
	# A puppet's split shows only to the local player's Gyo (1 for our own).
	var seen := 1.0
	if player and player.remote:
		seen = clampf(viewer_gyo(), 0.0, 1.0)
	_split_seen = lerpf(_split_seen, seen, 1.0 - exp(-4.0 * delta))
	var lean := flow.bias_applied
	var profile := AuraFlow.bias_profile(lean) if player and player.remote and absf(lean) > 0.001 else {}
	var power := lerpf(0.0, SPLIT_READ_GAIN, _split_seen) - 1.0
	for region: int in AuraFlow.BASE_SHARE:
		var target: float = flow.share[region] / AuraFlow.BASE_SHARE[region]
		if not profile.is_empty() and flow.ko_charge <= flow.ryu_amount:
			target *= pow(maxf(profile[region] / AuraFlow.BASE_SHARE[region], 0.01), power)
		if region == AuraFlow.Region.HEAD:
			target += flow.gyo_strength * gyo_head_boost
		var rising := target > _region_root[region]
		_region_root[region] = lerpf(_region_root[region], target, 1.0 - exp(-(flow_in_root if rising else flow_out_root) * delta))
		rising = target > _region_tip[region]
		_region_tip[region] = lerpf(_region_tip[region], target, 1.0 - exp(-(flow_in_tip if rising else flow_out_tip) * delta))
		var limit := upload_threshold * maxf(1.0, _region_tip[region])
		if absf(_region_root[region] - _sent_root[region]) > limit or absf(_region_tip[region] - _sent_tip[region]) > limit:
			changed = true
	if changed:
		_upload_regions()


func _upload_regions() -> void:
	_sent_root = _region_root.duplicate()
	_sent_tip = _region_tip.duplicate()
	for material in _shell_materials:
		material.set_shader_parameter("region_root", _sent_root)
		material.set_shader_parameter("region_tip", _sent_tip)


func _on_ren_burst(strength: float) -> void:
	var s := clampf(strength, 0.2, 1.0)
	_burst_boost = 1.6 * s
	_dust_ring.global_position = player.global_position + Vector3.UP * 0.05
	_dust_ring.amount_ratio = s
	_dust_ring.restart()
	_shockwave_time = 0.0
	_shockwave.visible = true
	_ground_ring.visible = true
	_ground_ring.global_position = player.global_position + Vector3.UP * 0.03
	player.camera_rig.add_trauma(0.55 * s)
	player.camera_rig.kick_fov(9.0 * s)


func _on_stats_changed() -> void:
	for material in _shell_materials:
		material.set_shader_parameter("ren_ceiling", nen.aura.stats.ren_ceiling)


## A novice's Ten flickers: the drawn shroud dips and surges on an uneven
## beat, harder under strain, with an occasional gutter where it nearly goes
## out. Settled Ten (ten_stability 1) passes `shown` through unchanged.
func _unstable_ten(shown: float, delta: float) -> float:
	var aura := nen.aura
	var held := aura.mode == AuraState.Mode.TEN or aura.mode == AuraState.Mode.REN
	var target := 0.0
	if held and aura.stats.ten_stability < 1.0:
		target = (1.0 - aura.stats.ten_stability) * (0.45 + 0.55 * aura.shroud_strain)
	_unsteady = lerpf(_unsteady, target, 1.0 - exp(-4.0 * delta))
	if _unsteady < 0.002:
		return shown
	var t := _time
	var wave := sin(t * 9.0) * 0.5 + sin(t * 23.0 + 1.7) * 0.3 + sin(t * 3.3 + 0.4) * 0.2
	# Every so often the hold slips: a sharp, short dip.
	var slip := pow(maxf(0.0, sin(t * 1.9) * sin(t * 0.77 + 2.0)), 6.0)
	return shown * (1.0 + _unsteady * (0.28 * wave - 0.75 * slip))


## Ken: eases the shell stack into its dense, close, slow look, and near the
## end of the endurance makes the hold flicker and gutter.
func _ken_hold(shown: float, delta: float) -> float:
	var aura := nen.aura
	ken_look = lerpf(ken_look, 1.0 if aura.ken else 0.0, 1.0 - exp(-(5.0 if aura.ken else 3.0) * delta))
	if absf(ken_look - _ken_sent) > 0.004:
		_ken_sent = ken_look
		var k := ken_look
		for material in _shell_materials:
			material.set_shader_parameter("ren_lift", lerpf(0.42, 0.09, k))
			material.set_shader_parameter("ten_lift", lerpf(0.03, 0.02, k))
			material.set_shader_parameter("rise_speed", lerpf(1.0, 0.38, k))
			material.set_shader_parameter("front_opacity", lerpf(0.025, 0.085, k))
			material.set_shader_parameter("ren_thickness", lerpf(0.06, 0.085, k))
			material.set_shader_parameter("layer_opacity", lerpf(0.32, 0.4, k))
	if not aura.ken:
		return shown
	var tired := smoothstep(0.62, 1.0, aura.ken_fatigue)
	if tired <= 0.0:
		return shown
	var t := _time
	var wave := sin(t * 13.0) * 0.5 + sin(t * 29.0 + 0.7) * 0.3 + sin(t * 5.1) * 0.2
	var slip := pow(maxf(0.0, sin(t * 2.6) * sin(t * 1.15 + 1.0)), 5.0)
	return shown * (1.0 + tired * (0.16 * wave - 0.55 * slip))


## In: how much of the shroud the eyes looking at it see through it, as
## read by their Gyo (viewer_gyo). Returns the factor to draw the shroud at.
func _in_veil(delta: float) -> float:
	var target := 1.0
	var en_target := 1.0
	if nen.veil and nen.in_strength > 0.001:
		target = nen.visibility_to(viewer_gyo())
		en_target = target
	in_visibility = lerpf(in_visibility, target, 1.0 - exp(-10.0 * delta))
	en_visibility = lerpf(en_visibility, en_target, 1.0 - exp(-10.0 * delta))
	# Not cut off as in Zetsu: a thin skin of it always stays.
	return lerpf(0.1, 1.0, in_visibility)


## Reads what the user's Hatsu is doing (HatsuTint.activity) a few times a
## second: its colour and how far the smoke should lean. Under In the lean
## shows only as far as the looker sees the ability (NenFx.concealment_of),
## and Specialization's colour shimmers (opal, not a rainbow).
func _update_hatsu_tint(delta: float) -> void:
	_hatsu_read -= delta
	if _hatsu_read <= 0.0:
		_hatsu_read = 0.1
		var user: Object = player if player else nen
		var act := HatsuTint.activity(user)
		hatsu_tint = act.color
		var seen := 1.0
		if player:
			var c := NenFx.concealment_of(player)
			if c.x > 0.0:
				seen = lerpf(c.y, 1.0, clampf(viewer_gyo(), 0.0, 1.0))
		_hatsu_target = float(act.amount) * seen
		if _hatsu_target > 0.0 and nen and nen.hatsu and HatsuTint.iridescent(nen.hatsu.category):
			hatsu_tint = HatsuTint.shimmer(hatsu_tint, _time)


## Gyo of whoever is looking at this body (strength x clarity): the user's
## own for their own body; for another player's puppet (Player.remote) the
## local player's, fading with distance and a novice's clarity as
## GyoVision's reveal does. In is judged against this, never against the
## hidden user's own Gyo.
func viewer_gyo() -> float:
	if player == null or not player.remote:
		return nen.flow.gyo_strength * nen.aura.stats.gyo_clarity
	var viewer := get_tree().get_first_node_in_group("player") as Player
	if viewer == null or viewer.nen == null or viewer.nen.flow == null:
		return 0.0
	return GyoReading.at(viewer.nen.flow.gyo_strength, viewer.nen.aura.stats.gyo_clarity,
		(viewer.global_position + Vector3.UP * 1.6).distance_to(player.global_position + Vector3.UP))


## A step of the Ryu split: a soft whoosh, brighter toward offence.
func _on_ryu_bias_changed(value: float) -> void:
	var up := value > _bias_heard
	_bias_heard = value
	NenSfx.play(&"ryu_whoosh", player, -15.0, 1.18 if up else 0.86)


func _on_in_changed(on: bool) -> void:
	if on:
		NenSfx.play(&"zetsu_close", player, -9.0, 1.3)
	else:
		NenSfx.play(&"zetsu_open", player, -8.0, 1.25)


## The nodes opening: the shroud blooms out of nothing and settles.
func _awakening_bloom(delta: float) -> float:
	if _awaken_time < 0.0:
		return 0.0
	_awaken_time += delta
	var t := _awaken_time
	if t > 3.0:
		_awaken_time = -1.0
		return 0.0
	var rise := smoothstep(0.0, 0.35, t)
	var fall := 1.0 - smoothstep(0.6, 3.0, t)
	return _awaken_strength * rise * fall * (1.0 + 0.15 * sin(t * 14.0) * fall)


func _on_awakened(path: int) -> void:
	var forced := path == NenProgress.Awakening.FORCED
	_awaken_strength = 2.2 if forced else 0.9
	_awaken_time = 0.0
	if forced:
		_dust_ring.global_position = player.global_position + Vector3.UP * 0.05
		_dust_ring.amount_ratio = 0.8
		_dust_ring.restart()
		_shockwave_time = 0.0
		_shockwave.visible = true
		_ground_ring.visible = true
		_ground_ring.global_position = player.global_position + Vector3.UP * 0.03
		player.camera_rig.add_trauma(0.5)
		player.camera_rig.kick_fov(6.0)
	else:
		player.camera_rig.kick_fov(2.0)


## Unawakened: no shroud, only a rare, faint thread of aura drifting off.
func _update_dormant_seep() -> void:
	_wisp_material.gravity = Vector3(0.0, 0.08, 0.0)
	_wisp_material.spread = 180.0
	_wisp_material.initial_velocity_max = 0.3
	_wisp_material.color = Color(aura_color, 0.08)
	for i in _wisps.size():
		var wisp := _wisps[i]
		# Only the trunk and head let any of it go.
		wisp.emitting = i <= 2
		wisp.amount_ratio = 0.12
		wisp.global_position = bone_position(_wisp_bones[i])


func _update_shockwave(delta: float) -> void:
	if _shockwave_time < 0.0:
		return
	_shockwave_time += delta
	var t := _shockwave_time / SHOCKWAVE_DURATION
	if t >= 1.6:
		_shockwave_time = -1.0
		_ground_ring.visible = false
		return
	var eased := 1.0 - pow(1.0 - minf(t, 1.0), 3.0)
	_shockwave.visible = t < 1.0
	_shockwave.global_position = player.global_position + Vector3.UP * 1.0
	_shockwave.scale = Vector3.ONE * lerpf(0.6, SHOCKWAVE_RADIUS, eased)
	_shockwave_material.set_shader_parameter("progress", minf(t, 1.0))
	# The ground ring travels a little slower and lingers.
	var ring_t := clampf(t / 1.6, 0.0, 1.0)
	_ground_ring_material.set_shader_parameter("progress", 1.0 - pow(1.0 - ring_t, 2.5))


# --- Construction -----------------------------------------------------------

## Region and limb depth for every bone. Depth is the rest-pose distance from
## the region's root bone (the topmost bone of that region), normalised per
## region. The torso is one block (depth 0); aura flows out of it.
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

# The GPUParticles3D nodes are left unnamed on purpose: in Godot 4.7, naming one
# before add_child leaks its process shader at exit ("ParticlesShaderRD were
# never freed"). If they ever need names, set them after add_child.

func _build_shells(model: Node) -> void:
	for source: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if source.skin == null:
			continue
		var bind_region := PackedInt32Array()
		var bind_depth := PackedFloat32Array()
		bind_region.resize(MAX_BINDS)
		bind_depth.resize(MAX_BINDS)
		bind_region.fill(AuraFlow.Region.TORSO)
		for b in mini(source.skin.get_bind_count(), MAX_BINDS):
			var bone := source.skin.get_bind_bone(b)
			if bone < 0:
				bone = skeleton.find_bone(source.skin.get_bind_name(b))
			if bone >= 0:
				bind_region[b] = _bone_region[bone]
				bind_depth[b] = _bone_depth[bone]
		for i in SHELL_LAYERS:
			var material := ShaderMaterial.new()
			material.shader = SHELL_SHADER
			material.render_priority = i
			material.set_shader_parameter("noise_tex", noise)
			material.set_shader_parameter("aura_color", aura_color)
			material.set_shader_parameter("ren_ceiling", nen.aura.stats.ren_ceiling)
			material.set_shader_parameter("bind_region", bind_region)
			material.set_shader_parameter("bind_depth", bind_depth)
			material.set_shader_parameter("layer", float(i) / (SHELL_LAYERS - 1))
			var shell := MeshInstance3D.new()
			shell.name = "%sAura%d" % [source.name, i]
			shell.mesh = source.mesh
			shell.skin = source.skin
			shell.transform = source.transform
			shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shell.material_override = material
			source.get_parent().add_child(shell)
			shell.skeleton = shell.get_path_to(skeleton)
			_shell_materials.append(material)
			_shells.append(shell)
			_shell_layer.append(i)
	_upload_regions()


## Aura detail (Settings): High and Ultra draw every shell layer; Medium
## three, Low two (spread over the same depth, so the shroud keeps its
## reach and only loses some of its depth), with fewer wisps.
func _apply_quality() -> void:
	var level := GraphicsQuality.level(&"aura")
	if level == _quality:
		return
	_quality = level
	_wisp_scale = GraphicsQuality.aura_wisp_share(level)
	for k in _shells.size():
		var slot := GraphicsQuality.aura_shell_slot(_shell_layer[k], SHELL_LAYERS, level)
		_shells[k].visible = slot >= 0.0
		_shell_materials[k].set_shader_parameter("layer", maxf(slot, 0.0))


func _build_flame() -> void:
	flame = AuraFlame.new()
	flame.name = "AuraFlame"
	add_child(flame)
	flame.setup(skeleton, noise, aura_color)
	flame.density_of = bone_density
	flame.ren_ceiling = nen.aura.stats.ren_ceiling


func _build_wisps() -> void:
	_wisp_material = lick_process_material()

	var draw := lick_quad(Vector2(0.12, 0.3), 1.4)
	for bone_name: String in WISP_BONES:
		var bone := skeleton.find_bone("mixamorig_" + bone_name)
		if bone < 0:
			continue
		var wisp := GPUParticles3D.new()
		wisp.amount = 9
		wisp.lifetime = 1.1
		wisp.randomness = 0.4
		wisp.local_coords = false
		wisp.process_material = _wisp_material
		wisp.draw_pass_1 = draw
		wisp.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
		wisp.top_level = true
		add_child(wisp)
		_wisps.append(wisp)
		_wisp_bones.append(bone)

	# Dense, fast, churning aura off a concentrated fist or foot: smaller,
	# brighter puffs that live briefly, so the concentration stays compact.
	_focus_material = focus_process_material()
	var focus_draw := lick_quad(Vector2(0.06, 0.26), 2.2)
	for pair: Array in FOCUS_POINTS:
		var a := skeleton.find_bone("mixamorig_" + pair[0])
		var b := skeleton.find_bone("mixamorig_" + pair[1])
		if a < 0 or b < 0:
			continue
		var wisp := GPUParticles3D.new()
		wisp.amount = 30
		wisp.lifetime = 0.65
		wisp.randomness = 0.5
		wisp.local_coords = false
		wisp.emitting = false
		wisp.process_material = _focus_material
		wisp.draw_pass_1 = focus_draw
		wisp.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
		wisp.top_level = true
		add_child(wisp)
		_focus_wisps.append(wisp)
		_focus_bones.append(PackedInt32Array([a, b]))


func _build_light() -> void:
	_light = OmniLight3D.new()
	_light.light_color = aura_color
	_light.omni_range = 4.5
	_light.omni_attenuation = 1.6
	_light.shadow_enabled = false
	_light.light_energy = 0.0
	_light.top_level = true
	add_child(_light)


func _build_burst_effects() -> void:
	# Dust thrown out along the ground in a ring.
	var ring := ParticleProcessMaterial.new()
	ring.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ring.emission_ring_axis = Vector3.UP
	ring.emission_ring_radius = 0.45
	ring.emission_ring_inner_radius = 0.3
	ring.emission_ring_height = 0.05
	ring.direction = Vector3.UP
	ring.spread = 10.0
	ring.initial_velocity_min = 0.2
	ring.initial_velocity_max = 0.8
	ring.radial_velocity_min = 4.0
	ring.radial_velocity_max = 7.5
	ring.gravity = Vector3(0, -0.6, 0)
	ring.damping_min = 4.0
	ring.damping_max = 7.0
	ring.scale_min = 1.0
	ring.scale_max = 2.2
	ring.scale_curve = curve_texture([Vector2(0, 0.4), Vector2(0.25, 1.0), Vector2(1, 1.3)])
	ring.color = dust_color
	ring.color_ramp = fade_ramp()
	_dust_ring = GPUParticles3D.new()
	_dust_ring.amount = 90
	_dust_ring.lifetime = 1.1
	_dust_ring.one_shot = true
	_dust_ring.explosiveness = 0.95
	_dust_ring.emitting = false
	_dust_ring.local_coords = false
	_dust_ring.process_material = ring
	_dust_ring.draw_pass_1 = particle_quad(0.5, 1.0, 0.0)
	_dust_ring.visibility_aabb = AABB(Vector3(-8, -1, -8), Vector3(16, 4, 16))
	_dust_ring.top_level = true
	add_child(_dust_ring)

	# Loose dust lifting off the ground while Ren is held high.
	var ground := ParticleProcessMaterial.new()
	ground.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	ground.emission_ring_axis = Vector3.UP
	ground.emission_ring_radius = 1.0
	ground.emission_ring_inner_radius = 0.35
	ground.emission_ring_height = 0.02
	ground.direction = Vector3.UP
	ground.spread = 20.0
	ground.initial_velocity_min = 0.3
	ground.initial_velocity_max = 0.9
	ground.radial_velocity_min = 0.6
	ground.radial_velocity_max = 1.6
	ground.gravity = Vector3(0, 0.4, 0)
	ground.damping_min = 1.0
	ground.damping_max = 2.0
	ground.scale_min = 0.5
	ground.scale_max = 1.2
	ground.color = Color(dust_color, dust_color.a * 0.6)
	ground.color_ramp = fade_ramp()
	ground.turbulence_enabled = true
	ground.turbulence_noise_strength = 2.0
	_ground_dust = GPUParticles3D.new()
	_ground_dust.amount = 60
	_ground_dust.lifetime = 1.4
	_ground_dust.emitting = false
	_ground_dust.local_coords = false
	_ground_dust.process_material = ground
	_ground_dust.draw_pass_1 = particle_quad(0.35, 1.0, 0.0)
	_ground_dust.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 4, 10))
	_ground_dust.top_level = true
	add_child(_ground_dust)

	# Ring of light racing out along the ground.
	_ground_ring_material = ShaderMaterial.new()
	_ground_ring_material.shader = GROUND_RING_SHADER
	_ground_ring_material.set_shader_parameter("color", aura_color)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * SHOCKWAVE_RADIUS * 2.4
	_ground_ring = MeshInstance3D.new()
	_ground_ring.name = "GroundRing"
	_ground_ring.mesh = plane
	_ground_ring.material_override = _ground_ring_material
	_ground_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_ring.visible = false
	_ground_ring.top_level = true
	add_child(_ground_ring)

	# Pressure wave.
	_shockwave_material = ShaderMaterial.new()
	_shockwave_material.shader = SHOCKWAVE_SHADER
	_shockwave_material.set_shader_parameter("tint", aura_color)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	_shockwave = MeshInstance3D.new()
	_shockwave.name = "Shockwave"
	_shockwave.mesh = sphere
	_shockwave.material_override = _shockwave_material
	_shockwave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shockwave.visible = false
	_shockwave.top_level = true
	add_child(_shockwave)


## Billboard quad for particles; colour comes from the process material.
## `wisp` 1: a lick of aura smoke (drawn out upward, frayed); 0: a round
## soft puff, for dust (see aura_wisp.gdshader).
static func particle_quad(size: float, energy: float, wisp := 1.0) -> QuadMesh:
	# (Perf) Never changed once made, so the same one is handed out again:
	# bursts and hits make these by the dozen. The cache is bounded.
	var key := Vector3(size, energy, wisp)
	var cached: QuadMesh = _shared.get(key)
	if cached:
		return cached
	var material := ShaderMaterial.new()
	material.shader = WISP_SHADER
	material.set_shader_parameter("energy", energy)
	material.set_shader_parameter("wisp", wisp)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = material
	_share(key, quad)
	return quad


## Read-only resources handed out more than once (particle_quad, the ramps,
## curve_texture): key -> resource, at most SHARED_MAX of them.
static var _shared := {}
const SHARED_MAX := 512


static func _share(key: Variant, resource: Resource) -> void:
	if _shared.size() < SHARED_MAX:
		_shared[key] = resource


## Long soft streak for a lick of aura (aura_lick.gdshader); needs a process
## material with `particle_flag_align_y` (see lick_process_material).
static func lick_quad(size: Vector2, energy: float) -> QuadMesh:
	var material := ShaderMaterial.new()
	material.shader = LICK_SHADER
	material.set_shader_parameter("energy", energy)
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = material
	return quad


## Licks peeling off a bone: few, slow, rising, stretched along their path,
## fading in and thinning away (no pop at either end).
static func lick_process_material() -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.09
	m.direction = Vector3.UP
	m.spread = 15.0
	m.initial_velocity_min = 0.25
	m.initial_velocity_max = 0.45
	m.damping_min = 0.3
	m.damping_max = 0.6
	m.gravity = Vector3(0.0, 0.8, 0.0)
	m.particle_flag_align_y = true
	m.scale_min = 0.7
	m.scale_max = 1.25
	m.scale_curve = curve_texture([Vector2(0, 0.5), Vector2(0.35, 1.0), Vector2(1, 0.75)])
	m.color_ramp = lick_ramp()
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.8
	m.turbulence_noise_scale = 3.0
	m.turbulence_noise_speed = Vector3(0.0, 0.6, 0.0)
	m.turbulence_influence_min = 0.01
	m.turbulence_influence_max = 0.03
	return m


## Dense, quick licks off a concentrated fist or foot: churning, but still
## streaks that thin away rather than puffs.
static func focus_process_material() -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.06
	m.direction = Vector3.UP
	m.spread = 60.0
	m.initial_velocity_min = 0.35
	m.initial_velocity_max = 0.8
	m.damping_min = 1.2
	m.damping_max = 2.2
	m.particle_flag_align_y = true
	m.scale_min = 0.6
	m.scale_max = 1.2
	m.scale_curve = curve_texture([Vector2(0, 0.5), Vector2(0.3, 1.0), Vector2(1, 0.5)])
	m.color_ramp = lick_ramp()
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.6
	m.turbulence_noise_scale = 1.6
	m.turbulence_noise_speed = Vector3(0.0, 1.5, 0.0)
	m.turbulence_influence_min = 0.08
	m.turbulence_influence_max = 0.2
	return m


## A lick's life: eases in, holds briefly, thins away slowly.
static func lick_ramp() -> GradientTexture1D:
	if _shared.has(&"lick_ramp"):
		return _shared[&"lick_ramp"]
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.25, Color(1, 1, 1, 1))
	gradient.add_point(0.55, Color(1, 1, 1, 0.55))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	_share(&"lick_ramp", texture)
	return texture


## Fade in quickly, hold, fade out: the usual life of a puff of aura.
static func fade_ramp() -> GradientTexture1D:
	if _shared.has(&"fade_ramp"):
		return _shared[&"fade_ramp"]
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.2, Color(1, 1, 1, 1))
	gradient.add_point(0.6, Color(1, 1, 1, 0.6))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	_share(&"fade_ramp", texture)
	return texture


static func curve_texture(points: Array) -> CurveTexture:
	var key := var_to_bytes(points)
	if _shared.has(key):
		return _shared[key]
	var curve := Curve.new()
	for p: Vector2 in points:
		curve.add_point(p)
	var texture := CurveTexture.new()
	texture.curve = curve
	_share(key, texture)
	return texture


func _make_noise() -> NoiseTexture3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.06
	noise.fractal_octaves = 3
	var texture := NoiseTexture3D.new()
	texture.width = 64
	texture.height = 64
	texture.depth = 64
	texture.seamless = true
	texture.normalize = true
	texture.noise = noise
	return texture
