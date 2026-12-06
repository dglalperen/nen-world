class_name IslandForest
extends VegetationForest
## The island's trees, with the valley's procedural species, levels of
## detail, impostors, shadow stand-ins and trunk colliders (VegetationForest);
## only where they grow differs. The northern forest is dense and dark (firs
## and spruces, their needles tinted deeper than the valley's), its southern
## margin mixed with broadleaves; lone trees stand in the meadows, wind-bent
## pines on the east cliffs, alders round the marsh. Nothing grows on the
## beaches, the roads, the town, or in the shrine's clearing.

const ISLAND_CELL := 3.4
const ISLAND_REACH := 172.0
const ISLAND_SEED := 9157
const ISLAND_BUSHES := 240


## The valley's meshes, the firs' needles darkened for the deep forest.
func _build_meshes() -> void:
	super()
	for id: String in ["fir_a", "fir_b", "spruce", "young_fir"]:
		(_foliage_materials[id] as ShaderMaterial).set_shader_parameter("tint", Color(0.62, 0.8, 0.64))
	(_foliage_materials["pine_a"] as ShaderMaterial).set_shader_parameter("tint", Color(0.66, 0.88, 0.58))


func _place() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ISLAND_SEED
	var cells := int(ISLAND_REACH / ISLAND_CELL)
	var trunk_body := StaticBody3D.new()
	trunk_body.name = "TrunkColliders"
	trunk_body.set_meta("surface", "wood")
	add_child(trunk_body)
	for j in range(-cells, cells + 1):
		for i in range(-cells, cells + 1):
			var jitter := Vector2(rng.randf(), rng.randf())
			var roll := rng.randf()
			var pick := rng.randf()
			var size := rng.randf()
			var yaw := rng.randf() * TAU
			var x := (i + jitter.x) * ISLAND_CELL
			var z := (j + jitter.y) * ISLAND_CELL
			if Vector2(x, z).length() > ISLAND_REACH:
				continue
			var f := IslandLayout.forest_amount(x, z)
			var cliff := IslandLayout.cliff_amount(x, z)
			var marsh := IslandLayout.marsh_amount(x, z)
			# Dense in the forest; lone trees elsewhere.
			var chance := f * 0.78 + cliff * 0.07 + 0.012 + marsh * 0.03 * (1.0 - marsh)
			chance *= 1.0 - IslandLayout.town_amount(x, z)
			if roll > chance:
				continue
			var h := IslandLayout.land_height(x, z)
			if h < 1.0:
				continue
			if IslandLayout.keeps_clear(x, z, 2.2):
				continue
			var up := _up(x, z)
			if up < 0.8:
				continue
			var id := _island_species(f, cliff, marsh, pick)
			var spec: Dictionary = SPECIES[id]
			var scale := lerpf(0.75, 1.2, size) if id != "young_fir" else lerpf(0.6, 1.5, size)
			if f < 0.3:
				scale *= 0.85
			var xform := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), Vector3(x, h - 0.25, z))
			trees.append([id, xform])
			var trunk_r: float = (spec.height * 0.017 + 0.06) * scale * 1.1
			var shape := CylinderShape3D.new()
			shape.radius = maxf(trunk_r, 0.12)
			shape.height = 5.0
			var collider := CollisionShape3D.new()
			collider.shape = shape
			collider.position = Vector3(x, h + 2.2, z)
			trunk_body.add_child(collider)
			collider_count += 1
	_island_bushes(rng)
	tree_count = trees.size()


func _up(x: float, z: float) -> float:
	var s := 1.0
	var dx := IslandLayout.land_height(x + s, z) - IslandLayout.land_height(x - s, z)
	var dz := IslandLayout.land_height(x, z + s) - IslandLayout.land_height(x, z - s)
	return Vector3(-dx, 2.0 * s, -dz).normalized().y


func _island_species(f: float, cliff: float, marsh: float, pick: float) -> String:
	if cliff > 0.5:
		return "pine_a" if pick < 0.6 else "pine_b"
	if marsh > 0.2:
		return "alder" if pick < 0.7 else "young_fir"
	if f < 0.25:
		# Meadow loners and the forest's ragged margin.
		if pick < 0.3:
			return "alder" if pick < 0.18 else "aspen"
		if pick < 0.5:
			return "pine_b"
		if pick < 0.7:
			return "young_fir"
		return "fir_a"
	if f < 0.55:
		if pick < 0.18:
			return "aspen" if pick < 0.08 else "alder"
		if pick < 0.3:
			return "young_fir"
		return "fir_a" if pick < 0.7 else "fir_b"
	# The deep forest: tall spruce and fir, a few pines.
	if pick < 0.08:
		return "pine_a"
	if pick < 0.16:
		return "young_fir"
	if pick < 0.5:
		return "fir_b"
	return "spruce" if pick < 0.82 else "fir_a"


## Leafy bushes along the forest's margin, round the marsh and in the
## meadows, in small clumps.
func _island_bushes(rng: RandomNumberGenerator) -> void:
	var placed := 0
	var tries := 0
	var detail := FastNoiseLite.new()
	detail.seed = 61
	detail.frequency = 0.07
	while placed < ISLAND_BUSHES and tries < ISLAND_BUSHES * 40:
		tries += 1
		var angle := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 150.0
		var x := cos(angle) * r
		var z := sin(angle) * r
		var roll := rng.randf()
		var size := rng.randf()
		var yaw := rng.randf() * TAU
		var f := IslandLayout.forest_amount(x, z)
		var margin := 1.0 - absf(f - 0.3) / 0.35
		var marsh_edge := 1.0 - absf(IslandLayout.marsh_amount(x, z) - 0.4) / 0.4
		var clump := 0.5 + 0.5 * detail.get_noise_2d(x * 2.0 + 99.0, z * 2.0)
		if roll > maxf(maxf(margin, marsh_edge * 0.6), 0.08) * smoothstep(0.42, 0.68, clump):
			continue
		var h := IslandLayout.land_height(x, z)
		if h < 0.9 or IslandLayout.keeps_clear(x, z, 1.5) or IslandLayout.town_amount(x, z) > 0.3:
			continue
		trees.append(["bush", Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * lerpf(0.6, 1.35, size)), Vector3(x, h - 0.1, z))])
		placed += 1
