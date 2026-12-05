class_name StrikeTrail
extends MeshInstance3D
## A brief white aura smear behind a fast limb: the fist of a cross, the shin
## of a roundhouse. Aura is white smoke, so the trail is a soft ribbon torn
## off the limb that thins and fades in a fraction of a second, not a hard
## blade. It sits on the ProceduralPose (which creates it), so the player,
## remote puppets, Tsumugi, the wanderers and Oboro all get it.
##
## Every frame it reads the limb points the pose recorded (fists, and for the
## legs the toe and mid-shin) and, for the limb the current strike throws,
## adds a sample when the limb moves fast relative to the body. Samples age
## out over LIFETIME; the ribbon is rebuilt from them each frame.
##
## Strength: subtle on lights, fuller on heavies and kicks, thickest with Ko
## or Ryu packed into the limb (ProceduralPose.strike_ko, the Ko punch's
## charge, and `ProceduralPose.limb_aura` when a writer sets it from the live
## AuraFlow densities). Off on Low effects quality; fewer samples on Medium.

const SHADER := preload("res://shaders/strike_trail.gdshader")
## Seconds a sample lives.
const LIFETIME := 0.2
## Limb speed (m/s, relative to the body) below which nothing is drawn.
const MIN_SPEED := 2.2
## Speed (m/s) at which the trail reaches its full strength.
const FULL_SPEED := 7.0
## Ribbon half-width (m) for a fist at strength 1; a shin smear spans the shin.
const FIST_WIDTH := 0.05
## Samples per limb kept at most (High); Medium keeps half.
const MAX_SAMPLES := 14

## The pose whose limbs it follows (the parent).
var pose: ProceduralPose
## Seconds the pre-warm triangle stays drawn (compiles the material early).
var _warm := 3
## Per limb (0 left fist, 1 right fist, 2 left leg, 3 right leg): samples as
## [a: Vector3, b: Vector3, age: float, strength: float]; a/b are the two
## edges of the ribbon (fists: both at the knuckles, spread at build time).
var _trails: Array = [[], [], [], []]
var _last: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _has_last := false
var _last_root := Vector3.ZERO
var _mesh := ImmediateMesh.new()
var _quality := 2
var _quality_check := 0.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material_override = material
	_quality = GraphicsQuality.level(&"effects")


func _process(delta: float) -> void:
	_quality_check -= delta
	if _quality_check <= 0.0:
		_quality_check = 1.0
		_quality = GraphicsQuality.level(&"effects")
	if pose == null or not is_instance_valid(pose):
		queue_free()
		return
	var skeleton := pose.get_skeleton()
	if skeleton == null or not pose.fists_ready or _quality <= GraphicsQuality.LOW:
		_clear()
		return
	global_transform = Transform3D.IDENTITY
	var xf := skeleton.global_transform
	var points := [xf * pose.fists[0], xf * pose.fists[1], xf * pose.feet[0], xf * pose.feet[3]]
	var shins := [xf * pose.feet[2], xf * pose.feet[5]]
	var root := xf.origin
	var keep := MAX_SAMPLES if _quality >= GraphicsQuality.HIGH else MAX_SAMPLES / 2
	for limb in 4:
		var trail: Array = _trails[limb]
		for sample: Array in trail:
			sample[2] += delta
		while not trail.is_empty() and trail[0][2] > LIFETIME:
			trail.pop_front()
		if not _has_last or delta <= 0.0:
			continue
		var moved: Vector3 = (points[limb] - _last[limb]) - (root - _last_root)
		var speed := moved.length() / delta
		var strength := limb_strength(pose, limb)
		if strength <= 0.0 or speed < MIN_SPEED:
			continue
		strength *= clampf((speed - MIN_SPEED) / (FULL_SPEED - MIN_SPEED), 0.15, 1.0)
		var a: Vector3 = points[limb]
		var b: Vector3 = a
		if limb >= 2:
			# A kick smears the whole shin: toe to mid-shin, narrowed toward
			# the toe by strength so lights stay thin.
			b = a.lerp(shins[limb - 2], clampf(0.45 + 0.4 * strength, 0.0, 1.0))
		trail.append([a, b, 0.0, strength])
		while trail.size() > keep:
			trail.pop_front()
	for limb in 4:
		_last[limb] = points[limb]
	_last_root = root
	_has_last = true
	_build()


## 0..1.6 strength of the trail on `limb` right now: zero unless the current
## strike throws that limb and is past its anticipation; scaled by how heavy
## the move is and by Ko or Ryu in the limb. Pure (reads the pose fields
## only), so it is unit-tested.
static func limb_strength(p: ProceduralPose, limb: int) -> float:
	var move := p.strike_move
	if move == null:
		return 0.0
	var t := p.strike_time
	if t < move.windup * 0.6 or t > move.recover_start + move.recover * 0.35:
		return 0.0
	var mine := false
	match move.limb:
		StrikeMove.Limb.FOOT:
			mine = limb == 2 + move.side
		StrikeMove.Limb.HANDS:
			mine = limb < 2
		_:
			mine = limb == move.side
	if not mine:
		return 0.0
	var s := 0.35
	if move.heavy or move.is_kick or move.kind == StrikeMove.Kind.DASH:
		s = 0.6
	if move.kind == StrikeMove.Kind.KO:
		s = maxf(s, 0.7 + 0.7 * clampf(p.ko_charge, 0.0, 1.0))
	s += 0.7 * clampf(p.strike_ko, 0.0, 1.0)
	if p.limb_aura.size() == 4:
		s += 0.5 * clampf(p.limb_aura[limb], 0.0, 1.0)
	if p.heavy_charge > 0.0 and move.kind == StrikeMove.Kind.HEAVY:
		s += 0.3 * p.heavy_charge
	return minf(s, 1.6)


func _clear() -> void:
	for trail: Array in _trails:
		trail.clear()
	_has_last = false
	_mesh.clear_surfaces()
	if _warm > 0:
		_warm -= 1
		_warm_triangle()


## A fully transparent sliver drawn for the first frames so the material's
## pipeline is compiled before the first blow, not on it (no hitch).
func _warm_triangle() -> void:
	var at := pose.get_skeleton().global_position if is_instance_valid(pose) and pose.get_skeleton() else Vector3.ZERO
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3.ZERO, Vector3(0.001, 0, 0), Vector3(0, 0.001, 0)]:
		_mesh.surface_set_color(Color(1, 1, 1, 0))
		_mesh.surface_set_uv(Vector2.ZERO)
		_mesh.surface_add_vertex(at + v)
	_mesh.surface_end()


func _build() -> void:
	_mesh.clear_surfaces()
	var any := false
	for trail: Array in _trails:
		if trail.size() >= 2:
			any = true
	if not any:
		if _warm > 0:
			_warm -= 1
			_warm_triangle()
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_position if cam else Vector3(0, 2, 5)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for limb in 4:
		var trail: Array = _trails[limb]
		var n := trail.size()
		if n < 2:
			continue
		var edges: Array = []
		for i in n:
			var sample: Array = trail[i]
			var age: float = sample[2] / LIFETIME
			var fade := pow(1.0 - clampf(age, 0.0, 1.0), 1.6)
			var a: Vector3 = sample[0]
			var b: Vector3 = sample[1]
			if limb < 2:
				# A fist: a camera-facing ribbon across the direction of travel.
				var j := clampi(i + 1, 0, n - 1) if i < n - 1 else i
				var k := clampi(i - 1, 0, n - 1) if i > 0 else i
				var travel: Vector3 = trail[j][0] - trail[k][0]
				var side := travel.cross(eye - a)
				side = side.normalized() if side.length_squared() > 1e-8 else Vector3.UP
				var half: float = FIST_WIDTH * (0.5 + 0.8 * float(sample[3])) * (0.4 + 0.6 * fade)
				b = a - side * half
				a = a + side * half
			edges.append([a, b, fade * clampf(float(sample[3]), 0.0, 1.0)])
		# Newest at UV.x 0.
		for i in range(n - 1, 0, -1):
			var e0: Array = edges[i]
			var e1: Array = edges[i - 1]
			var u0 := float(n - 1 - i) / float(n - 1)
			var u1 := float(n - i) / float(n - 1)
			_quad(e0[0], e0[1], e1[0], e1[1], u0, u1, e0[2], e1[2])
	_mesh.surface_end()


func _quad(a0: Vector3, b0: Vector3, a1: Vector3, b1: Vector3, u0: float, u1: float, f0: float, f1: float) -> void:
	var verts := [[a0, Vector2(u0, 0.0), f0], [b0, Vector2(u0, 1.0), f0], [a1, Vector2(u1, 0.0), f1],
		[b0, Vector2(u0, 1.0), f0], [b1, Vector2(u1, 1.0), f1], [a1, Vector2(u1, 0.0), f1]]
	for v: Array in verts:
		_mesh.surface_set_color(Color(1, 1, 1, v[2]))
		_mesh.surface_set_uv(v[1])
		_mesh.surface_add_vertex(v[0])


## Samples alive on `limb` (tests and the showcase suite read it).
func sample_count(limb: int) -> int:
	return (_trails[limb] as Array).size()
