class_name DivinationStation
extends Node3D
## Water divination: a stone plinth with a wooden top, a glass of water and a
## leaf floating on it. Walk up, face it and hold Ren:
##
## 1. Step in: the body walks the last half metre, faces the glass and the
##    hands come up and cup it (DivinationHands), leaning over it (a pose
##    overlay on ProceduralPose). The camera eases into a close, framed view.
## 2. Flow (~2 s): aura pours from the palms into the water.
## 3. Sign: the water answers for the user's type (see DivinationVessel). The
##    Transmuter's sign is a taste, so a finger dips, rises to the lips, and a
##    caption says what the tongue found.
## 4. Reveal: the type is brushed onto the screen in ink (CalligraphyReveal)
##    and NenController.reveal_type() is called.
## 5. Return: hands, lean and camera go back to where they were; the glass
##    settles back to plain water. It can be done again at any time and always
##    shows the current type (F2 cycles it), so every sign can be seen.
##
## Letting go of Ren, moving off or running dry before the reveal cancels it
## gracefully: everything eases back from wherever it got to. Once the name is
## being written Ren may end; the hands stay on the glass until it is done
## (walking off still ends it).
##
## Local frame: the person stands on the +Z side facing -Z; the glass is at
## the origin of the table top.

signal phase_changed(phase: int)

enum Phase { IDLE, STEP_IN, FLOW, SIGN, REVEAL, RETURN }

## Share of Ren's usual cost while the ceremony runs.
const CEREMONY_REN_COST := 0.3
const TASTE_CAPTION := "Sweet... faintly, though nothing was added to it."

@export_group("Station")
## Height of the table top (m).
@export var table_height := 0.92
## The solid part of the plinth: tall enough to block the body, low enough
## that the camera's spring arm never catches on it in the close shots.
@export var collision_height := 0.5
## Horizontal distance from the glass to where the feet stand while divining.
@export var stand_distance := 0.5
## The prompt appears within this distance of the glass (m), when facing it.
@export var prompt_radius := 1.3
## Minimum cosine between the body's facing and the direction to the glass.
@export var facing_cosine := 0.35

@export_group("Timing (s)")
@export var step_in_time := 0.85
@export var flow_time := 1.8
@export var sign_time := 3.6
@export var taste_sign_time := 4.4
@export var settle_time := 1.8

@export_group("Feel")
## How quickly the camera eases toward a framing (1/s).
@export var camera_sharpness := 2.6
@export var body_in_rate := 3.5
@export var body_out_rate := 3.0

var phase := Phase.IDLE
var phase_time := 0.0
var vessel: DivinationVessel
var overlay: DivinationOverlay
## The type whose sign is showing (fixed when the ceremony starts).
var shown_type := 0
## True if the last ceremony was cancelled before its reveal.
var cancelled := false
## Story mode: the glass only answers when the mentor has brought you to it
## (StoryDirector sets this). Free training leaves it false.
var story_locked := false

var _player: Player
var _nen: NenController
var _hands: DivinationHands
var _body := 0.0
var _hands_weight := 0.0
var _overlay_added := false
var _needs_release := false
var _prompt := 0.0
var _vignette := 0.0
var _settling := false
var _start_position := Vector3.ZERO
var _start_facing := 0.0
var _step_length := 0.0
var _taste_dipped := false
var _taste_captioned := false
var _droplet: MeshInstance3D
# Camera: what it was before, what it is now while we drive it.
var _camera_driven := false
var _camera_saved := {}
var _camera_now := {}


func _ready() -> void:
	process_priority = -10
	_build_plinth()
	vessel = DivinationVessel.new()
	vessel.name = "Vessel"
	vessel.position = Vector3(0, table_height, 0)
	add_child(vessel)
	overlay = DivinationOverlay.new()
	overlay.name = "Overlay"
	add_child(overlay)
	_build_droplet()


func _exit_tree() -> void:
	if _nen and is_instance_valid(_nen):
		_nen.aura.ren_cost_scale = 1.0
	_release_body()
	_restore_camera_now()


# --- Queries -------------------------------------------------------------------

## World position of the glass's centre (the part the hands hold).
func glass_centre() -> Vector3:
	return vessel.global_position + Vector3.UP * 0.07


## Where the feet stand while divining.
func stand_point() -> Vector3:
	return global_transform * Vector3(0, 0, stand_distance)


## Direction from the person to the glass, horizontal.
func away_direction() -> Vector3:
	return -global_basis.z.normalized()


func is_busy() -> bool:
	return phase != Phase.IDLE


func in_reach() -> bool:
	if not _find_player():
		return false
	var to_glass := vessel.global_position - _player.global_position
	to_glass.y = 0.0
	if to_glass.length() > prompt_radius or to_glass.length() < 0.05:
		return false
	var facing := _player.visual.global_basis.z
	facing.y = 0.0
	return facing.normalized().dot(to_glass.normalized()) > facing_cosine


# --- Frame ----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not _find_player():
		return
	var aura := _nen.aura
	# A steady Ren poured into a glass, not pushed outward: it costs far less.
	var ceremony := phase in [Phase.STEP_IN, Phase.FLOW, Phase.SIGN, Phase.REVEAL]
	aura.ren_cost_scale = CEREMONY_REN_COST if ceremony else 1.0
	var aura_visual := _player.get_node_or_null(^"AuraVisual")
	if aura_visual and "calm" in aura_visual:
		aura_visual.calm = 1.0 if ceremony else 0.0
	var in_ren := aura.mode == AuraState.Mode.REN and not aura.is_exhausted
	if not in_ren:
		_needs_release = false
	phase_time += delta

	match phase:
		Phase.IDLE:
			if in_ren and not _needs_release and not story_locked and in_reach() and _player.is_on_floor():
				_begin()
		Phase.STEP_IN, Phase.FLOW, Phase.SIGN:
			if not in_ren or _player.move_input.length() > 0.25 or not _player.is_on_floor():
				_cancel()
			else:
				_hold_player(delta)
				_advance()
		Phase.REVEAL:
			# The answer is given: Ren may end now. Only walking off breaks the moment.
			if _player.move_input.length() > 0.25 or not _player.is_on_floor():
				_set_phase(Phase.RETURN)
			else:
				_hold_player(delta)
				if not overlay.reveal.is_playing() or phase_time > overlay.reveal.duration():
					_set_phase(Phase.RETURN)
		Phase.RETURN:
			if _body < 0.01 and _hands_weight < 0.01 and not _camera_driven:
				_set_phase(Phase.IDLE)


func _process(delta: float) -> void:
	if not _find_player():
		return
	var ceremony := phase in [Phase.STEP_IN, Phase.FLOW, Phase.SIGN, Phase.REVEAL]
	_ease_body(delta, ceremony)
	_update_vessel(delta)
	_update_taste(delta)
	_update_camera(delta, ceremony)
	var show_prompt := phase == Phase.IDLE and not story_locked and in_reach() and not _nen.aura.is_exhausted \
		and not overlay.reveal.is_playing() and vessel.sign_type < 0
	_prompt = lerpf(_prompt, 1.0 if show_prompt else 0.0, 1.0 - exp(-(8.0 if show_prompt else 12.0) * delta))
	overlay.prompt = _prompt
	overlay.prompt_anchor = glass_centre() + Vector3.UP * 0.1
	_vignette = lerpf(_vignette, 0.75 if ceremony else 0.0, 1.0 - exp(-(2.0 if ceremony else 3.0) * delta))
	overlay.vignette = _vignette


# --- Phases ---------------------------------------------------------------------

func _begin() -> void:
	shown_type = _nen.nen_type
	cancelled = false
	_needs_release = true
	_taste_dipped = false
	_taste_captioned = false
	# A new ceremony on a glass still settling: finish the settle at once.
	vessel.sign_type = -1
	vessel.settle = 1.0
	_settling = false
	_start_position = _player.global_position
	_start_facing = _player.visual.rotation.y
	var stand := stand_point()
	_step_length = Vector2(stand.x - _start_position.x, stand.z - _start_position.z).length()
	_attach_body()
	_capture_camera()
	_set_phase(Phase.STEP_IN)


func _advance() -> void:
	match phase:
		Phase.STEP_IN:
			if phase_time >= step_in_time:
				_set_phase(Phase.FLOW)
		Phase.FLOW:
			if phase_time >= flow_time:
				vessel.sign_type = shown_type
				vessel.sign_time = 0.0
				vessel.settle = 0.0
				_set_phase(Phase.SIGN)
		Phase.SIGN:
			if phase_time >= _sign_duration():
				overlay.play_reveal(shown_type)
				_nen.reveal_type()
				_set_phase(Phase.REVEAL)


func _cancel() -> void:
	cancelled = true
	_set_phase(Phase.RETURN)


func _set_phase(next: Phase) -> void:
	if next == Phase.RETURN and vessel.sign_type >= 0:
		_settling = true
	phase = next
	phase_time = 0.0
	phase_changed.emit(next)


func _sign_duration() -> float:
	return taste_sign_time if shown_type == NenType.Type.TRANSMUTER else sign_time


# --- Body -----------------------------------------------------------------------

func _attach_body() -> void:
	if not _overlay_added:
		_player.animator.pose.add_overlay(_pose_overlay)
		_overlay_added = true
	if _hands == null or not is_instance_valid(_hands):
		_hands = DivinationHands.new()
		_hands.name = "DivinationHands"
		_hands.influence = 0.0
		_player.animator.pose.get_skeleton().add_child(_hands)
	_hands.active = true


func _release_body() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _overlay_added:
		_player.animator.pose.remove_overlay(_pose_overlay)
		_overlay_added = false
	if _hands != null and is_instance_valid(_hands):
		_hands.active = false
		_hands.influence = 0.0


## Walks the last steps to the glass, then keeps the feet planted there.
func _hold_player(delta: float) -> void:
	var stand := stand_point()
	var to_glass := vessel.global_position - stand
	var face := atan2(to_glass.x, to_glass.z)
	if phase == Phase.STEP_IN:
		var k := _smooth(clampf(phase_time / (step_in_time * 0.8), 0.0, 1.0))
		var target := _start_position.lerp(stand, k)
		target.y = _player.global_position.y
		_player.global_position = target
		_player.face(lerp_angle(_start_facing, face, _smooth(clampf(phase_time / (step_in_time * 0.6), 0.0, 1.0))))
	else:
		var hold := Vector3(stand.x, _player.global_position.y, stand.z)
		_player.global_position = _player.global_position.lerp(hold, 1.0 - exp(-10.0 * delta))
		_player.face(face)
	_player.velocity = Vector3(0, _player.velocity.y, 0)


func _ease_body(delta: float, ceremony: bool) -> void:
	var rate := body_in_rate if ceremony else body_out_rate
	_body = lerpf(_body, 1.0 if ceremony else 0.0, 1.0 - exp(-rate * delta))
	# The hands follow the step: they come up once the body is nearly there.
	var hands_target := 0.0
	if ceremony and not (phase == Phase.STEP_IN and phase_time < step_in_time * 0.3):
		hands_target = 1.0
	_hands_weight = lerpf(_hands_weight, hands_target, 1.0 - exp(-(4.0 if hands_target > 0.5 else 3.5) * delta))
	if not ceremony and _body < 0.01 and _hands_weight < 0.01:
		_body = 0.0
		_hands_weight = 0.0
		_release_body()
		return
	if _hands != null and is_instance_valid(_hands):
		_hands.influence = _smooth(_hands_weight)
		_hands.glass_centre = glass_centre()
		_hands.glass_radius = DivinationVessel.outer_radius(0.07)
		_hands.glass_away = away_direction()
		_hands.grip = _flow_amount()
		# Once the water starts to answer, the hands ease off the glass.
		var open := 0.0
		if phase == Phase.SIGN:
			open = _smooth(_window(phase_time, 0.0, 1.2))
		elif phase == Phase.REVEAL:
			open = 1.0
		_hands.open_hands = lerpf(_hands.open_hands, open, 1.0 - exp(-4.0 * get_process_delta_time()))


## Pose overlay: lean over the glass and look into it; small steps while
## walking in; the head lifts a little to taste.
func _pose_overlay(pose: ProceduralPose, _delta: float) -> void:
	var w := _smooth(_body)
	if w < 0.001:
		return
	var taste := _taste_lift()
	pose.add_rotation("Spine", Vector3.RIGHT, 7.0 * w)
	pose.add_rotation("Spine1", Vector3.RIGHT, 7.0 * w - 3.0 * taste)
	pose.add_rotation("Spine2", Vector3.RIGHT, 5.0 * w - 3.0 * taste)
	pose.add_rotation("Neck", Vector3.RIGHT, 16.0 * w - 10.0 * taste)
	pose.add_rotation("Head", Vector3.RIGHT, 12.0 * w - 8.0 * taste)
	# Shoulders roll forward a touch as the arms reach.
	pose.add_rotation("LeftShoulder", Vector3.UP, -6.0 * w)
	pose.add_rotation("RightShoulder", Vector3.UP, 6.0 * w)
	if phase == Phase.STEP_IN and _step_length > 0.05:
		var amount := clampf(_step_length / 0.6, 0.3, 1.0)
		var p := phase_time / (step_in_time * 0.8)
		for side in 2:
			var s := sin(PI * clampf((p - 0.45 * side) / 0.55, 0.0, 1.0)) * amount
			var leg := "Left" if side == 0 else "Right"
			pose.add_rotation(leg + "UpLeg", Vector3.RIGHT, -24.0 * s)
			pose.add_rotation(leg + "Leg", Vector3.RIGHT, 42.0 * s)
			pose.add_rotation(leg + "Foot", Vector3.RIGHT, -12.0 * s)


# --- Transmuter: tasting --------------------------------------------------------

## 0..1: how far the head has tipped up to taste.
func _taste_lift() -> float:
	if not _tasting():
		return 0.0
	var t := phase_time
	return _smooth(_window(t, 1.6, 2.4)) * (1.0 - _smooth(_window(t, 3.4, 4.2)))


func _tasting() -> bool:
	return phase == Phase.SIGN and shown_type == NenType.Type.TRANSMUTER


func _update_taste(_delta: float) -> void:
	if _hands == null or not is_instance_valid(_hands):
		_droplet.visible = false
		return
	if not _tasting():
		_hands.override_weight[1] = lerpf(_hands.override_weight[1], 0.0, 0.2)
		_droplet.visible = false
		return
	var t := phase_time
	var away := away_direction()
	var left := Vector3.UP.cross(away).normalized()
	var reach := 0.178
	# Fingertip just in the water, the hand pointing down into the glass.
	var surface := vessel.surface_world() + left * -0.008 + away * 0.004
	var dip_fingers := (away * 0.3 + Vector3.DOWN).normalized()
	var dip_tip := surface + Vector3.DOWN * 0.006 * _smooth(_window(t, 1.05, 1.3))
	# Fingertip at the lips, the finger pointing back toward the mouth.
	var lips_fingers := (Vector3.UP * 0.45 - away).normalized()
	var lips_tip := _hands.mouth + away * 0.012
	var to_lips := _smooth(_window(t, 1.55, 2.4))
	var tip := dip_tip.lerp(lips_tip, to_lips)
	# Arc outward on the way up so the hand doesn't cut through the glass.
	tip += (away * 0.05 + Vector3.UP * 0.03) * sin(PI * to_lips)
	var fingers := dip_fingers.slerp(lips_fingers, to_lips).normalized()
	var palm := left.lerp((left * 0.6 + Vector3.DOWN * 0.4).normalized(), to_lips).normalized()
	_hands.override_wrist[1] = tip - fingers * reach
	_hands.override_fingers[1] = fingers
	_hands.override_palm[1] = palm
	_hands.override_pole[1] = (-left * 0.8 + Vector3.DOWN * 0.7 + away * 0.2 * to_lips).normalized()
	_hands.override_point[1] = 1.0
	_hands.override_weight[1] = _smooth(_window(t, 0.55, 1.15)) * (1.0 - _smooth(_window(t, 3.5, 4.3)))
	if not _taste_dipped and t >= 1.3:
		_taste_dipped = true
		vessel.dip(surface)
	if t >= 2.4 and not _taste_captioned:
		_taste_captioned = true
		overlay.show_caption(TASTE_CAPTION, 4.2)
	# A bead of water on the fingertip from the dip until it reaches the lips.
	_droplet.visible = t > 1.35 and t < 2.35
	if _droplet.visible:
		_droplet.global_position = _hands.fingertips[1] + Vector3.DOWN * 0.003


# --- Vessel ---------------------------------------------------------------------

func _flow_amount() -> float:
	match phase:
		Phase.STEP_IN:
			return 0.0
		Phase.FLOW:
			return _smooth(_window(phase_time, 0.0, 0.7))
		Phase.SIGN:
			return lerpf(1.0, 0.45, _smooth(_window(phase_time, 0.0, 1.5)))
		Phase.REVEAL:
			return lerpf(0.45, 0.2, _smooth(_window(phase_time, 0.0, 1.0)))
	return 0.0


func _update_vessel(delta: float) -> void:
	vessel.flow = lerpf(vessel.flow, _flow_amount(), 1.0 - exp(-6.0 * delta))
	if vessel.sign_type >= 0 and not _settling:
		vessel.sign_time += delta
	if _settling:
		vessel.settle = minf(vessel.settle + delta / settle_time, 1.0)
		if vessel.settle >= 1.0:
			vessel.sign_type = -1
			_settling = false
	var hands_on := _hands != null and is_instance_valid(_hands) and _hands.ready_pose and _hands_weight > 0.6
	for side in 2:
		vessel.palms[side] = _hands.palms[side] if hands_on and _hands.override_weight[side] < 0.5 else Vector3.ZERO


# --- Camera ---------------------------------------------------------------------

func _capture_camera() -> void:
	var rig := _player.camera_rig
	if not _camera_driven:
		_camera_saved = {"yaw": rig.yaw, "pitch": rig.pitch, "distance": rig.distance, "height": rig.height_offset}
		_camera_now = _camera_saved.duplicate()
	_camera_driven = true


## The framing for the current moment: [yaw offset from looking back across
## the table (deg), pitch (deg), distance, how far (m) the glass sits below
## the centre of the frame]. The rig orbits the player, so the pivot height
## is solved to put the glass where the shot wants it.
func _shot() -> Array:
	if phase == Phase.STEP_IN or phase == Phase.FLOW:
		return [30.0, -14.0, 1.6, 0.1]
	match shown_type:
		NenType.Type.ENHANCER:
			return [16.0, -24.0, 0.95, 0.0]
		NenType.Type.TRANSMUTER:
			return [30.0, -4.0, 1.3, 0.26]
		NenType.Type.EMITTER:
			return [26.0, -12.0, 0.95, 0.0]
		NenType.Type.CONJURER:
			return [14.0, -20.0, 0.9, 0.0]
		NenType.Type.MANIPULATOR:
			return [8.0, -40.0, 0.9, 0.0]
		NenType.Type.SPECIALIST:
			return [34.0, -4.0, 1.25, -0.09]
	return [30.0, -14.0, 1.6, 0.1]


func _update_camera(delta: float, ceremony: bool) -> void:
	if not _camera_driven:
		return
	var rig := _player.camera_rig
	var target: Dictionary
	if ceremony:
		var shot := _shot()
		var offset := deg_to_rad(shot[0])
		var dir := global_basis * Vector3(sin(offset), 0, -cos(offset))
		var pitch := deg_to_rad(shot[1])
		# Pivot height that puts the glass on the view axis (plus the bias).
		var glass_y := glass_centre().y - _player.global_position.y
		var along := stand_distance * cos(offset)
		var height: float = glass_y - along * tan(-pitch) + float(shot[3])
		target = {"yaw": atan2(dir.x, dir.z), "pitch": pitch, "distance": shot[2], "height": height}
		if phase == Phase.REVEAL:
			# A slow push in while the name is written.
			target.distance = shot[2] * (1.0 - 0.06 * _smooth(_window(phase_time, 0.0, 4.0)))
	else:
		target = _camera_saved
	var k := 1.0 - exp(-camera_sharpness * delta)
	_camera_now.yaw = lerp_angle(_camera_now.yaw, target.yaw, k)
	for key: String in ["pitch", "distance", "height"]:
		_camera_now[key] = lerpf(_camera_now[key], target[key], k)
	rig.set_view(_camera_now.yaw, _camera_now.pitch)
	rig.distance = _camera_now.distance
	rig.height_offset = _camera_now.height
	if not ceremony:
		var close := absf(angle_difference(_camera_now.yaw, target.yaw)) < 0.01 and absf(_camera_now.pitch - target.pitch) < 0.01 \
			and absf(_camera_now.distance - target.distance) < 0.02 and absf(_camera_now.height - target.height) < 0.01
		if close:
			_restore_camera_now()


func _restore_camera_now() -> void:
	if not _camera_driven or _player == null or not is_instance_valid(_player):
		_camera_driven = false
		return
	var rig := _player.camera_rig
	rig.set_view(_camera_saved.yaw, _camera_saved.pitch)
	rig.distance = _camera_saved.distance
	rig.height_offset = _camera_saved.height
	_camera_driven = false


# --- Construction ---------------------------------------------------------------

func _build_plinth() -> void:
	var stone := _stone_material()
	var base_h := 0.07
	var capital_h := 0.05
	var top_h := 0.035
	var column_h := table_height - base_h - capital_h - top_h
	_box(Vector3(0.42, base_h, 0.42), Vector3(0, base_h * 0.5, 0), stone)
	_box(Vector3(0.36, 0.02, 0.36), Vector3(0, base_h + 0.01, 0), stone)
	var column := CylinderMesh.new()
	column.top_radius = 0.135
	column.bottom_radius = 0.155
	column.height = column_h
	column.radial_segments = 4
	column.rings = 1
	var column_instance := MeshInstance3D.new()
	column_instance.mesh = column
	column_instance.material_override = stone
	column_instance.position = Vector3(0, base_h + column_h * 0.5, 0)
	column_instance.rotation.y = PI * 0.25
	add_child(column_instance)
	_box(Vector3(0.33, capital_h, 0.33), Vector3(0, table_height - top_h - capital_h * 0.5, 0), stone)
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://shaders/divination_wood.gdshader")
	_box(Vector3(0.42, top_h, 0.42), Vector3(0, table_height - top_h * 0.5, 0), wood)

	# Collision: just the lower column, so the plinth never snags the body
	# and the camera's spring arm can pass over the table top.
	var body := StaticBody3D.new()
	body.name = "Collision"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.26, collision_height, 0.26)
	shape.shape = box
	shape.position = Vector3(0, collision_height * 0.5, 0)
	body.add_child(shape)
	add_child(body)


func _box(size: Vector3, centre: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = centre
	add_child(instance)


func _stone_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_octaves = 5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.27, 0.27, 0.28))
	ramp.set_color(1, Color(0.47, 0.46, 0.44))
	var albedo := NoiseTexture2D.new()
	albedo.noise = noise
	albedo.color_ramp = ramp
	albedo.seamless = true
	var bump := NoiseTexture2D.new()
	bump.noise = noise
	bump.as_normal_map = true
	bump.bump_strength = 4.0
	bump.seamless = true
	var material := StandardMaterial3D.new()
	material.albedo_texture = albedo
	material.normal_enabled = true
	material.normal_texture = bump
	material.normal_scale = 0.6
	material.roughness = 0.9
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(2.2, 2.2, 2.2)
	return material


func _build_droplet() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.0035
	sphere.height = 0.0075
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.85, 0.93, 1.0, 0.35)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.02
	material.metallic_specular = 0.9
	material.rim_enabled = true
	material.rim = 0.8
	_droplet = MeshInstance3D.new()
	_droplet.mesh = sphere
	_droplet.material_override = material
	_droplet.visible = false
	_droplet.top_level = true
	add_child(_droplet)


# --- Helpers ---------------------------------------------------------------------

func _find_player() -> bool:
	if _player != null and is_instance_valid(_player):
		return _nen != null
	_player = get_tree().get_first_node_in_group("player") as Player
	if _player == null or _player.nen == null or _player.nen.aura == null:
		_player = null
		return false
	_nen = _player.nen
	return true


static func _window(t: float, from: float, to: float) -> float:
	return clampf((t - from) / maxf(to - from, 0.0001), 0.0, 1.0)


static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
