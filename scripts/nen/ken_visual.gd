class_name KenVisual
extends Node3D
## The look, feel and sound of Ken around the AuraVisual's shroud (which
## itself turns dense and steady, see AuraVisual._ken_hold).
##
## - Settling in: instead of Ren's outward burst, a ring of light closes in
##   along the ground to the feet, the shroud swells once and pulls tight,
##   the camera draws in a touch. A low gathering sound under it.
## - The stance (a ProceduralPose overlay, on top of the Ren stance that
##   PlayerCombat asks for in Ken): grounded and a little lower, feet set
##   wider, chest set and shoulders down, chin tucked: the breath held.
## - Fatigue: as the endurance runs out the stance trembles (PlayerCombat)
##   and the breath breaks through in uneven heaves; when Ken gives out the
##   body sags for a moment with a ragged release.

const GROUND_RING_SHADER := preload("res://shaders/ground_ring.gdshader")
const SETTLE_TIME := 0.55
const RING_RADIUS := 1.7

## Set by AuraVisual before add_child.
var visual: AuraVisual

var _ring: MeshInstance3D
var _ring_material: ShaderMaterial
var _settle := -1.0
var _weight := 0.0
var _sag := 0.0
var _time := 0.0
var _overlay := Callable(self, "_pose_layer")
var _overlay_on := false


func _ready() -> void:
	_ring_material = ShaderMaterial.new()
	_ring_material.shader = GROUND_RING_SHADER
	_ring_material.set_shader_parameter("color", visual.aura_color)
	_ring_material.set_shader_parameter("width", 0.06)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * RING_RADIUS * 2.0
	_ring = MeshInstance3D.new()
	_ring.name = "KenRing"
	_ring.mesh = plane
	_ring.material_override = _ring_material
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	_ring.visible = false
	add_child(_ring)
	visual.nen.ken_changed.connect(_on_ken_changed)
	visual.nen.ken_broke.connect(_on_ken_broke)


func _process(delta: float) -> void:
	_time += delta
	var aura := visual.nen.aura
	_weight = lerpf(_weight, 1.0 if aura.ken else 0.0, 1.0 - exp(-(6.0 if aura.ken else 4.0) * delta))
	_sag = maxf(0.0, _sag - delta * 1.4)
	_set_overlay(_weight > 0.01 or _sag > 0.0)
	if _settle >= 0.0:
		_settle += delta
		var t := clampf(_settle / SETTLE_TIME, 0.0, 1.0)
		_ring.visible = t < 1.0
		_ring.global_position = visual.player.global_position + Vector3.UP * 0.03
		# Closing in: the ring shrinks to the feet, brightest as it arrives.
		_ring_material.set_shader_parameter("progress", lerpf(0.95, 0.12, 1.0 - pow(1.0 - t, 2.0)))
		_ring_material.set_shader_parameter("energy", 2.2 * (1.0 - smoothstep(0.75, 1.0, t)))
		if t >= 1.0:
			_settle = -1.0


func _on_ken_changed(on: bool) -> void:
	var player := visual.player
	if on:
		_settle = 0.0
		visual._burst_boost = maxf(visual._burst_boost, 0.55)
		player.camera_rig.kick_fov(-2.5)
		player.camera_rig.add_trauma(0.08)
		NenSfx.play(&"leak_gather", player, -6.0, 0.72)
		NenSfx.play(&"surge_on", player, -10.0, 0.7)
	elif not visual.nen.aura.is_exhausted:
		NenSfx.play(&"ren_release", player, -7.0, 0.82)


func _on_ken_broke() -> void:
	_sag = 1.0
	visual.player.camera_rig.add_trauma(0.14)
	NenSfx.play(&"exhaust", visual.player, -9.0, 1.15)


func _set_overlay(on: bool) -> void:
	if on == _overlay_on:
		return
	var pose := visual.player.animator.pose if visual.player.animator else null
	if pose == null:
		return
	_overlay_on = on
	if on:
		pose.add_overlay(_overlay)
	else:
		pose.remove_overlay(_overlay)


## Skeleton space: +X the character's left, +Y up, +Z forward.
func _pose_layer(pose: ProceduralPose, _delta: float) -> void:
	var w := _weight
	var aura := visual.nen.aura
	var tired := smoothstep(0.6, 1.0, aura.ken_fatigue) * w
	# The held breath gives: uneven heaves through the chest near the end.
	var heave := tired * maxf(0.0, sin(_time * 3.4) * sin(_time * 1.3 + 0.6)) * 5.0
	# Chest set, shoulders pressed down, chin in.
	pose.add_rotation("Spine1", Vector3.RIGHT, -2.5 * w + heave * 0.4)
	pose.add_rotation("Spine2", Vector3.RIGHT, -2.0 * w - heave)
	pose.add_rotation("Neck", Vector3.RIGHT, 4.0 * w + 4.0 * _sag)
	pose.add_rotation("Head", Vector3.RIGHT, 2.0 * w)
	pose.add_rotation("LeftShoulder", Vector3.BACK, 3.5 * w + heave * 0.3)
	pose.add_rotation("RightShoulder", Vector3.BACK, -3.5 * w - heave * 0.3)
	# Feet set wider and the weight sunk.
	for side in 2:
		var out := 1.0 if side == 0 else -1.0
		var prefix := "Left" if side == 0 else "Right"
		pose.add_rotation(prefix + "UpLeg", Vector3.BACK, 4.0 * w * out)
		pose.add_rotation(prefix + "Foot", Vector3.BACK, -4.0 * w * out)
	pose.add_crouch(5.0 * w + 10.0 * _sag)
	# Giving out: a slump forward for a breath.
	pose.add_rotation("Spine", Vector3.RIGHT, 9.0 * _sag)
	pose.add_rotation("Spine1", Vector3.RIGHT, 6.0 * _sag)
