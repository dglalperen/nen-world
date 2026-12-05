class_name GraduationCord
extends RefCounted
## Oboro's cord: what a graduate wears. A braided cord of indigo and undyed
## thread knotted twice round the left wrist, and a small pale token of
## wood hanging off it with 朧 burnt into it (Oboro's own, from their first
## teacher). Rides the X Bot's LeftHand bone on the character's own skeleton
## (CharacterDresser.find_skeleton), beside the dresser's pieces: re-dressing
## in the creator leaves it on.
##
##   GraduationCord.attach(character)   (idempotent)
##   GraduationCord.detach(character)
##   GraduationCord.worn(character) -> bool
##
## Multiplayer: not a world object, so not host-simulated like NetWorld's
## dummies and props. It is part of a player's look, owned by that player:
## the story ties it on (chapter_graduation; StoryDirector at boot for a
## graduate), and the story never runs online (a session is free training
## only, Net.can_play), so it never changes mid-session. A graduate's Net
## profile carries `cord` beside their Appearance (Net._my_profile), and
## each RemotePlayer ties it on (or takes it off) its puppet in
## apply_profile, the same owner-sent way the look itself travels.

const NODE_NAME := "GraduationCord"
const INDIGO := Color(0.16, 0.2, 0.36)
const UNDYED := Color(0.86, 0.82, 0.72)
const WOOD := Color(0.78, 0.68, 0.52)
## Oboro's mark, burnt into the token (StoryMentor.KANJI). Kept here, not
## read from StoryMentor: that script names autoloads, and anything naming
## this one (Net's profile, its unit test) would then fail to compile from a
## `-s` main script.
const KANJI := "朧"


static func worn(character: Node) -> bool:
	return _find(character) != null


static func attach(character: Node) -> Node3D:
	if character == null:
		return null
	var existing := _find(character)
	if existing:
		return existing
	var skel := CharacterDresser.find_skeleton(character)
	if skel == null or skel.find_bone("mixamorig_LeftHand") < 0:
		return null
	var attach_node := BoneAttachment3D.new()
	attach_node.name = NODE_NAME
	attach_node.bone_name = "mixamorig_LeftHand"
	skel.add_child(attach_node)
	# Authored in metres in the hand bone's frame (the armature is in cm).
	var root := Node3D.new()
	root.name = "Cord"
	root.scale = Vector3.ONE * 100.0
	attach_node.add_child(root)
	_build(root)
	return attach_node


static func detach(character: Node) -> void:
	var node := _find(character)
	if node:
		node.queue_free()


static func _find(character: Node) -> Node3D:
	if character == null:
		return null
	var skel := CharacterDresser.find_skeleton(character)
	return skel.get_node_or_null(NODE_NAME) as Node3D if skel else null


static func _material(color: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


## The cord: two thin rings of each colour twisted round the wrist (the bone
## runs along +Y), a knot, and the token hanging from two short tails.
static func _build(root: Node3D) -> void:
	var indigo := _material(INDIGO)
	var undyed := _material(UNDYED)
	# A faint sheen so it still reads at dusk against the dark gi.
	undyed.emission_enabled = true
	undyed.emission = UNDYED * 0.12
	for i in 4:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.042
		torus.outer_radius = 0.055
		torus.rings = 20
		torus.ring_segments = 6
		ring.mesh = torus
		ring.material_override = indigo if i % 2 == 0 else undyed
		ring.position = Vector3(0, -0.02 + 0.011 * i, 0)
		ring.rotation = Vector3(0.12 * (1 if i % 2 == 0 else -1), 0.4 * i, 0.08)
		ring.scale = Vector3(1.0, 1.0, 0.86)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
	# The knot on the back of the wrist (-Z is the back of the hand on the X Bot's left).
	var knot := MeshInstance3D.new()
	var knot_mesh := SphereMesh.new()
	knot_mesh.radius = 0.011
	knot_mesh.height = 0.02
	knot.mesh = knot_mesh
	knot.material_override = indigo
	knot.position = Vector3(0, 0.0, -0.05)
	root.add_child(knot)
	for side in [-1.0, 1.0]:
		var tail := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.006, 0.03, 0.006)
		tail.mesh = box
		tail.material_override = undyed if side < 0 else indigo
		tail.position = Vector3(side * 0.006, -0.022, -0.054)
		tail.rotation = Vector3(0.3, 0, side * 0.25)
		root.add_child(tail)
	# The token: a small disc of pale wood with the kanji burnt in.
	var token := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.022
	disc.bottom_radius = 0.022
	disc.height = 0.005
	disc.radial_segments = 16
	token.mesh = disc
	token.material_override = _material(WOOD, 0.7)
	token.position = Vector3(0, -0.045, -0.062)
	token.rotation = Vector3(PI * 0.5, 0, 0)
	root.add_child(token)
	var mark := Label3D.new()
	mark.text = KANJI
	mark.font = UiStyle.kanji_font()
	mark.font_size = 48
	mark.pixel_size = 0.00055
	mark.modulate = Color(0.22, 0.12, 0.07)
	mark.outline_size = 0
	mark.double_sided = true
	mark.position = Vector3(0, -0.045, -0.0655)
	mark.rotation = Vector3(0, PI, 0)
	root.add_child(mark)
