class_name WandererLook
extends RefCounted
## How a wanderer looks: a recipe from their identity (colours, what is on
## their head, their outer layer, what they carry, how they stand), and the
## dressing of the X Bot rig from it, the way Tsumugi is dressed (the
## mentor's gi shader in other colours, simple meshes on bone attachments).
## Each archetype has its own silhouette: the traveller's straw hat and pack,
## the hermit's robe and back-staff, the rival's sleeveless top and school
## headband, the bounty-seeker's long coat tails, cap and scarf, the old
## watcher's shawl, headscarf and stoop, the pilgrim's white robe, cone hat
## and beads.
##
## The body itself (cloth painted on the skin, hair, belt, height and build)
## goes through the character creator's CharacterDresser with an Appearance
## made for the archetype (`appearance()`); the props above sit on top. The
## gi-shader dressing stays as the fallback when there is no dresser.

const A := WandererIdentity.Archetype
const GI_SHADER := preload("res://assets/story/shaders/mentor_gi.gdshader")
const SKINS := [Color(0.72, 0.56, 0.45), Color(0.62, 0.47, 0.37), Color(0.5, 0.36, 0.27), Color(0.8, 0.64, 0.52),
	Color(0.42, 0.3, 0.22), Color(0.68, 0.53, 0.4)]
const HAIRS := [Color(0.06, 0.05, 0.045), Color(0.16, 0.1, 0.06), Color(0.3, 0.2, 0.12), Color(0.1, 0.08, 0.07)]

const PALETTES := {
	A.TRAVELLER: [[Color(0.45, 0.38, 0.24), Color(0.22, 0.2, 0.16)], [Color(0.32, 0.4, 0.3), Color(0.2, 0.18, 0.15)],
		[Color(0.55, 0.42, 0.28), Color(0.25, 0.22, 0.2)]],
	A.HERMIT: [[Color(0.36, 0.36, 0.34), Color(0.3, 0.3, 0.28)], [Color(0.28, 0.3, 0.26), Color(0.24, 0.25, 0.22)],
		[Color(0.42, 0.38, 0.32), Color(0.34, 0.31, 0.26)]],
	A.RIVAL: [[Color(0.1, 0.14, 0.32), Color(0.06, 0.06, 0.08)], [Color(0.42, 0.08, 0.08), Color(0.08, 0.07, 0.07)],
		[Color(0.08, 0.08, 0.09), Color(0.3, 0.27, 0.22)], [Color(0.86, 0.84, 0.78), Color(0.12, 0.13, 0.2)]],
	A.BOUNTY: [[Color(0.16, 0.14, 0.12), Color(0.1, 0.1, 0.1)], [Color(0.22, 0.2, 0.17), Color(0.12, 0.11, 0.1)],
		[Color(0.14, 0.17, 0.2), Color(0.09, 0.09, 0.1)]],
	A.WATCHER: [[Color(0.3, 0.22, 0.3), Color(0.2, 0.17, 0.2)], [Color(0.28, 0.3, 0.38), Color(0.2, 0.2, 0.24)]],
	A.PILGRIM: [[Color(0.88, 0.87, 0.82), Color(0.84, 0.83, 0.78)], [Color(0.8, 0.78, 0.7), Color(0.74, 0.72, 0.64)]],
}
const ACCENTS := [Color(0.62, 0.12, 0.1), Color(0.12, 0.3, 0.55), Color(0.8, 0.62, 0.2), Color(0.2, 0.45, 0.3),
	Color(0.9, 0.88, 0.82), Color(0.08, 0.08, 0.09)]


## The recipe for `id` (deterministic from `rng`).
static func recipe(id: WandererIdentity, rng: RandomNumberGenerator) -> Dictionary:
	var palettes: Array = PALETTES[id.archetype]
	var pal: Array = palettes[rng.randi() % palettes.size()]
	var r := {
		"top": pal[0], "trousers": pal[1], "skin": SKINS[rng.randi() % SKINS.size()],
		"hair": HAIRS[rng.randi() % HAIRS.size()], "accent": ACCENTS[rng.randi() % ACCENTS.size()],
		"wraps": Color(0.86, 0.84, 0.78), "hands": "wrapped", "sleeves": "long",
		"hair_style": ["short", "tail", "bun", "short"][rng.randi() % 4],
		"headwear": "none", "outer": "none", "pack": "none", "staff": false, "cane": false,
		"beads": false, "scarf": false, "height": rng.randf_range(0.96, 1.04), "hunch": 0.0,
	}
	match id.archetype:
		A.TRAVELLER:
			r.headwear = ["straw_cone", "wide_brim"][rng.randi() % 2]
			r.pack = ["backpack", "bedroll"][rng.randi() % 2]
			r.sleeves = "rolled"
			r.hands = "bare" if rng.randf() < 0.5 else "wrapped"
			r.staff = rng.randf() < 0.35
		A.HERMIT:
			r.outer = "robe"
			r.hair_style = ["long", "bald", "bun"][rng.randi() % 3]
			r.hair = Color(0.55, 0.53, 0.5) if rng.randf() < 0.6 else r.hair
			r.staff = true
			r.beads = rng.randf() < 0.5
			r.hands = "bare"
		A.RIVAL:
			r.headwear = "headband"
			r.sleeves = "bare"
			r.hair_style = ["short", "tail"][rng.randi() % 2]
			r.wraps = r.accent.darkened(0.2) if rng.randf() < 0.4 else Color(0.86, 0.84, 0.78)
		A.BOUNTY:
			r.outer = "coat"
			r.headwear = ["cap", "hood"][rng.randi() % 2]
			r.scarf = true
			r.hands = "gloved"
			r.wraps = Color(0.09, 0.08, 0.07)
			r.pack = "gourd"
		A.WATCHER:
			r.outer = "shawl"
			r.headwear = "headscarf"
			r.hair = Color(0.78, 0.77, 0.74)
			r.hair_style = "bun"
			r.hands = "bare"
			r.skin = (r.skin as Color).lightened(0.04)
			r.height = rng.randf_range(0.9, 0.94)
			r.hunch = 1.0
			r.cane = true
		A.PILGRIM:
			r.outer = "robe"
			r.headwear = "straw_cone"
			r.beads = true
			r.staff = true
			r.hands = "wrapped"
			r.accent = Color(0.55, 0.12, 0.1)
	return r


## Outfit per archetype (Appearance.OUTFITS): what each wears under the props.
const OUTFIT_FOR := {
	A.TRAVELLER: [3, 0, 4], A.HERMIT: [2, 4], A.RIVAL: [1, 0, 6], A.BOUNTY: [3], A.WATCHER: [4], A.PILGRIM: [4, 0],
}
## Belt per archetype (Appearance.BELTS).
const BELT_FOR := {A.TRAVELLER: [3, 4], A.HERMIT: [3, 1], A.RIVAL: [2, 1], A.BOUNTY: [4], A.WATCHER: [1], A.PILGRIM: [2]}
## Headwear that covers the hair (keeps the dresser's hair short under it).
const COVERS_HAIR := ["straw_cone", "wide_brim", "cap", "hood", "headscarf"]


## The creator's Appearance for wanderer `id` with recipe `r`: a seeded
## random look, then the archetype's outfit and belt, dyes nearest the
## recipe's colours, hair to match (short under a hat), and the height.
static func appearance(id: WandererIdentity, r: Dictionary) -> Appearance:
	var a := Appearance.random(id.seed)
	a.name = id.given
	var rng := RandomNumberGenerator.new()
	rng.seed = id.seed * 31 + 7
	var outfits: Array = OUTFIT_FOR.get(id.archetype, [0])
	a.outfit = int(outfits[rng.randi() % outfits.size()])
	var belts: Array = BELT_FOR.get(id.archetype, [1])
	a.belt = int(belts[rng.randi() % belts.size()])
	a.primary = _nearest_dye(r.top)
	a.secondary = _nearest_dye(r.trousers)
	a.accent = _nearest_dye(r.accent)
	a.hair_color = _nearest(Appearance.HAIR_COLORS, r.hair)
	a.skin = _nearest_color(Appearance.SKIN_TONES, r.skin)
	var style := String(r.hair_style)
	a.hair = {"bald": 0, "short": 1, "bun": 2, "tail": 3, "long": 5}.get(style, 1)
	if String(r.headwear) in COVERS_HAIR:
		a.hair = 0 if style == "bald" else 1
	match String(r.hands):
		"bare":
			a.wraps = 0 if rng.randf() < 0.6 else 3
		"gloved":
			a.wraps = 0
		_:
			a.wraps = [1, 2, 4][rng.randi() % 3]
	a.footwear = 3 if id.archetype == A.BOUNTY else (2 if id.archetype in [A.PILGRIM, A.TRAVELLER] else a.footwear)
	a.height = clampf((float(r.height) - Appearance.HEIGHT_SCALE.x) / (Appearance.HEIGHT_SCALE.y - Appearance.HEIGHT_SCALE.x), 0.0, 1.0)
	if id.archetype == A.WATCHER:
		a.build = minf(a.build, 0.3)
	return a


static func _nearest_dye(c: Color) -> int:
	return _nearest(Appearance.DYES, c)


## Index of the [name, colour] entry nearest `c`.
static func _nearest(list: Array, c: Color) -> int:
	var colors: Array = []
	for entry: Array in list:
		colors.append(entry[1])
	return _nearest_color(colors, c)


static func _nearest_color(colors: Array, c: Color) -> int:
	var best := 0
	var best_d := INF
	for i in colors.size():
		var o: Color = colors[i]
		var d := Vector3(o.r - c.r, o.g - c.g, o.b - c.b).length_squared()
		if d < best_d:
			best_d = d
			best = i
	return best


## Dresses wanderer `w` (a SparringPartner) with recipe `r`. Returns the
## pivots of anything that should stream behind (headband and scarf tails).
## With an identity, the body goes through the CharacterDresser.
static func dress(w: Node3D, r: Dictionary, id: WandererIdentity = null) -> Array[Node3D]:
	var tails: Array[Node3D] = []
	var dressed: CharacterDresser = null
	if id != null:
		dressed = CharacterDresser.dress(w.get(&"model"), appearance(id, r))
	if dressed != null:
		return _props(w, r, tails, true)
	var weave := NoiseTexture2D.new()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.09
	noise.seed = int(r.get("height", 1.0) * 1000.0)
	weave.noise = noise
	weave.seamless = true
	weave.width = 256
	weave.height = 256
	weave.generate_mipmaps = true
	var model: Node3D = w.get(&"model")
	var skeleton: Skeleton3D = w.get(&"skeleton")
	var visual: Node3D = w.get(&"visual")
	for source: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var parts := PackedInt32Array()
		parts.resize(128)
		for b in mini(source.skin.get_bind_count(), 128):
			var bone := source.skin.get_bind_bone(b)
			var bone_name := source.skin.get_bind_name(b)
			if bone >= 0:
				bone_name = skeleton.get_bone_name(bone)
			parts[b] = part_for(bone_name, r)
		var material := ShaderMaterial.new()
		material.shader = GI_SHADER
		material.set_shader_parameter("bind_part", parts)
		material.set_shader_parameter("weave", weave)
		material.set_shader_parameter("top_color", r.top)
		material.set_shader_parameter("trouser_color", r.trousers)
		material.set_shader_parameter("skin_color", r.skin)
		material.set_shader_parameter("joint_color", r.wraps)
		source.material_override = material
	visual.scale = Vector3.ONE * float(r.height)
	return _props(w, r, tails, false)


## The props on bone attachments. `dressed`: the body came from the
## CharacterDresser (it has the hair, belt and garment shapes already).
static func _props(w: Node3D, r: Dictionary, tails: Array[Node3D], dressed: bool) -> Array[Node3D]:
	var top := _cloth(r.top)
	var dark := _cloth((r.trousers as Color).darkened(0.15))
	var accent := _cloth(r.accent)
	var hair := _cloth(r.hair, 0.6)
	var straw := _cloth(Color(0.62, 0.52, 0.3), 0.95)
	var wood := _cloth(Color(0.32, 0.22, 0.13), 0.8)
	var hips := _attach(w, "mixamorig_Hips")
	var chest := _attach(w, "mixamorig_Spine2")
	var head := _attach(w, "mixamorig_Head")
	var neck := _attach(w, "mixamorig_Neck")

	# A sash at the waist for everyone (accent for the rival and pilgrim).
	var sash_mat := accent if r.headwear == "headband" or r.beads else dark
	if not dressed:
		_add(hips, _torus(0.135, 0.17), sash_mat, Vector3(0, 7.5, 1.2), Vector3.ZERO, Vector3(1.0, 1.15, 0.78))

	# Hair.
	match "" if dressed else String(r.hair_style):
		"short", "tail", "bun", "long":
			_add(head, _hemisphere(0.108, 0.2), hair, Vector3(0, 8.2, -1.8), Vector3(-0.3, 0, 0), Vector3(1.0, 1.08, 1.1))
	match "" if dressed else String(r.hair_style):
		"tail":
			_add(head, _capsule(0.024, 0.13), hair, Vector3(0, 6.0, -11.5), Vector3(0.6, 0, 0))
		"bun":
			_add(head, _sphere(0.05), hair, Vector3(0, 15.0, -9.0), Vector3.ZERO)
		"long":
			_add(head, _box(Vector3(0.16, 0.3, 0.04)), hair, Vector3(0, -6.0, -10.5), Vector3(0.12, 0, 0))

	# Headwear.
	match String(r.headwear):
		"straw_cone":
			_add(head, _cone(0.3, 0.0, 0.15), straw, Vector3(0, 19.0, 0.5), Vector3(-0.08, 0, 0))
			_add(head, _cone(0.3, 0.29, 0.012), straw, Vector3(0, 11.9, 0.5), Vector3(-0.08, 0, 0))
		"wide_brim":
			_add(head, _cone(0.27, 0.27, 0.012), straw, Vector3(0, 14.5, 0.5), Vector3(-0.06, 0, 0))
			_add(head, _cone(0.1, 0.115, 0.1), straw, Vector3(0, 19.0, 0.0), Vector3(-0.06, 0, 0))
			_add(head, _cone(0.117, 0.117, 0.022), accent, Vector3(0, 15.6, 0.0), Vector3(-0.06, 0, 0))
		"headband":
			_add(head, _torus(0.1, 0.115), accent, Vector3(0, 9.5, 0.6), Vector3(-0.14, 0, 0), Vector3(0.98, 1.6, 1.08))
			for i in 2:
				tails.append(_tail(head, Vector3((i - 0.5) * 2.4, 10.4, -11.4), Vector3(0.032, 0.26, 0.004), accent))
		"cap":
			_add(head, _cone(0.1, 0.113, 0.085), dark, Vector3(0, 15.5, -0.5), Vector3(-0.15, 0, 0))
			_add(head, _box(Vector3(0.15, 0.012, 0.09)), dark, Vector3(0, 13.0, 11.0), Vector3(-0.25, 0, 0))
		"hood":
			_add(head, _hemisphere(0.15, 0.26), dark, Vector3(0, 7.0, -3.5), Vector3(-0.35, 0, 0), Vector3(1.0, 1.1, 1.15))
		"headscarf":
			_add(head, _hemisphere(0.13, 0.22), accent, Vector3(0, 7.5, -2.5), Vector3(-0.3, 0, 0), Vector3(1.0, 1.1, 1.12))
			_add(head, _box(Vector3(0.2, 0.16, 0.012)), accent, Vector3(0, -2.0, -9.5), Vector3(0.15, 0, 0))

	# Outer layer (dressed: the outfit's coat tails and hakama do the robe and
	# coat; the shawl stays).
	match "" if dressed and r.outer in ["coat", "robe"] else String(r.outer):
		"robe":
			for side in 2:
				var z := 10.0 if side == 0 else -11.0
				var tilt := 0.12 if side == 0 else -0.14
				_add(hips, _box(Vector3(0.36, 0.72, 0.012)), top, Vector3(0, -32.0, z), Vector3(tilt, 0, 0))
			_add(chest, _torus(0.15, 0.19), top, Vector3(0, 2.0, 1.0), Vector3(0.2, 0, 0), Vector3(1.0, 0.7, 0.8))
		"coat":
			for side in 2:
				var x := 9.0 if side == 0 else -9.0
				_add(hips, _box(Vector3(0.19, 0.78, 0.014)), top, Vector3(x, -34.0, -11.5), Vector3(-0.16, 0, x * 0.008))
			_add(chest, _box(Vector3(0.4, 0.07, 0.24)), top, Vector3(0, 14.0, -1.0), Vector3.ZERO)
		"shawl":
			_add(chest, _hemisphere(0.25, 0.3), accent, Vector3(0, 6.0, -1.0), Vector3(-0.1, 0, 0), Vector3(1.0, 0.75, 0.85))
			_add(chest, _box(Vector3(0.42, 0.3, 0.012)), accent, Vector3(0, -6.0, -12.5), Vector3(0.12, 0, 0))
			# A long skirt.
			for side in (0 if dressed else 2):
				var z := 10.0 if side == 0 else -11.0
				_add(hips, _box(Vector3(0.38, 0.76, 0.012)), dark, Vector3(0, -34.0, z), Vector3(0.1 if side == 0 else -0.12, 0, 0))

	# Carried things.
	match String(r.pack):
		"backpack":
			_add(chest, _box(Vector3(0.3, 0.36, 0.16)), wood, Vector3(0, -6.0, -20.0), Vector3.ZERO)
			_add(chest, _cone(0.055, 0.055, 0.36), _cloth(Color(0.5, 0.18, 0.12)), Vector3(0, 15.0, -20.0), Vector3(0, 0, PI / 2))
		"bedroll":
			_add(chest, _cone(0.075, 0.075, 0.42), _cloth(Color(0.28, 0.32, 0.4)), Vector3(0, -12.0, -16.0), Vector3(0, 0, PI / 2))
			_add(chest, _box(Vector3(0.04, 0.5, 0.01)), dark, Vector3(8.0, 0.0, -13.0), Vector3(0, 0, 0.5))
		"gourd":
			_add(hips, _sphere(0.06), straw, Vector3(15.0, 2.0, 2.0), Vector3.ZERO)
			_add(hips, _sphere(0.04), straw, Vector3(15.0, 10.0, 2.0), Vector3.ZERO)
	if r.staff:
		_add(chest, _cone(0.017, 0.017, 1.65), wood, Vector3(0, -8.0, -15.0), Vector3(0, 0, 0.55))
		if r.beads:
			_add(chest, _torus(0.03, 0.04), _cloth(Color(0.7, 0.6, 0.3), 0.4), Vector3(-42.0, 64.0, -15.0), Vector3(PI / 2, 0, 0.55))
	if r.beads:
		_add(neck, _torus(0.085, 0.1), _cloth(Color(0.25, 0.14, 0.08), 0.5), Vector3(0, -2.0, 3.0), Vector3(0.6, 0, 0), Vector3(1.1, 1.0, 1.25))
	if r.scarf:
		_add(neck, _torus(0.07, 0.11), accent, Vector3(0, 3.0, 1.5), Vector3(0.1, 0, 0), Vector3(1.0, 1.4, 1.1))
		tails.append(_tail(neck, Vector3(5.0, 3.0, -7.0), Vector3(0.07, 0.34, 0.006), accent))
	if r.cane:
		var hand := _attach(w, "mixamorig_RightHand")
		_add(hand, _cone(0.014, 0.014, 0.9), wood, Vector3(0, 6.0, 2.0), Vector3(PI / 2, 0, 0))
	return tails


## Which part of the gi shader a bone's skin is (0 top, 1 trousers, 2 skin, 3 wraps).
static func part_for(bone_name: String, r: Dictionary) -> int:
	var n := bone_name.trim_prefix("mixamorig_")
	if n.begins_with("Head") or n.ends_with("Eye") or n == "Neck":
		return 2
	if n.contains("Hand"):
		return 2 if r.hands == "bare" else 3
	if n.contains("ForeArm"):
		return 0 if r.sleeves == "long" else 2
	if n.ends_with("Arm"):
		return 2 if r.sleeves == "bare" else 0
	if n.contains("Leg") or n.contains("Foot") or n.contains("Toe") or n == "Hips":
		return 1
	return 0


# --- Meshes ------------------------------------------------------------------------

static func _attach(w: Node3D, bone_name: String) -> BoneAttachment3D:
	var attach := BoneAttachment3D.new()
	attach.bone_name = bone_name
	(w.get(&"skeleton") as Skeleton3D).add_child(attach)
	return attach


## A mesh on an attachment (positions in the rig's centimetres).
static func _add(parent: Node3D, mesh: Mesh, material: Material, at: Vector3, rot: Vector3, scale := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	m.scale = scale / 0.01
	m.position = at
	m.rotation = rot
	parent.add_child(m)
	return m


static func _tail(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	_add(pivot, _box(size), material, Vector3(0, -size.y * 50.0, 0), Vector3.ZERO)
	return pivot


static func _cloth(color: Color, roughness := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 16
	s.rings = 8
	return s


static func _hemisphere(radius: float, height: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = height
	s.is_hemisphere = true
	return s


static func _capsule(radius: float, height: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	return c


static func _cone(bottom: float, top_: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = bottom
	c.top_radius = top_
	c.height = height
	c.radial_segments = 20
	c.rings = 1
	return c


static func _torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 24
	t.ring_segments = 8
	return t
