class_name CharacterDresser
extends Node3D
## Puts an Appearance on any character built on the X Bot skeleton: the
## player, remote players, wandering Nen users, the creator's preview.
##
##   CharacterDresser.dress(owner, look) -> CharacterDresser
##
## `owner` is anything with the X Bot Skeleton3D somewhere below it (the
## character body, its model, or the skeleton itself). Calling it again
## re-dresses in place (the creator does this on every change). The dresser
## lives on the skeleton as a child named "Dresser" (a Node3D, so the
## spring cloth under it hides with the character).
##
## What it does:
## - Body: the X Bot meshes get their rest position baked into CUSTOM0 (once,
##   shared) and the outfit shader (assets/characters/outfits/outfit_body):
##   clothes, skin, hairline and face are painted in rest space and pushed out
##   along the skinned normals, so they deform with every pose and never clip.
##   It goes in the surface override slot: material_override stays free for
##   the systems that already use it.
## - Shape: model scale for height, BodyShape (first modifier) for shoulders,
##   hips and head.
## - Pieces: belt / sash on the hips, hair on the head (BoneAttachment3D), and
##   spring cloth (ClothRibbon) for sash ends, coat and tunic panels and hair
##   that swings.
## - Hooks: `appearance_scale(skeleton)` (read-only girth for aura capsules),
##   `height_of(skeleton)`, and the `dressed` signal.

signal dressed(look: Appearance)

const BODY_SHADER := preload("res://assets/characters/outfits/outfit_body.gdshader")
const HAIR_SHADER := preload("res://assets/characters/outfits/outfit_hair.gdshader")
const NODE_NAME := "Dresser"
const LINEN := Color(0.86, 0.83, 0.76)
const SHOE := Color(0.09, 0.08, 0.08)
const LEATHER := Color(0.22, 0.13, 0.08)

## Per outfit: the body shader's garment shape and the cloth panels.
## panels: "" none, "coat" long open-front tails, "skirt" a short skirt,
## "jacket" the gi jacket's short skirt below the belt.
const OUTFIT_SHAPES := [
	{"sleeve_end": 0.56, "top_hem": 0.99, "neckline": 0, "top_loose": 0.009, "sleeve_flare": 0.014,
		"pants_hem": 0.085, "pants_loose": 0.007, "pants_flare": 0.018, "pants_gather": 0.0, "pleats": 0.0, "panels": "jacket"},
	{"sleeve_end": 0.185, "top_hem": 0.99, "neckline": 0, "top_loose": 0.009, "sleeve_flare": 0.0,
		"pants_hem": 0.085, "pants_loose": 0.007, "pants_flare": 0.018, "pants_gather": 0.0, "pleats": 0.0, "panels": "jacket"},
	{"sleeve_end": 0.18, "top_hem": 0.98, "neckline": 3, "top_loose": 0.007, "sleeve_flare": 0.0,
		"pants_hem": 0.26, "pants_loose": 0.01, "pants_flare": 0.035, "pants_gather": 0.1, "pleats": 0.0, "panels": ""},
	{"sleeve_end": 0.7, "top_hem": 0.99, "neckline": 2, "top_loose": 0.012, "sleeve_flare": 0.01,
		"pants_hem": 0.085, "pants_loose": 0.004, "pants_flare": 0.006, "pants_gather": 0.0, "pleats": 0.0, "panels": "coat"},
	{"sleeve_end": 0.33, "top_hem": 0.98, "neckline": 0, "top_loose": 0.008, "sleeve_flare": 0.02,
		"pants_hem": 0.04, "pants_loose": 0.012, "pants_flare": 0.06, "pants_gather": 0.0, "pleats": 1.0, "panels": ""},
	{"sleeve_end": 0.3, "top_hem": 0.99, "neckline": 1, "top_loose": 0.008, "sleeve_flare": 0.008,
		"pants_hem": 0.09, "pants_loose": 0.002, "pants_flare": 0.0, "pants_gather": 0.0, "pleats": 0.0, "panels": "skirt"},
	{"sleeve_end": 0.16, "top_hem": 1.0, "neckline": 4, "top_loose": 0.003, "sleeve_flare": 0.0,
		"pants_hem": 0.47, "pants_loose": 0.008, "pants_flare": 0.012, "pants_gather": 0.0, "pleats": 0.0, "panels": ""},
]
## Wraps: [from this far along the arm (0 none), up the shin to (0 none)].
const WRAP_SHAPES := [[0.0, 0.0], [0.655, 0.0], [0.47, 0.0], [0.0, 0.4], [0.655, 0.4], [0.47, 0.45]]

static var _baked := {}
static var _weave: NoiseTexture2D

var look: Appearance
var skeleton: Skeleton3D
var model: Node3D
var shape: BodyShape
var body_materials: Array[ShaderMaterial] = []
var _pieces: Array[Node] = []
var _cloth_material: StandardMaterial3D


## Dresses the X Bot under `owner` in `look`. Returns the dresser (null if
## there is no X Bot skeleton below `owner`).
static func dress(owner: Node, look: Appearance) -> CharacterDresser:
	var skel := find_skeleton(owner)
	if skel == null:
		push_warning("CharacterDresser: no Skeleton3D under %s" % owner.name)
		return null
	var dresser := skel.get_node_or_null(NODE_NAME) as CharacterDresser
	if dresser == null:
		dresser = CharacterDresser.new()
		dresser.name = NODE_NAME
		skel.add_child(dresser)
		dresser._attach(skel)
	dresser.apply(look)
	return dresser


static func find_skeleton(owner: Node) -> Skeleton3D:
	if owner is Skeleton3D:
		return owner
	var found := owner.find_children("*", "Skeleton3D", true, false)
	return found[0] if not found.is_empty() else null


## The dresser on a character (null if undressed).
static func of(owner: Node) -> CharacterDresser:
	var skel := find_skeleton(owner)
	return skel.get_node_or_null(NODE_NAME) as CharacterDresser if skel else null


## Read-only hook for aura code: how much wider than the bare X Bot the
## dressed body is (1 when undressed). Multiply capsule radii by it.
static func appearance_scale(skel: Skeleton3D) -> float:
	var dresser := skel.get_node_or_null(NODE_NAME) as CharacterDresser if skel else null
	return dresser.look.girth() if dresser and dresser.look else 1.0


## Model scale of the dressed body (1 when undressed).
static func height_of(skel: Skeleton3D) -> float:
	var dresser := skel.get_node_or_null(NODE_NAME) as CharacterDresser if skel else null
	return dresser.look.height_scale() if dresser and dresser.look else 1.0


func _attach(skel: Skeleton3D) -> void:
	skeleton = skel
	model = skel
	# The glTF root above the Armature carries the height scale.
	while model.get_parent() is Node3D and not (model.get_parent() is CharacterBody3D) \
			and model.get_parent().name != "LeanPivot" and model.get_parent().name != "Visual":
		model = model.get_parent() as Node3D
		if model.name == "Model" or model.scene_file_path != "":
			break
	shape = BodyShape.new()
	shape.name = "BodyShape"
	skeleton.add_child(shape)
	skeleton.move_child(shape, 0)
	for source: MeshInstance3D in skeleton.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D):
		# Only the body's own meshes: overlays built on them (the aura's
		# shells) carry their own material_override and are left alone.
		if source.skin == null or source.mesh == null or source.material_override != null:
			continue
		source.mesh = _baked_mesh(source.mesh)
		var mat := ShaderMaterial.new()
		mat.shader = BODY_SHADER
		mat.set_shader_parameter("weave", _weave_texture())
		mat.set_shader_parameter("joints", 1.0 if source.name.contains("Joints") else 0.0)
		source.set_surface_override_material(0, mat)
		body_materials.append(mat)


## Re-dresses in `next` (a copy is kept).
func apply(next: Appearance) -> void:
	look = next.duplicate()
	model.scale = Vector3.ONE * look.height_scale()
	shape.configure(look)
	_paint_body()
	for piece in _pieces:
		if is_instance_valid(piece):
			piece.queue_free()
	_pieces.clear()
	_cloth_material = _cloth(look.dye(0))
	_build_belt()
	_build_panels()
	_build_hair()
	dressed.emit(look)


func torso_bulk() -> float:
	return lerpf(-0.008, 0.028, look.build)


func limb_bulk() -> float:
	return lerpf(-0.004, 0.012, look.build)


# --- Body -----------------------------------------------------------------------------

func _paint_body() -> void:
	var o: Dictionary = OUTFIT_SHAPES[look.outfit]
	var wrap: Array = WRAP_SHAPES[look.wraps]
	for mat in body_materials:
		mat.set_shader_parameter("skin_color", look.skin_color())
		mat.set_shader_parameter("top_color", look.dye(0))
		mat.set_shader_parameter("bottom_color", look.dye(1))
		mat.set_shader_parameter("accent_color", look.dye(2))
		mat.set_shader_parameter("hair_color", look.hair_tint())
		mat.set_shader_parameter("wrap_color", LINEN)
		mat.set_shader_parameter("shoe_color", SHOE)
		for key: String in ["sleeve_end", "top_hem", "top_loose", "sleeve_flare", "pants_hem", "pants_loose",
				"pants_flare", "pants_gather", "pleats"]:
			mat.set_shader_parameter(key, o[key])
		mat.set_shader_parameter("neckline", o.neckline)
		mat.set_shader_parameter("wrap_arm_from", wrap[0])
		mat.set_shader_parameter("wrap_shin_to", wrap[1])
		mat.set_shader_parameter("footwear", look.footwear)
		mat.set_shader_parameter("scalp", 1 if look.hair == 0 else 0)
		mat.set_shader_parameter("face", look.face)
		mat.set_shader_parameter("bulk_torso", torso_bulk())
		mat.set_shader_parameter("bulk_limb", limb_bulk())


static func _baked_mesh(source: Mesh) -> Mesh:
	if source.has_meta("rest_baked"):
		return source
	var key := source.get_instance_id()
	if _baked.has(key):
		return _baked[key]
	var baked := ArrayMesh.new()
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var custom := PackedFloat32Array()
		custom.resize(verts.size() * 4)
		for i in verts.size():
			custom[i * 4] = verts[i].x
			custom[i * 4 + 1] = verts[i].y
			custom[i * 4 + 2] = verts[i].z
			custom[i * 4 + 3] = 1.0
		arrays[Mesh.ARRAY_CUSTOM0] = custom
		var flags := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() == verts.size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		baked.surface_set_material(s, source.surface_get_material(s))
	baked.set_meta("rest_baked", true)
	_baked[key] = baked
	return baked


static func _weave_texture() -> NoiseTexture2D:
	if _weave == null:
		_weave = NoiseTexture2D.new()
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.frequency = 0.08
		_weave.noise = noise
		_weave.seamless = true
		_weave.width = 256
		_weave.height = 256
		_weave.generate_mipmaps = true
	return _weave


# --- Pieces ---------------------------------------------------------------------------

func _cloth(color: Color, rough := 0.92) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## A node riding `bone` whose children are authored in metres in the bone's frame.
func _mount(bone_name: String) -> Node3D:
	var attach := BoneAttachment3D.new()
	attach.bone_name = "mixamorig_" + bone_name
	skeleton.add_child(attach)
	_pieces.append(attach)
	var root := Node3D.new()
	root.scale = Vector3.ONE * 100.0
	attach.add_child(root)
	return root


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, scale_ := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.scale = scale_
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _ribbon(bone_name: String, mat: Material, config: Dictionary) -> ClothRibbon:
	var r := ClothRibbon.new()
	for key: String in config:
		r.set(key, config[key])
	add_child(r)
	r.setup(skeleton, bone_name, mat)
	_pieces.append(r)
	return r


func _bone(bone_name: String) -> int:
	return skeleton.find_bone("mixamorig_" + bone_name)


## Capsules the leg-side cloth stays out of (thighs, shins, pelvis).
func _leg_colliders(extra := 0.0) -> Array:
	var limb := limb_bulk() + extra
	var o: Dictionary = OUTFIT_SHAPES[look.outfit]
	var pants: float = o.pants_loose + o.pants_flare * 0.4
	return [
		[_bone("LeftUpLeg"), _bone("LeftLeg"), 0.092 + limb + pants],
		[_bone("RightUpLeg"), _bone("RightLeg"), 0.092 + limb + pants],
		[_bone("LeftLeg"), _bone("LeftFoot"), 0.065 + limb + pants],
		[_bone("RightLeg"), _bone("RightFoot"), 0.065 + limb + pants],
		[_bone("Hips"), _bone("Spine"), 0.13 + torso_bulk()],
	]


## Waist ring (in the hips' frame): centre, radius x, radius z.
func _waist() -> Array:
	var o: Dictionary = OUTFIT_SHAPES[look.outfit]
	var grow := maxf(torso_bulk(), -0.004) + float(o.top_loose)
	return [Vector3(0, 0.062, -0.02), 0.132 + grow, 0.122 + grow * 1.1]


func _build_belt() -> void:
	if look.belt == 0:
		return
	var hips := _mount("Hips")
	var waist := _waist()
	var centre: Vector3 = waist[0]
	var rx: float = waist[1]
	var rz: float = waist[2]
	var accent := _cloth(look.dye(2))
	match look.belt:
		1, 2:
			var wide := look.belt == 2
			var torus := TorusMesh.new()
			torus.inner_radius = 0.94
			torus.outer_radius = 1.06
			torus.rings = 32
			torus.ring_segments = 8
			var band_h := 0.07 if wide else 0.042
			_mesh(hips, torus, accent, centre, Vector3(rx, band_h / 0.12, rz))
			if wide:
				# Flat bow at the back.
				var box := BoxMesh.new()
				box.size = Vector3(0.16, 0.07, 0.03)
				_mesh(hips, box, accent, centre + Vector3(0, 0.005, -rz - 0.012))
				var knot := BoxMesh.new()
				knot.size = Vector3(0.05, 0.08, 0.04)
				_mesh(hips, knot, accent, centre + Vector3(0, 0.005, -rz - 0.025))
			else:
				var knot := SphereMesh.new()
				knot.radius = 0.026
				knot.height = 0.044
				var at := centre + Vector3(rx * 0.62, -0.005, rz * 0.8)
				_mesh(hips, knot, accent, at)
				for i in 2:
					_ribbon("Hips", accent, {"anchor": at + Vector3(i * 0.012, -0.012, 0.012),
						"rest_dir": Vector3(0.15 + i * 0.1, -1.0, 0.18), "side": Vector3(1, 0, -0.3),
						"length": 0.26 - i * 0.05, "segments": 5, "width": 0.042, "width_end": 0.038,
						"stiffness": 0.2, "stiffness_tip": 0.04, "colliders": _leg_colliders()})
		3:
			var rope := _cloth(look.dye(2).lerp(Color(0.7, 0.6, 0.45), 0.4), 0.95)
			for i in 2:
				var torus := TorusMesh.new()
				torus.inner_radius = 0.97
				torus.outer_radius = 1.03
				torus.rings = 32
				torus.ring_segments = 6
				_mesh(hips, torus, rope, centre + Vector3(0, -0.006 + i * 0.012, 0), Vector3(rx + 0.002, 0.15, rz + 0.002))
			var at := centre + Vector3(-rx * 0.7, -0.01, rz * 0.7)
			var knot := SphereMesh.new()
			knot.radius = 0.018
			knot.height = 0.03
			_mesh(hips, knot, rope, at)
			for i in 2:
				_ribbon("Hips", rope, {"anchor": at + Vector3(-0.006 * i, -0.01, 0.006),
					"rest_dir": Vector3(-0.1 - i * 0.1, -1.0, 0.15), "length": 0.2 + i * 0.04, "segments": 4,
					"width": 0.014, "width_end": 0.01, "tube": true, "stiffness": 0.18,
					"colliders": _leg_colliders()})
		4:
			var leather := _cloth(LEATHER, 0.6)
			leather.cull_mode = BaseMaterial3D.CULL_BACK
			var torus := TorusMesh.new()
			torus.inner_radius = 0.96
			torus.outer_radius = 1.04
			torus.rings = 32
			torus.ring_segments = 6
			_mesh(hips, torus, leather, centre, Vector3(rx, 0.035 / 0.08, rz))
			var metal := StandardMaterial3D.new()
			metal.albedo_color = Color(0.62, 0.56, 0.42)
			metal.metallic = 0.85
			metal.roughness = 0.35
			var buckle := BoxMesh.new()
			buckle.size = Vector3(0.045, 0.038, 0.01)
			_mesh(hips, buckle, metal, centre + Vector3(0, 0, rz + 0.006))


func _build_panels() -> void:
	var kind: String = OUTFIT_SHAPES[look.outfit].panels
	if kind == "":
		return
	var waist := _waist()
	var centre: Vector3 = waist[0]
	var rx: float = waist[1] + 0.004
	var rz: float = waist[2] + 0.004
	var coat := kind == "coat"
	# Angles round the waist (0 = front, + = to the character's left).
	var angles := [0.0, 55.0, 110.0, 180.0, -110.0, -55.0]
	var length := 0.24
	var arc := 58.0
	if coat:
		angles = [40.0, 85.0, 135.0, 180.0, -135.0, -85.0, -40.0]
		length = 0.5
		arc = 52.0
	elif kind == "jacket":
		angles = [15.0, 60.0, 105.0, 150.0, -150.0, -105.0, -60.0, -15.0]
		length = 0.15
		arc = 47.0
	var mat := _cloth(look.dye(0))
	for a_deg: float in angles:
		var a := deg_to_rad(a_deg)
		var out := Vector3(sin(a), 0.0, cos(a))
		var at := centre + Vector3(out.x * rx, -0.03, out.z * rz)
		var tangent := Vector3(cos(a), 0.0, -sin(a))
		var span := arc / 360.0 * TAU * (rx + rz) * 0.5
		_ribbon("Hips", mat, {"anchor": at, "rest_dir": (Vector3.DOWN + out * 0.32).normalized(), "side": tangent, "facing": out,
			"length": length, "segments": 6 if coat else (3 if kind == "jacket" else 4), "width": span * 1.15,
			"width_end": span * (1.45 if coat else 1.3),
			"stiffness": 0.35, "stiffness_tip": 0.12, "damping": 0.9, "flutter": 0.6 if coat else 0.3,
			"colliders": _leg_colliders(0.012)})


## Hair styles: [volume, crown, front_line, nape_line, bangs, tufts] for the
## shell (outfit_hair), then the pieces on top.
const HAIR_SHELLS := [
	[],
	[0.007, 0.009, 1.738, 1.6, 0.55, 0.0],
	[0.004, 0.004, 1.748, 1.6, 0.0, 0.0],
	[0.005, 0.005, 1.748, 1.6, 0.0, 0.0],
	[0.013, 0.02, 1.73, 1.59, 0.85, 0.02],
	[0.013, 0.012, 1.735, 1.52, 1.0, 0.0],
]


func _build_hair() -> void:
	if look.hair == 0:
		return
	var tint := look.hair_tint()
	_build_hair_shell(HAIR_SHELLS[look.hair], tint)
	var head := _mount("Head")
	var hair := StandardMaterial3D.new()
	hair.albedo_color = tint
	hair.roughness = 0.5
	hair.cull_mode = BaseMaterial3D.CULL_DISABLED
	var accent := _cloth(look.dye(2))
	match look.hair:
		2: # Topknot on the crown.
			var sway := SwayPivot.new()
			sway.position = Vector3(0, 0.19, -0.06)
			head.add_child(sway)
			var bun := SphereMesh.new()
			bun.radius = 0.04
			bun.height = 0.07
			_mesh(sway, bun, hair, Vector3(0, 0.028, -0.012), Vector3(1.0, 1.0, 1.1))
			var tie := TorusMesh.new()
			tie.inner_radius = 0.018
			tie.outer_radius = 0.027
			_mesh(sway, tie, accent, Vector3(0, 0.0, 0.0), Vector3.ONE, Vector3(-0.35, 0, 0))
		3: # A long tail from a tie at the back of the head.
			var tie := TorusMesh.new()
			tie.inner_radius = 0.014
			tie.outer_radius = 0.024
			_mesh(head, tie, accent, Vector3(0, 0.1, -0.128), Vector3.ONE, Vector3(1.3, 0, 0))
			var gather := SphereMesh.new()
			gather.radius = 0.022
			gather.height = 0.04
			_mesh(head, gather, hair, Vector3(0, 0.1, -0.124))
			_ribbon("Head", hair, {"anchor": Vector3(0, 0.098, -0.14), "rest_dir": Vector3(0, -1.0, -0.4),
				"length": 0.44, "segments": 7, "width": 0.042, "width_end": 0.012, "tube": true,
				"stiffness": 0.22, "stiffness_tip": 0.03, "gravity": 7.0, "colliders": _back_colliders()})
		4: # Swept spikes: clumps off the crown and the back, a few over the brow.
			var sway := SwayPivot.new()
			sway.position = Vector3(0, 0.12, -0.03)
			sway.gain = 0.6
			head.add_child(sway)
			var centre := Vector3(0, 0.095, -0.01)
			# [elevation, azimuth (0 = straight back, + = left), length] in degrees / m.
			var spikes := [[72.0, 0.0, 0.15], [52.0, -42.0, 0.13], [52.0, 42.0, 0.13], [30.0, -85.0, 0.1],
				[30.0, 85.0, 0.1], [34.0, -18.0, 0.15], [34.0, 18.0, 0.15], [8.0, 0.0, 0.13],
				[10.0, -48.0, 0.11], [10.0, 48.0, 0.11], [58.0, 160.0, 0.08], [58.0, -160.0, 0.08], [62.0, 180.0, 0.09]]
			for sp: Array in spikes:
				var elev := deg_to_rad(sp[0])
				var azim := deg_to_rad(sp[1])
				var dir := Vector3(sin(azim) * cos(elev), sin(elev), -cos(azim) * cos(elev))
				var front := absf(sp[1]) > 120.0
				var axis := (dir + (Vector3(0, 0.6, 0.15) if front else Vector3(0, 0.3, -0.55))).normalized()
				var length: float = sp[2]
				var cone := CylinderMesh.new()
				cone.top_radius = 0.0
				cone.bottom_radius = 0.03 if not front else 0.024
				cone.height = length
				cone.radial_segments = 7
				cone.rings = 1
				var base := centre + dir * 0.1
				var mi := _mesh(sway, cone, hair, base + axis * length * 0.45 - sway.position)
				mi.basis = Basis(Quaternion(Vector3.UP, axis))
		5: # Shoulder-length: overlapping locks round the back and sides.
			var colliders := _back_colliders()
			colliders.append([_bone("Head"), _bone("HeadTop_End"), 0.1])
			var locks := StandardMaterial3D.new()
			locks.albedo_color = tint
			locks.roughness = 0.7
			locks.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
			locks.cull_mode = BaseMaterial3D.CULL_DISABLED
			for a_deg: float in [70.0, 92.0, 114.0, 136.0, 158.0, 180.0, 202.0, 224.0, 246.0, 268.0, 290.0]:
				var a := deg_to_rad(a_deg)
				var out := Vector3(sin(a), 0.0, cos(a))
				var side_lock := absf(out.z) < 0.45
				_ribbon("Head", locks, {"anchor": Vector3(out.x * 0.095, 0.045 if side_lock else 0.02, -0.01 + out.z * 0.118),
					"rest_dir": (Vector3.DOWN + out * 0.18).normalized(), "side": Vector3(cos(a), 0, -sin(a)),
					"facing": out, "length": 0.16 if side_lock else 0.15, "segments": 4, "width": 0.062,
					"width_end": 0.03, "stiffness": 0.32, "stiffness_tip": 0.1, "flutter": 0.25, "colliders": colliders})


## The scalp shell over the body's own surface mesh.
func _build_hair_shell(params: Array, tint: Color) -> void:
	var surface: MeshInstance3D = null
	for source: Node in skeleton.get_children():
		if source is MeshInstance3D and (source as MeshInstance3D).skin != null and not source.name.contains("Joints") \
				and (source as MeshInstance3D).mesh != null and (source as MeshInstance3D).mesh.has_meta("rest_baked"):
			surface = source
			break
	if surface == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = HAIR_SHADER
	mat.set_shader_parameter("hair_color", tint)
	for i in 6:
		mat.set_shader_parameter(["volume", "crown", "front_line", "nape_line", "bangs", "tufts"][i], params[i])
	var shell := MeshInstance3D.new()
	shell.name = "HairShell"
	shell.mesh = surface.mesh
	shell.skin = surface.skin
	shell.transform = surface.transform
	shell.material_override = mat
	skeleton.add_child(shell)
	shell.skeleton = shell.get_path_to(skeleton)
	_pieces.append(shell)


func _back_colliders() -> Array:
	return [
		[_bone("Neck"), _bone("Head"), 0.06],
		[_bone("Spine2"), _bone("Neck"), 0.11 + torso_bulk()],
		[_bone("Spine1"), _bone("Spine2"), 0.13 + torso_bulk()],
		[_bone("Spine2"), _bone("LeftArm"), 0.07],
		[_bone("Spine2"), _bone("RightArm"), 0.07],
	]


## A rigid piece (a bun, spikes) that sways a little against the head's
## acceleration on a damped spring.
class SwayPivot extends Node3D:
	var gain := 1.0
	var _last := Vector3.ZERO
	var _vel := Vector3.ZERO
	var _angle := Vector2.ZERO
	var _spin := Vector2.ZERO
	var _primed := false

	func _process(delta: float) -> void:
		if delta <= 0.0:
			return
		var at := global_position
		var vel := (at - _last) / delta
		_last = at
		if not _primed or vel.length() > 30.0:
			_primed = true
			_vel = Vector3.ZERO
			return
		var accel := (vel - _vel) / delta
		_vel = vel
		var local := get_parent_node_3d().global_basis.orthonormalized().inverse() * accel
		var drive := Vector2(local.z, -local.x) * 0.0025 * gain
		_spin += (drive - _angle * 90.0 - _spin * 9.0) * delta
		_angle += _spin * delta
		_angle = _angle.limit_length(0.35)
		rotation = Vector3(_angle.x, 0.0, _angle.y)
