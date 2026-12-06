class_name SlipFuda
extends Node3D
## One paper slip as the world shows it: a small washi fuda with its kanji
## brushed in ink on both faces, a vermilion border, a faint wreath of white
## aura smoke curling off it (the island's Hatsu still lives in the paper)
## and a soft glow behind it in its rarity's colour.
##
## It hovers and turns slowly while waiting. `presence` 0..1 fades all of it
## (an In-hidden slip is condensed by Gyo through this). `fly_to(target)`
## sends it into a hand: it lifts, spins edge-on and streaks over in an arc,
## shrinking, then frees itself. `dissolve()` frays the paper away into smoke
## (a slip lost, a beast's slip the island would not make).
##
## Cost (SlipFx.detail): Low = paper, ink and one smoke wreath; Medium adds
## the glow; High adds wisps; Ultra a small light for rare slips.

signal arrived

const SIZE := Vector2(0.13, 0.34)
const HOVER := 0.06
const TURN_SPEED := 0.5
const FLY_TIME := 0.55

var kanji := "札"
var rarity := 0
## 0..1 how present the slip is (In reveal, fades).
var presence := 1.0:
	set(value):
		presence = clampf(value, 0.0, 1.0)
		_apply_presence()
## False: it lies still (buried, in a chest, settled on the ground).
var hovering := true

var _paper_mat: ShaderMaterial
var _smoke_mat: ShaderMaterial
var _glow_mat: ShaderMaterial
var _labels: Array[Label3D] = []
var _stamp: MeshInstance3D
var _pivot: Node3D
var _smoke: MeshInstance3D
var _glow: MeshInstance3D
var _wisps: GPUParticles3D
var _light: OmniLight3D
var _time := 0.0
var _seed := 0.0
var _burn := 0.0
var _burning := false
var _flying := false
var _fly_from := Vector3.ZERO
var _fly_target: Node3D
var _fly_offset := Vector3.ZERO
var _fly_t := 0.0


## A slip with `kanji` at `rarity`, ready to add to the tree.
static func make(kanji_: String, rarity_: int) -> SlipFuda:
	var f := SlipFuda.new()
	f.kanji = kanji_ if not kanji_.is_empty() else "札"
	f.rarity = rarity_
	return f


func _ready() -> void:
	_seed = randf()
	_time = _seed * 10.0
	_build()
	_apply_presence()


func _build() -> void:
	var detail := SlipFx.detail()
	var glow_color := SlipFx.rarity_color(rarity)
	_pivot = Node3D.new()
	add_child(_pivot)
	_paper_mat = SlipFx.material(&"paper")
	_paper_mat.set_shader_parameter(&"glow_color", glow_color)
	_paper_mat.set_shader_parameter(&"glow", 0.25 + 0.35 * rarity)
	var quad := QuadMesh.new()
	quad.size = SIZE
	var paper := MeshInstance3D.new()
	paper.mesh = quad
	paper.material_override = _paper_mat
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(paper)
	for side in 2:
		var label := Label3D.new()
		label.text = kanji
		label.font = UiStyle.kanji_font()
		label.font_size = 96 if kanji.length() == 1 else 64
		label.pixel_size = 0.0009
		label.modulate = SlipFx.INK
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.render_priority = 2
		label.alpha_cut = Label3D.ALPHA_CUT_DISABLED
		label.position = Vector3(0, 0.02, 0.002 if side == 0 else -0.002)
		label.rotation.y = 0.0 if side == 0 else PI
		if kanji.length() > 1:
			# Two characters run top to bottom, as a fuda is written.
			label.text = "\n".join(kanji.split(""))
			label.line_spacing = -8.0
		_pivot.add_child(label)
		_labels.append(label)
	# A small red seal stamp under the kanji, on the front.
	var stamp := MeshInstance3D.new()
	var stamp_quad := QuadMesh.new()
	stamp_quad.size = Vector2(0.03, 0.03)
	stamp.mesh = stamp_quad
	var stamp_mat := StandardMaterial3D.new()
	stamp_mat.albedo_color = SlipFx.SEAL_RED
	stamp_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	stamp_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	stamp.material_override = stamp_mat
	stamp.position = Vector3(0, -0.12, 0.0025)
	stamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(stamp)
	stamp.set_meta(&"mat", stamp_mat)
	_stamp = stamp

	_smoke_mat = SlipFx.material(&"smoke")
	_smoke_mat.set_shader_parameter(&"seed", _seed)
	_smoke_mat.set_shader_parameter(&"strength", 0.32)
	_smoke = SlipFx.billboard(_smoke_mat, Vector2(0.36, 0.62))
	_smoke.position = Vector3(0, 0.12, 0)
	add_child(_smoke)
	if detail >= GraphicsQuality.MEDIUM:
		_glow_mat = SlipFx.material(&"glow")
		_glow_mat.set_shader_parameter(&"color", glow_color)
		_glow = SlipFx.billboard(_glow_mat, Vector2.ONE * (0.55 + 0.15 * rarity))
		add_child(_glow)
	if detail >= GraphicsQuality.HIGH:
		_wisps = SlipFx.wisps(self, Vector3(0.05, 0.12, 0.02), 4 + rarity * 2, 0.12)
	if detail >= GraphicsQuality.ULTRA and rarity >= 2:
		_light = OmniLight3D.new()
		_light.light_color = glow_color
		_light.light_energy = 0.35 * rarity
		_light.omni_range = 1.6
		_light.shadow_enabled = false
		add_child(_light)



func _process(delta: float) -> void:
	_time += delta
	if _flying:
		_step_flight(delta)
		return
	if _burning:
		_burn = minf(1.2, _burn + delta * 1.4)
		_paper_mat.set_shader_parameter(&"burn", _burn)
		_smoke_mat.set_shader_parameter(&"strength", 0.32 + 0.5 * sin(minf(_burn, 1.0) * PI))
		_apply_presence()
		if _burn >= 1.2:
			queue_free()
		return
	if hovering:
		_pivot.position.y = sin(_time * 1.3) * HOVER
		_pivot.rotation.y += TURN_SPEED * delta
		_pivot.rotation.z = sin(_time * 0.9) * 0.08
	if _glow_mat:
		_glow_mat.set_shader_parameter(&"strength", presence * (0.45 + 0.12 * sin(_time * 2.1)) * (0.7 + 0.25 * rarity))


func _apply_presence() -> void:
	if _paper_mat == null:
		return
	var a := presence * (1.0 - clampf(_burn, 0.0, 1.0) * 0.6)
	_paper_mat.set_shader_parameter(&"presence", presence)
	for label in _labels:
		if label:
			label.modulate.a = a
	if _stamp:
		(_stamp.get_meta(&"mat") as StandardMaterial3D).albedo_color.a = a * 0.9
	if not _burning:
		_smoke_mat.set_shader_parameter(&"strength", 0.32 * presence)
	if _glow_mat:
		_glow_mat.set_shader_parameter(&"strength", presence * 0.5)
	if _wisps:
		_wisps.emitting = presence > 0.3
	if _light:
		_light.light_energy = 0.35 * rarity * presence
	visible = presence > 0.001


## Sends the slip into `target`'s hand (offset from its origin), then frees it.
func fly_to(target: Node3D, offset := Vector3(0, 1.1, 0)) -> void:
	if target == null or not is_instance_valid(target):
		dissolve()
		return
	_flying = true
	_fly_t = 0.0
	_fly_from = global_position
	_fly_target = target
	_fly_offset = offset
	top_level = true
	global_position = _fly_from


func _step_flight(delta: float) -> void:
	_fly_t = minf(1.0, _fly_t + delta / FLY_TIME)
	var goal := _fly_from
	if is_instance_valid(_fly_target):
		goal = _fly_target.global_position + _fly_offset
	# Lift first, then streak into the hand along an arc.
	var e := UiStyle.smooth(_fly_t)
	var arc := sin(_fly_t * PI) * 0.6
	global_position = _fly_from.lerp(goal, e) + Vector3.UP * arc
	_pivot.rotation.y += delta * 14.0 * (1.0 - _fly_t * 0.5)
	scale = Vector3.ONE * lerpf(1.0, 0.35, e)
	presence = 1.0 - smoothstep(0.75, 1.0, _fly_t)
	if _fly_t >= 1.0:
		_flying = false
		arrived.emit()
		queue_free()


## Frays away into smoke, then frees itself.
func dissolve() -> void:
	if _burning:
		return
	_burning = true
	hovering = false
