class_name MeditationStone
extends TrainingSpot
## A broad flat stone in a bed of raked gravel on the west side, facing the
## pass where the sun goes down. Sit (seiza) and breathe with the circle:
## hold interact while it grows, let go while it shrinks.
##
## In Zetsu it is rest: the closer the breath follows the circle, the faster
## fatigue drains (on top of Zetsu's own rest). In Ten it is the calm root of
## every technique: following the breath steadies the shroud and trains Ten
## and CONTROL. Ren breaks the stillness: nothing is learned.

## Seconds for one breath (in, then out).
const BREATH := 7.0
## Height of the stone's top (a step, so it can be walked onto).
const TOP := 0.32

## 0..1 the guide circle and the trainee's breath.
var guide := 0.0
var breath := 0.0
var _w_sit := 0.0
var _phase := 0.0


func _init() -> void:
	kind = TrainingSpots.KIND_MEDITATION
	title = "Meditation stone"
	kanji = "静"
	verb = "sit and meditate"
	instruction = "Hold %s as the circle grows, let go as it shrinks. Zetsu to rest, Ten to steady the shroud." % "X"
	interact_ends = false
	reach = 2.2


func _build() -> void:
	position = WorldSites.MEDITATION
	instruction = "Hold %s as the circle grows, let go as it shrinks. Zetsu rests you, Ten steadies the shroud." % Settings.hint(&"interact")
	# The stone: a low, flat-topped slab of granite.
	var mesh := RockShapes.blob(Vector3(1.05, 0.42, 0.85), 3.2, 0.07, 7, 36, {"flat_top": 0.78, "sink": 0.25})
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = RockShapes.material("stone", 0.25)
	mi.rotation.y = 0.4
	add_child(mi)
	var body := StaticBody3D.new()
	body.set_meta("surface", "stone")
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.85
	cyl.height = TOP
	shape.shape = cyl
	shape.position = Vector3.UP * TOP * 0.5
	body.add_child(shape)
	add_child(body)
	# Raked gravel round it, rings centred on the stone, and an edging.
	var gravel: ShaderMaterial = (ArchMaterials.get_material("gravel") as ShaderMaterial).duplicate()
	gravel.set_shader_parameter(&"rake", 0.09)
	gravel.set_shader_parameter(&"rake_center", Vector2(position.x, position.z))
	gravel.set_shader_parameter(&"rake_inner", 1.0)
	var m := ArchMesh.Merger.new()
	m.lathe(PackedVector2Array([Vector2(0, 0.012), Vector2(2.8, 0.012), Vector2(0, 0.012)]), Transform3D.IDENTITY, gravel, 48)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 40:
		var a := TAU * i / 40.0
		var p := Vector3(cos(a), 0, sin(a)) * 2.88
		var s := Vector3(0.3 + rng.randf_range(-0.03, 0.04), 0.08 + rng.randf_range(0.0, 0.03), 0.13)
		m.box(s, Transform3D(Basis(Vector3.UP, -a + PI * 0.5), p + Vector3.UP * (s.y * 0.5 - 0.02)), ArchMaterials.get_material("granite"), 0.025)
	var bed := ArchPieces.instance(m.commit())
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bed)
	# A stone lantern at the edge of the gravel (lit at night: NightLights).
	var lantern := ArchPieces.instance(CompoundDressing.lantern_mesh())
	lantern.position = lantern_position() - position
	lantern.rotation.y = 0.7
	add_child(lantern)
	var lbody := StaticBody3D.new()
	lbody.set_meta("surface", "stone")
	var lshape := CollisionShape3D.new()
	var lcyl := CylinderShape3D.new()
	lcyl.radius = 0.3
	lcyl.height = 1.9
	lshape.shape = lcyl
	lshape.position = lantern.position + Vector3.UP * 0.95
	lbody.add_child(lshape)
	add_child(lbody)


## The stone lantern beside the gravel (world, at its foot).
static func lantern_position() -> Vector3:
	return WorldSites.MEDITATION + Vector3(1.6, 0, 2.6)


## On the stone, facing the pass (west-south-west).
func seat() -> Transform3D:
	var dir := Vector3(cos(WorldTime.PASS_ANGLE), 0.0, sin(WorldTime.PASS_ANGLE))
	return Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), WorldSites.MEDITATION + Vector3.UP * TOP)


func interact_point() -> Vector3:
	return WorldSites.MEDITATION


func pose_hint() -> StringName:
	return &"seiza"


func _begin_session() -> void:
	_phase = 0.0
	guide = 0.0
	breath = 0.0
	_w_sit = 0.0


func _session_step(delta: float) -> void:
	_w_sit = move_toward(_w_sit, 1.0, delta / 0.9)
	if _w_sit < 1.0:
		return
	_phase += delta / BREATH
	guide = 0.5 - 0.5 * cos(TAU * _phase)
	var inhale := Input.is_action_pressed(&"interact") and interact_fresh()
	breath = move_toward(breath, 1.0 if inhale else 0.0, delta * 2.0 / BREATH * 1.15)
	var match_ := 1.0 - clampf(absf(breath - guide) * 2.6, 0.0, 1.0)
	focus = lerpf(focus, match_, 1.0 - exp(-delta / 2.5))
	var aura := player.nen.aura
	var s := 0.3 + 0.65 * focus
	match aura.mode:
		AuraState.Mode.ZETSU:
			# Deep rest: recovery runs faster with a calm breath.
			rest(delta, 0.2 + 0.6 * focus)
			report(T.ZETSU, Q.CONTROL, s * 0.85, delta)
		AuraState.Mode.TEN:
			report(T.TEN, Q.CONTROL, s, delta)
			rest(delta, 0.25 * focus)
		AuraState.Mode.REN:
			focus = lerpf(focus, 0.0, 1.0 - exp(-delta * 1.5))
			strain = 0.0
		_:
			strain = 0.0


func _move_player(delta: float) -> void:
	super(delta)
	player.set_body_pose(0.0, Vector3.DOWN * StoryPoses.SEIZA_DROP * smooth(_w_sit))


func _pose_layer(pose: ProceduralPose, _delta: float) -> void:
	StoryPoses.seiza(pose, smooth(_w_sit), breath * 2.0 - 1.0)


func draw_gauge(canvas: Control, rect: Rect2, font: Font) -> void:
	var c := rect.position + Vector2(rect.size.y * 0.5 + 8.0, rect.size.y * 0.5)
	var r_max := rect.size.y * 0.48
	# The guide ring and the breath disc.
	canvas.draw_arc(c, lerpf(r_max * 0.3, r_max, guide), 0.0, TAU, 48, Color(UiStyle.COLOR_AURA, 0.8), 2.0, true)
	canvas.draw_circle(c, lerpf(r_max * 0.3, r_max, breath), Color(UiStyle.COLOR_AURA, 0.18 + 0.2 * focus))
	var mode := "—"
	if in_session:
		match player.nen.aura.mode:
			AuraState.Mode.ZETSU: mode = "Zetsu · resting"
			AuraState.Mode.TEN: mode = "Ten · steadying"
			AuraState.Mode.REN: mode = "Ren · too much, let it settle"
			_: mode = "Close the nodes (Zetsu) or hold Ten"
	var x := c.x + r_max + 22.0
	canvas.draw_string(font, Vector2(x, rect.position.y + 22), "breathe %s" % ("in" if guide_rising() else "out"), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_BODY, UiStyle.COLOR_TEXT)
	canvas.draw_string(font, Vector2(x, rect.position.y + 44), mode, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM)


func guide_rising() -> bool:
	return fmod(_phase, 1.0) < 0.5
