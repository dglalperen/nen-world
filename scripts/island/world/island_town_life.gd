class_name IslandTownLife
extends IslandBuilder
## The town lived in, with nobody about: the island's people are only ever
## visitors, but its town looks as if its own folk just stepped inside.
##   - washing on lines strung between the houses, stirring in the wind
##   - noren curtains over the shop doors, each with its trade's character,
##     and a white paper lantern under the eave that lights at dusk
##   - potted plants by the doors; baskets of fish on the quay and outside
##     the fishmonger; crates and barrels stacked behind the market stalls,
##     by the inn and the storehouse; a handcart left by the cross street
##   - smoke from the inn's chimney and a house's, greyer by day, dim by night
##   - sparrows pecking on the square and the quay by day (StoryBirds, the
##     valley's flocks: they feel aura and burst up from Ren)
## Doors come from IslandTown.house_frame, so every curtain hangs on a door.
## Props stand off the streets, lanes and the square's middle; anything that
## blocks a body has a collider (thin ones the camera fades, like the
## valley's dressing). Cloth sways in a small vertex shader; Low hangs it
## still and draws half the smoke.

## Shops: house id -> [kanji on the noren, cloth colour, what stands by the door].
const SHOPS := {
	"house_w1": ["魚", Color(0.16, 0.2, 0.38), "fish"],
	"house_e1": ["茶", Color(0.22, 0.28, 0.18), "pot"],
	"house_w3": ["米", Color(0.62, 0.46, 0.18), "pot"],
	"house_e3": ["酒", Color(0.5, 0.16, 0.1), "pot"],
	"house_w2": ["薬", Color(0.12, 0.14, 0.24), "pot"],
	"house_e2": ["布", Color(0.36, 0.22, 0.3), "pot"],
}
## Shops whose eave carries a paper lantern (each is a light at dusk).
const LANTERN_SHOPS := ["house_w1", "house_e1", "house_e3", "house_w2"]
## Washing lines: from (x, z) to (x, z) on the terrace.
const LINES := [
	[Vector2(-17.4, 135.0), Vector2(-11.6, 138.4)],
	[Vector2(12.1, 138.4), Vector2(17.4, 135.2)],
	[Vector2(-15.9, 88.7), Vector2(-15.9, 93.9)],
	[Vector2(17.6, 125.2), Vector2(24.6, 125.2)],
]
const LINE_HEIGHT := 2.15
## StoryBirds, loaded by path when the flocks land (not a static type here).
const BIRDS := "res://scripts/story/wildlife.gd"
## Stacks of cargo: centre (x, z) and how many pieces.
const STACKS := [
	[Vector2(-23.0, 100.2), 3], [Vector2(-29.0, 100.3), 2], [Vector2(-23.0, 115.6), 2], [Vector2(-29.2, 115.6), 3],
	[Vector2(31.3, 115.6), 3], [Vector2(28.6, 136.2), 2],
]
## Fish baskets on the quay.
const QUAY_BASKETS := [Vector2(-6.2, 143.4), Vector2(-7.1, 142.7), Vector2(5.9, 143.6)]
const CART := [Vector2(-15.6, 125.4), 0.5]
## Chimneys: base (x, z), top height above the terrace.
const CHIMNEYS := [[Vector2(31.2, 120.5), 7.8], [Vector2(26.7, 137.5), 5.0]]
## Sparrow flocks (x, z), on paving.
const FLOCKS := [Vector2(7.0, 116.0), Vector2(-20.0, 142.6)]
const WASHING := [Color(0.92, 0.9, 0.84), Color(0.86, 0.87, 0.9), Color(0.2, 0.25, 0.42), Color(0.7, 0.6, 0.42),
	Color(0.58, 0.68, 0.78), Color(0.9, 0.86, 0.76), Color(0.42, 0.2, 0.16)]
const CLOTH_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 albedo : source_color = vec3(0.9);
uniform float height = 0.7;
uniform float sway = 0.06;
void vertex() {
	vec3 wp = NODE_POSITION_WORLD;
	float pin = clamp((height * 0.5 - VERTEX.y) / height, 0.0, 1.0);
	float t = TIME * 1.5 + wp.x * 0.7 + wp.z * 0.45;
	float gust = 0.6 + 0.4 * sin(TIME * 0.31 + wp.x * 0.05);
	VERTEX.z += sin(t) * sway * gust * pin * pin;
	VERTEX.x += sin(t * 0.7 + 1.3) * sway * 0.25 * pin;
}
void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = 0.95;
	BACKLIGHT = albedo * 0.25;
}
"""

## Built once per town (instance, not static: static resources outlive the
## renderer at exit and crash the quit).
var _cloth_shader: Shader
var _meshes := {}

var flocks: Array[Node3D] = []
var _smoke: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _low := false


func _ready() -> void:
	_rng.seed = 5150
	_low = GraphicsQuality.level(&"effects") == GraphicsQuality.LOW
	_build_shops()
	_build_washing()
	_build_cargo()
	_build_cart()
	_build_chimneys()
	_add_flocks.call_deferred()


# --- Cloth --------------------------------------------------------------------------------------

## A hanging cloth quad `size` at `xf` (top edge pinned): swaying on Medium
## and up, still on Low.
func _cloth(size: Vector2, xf: Transform3D, color: Color, sway := 0.06) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if size.x < 0.3 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.visibility_range_end = 70.0
	mi.visibility_range_end_margin = 6.0
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if _low:
		mi.material_override = IslandArch.cloth(color)
	else:
		if _cloth_shader == null:
			_cloth_shader = Shader.new()
			_cloth_shader.code = CLOTH_SHADER
		var m := ShaderMaterial.new()
		m.shader = _cloth_shader
		m.set_shader_parameter("albedo", color)
		m.set_shader_parameter("height", size.y)
		m.set_shader_parameter("sway", sway)
		mi.material_override = m
	add_child(mi)
	return mi


# --- Shops ----------------------------------------------------------------------------------------

func _build_shops() -> void:
	for id: String in SHOPS:
		var shop: Array = SHOPS[id]
		var f := IslandTown.house_frame(id)
		var xf: Transform3D = f.xf
		var door_x: float = f.door_x
		var front: float = float(f.d) * 0.5
		# The noren: a dark rod over the door, three cloth panels, the trade's
		# character across the middle one.
		var m := ArchMesh.Merger.new()
		m.box(Vector3(1.5, 0.045, 0.045), IslandArch.at(door_x, 2.44, front + 0.13), IslandArch.mat("timber_dark"), 0.0, 0)
		for k in 3:
			var local := Transform3D(Basis.IDENTITY, Vector3(door_x + (k - 1) * 0.48, 2.06, front + 0.12))
			_cloth(Vector2(0.46, 0.72), xf * local, shop[1], 0.015)
		var mark := ArchMaterials.carving(str(shop[0]), 0.26 / 96.0, Color(0.95, 0.93, 0.86, 0.95))
		mark.transform = xf * Transform3D(Basis.IDENTITY, Vector3(door_x, 2.12, front + 0.15))
		add_child(mark)
		# Toward the middle of the front from the door: what stands there.
		var side := 1.0 if door_x < 0.0 else -1.0
		var by := xf * Vector3(door_x + side * 1.0, 0.0, front + 0.42)
		if shop[2] == "fish":
			_basket(by, _rng.randf() * TAU)
			_basket(xf * Vector3(door_x + side * 1.62, 0.0, front + 0.4), _rng.randf() * TAU)
		else:
			_pot(by)
		if id in LANTERN_SHOPS:
			# A white paper lantern on a bracket under the eave, the far side
			# of the door.
			var lx := door_x - side * 1.0
			m.box(Vector3(0.05, 0.05, 0.62), IslandArch.at(lx, 2.86, front + 0.31), IslandArch.mat("timber_dark"), 0.0, 2)
			var lantern := IslandArch.hanging_lantern(false)
			for i in lantern.get_surface_count():
				m.add(lantern, IslandArch.at(lx, 2.86, front + 0.58), lantern.surface_get_material(i), i)
			lantern_point(xf * Vector3(lx, 2.42, front + 0.58), 0.55, 5.0)
		mesh_at(m.commit(), xf, 90.0)


## A potted plant: a terracotta pot and a round, clipped shrub.
func _pot(at: Vector3) -> void:
	var mesh := _pot_mesh(_rng.randi() % 2)
	mesh_at(mesh, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at), 60.0)
	solid_cylinder(at, 0.22, 0.6, "stone")


func _pot_mesh(variant: int) -> ArrayMesh:
	var key := "pot:%d" % variant
	if _meshes.has(key):
		return _meshes[key]
	var m := ArchMesh.Merger.new()
	var clay := SlipFx.prop_material(Color(0.62, 0.33, 0.2), 0.8)
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.15, 0), Vector2(0.2, 0.3), Vector2(0.23, 0.34), Vector2(0.23, 0.38),
		Vector2(0.19, 0.38), Vector2(0.19, 0.33), Vector2(0, 0.33)]), Transform3D.IDENTITY, clay, 14)
	var leaf := SlipFx.prop_material(Color(0.22, 0.36, 0.16) if variant == 0 else Color(0.3, 0.42, 0.18), 0.9)
	var blobs := [[Vector3(0, 0.56, 0), 0.24], [Vector3(0.1, 0.72, 0.05), 0.17], [Vector3(-0.08, 0.68, -0.06), 0.16]] if variant == 0 \
		else [[Vector3(0, 0.5, 0), 0.2], [Vector3(0.05, 0.78, 0), 0.13], [Vector3(-0.04, 0.98, 0.02), 0.09]]
	for b: Array in blobs:
		var sphere := SphereMesh.new()
		sphere.radius = b[1]
		sphere.height = float(b[1]) * 1.7
		sphere.radial_segments = 10
		sphere.rings = 6
		m.add(sphere, Transform3D(Basis.IDENTITY, b[0]), leaf, 0)
	var mesh := m.commit()
	_meshes[key] = mesh
	return mesh


## A shallow rattan basket of silver fish.
func _basket(at: Vector3, yaw: float) -> void:
	mesh_at(_basket_mesh(), Transform3D(Basis(Vector3.UP, yaw), at), 50.0)
	solid_cylinder(at, 0.3, 0.3, "wood")


func _basket_mesh() -> ArrayMesh:
	if _meshes.has("basket"):
		return _meshes["basket"]
	var m := ArchMesh.Merger.new()
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.24, 0), Vector2(0.31, 0.16), Vector2(0.33, 0.2), Vector2(0.29, 0.2),
		Vector2(0.27, 0.15), Vector2(0, 0.12)]), Transform3D.IDENTITY, IslandArch.mat("rattan"), 14)
	var scale_mat := StandardMaterial3D.new()
	scale_mat.albedo_color = Color(0.62, 0.66, 0.68)
	scale_mat.metallic = 0.4
	scale_mat.roughness = 0.35
	var fish := SphereMesh.new()
	fish.radius = 0.5
	fish.height = 1.0
	fish.radial_segments = 8
	fish.rings = 5
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 6:
		var a := k * TAU / 6.0 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(0.04, 0.17)
		var basis := Basis(Vector3.UP, a + PI * 0.5).scaled(Vector3(0.07, 0.05, 0.3))
		m.add(fish, Transform3D(basis, Vector3(cos(a) * r, 0.15 + k * 0.006, sin(a) * r)), scale_mat, 0)
	var mesh := m.commit()
	_meshes["basket"] = mesh
	return mesh


# --- Washing ------------------------------------------------------------------------------------

func _build_washing() -> void:
	var y := IslandLayout.TOWN_Y
	var m := ArchMesh.Merger.new()
	var dark := IslandArch.mat("timber_dark")
	for line: Array in LINES:
		var a: Vector2 = line[0]
		var b: Vector2 = line[1]
		for p: Vector2 in [a, b]:
			m.box(Vector3(0.1, LINE_HEIGHT + 0.15, 0.1), IslandArch.at(p.x, y + (LINE_HEIGHT + 0.15) * 0.5, p.y), dark, 0.01, 1)
			solid_cylinder(Vector3(p.x, y, p.y), 0.09, LINE_HEIGHT + 0.15, "wood")
		var a3 := Vector3(a.x, y + LINE_HEIGHT, a.y)
		var b3 := Vector3(b.x, y + LINE_HEIGHT, b.y)
		var sag := 0.18
		var pts := PackedVector3Array()
		for i in 9:
			var u := i / 8.0
			pts.append(a3.lerp(b3, u) + Vector3.DOWN * sin(u * PI) * sag)
		m.tube(pts, 0.012, Transform3D.IDENTITY, IslandArch.mat("rope"), 5)
		# Garments along it, pegged at the top, facing across the line.
		var dir := (b3 - a3)
		var length := Vector2(dir.x, dir.z).length()
		var yaw := atan2(-dir.z, dir.x)
		var along := 0.45
		while along < length - 0.4:
			var u := along / length
			var top := a3.lerp(b3, u) + Vector3.DOWN * (sin(u * PI) * sag + 0.02)
			var kind := _rng.randi() % 3
			var size := [Vector2(0.62, 0.82), Vector2(0.46, 0.5), Vector2(0.3, 0.38)][kind] as Vector2
			size *= _rng.randf_range(0.9, 1.1)
			var color: Color = WASHING[_rng.randi() % WASHING.size()]
			_cloth(size, Transform3D(Basis(Vector3.UP, yaw), top + Vector3.DOWN * size.y * 0.5), color, 0.07)
			along += size.x + _rng.randf_range(0.12, 0.3)
	mesh_at(m.commit(), Transform3D.IDENTITY, 80.0)


# --- Cargo and the cart -------------------------------------------------------------------------

func _build_cargo() -> void:
	var y := IslandLayout.TOWN_Y
	var barrel := _barrel_mesh()
	for stack: Array in STACKS:
		var c: Vector2 = stack[0]
		for k in int(stack[1]):
			var at := Vector3(c.x + (k - 1) * 0.72 + _rng.randf_range(-0.08, 0.08), y, c.y + _rng.randf_range(-0.15, 0.15))
			if k % 2 == 0:
				var size := 0.7 if k == 0 else 0.6
				var crate := ArchPieces.crate(size, _rng.randf() * 10.0)
				crate.transform = Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.2, 0.2)), at + Vector3.UP * size * 0.5)
				crate.visibility_range_end = 70.0
				add_child(crate)
				solid_box(Transform3D(Basis.IDENTITY, at), Vector3.ONE * size * 0.95, Vector3.UP * size * 0.5, "wood")
				if k == 0:
					# A smaller crate up on the first.
					var top := ArchPieces.crate(0.45, _rng.randf() * 10.0)
					top.transform = Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.5, 0.5)), at + Vector3.UP * (size + 0.225))
					top.visibility_range_end = 70.0
					add_child(top)
			else:
				mesh_at(barrel, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), at), 70.0)
				solid_cylinder(at, 0.32, 0.8, "wood")
	for p: Vector2 in QUAY_BASKETS:
		_basket(Vector3(p.x, y + 0.03, p.y), _rng.randf() * TAU)


func _barrel_mesh() -> ArrayMesh:
	if _meshes.has("barrel"):
		return _meshes["barrel"]
	var m := ArchMesh.Merger.new()
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.28, 0), Vector2(0.33, 0.4), Vector2(0.28, 0.8), Vector2(0, 0.8)]), Transform3D.IDENTITY, IslandArch.mat("timber_planks"), 14)
	for by: float in [0.12, 0.68]:
		m.lathe(PackedVector2Array([Vector2(0, by - 0.03), Vector2(0.31, by - 0.03), Vector2(0.31, by + 0.03), Vector2(0, by + 0.03)]), Transform3D.IDENTITY, IslandArch.mat("timber_dark"), 14)
	var mesh := m.commit()
	_meshes["barrel"] = mesh
	return mesh


## A two-wheeled handcart, shafts down, a couple of sacks still on it.
func _build_cart() -> void:
	var p: Vector2 = CART[0]
	var xf := Transform3D(Basis(Vector3.UP, float(CART[1])), Vector3(p.x, IslandLayout.TOWN_Y, p.y))
	var m := ArchMesh.Merger.new()
	var planks := IslandArch.mat("timber_planks")
	var dark := IslandArch.mat("timber_dark")
	# The bed tilts forward onto its shafts' tips.
	var tilt := Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 0.0, 0))
	m.box(Vector3(1.0, 0.07, 1.5), tilt * IslandArch.at(0, 0.66, 0), planks, 0.006, 0)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0.05, 0.22, 1.5), tilt * IslandArch.at(s * 0.5, 0.8, 0), planks, 0.004, 2)
		m.box(Vector3(0.07, 0.07, 1.4), tilt * IslandArch.at(s * 0.42, 0.6, 1.2), dark, 0.005, 2)
		# Wheels: a rim, a hub and four spokes.
		var wheel := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(s * 0.6, 0.4, -0.15))
		m.lathe(PackedVector2Array([Vector2(0.34, -0.035), Vector2(0.4, -0.035), Vector2(0.4, 0.035), Vector2(0.34, 0.035)]), wheel, dark, 18, false)
		m.lathe(PackedVector2Array([Vector2(0, -0.07), Vector2(0.07, -0.07), Vector2(0.07, 0.07), Vector2(0, 0.07)]), wheel, dark, 10)
		for k in 4:
			var spoke := Transform3D(Basis(Vector3.RIGHT, k * PI * 0.25), Vector3(s * 0.6, 0.4, -0.15))
			m.box(Vector3(0.03, 0.7, 0.03), spoke, planks, 0.0, 1)
	m.box(Vector3(1.3, 0.05, 0.05), IslandArch.at(0, 0.4, -0.15), dark, 0.0, 0)
	m.box(Vector3(0.06, 0.55, 0.06), IslandArch.at(0, 0.27, -0.72), dark, 0.0, 1)
	var sack := IslandArch.cloth(Color(0.72, 0.64, 0.48))
	m.box(Vector3(0.45, 0.28, 0.62), tilt * Transform3D(Basis(Vector3.UP, 0.2), Vector3(-0.2, 0.84, -0.25)), sack, 0.08, 0)
	m.box(Vector3(0.42, 0.25, 0.55), tilt * Transform3D(Basis(Vector3.UP, -0.15), Vector3(0.22, 0.83, 0.25)), sack, 0.08, 0)
	mesh_at(m.commit(), xf, 70.0).name = "Handcart"
	solid_box(xf, Vector3(1.3, 0.95, 2.4), Vector3(0, 0.47, 0.3), "wood")


# --- Chimney smoke ------------------------------------------------------------------------------

## Stone chimneys against a gable, each breathing a slow column of grey
## smoke (the aura's smoke shader, tinted: hearth smoke, not Nen).
func _build_chimneys() -> void:
	var y := IslandLayout.TOWN_Y
	var m := ArchMesh.Merger.new()
	var puffs := 2 if _low else 5
	for c: Array in CHIMNEYS:
		var p: Vector2 = c[0]
		var h: float = c[1]
		m.box(Vector3(0.7, h, 0.7), IslandArch.at(p.x, y + h * 0.5, p.y), IslandArch.mat("drystone"), 0.02, 1)
		m.box(Vector3(0.82, 0.14, 0.82), IslandArch.at(p.x, y + h + 0.07, p.y), IslandArch.mat("granite"), 0.02, 0)
		solid_box(Transform3D.IDENTITY, Vector3(0.7, h, 0.7), Vector3(p.x, y + h * 0.5, p.y), "stone")
		var top := Vector3(p.x, y + h + 0.2, p.y)
		for i in puffs:
			var mat := SlipFx.material(&"smoke")
			mat.set_shader_parameter(&"seed", _rng.randf())
			mat.set_shader_parameter(&"speed", 0.25)
			mat.set_shader_parameter(&"strength", 0.0)
			var puff := SlipFx.billboard(mat, Vector2(1.0, 1.3))
			puff.visibility_range_end = 120.0
			add_child(puff)
			puff.global_position = top
			_smoke.append({"node": puff, "mat": mat, "top": top, "phase": float(i) / puffs})
	mesh_at(m.commit(), Transform3D.IDENTITY, 160.0)


# --- Birds --------------------------------------------------------------------------------------

func _add_flocks() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Player if is_inside_tree() else null
	if player == null:
		return
	for p: Vector2 in FLOCKS:
		var flock: Node3D = load(BIRDS).new()
		flock.name = "Sparrows"
		flock.position = Vector3(p.x, IslandLayout.TOWN_Y + 0.03, p.y)
		add_child(flock)
		flock.call(&"setup", player)
		flocks.append(flock)


func _process(delta: float) -> void:
	_time += delta
	var daylight := WorldTime.daylight_now() if WorldTime.current else 1.0
	var rain := WorldWeather.sky_state().y
	# Sparrows roost at night and in the rain (as in the valley).
	var out := daylight > 0.35 and rain < 0.4
	for flock in flocks:
		if flock.visible != out:
			flock.visible = out
			flock.set_process(out)
	# Smoke: each puff rises, swells and thins on a slow loop, leaning with
	# the wind; grey by day, a dim haze by night.
	var tint := Color(0.62, 0.62, 0.64).lerp(Color(0.84, 0.84, 0.86), daylight) * lerpf(0.3, 1.0, daylight)
	for s: Dictionary in _smoke:
		var u := fmod(_time * 0.09 + float(s.phase), 1.0)
		var puff: MeshInstance3D = s.node
		var top: Vector3 = s.top
		puff.global_position = top + Vector3(u * 1.6 + sin(_time * 0.3 + float(s.phase) * 6.0) * 0.2, u * 3.4, u * 0.5)
		puff.scale = Vector3.ONE * (0.6 + u * 1.8)
		var mat: ShaderMaterial = s.mat
		mat.set_shader_parameter(&"strength", sin(u * PI) * 0.42 * (1.0 - 0.6 * rain))
		mat.set_shader_parameter(&"tint", tint)
