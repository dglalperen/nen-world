class_name BoulderYard
extends TrainingSpot
## Four lifting stones east of the ramps, graded by weight (60, 160, 350 and
## 650 kg, the weight brushed on a stake beside each). Squat to the stone you
## stand at, then raise Ren: aura reinforcing the body is Enhancement, so what
## can be lifted grows with the shroud's intensity and the user's affinity
## for Enhancement, and a user who knows Ryu sends aura into the arms as
## well. Hold the stone at the chest for a moment for a lift; let Ren go
## and it sinks back.
##
## The practice is a stone near the limit: an easy stone teaches nothing, a
## hopeless one only strains. Trains Ren and OUTPUT (and Ryu, CONTROL).

## kg, half sizes of each stone.
const STONES := [
	[60.0, Vector3(0.24, 0.19, 0.22)],
	[160.0, Vector3(0.33, 0.26, 0.3)],
	[350.0, Vector3(0.43, 0.34, 0.39)],
	[650.0, Vector3(0.53, 0.42, 0.48)],
]
## What an untrained but strong body lifts (kg) in plain Ten.
const BASE_LIFT := 140.0
## Seconds at the chest that make a lift.
const HOLD_TIME := 1.4

enum Phase { SET, LIFT, HOLD, LOWER }

var stones: Array[Dictionary] = []
## The stone being worked (index), its lift 0..1, the phase.
var active := -1
var lift := 0.0
var phase := Phase.SET
## Weight over what the body can lift now (1 = the limit).
var ratio := 0.0
var lifts := 0
var _w := 0.0
var _hold_t := 0.0
var _ryu_on := false
var _arm_share := 0.0


func _init() -> void:
	kind = TrainingSpots.KIND_BOULDERS
	title = "Lifting stones"
	kanji = "力"
	verb = "lift the stone"
	instruction = "Hold Ren to lift. A stone near your limit teaches; Ryu sends aura into the arms."
	reach = 1.3


func _build() -> void:
	position = WorldSites.BOULDERS
	instruction = "Hold %s (Ren) to lift. A stone near your limit teaches; Ryu sends aura into the arms." % Settings.hint(&"ren")
	var material := RockShapes.material("boulder", 0.15, true)
	material.set_shader_parameter("tile", 1.4)
	# A worn earth pad with a low timber edge; the stones in a row.
	var m := ArchMesh.Merger.new()
	for i in 4:
		var side := Vector3(0, 0, -1) if i == 0 else (Vector3(0, 0, 1) if i == 1 else (Vector3(-1, 0, 0) if i == 2 else Vector3(1, 0, 0)))
		var long := i < 2
		var size := Vector3(8.4 if long else 0.14, 0.12, 0.14 if long else 4.4)
		m.box(size, Transform3D(Basis.IDENTITY, side * Vector3(4.2, 0, 2.2) + Vector3.UP * 0.05), ArchMaterials.get_material("timber_dark"), 0.02)
	var edge := ArchPieces.instance(m.commit())
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(edge)
	for i in STONES.size():
		var weight: float = STONES[i][0]
		var radii: Vector3 = STONES[i][1]
		var rest := Vector3(-3.0 + i * 2.0, 0.0, 0.3)
		var mesh := RockShapes.blob(radii, 2.3, 0.1, 100 + i, 28, {"sink": 0.12})
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = material
		mi.position = rest
		mi.rotation.y = i * 1.3
		add_child(mi)
		var body := StaticBody3D.new()
		body.set_meta("surface", "stone")
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = maxf(radii.x, radii.z) * 0.92
		shape.shape = sphere
		shape.position = Vector3.UP * (radii.y * 0.88 - sphere.radius * 0.35)
		body.add_child(shape)
		body.position = rest
		add_child(body)
		# The weight, brushed on a stake beside it.
		var stake := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.09, 0.7, 0.05)
		stake.mesh = box
		stake.material_override = ArchMaterials.get_material("timber_light")
		stake.position = rest + Vector3(0.75, 0.35, -0.35)
		add_child(stake)
		var label := ArchMaterials.carving("%d" % int(weight), 0.18 / 96.0, Color(0.1, 0.08, 0.07, 0.95), false)
		label.position = stake.position + Vector3(0, 0.18, 0.027)
		add_child(label)
		var unit := ArchMaterials.carving("kg", 0.1 / 96.0, Color(0.1, 0.08, 0.07, 0.95), false)
		unit.position = stake.position + Vector3(0, 0.06, 0.027)
		add_child(unit)
		stones.append({"weight": weight, "radii": radii, "rest": rest, "mesh": mi, "body": body, "yaw": i * 1.3})


## The stone nearest the player (index).
func nearest_stone(from: Vector3) -> int:
	var best := 0
	var best_d := INF
	for i in stones.size():
		var p: Vector3 = to_global(stones[i].rest)
		var d := Vector2(p.x - from.x, p.z - from.z).length()
		if d < best_d:
			best_d = d
			best = i
	return best


## Where to stand to lift stone `i` (south of it, facing north).
func stand_for(i: int) -> Vector3:
	var radii: Vector3 = stones[i].radii
	return to_global(stones[i].rest + Vector3(0, 0, radii.z + 0.42))


func interact_point() -> Vector3:
	var p := _local_player()
	var i := active if active >= 0 else (nearest_stone(p.global_position) if p else 0)
	return stand_for(i)


func prompt_point() -> Vector3:
	var i := nearest_stone(_local_player().global_position) if _local_player() else 0
	return to_global(stones[i].rest) + Vector3.UP * 1.4


func seat() -> Transform3D:
	var i := active if active >= 0 else 1
	return Transform3D(Basis(Vector3.UP, PI), stand_for(i))


func pose_hint() -> StringName:
	return &"lift"


func _process(delta: float) -> void:
	super(delta)
	var p := _local_player()
	if p and not in_session and _prompt.visible and is_free():
		var i := nearest_stone(p.global_position)
		_prompt.text = "%s  lift the %d kg stone" % [Settings.hint(&"interact"), int(stones[i].weight)]


func _begin_session() -> void:
	active = nearest_stone(player.global_position)
	lift = 0.0
	phase = Phase.SET
	_w = 0.0
	_hold_t = 0.0
	(stones[active].body as StaticBody3D).collision_layer = 0


func _end_session() -> void:
	if active >= 0:
		(stones[active].mesh as Node3D).position = stones[active].rest
		(stones[active].mesh as Node3D).rotation = Vector3(0, stones[active].yaw, 0)
		(stones[active].body as StaticBody3D).collision_layer = 1
	_release_ryu()
	active = -1
	lift = 0.0


## What the body can lift now (kg).
func capacity() -> float:
	if not in_session:
		return BASE_LIFT
	var nen := player.nen
	var aura := nen.aura
	var arms := 1.0 + _arm_share * 0.8
	var fatigue := 1.0 - 0.3 * (nen.progress.fatigue if nen.progress else 0.0)
	return BASE_LIFT * aura.physical_multiplier * arms * fatigue


func _session_step(delta: float) -> void:
	_w = move_toward(_w, 1.0, delta / 0.6)
	var stone: Dictionary = stones[active]
	var weight: float = stone.weight
	var nen := player.nen
	var aura := nen.aura
	var pushing := aura.mode == AuraState.Mode.REN and not aura.is_exhausted
	# Ryu: aura into the arms while lifting, as much as the skill allows.
	var ryu_skill := nen.skill(T.RYU) if knows(T.RYU) else 0.0
	if pushing and ryu_skill > 0.0 and _w >= 1.0:
		var share: float = aura.stats.ryu_max_focus * (0.35 + 0.65 * ryu_skill)
		if not _ryu_on:
			nen.flow.set_ryu_split({AuraFlow.Region.LEFT_ARM: share * 0.5, AuraFlow.Region.RIGHT_ARM: share * 0.5})
			_ryu_on = true
		_arm_share = lerpf(_arm_share, share, 1.0 - exp(-4.0 * delta))
	else:
		_release_ryu()
		_arm_share = lerpf(_arm_share, 0.0, 1.0 - exp(-4.0 * delta))
	ratio = weight / maxf(capacity(), 1.0)
	match phase:
		Phase.SET:
			if _w >= 1.0:
				phase = Phase.LIFT
		Phase.LIFT:
			if pushing and ratio <= 1.0:
				lift = minf(1.0, lift + delta * (0.3 + 0.7 * (1.0 - ratio)))
			else:
				lift = maxf(0.0, lift - delta * (0.25 if pushing else 0.6))
			if lift >= 1.0:
				phase = Phase.HOLD
				_hold_t = 0.0
		Phase.HOLD:
			_hold_t += delta
			if not pushing or ratio > 1.05:
				phase = Phase.LIFT
			elif _hold_t >= HOLD_TIME:
				lifts += 1
				phase = Phase.LOWER
		Phase.LOWER:
			lift = maxf(0.0, lift - delta * 1.2)
			if lift <= 0.0:
				phase = Phase.LIFT
	# Effort: how close to the limit the stone is, while working it.
	var working := pushing and phase != Phase.LOWER and _w >= 1.0
	focus = lerpf(focus, clampf(1.0 - absf(1.0 - ratio) * 2.0, 0.0, 1.0) if working else 0.0, 1.0 - exp(-delta * 2.0))
	if working:
		var s := clampf(ratio, 0.0, 1.0)
		if ratio > 1.25:
			s = 0.6 # Hopeless: straining, not lifting.
		report(T.REN, Q.OUTPUT, s, delta)
		if _arm_share > 0.05:
			report(T.RYU, Q.CONTROL, s * 0.85, delta)
		tire(s, delta)
	else:
		strain = 0.0
	_place_stone()


func _release_ryu() -> void:
	if _ryu_on:
		_ryu_on = false
		if in_session and player.nen:
			player.nen.flow.clear_ryu()


## The stone between the ground and the chest, trembling under strain.
func _place_stone() -> void:
	var stone: Dictionary = stones[active]
	var mi: Node3D = stone.mesh
	var radii: Vector3 = stone.radii
	var rest: Vector3 = stone.rest
	var chest := to_local(player.global_position + player.visual.global_basis.z * (0.3 + radii.z) + Vector3.UP * (1.0 - radii.y * 0.3))
	var k := smooth(lift)
	var p := rest.lerp(chest, k)
	# Off the ground a touch as soon as it is gripped and lifting.
	if phase == Phase.LIFT and lift <= 0.0 and ratio > 1.0 and player.nen.aura.mode == AuraState.Mode.REN:
		var t := Time.get_ticks_msec() * 0.05
		p += Vector3(sin(t) * 0.004, 0.006 + 0.004 * sin(t * 1.7), 0)
	if strain > 0.85 and lift > 0.0:
		p.x += sin(Time.get_ticks_msec() * 0.06) * 0.006 * strain
	mi.position = p


func _move_player(delta: float) -> void:
	super(delta)
	var squat := smooth(_w) * (1.0 - smooth(lift))
	player.set_body_pose(0.12 * squat, Vector3.DOWN * 0.42 * squat)


func _pose_layer(pose: ProceduralPose, _delta: float) -> void:
	var w := smooth(_w)
	if w < 0.001 or active < 0:
		return
	lift_pose(pose, w, smooth(lift), clampf(strain, 0.0, 1.0), Time.get_ticks_msec() * 0.001)


## A visitor works through lifts: squat to the stone, rise with it to the
## chest, hold, set it down (a 7 s cycle; the stone itself stays put).
func visitor_pose(pose: ProceduralPose, w: float, t: float) -> void:
	var c := fmod(t, 7.0)
	var k := smoothstep(1.2, 2.8, c) * (1.0 - smoothstep(4.6, 6.0, c))
	var effort := 0.75 * smoothstep(1.0, 2.0, c) * (1.0 - smoothstep(4.4, 5.0, c))
	lift_pose(pose, w, k, effort, t)


## The lift: `k` 0 squatting at the stone .. 1 standing with it at the chest;
## `effort` over 0.7 shakes.
static func lift_pose(pose: ProceduralPose, w: float, k: float, effort: float, t: float) -> void:
	var squat := w * (1.0 - k)
	pose.add_crouch(70.0 * squat)
	pose.add_rotation("Spine", Vector3.RIGHT, (22.0 * squat - 6.0 * k * w))
	pose.add_rotation("Spine1", Vector3.RIGHT, 10.0 * squat)
	for side in ["Left", "Right"]:
		var out := 1.0 if side == "Left" else -1.0
		pose.add_rotation(side + "Arm", Vector3.RIGHT, lerpf(-55.0, -42.0, k) * w)
		pose.add_rotation(side + "Arm", Vector3.BACK, lerpf(-18.0, -6.0, k) * out * w)
		pose.add_rotation(side + "ForeArm", Vector3.UP, lerpf(18.0, 62.0, k) * out * w)
		pose.add_rotation(side + "ForeArm", Vector3.RIGHT, lerpf(-12.0, -58.0, k) * w)
		pose.add_rotation(side + "Hand", Vector3.BACK, 20.0 * out * w)
	if effort > 0.7:
		var shake := sin(t * 50.0) * (effort - 0.7) * 6.0
		pose.add_rotation("Spine1", Vector3.BACK, shake * w)
		pose.add_rotation("Neck", Vector3.RIGHT, (-8.0 * effort + shake) * w)


func draw_gauge(canvas: Control, rect: Rect2, font: Font) -> void:
	if active < 0:
		return
	var weight: float = stones[active].weight
	var cap := capacity()
	# Capacity against the stone: a bar with the stone's weight marked.
	var bar := Rect2(rect.position + Vector2(0, 18), Vector2(rect.size.x, 14))
	var top := maxf(weight * 1.6, cap * 1.1)
	canvas.draw_rect(bar, UiStyle.COLOR_TRACK)
	var fill := clampf(cap / top, 0.0, 1.0) * bar.size.x
	canvas.draw_rect(Rect2(bar.position, Vector2(fill, bar.size.y)), Color(UiStyle.COLOR_AURA, 0.5) if cap >= weight else Color(UiStyle.COLOR_WARN, 0.55))
	var wx := bar.position.x + weight / top * bar.size.x
	canvas.draw_line(Vector2(wx, bar.position.y - 6), Vector2(wx, bar.end.y + 6), UiStyle.COLOR_TEXT, 3.0)
	canvas.draw_string(font, Vector2(rect.position.x, rect.position.y + 10), "strength %d kg" % int(cap), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, UiStyle.COLOR_AURA)
	canvas.draw_string(font, Vector2(wx - 20, rect.position.y + 10), "%d kg" % int(weight), HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_LABEL, UiStyle.COLOR_TEXT)
	# The lift itself.
	var lift_bar := Rect2(rect.position + Vector2(0, 44), Vector2(rect.size.x * 0.5, 6))
	canvas.draw_rect(lift_bar, UiStyle.COLOR_TRACK)
	canvas.draw_rect(Rect2(lift_bar.position, Vector2(lift * lift_bar.size.x, 6)), UiStyle.COLOR_GOOD)
	var note := "lifts %d" % lifts
	if ratio > 1.25:
		note += "  ·  far too heavy for now"
	elif ratio > 1.0:
		note += "  ·  not quite: more Ren, Ryu into the arms"
	elif ratio < 0.4:
		note += "  ·  too light to teach you anything"
	canvas.draw_string(font, Vector2(lift_bar.end.x + 12, lift_bar.position.y + 8), note, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_SMALL, UiStyle.COLOR_DIM)
