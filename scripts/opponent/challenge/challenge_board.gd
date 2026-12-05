class_name ChallengeBoard
extends Node3D
## The challenge board: a wooden notice board on two posts south-east of the
## dojo, past the Hatsu range's rope, with a paper slip pinned up for every
## opponent on it (ChallengeRoster). A slip gets a red seal once you have
## beaten that opponent at Master (ChallengeRecords).
##
## Walk up and press interact: the ChallengePanel opens (pick an opponent, a
## level, the modifiers); "Bow in" hands the choice to a ChallengeBout, which
## runs the bout and its debrief. Free training only and offline (allowed()):
## in the apprenticeship or online the board is not there at all.
##
## Built in code from the architecture's materials (ArchMaterials: timber,
## washi-white paper, ink carvings); no particles, so the Low path is the
## same board.

const SPOT := Vector3(22.7, 0.0, 17.0)
## The way its face looks: back toward the range and the dojo's east side.
const FACE_TOWARD := Vector3(24.6, 0.0, 12.6)
const REACH := 2.4
const BOARD_W := 1.6
const BOARD_H := 1.0
const BOARD_Y := 1.2
const PAPER := Color(0.93, 0.9, 0.82)

var panel: ChallengePanel
var bout: ChallengeBout
var records: ChallengeRecords

var _prompt: Label3D
var _body: StaticBody3D
var _slips: Array[Node3D] = []
var _seals: Array[MeshInstance3D] = []
var _check := 0.0
var _here := true
var _time := 0.0


## Free training only, never online, never while the story runs (pure: tests).
static func allowed(sandbox: bool, online: bool, story_active: bool) -> bool:
	return sandbox and not online and not story_active


func _ready() -> void:
	add_to_group(&"challenge_board")
	if records == null:
		records = ChallengeRecords.shared()
	_build()
	panel = ChallengePanel.new()
	panel.name = "Panel"
	panel.records = records
	add_child(panel)
	panel.start_requested.connect(_on_start)
	bout = ChallengeBout.new()
	bout.name = "Bout"
	bout.records = records
	bout.stage = get_parent() as Node3D
	add_child(bout)
	records.changed.connect(_refresh_seals)
	_refresh_seals()


func _is_allowed() -> bool:
	var progress: Node = get_node_or_null(^"/root/Progress")
	var sandbox: bool = progress != null and progress.get(&"data") != null and bool(progress.data.sandbox)
	var net: Node = get_node_or_null(^"/root/Net")
	var online: bool = net != null and bool(net.get(&"online"))
	var scene := get_tree().current_scene
	var story := scene.get_node_or_null(^"Story") if scene else null
	var story_active: bool = story != null and bool(story.get(&"active"))
	return allowed(sandbox, online, story_active)


func _process(delta: float) -> void:
	_time += delta
	_check -= delta
	if _check <= 0.0:
		_check = 0.5
		var here := _is_allowed() or bout.active
		if here != _here:
			_here = here
			visible = here
			_body.collision_layer = 1 if here else 0
	var show := _here and _can_offer()
	_prompt.visible = show
	if show:
		_prompt.text = "%s  challenge board" % Settings.hint(&"interact")
	# The slips stir a little in the breeze.
	if _here:
		for i in _slips.size():
			_slips[i].rotation.x = sin(_time * 1.3 + i * 0.9) * 0.035


func _player() -> Node3D:
	return get_tree().get_first_node_in_group(&"player") as Node3D


func _flat_distance(node: Node3D) -> float:
	return Vector2(node.global_position.x - global_position.x, node.global_position.z - global_position.z).length()


## Near enough, nothing else holding the interact key, no bout on.
func _can_offer() -> bool:
	if bout.active or panel.is_open() or not _is_allowed():
		return false
	var player := _player()
	if player == null or _flat_distance(player) > REACH:
		return false
	var mine := _flat_distance(player)
	for group: StringName in [&"sparring_partner", &"wanderer"]:
		for other in get_tree().get_nodes_in_group(group):
			if other is SparringPartner:
				var sp := other as SparringPartner
				if (sp.in_bout or sp.drilling) and sp.opponent == player:
					return false
				var d := Vector2(sp.global_position.x - player.global_position.x, sp.global_position.z - player.global_position.z).length()
				if d < mine and sp.takes_interact(player):
					return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact") or event.is_echo():
		return
	if not _can_offer():
		return
	get_viewport().set_input_as_handled()
	panel.open()


func _on_start(entry: Dictionary, level: int, knowledge: int, halved: bool) -> void:
	if not bout.begin(entry, level, knowledge, halved):
		panel.show_note("%s can't come now: try again in a moment." % entry.name)
		panel.open()


# --- The board ---------------------------------------------------------------------------

func _build() -> void:
	global_position = SPOT
	var d := FACE_TOWARD - SPOT
	rotation.y = atan2(d.x, d.z)
	var timber := ArchMaterials.get_material("timber")
	var dark := ArchMaterials.get_material("timber_dark")
	var planks := ArchMaterials.get_material("timber_planks")
	var top := BOARD_Y + BOARD_H * 0.5
	for side in [-1.0, 1.0]:
		_box(Vector3(0.12, top + 0.32, 0.12), Vector3(side * (BOARD_W * 0.5 + 0.06), (top + 0.32) * 0.5, 0.0), dark)
	_box(Vector3(BOARD_W, BOARD_H, 0.05), Vector3(0, BOARD_Y, 0), planks)
	# A frame round the board, the header plank and a small roof against rain.
	_box(Vector3(BOARD_W + 0.04, 0.05, 0.08), Vector3(0, BOARD_Y - BOARD_H * 0.5, 0.01), timber)
	_box(Vector3(BOARD_W + 0.04, 0.2, 0.08), Vector3(0, top + 0.1, 0.01), timber)
	_box(Vector3(BOARD_W + 0.5, 0.05, 0.42), Vector3(0, top + 0.34, 0.02), dark)
	var title := ArchMaterials.carving("挑戦", 0.0016)
	title.position = Vector3(0, top + 0.1, 0.052)
	add_child(title)
	# The paper slips, one per opponent, pinned in a row.
	var paper := StandardMaterial3D.new()
	paper.albedo_color = PAPER
	paper.roughness = 0.95
	var seal := StandardMaterial3D.new()
	seal.albedo_color = Color(0.72, 0.13, 0.1)
	seal.roughness = 0.8
	var roster := ChallengeRoster.entries()
	var n := roster.size()
	var gap := (BOARD_W - 0.12) / float(n)
	for i in n:
		var e: Dictionary = roster[i]
		var slip := Node3D.new()
		slip.position = Vector3(-BOARD_W * 0.5 + 0.06 + gap * (i + 0.5), BOARD_Y + 0.36, 0.03)
		slip.rotation.z = sin(i * 2.3) * 0.05
		add_child(slip)
		var sheet := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(gap * 0.82, 0.62)
		sheet.mesh = quad
		sheet.material_override = paper
		sheet.position = Vector3(0, -0.31, 0)
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slip.add_child(sheet)
		var pin := MeshInstance3D.new()
		var pin_mesh := BoxMesh.new()
		pin_mesh.size = Vector3(0.025, 0.025, 0.02)
		pin.mesh = pin_mesh
		pin.material_override = dark
		pin.position = Vector3(0, -0.03, 0.008)
		slip.add_child(pin)
		var mark := ArchMaterials.carving(String(e.kanji), 0.0011)
		mark.position = Vector3(0, -0.17, 0.004)
		slip.add_child(mark)
		var name_label := ArchMaterials.carving(String(e.name), 0.00042)
		name_label.position = Vector3(0, -0.36, 0.004)
		slip.add_child(name_label)
		var stamp := MeshInstance3D.new()
		var stamp_mesh := QuadMesh.new()
		stamp_mesh.size = Vector2(0.07, 0.07)
		stamp.mesh = stamp_mesh
		stamp.material_override = seal
		stamp.position = Vector3(0, -0.52, 0.006)
		stamp.visible = false
		slip.add_child(stamp)
		_slips.append(slip)
		_seals.append(stamp)
	_body = StaticBody3D.new()
	_body.set_meta("surface", "wood")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(BOARD_W + 0.3, top + 0.4, 0.3)
	shape.shape = box
	shape.position = Vector3(0, (top + 0.4) * 0.5, 0)
	_body.add_child(shape)
	add_child(_body)
	_prompt = Label3D.new()
	_prompt.name = "Prompt"
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.font_size = 34
	_prompt.pixel_size = 0.0025
	_prompt.outline_size = 8
	_prompt.modulate = Color(0.92, 0.95, 1.0, 0.9)
	_prompt.position = Vector3(0, top + 0.75, 0)
	_prompt.visible = false
	add_child(_prompt)


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	add_child(mesh)


## A red seal on each slip whose opponent you have beaten at Master.
func _refresh_seals() -> void:
	var roster := ChallengeRoster.entries()
	for i in mini(roster.size(), _seals.size()):
		_seals[i].visible = int(records.entry(String(roster[i].id), OpponentTier.Level.MASTER).get("wins", 0)) > 0
