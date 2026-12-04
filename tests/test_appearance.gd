extends SceneTree
## Unit tests for Appearance (pure data) and the dressing on a bare X Bot.
## Run headless:
##   godot --headless --path . --script res://tests/test_appearance.gd

var _failures := 0
var _checks := 0


func _initialize() -> void:
	await process_frame
	_data()
	_random()
	_names()
	await _dressing()
	print("%d/%d checks passed" % [_checks - _failures, _checks])
	quit(1 if _failures > 0 else 0)


func _data() -> void:
	var a := Appearance.new()
	_check(Appearance.from_dict(a.to_dict()).equals(a), "default round-trips")
	a.name = "Hotaru"
	a.height = 0.83
	a.outfit = 3
	a.hair = 5
	a.primary = 7
	var b := Appearance.from_dict(a.to_dict())
	_check(b.equals(a) and b.name == "Hotaru" and b.outfit == 3, "edited look round-trips")
	_check(Appearance.from_dict(JSON.parse_string(JSON.stringify(a.to_dict()))).equals(a), "survives JSON (floats for ints)")
	var bad := Appearance.from_dict({"outfit": 99, "hair": -4, "height": 7.0, "build": "heavy", "skin": 2.6,
		"name": "\u0001\u0002  " + "x".repeat(80)})
	_check(bad.outfit == Appearance.OUTFITS.size() - 1 and bad.hair == 0, "choices are clamped")
	_check(bad.height == 1.0 and bad.build == Appearance.new().build, "sliders clamped, junk ignored")
	_check(bad.name.length() <= Appearance.NAME_MAX and not bad.name.contains("\u0001"), "names are cleaned and capped")
	_check(Appearance.from_dict(null).equals(Appearance.new()) and Appearance.from_dict([1, 2]).equals(Appearance.new()),
		"non-dicts give the default")
	_check(Appearance.clean_name("   ") == "Apprentice", "empty name falls back")
	# Every list size matches the declared choices.
	var sizes := {"skin": Appearance.SKIN_TONES.size(), "head": Appearance.HEADS.size(), "face": Appearance.FACES.size(),
		"hair": Appearance.HAIR_STYLES.size(), "hair_color": Appearance.HAIR_COLORS.size(),
		"outfit": Appearance.OUTFITS.size(), "belt": Appearance.BELTS.size(), "wraps": Appearance.WRAPS.size(),
		"footwear": Appearance.FOOTWEAR.size(), "primary": Appearance.DYES.size(),
		"secondary": Appearance.DYES.size(), "accent": Appearance.DYES.size()}
	var ok := true
	for key: String in sizes:
		ok = ok and Appearance.CHOICES[key] == sizes[key]
	_check(ok, "CHOICES match the option lists")
	_check(CharacterDresser.OUTFIT_SHAPES.size() == Appearance.OUTFITS.size(), "every outfit has a garment shape")
	_check(CharacterDresser.WRAP_SHAPES.size() == Appearance.WRAPS.size(), "every wrap choice has a shape")
	_check(CharacterDresser.HAIR_SHELLS.size() == Appearance.HAIR_STYLES.size(), "every hair style has a shell")
	var low := Appearance.new()
	low.height = 0.0
	var high := Appearance.new()
	high.height = 1.0
	_check(is_equal_approx(low.height_scale(), 0.92) and is_equal_approx(high.height_scale(), 1.08), "height scale range")
	_check(high.height_metres() > 1.9 and low.height_metres() < 1.7, "height in metres")
	var small := 10.0
	var big := 0.0
	for o in Appearance.OUTFITS.size():
		for build in [0.0, 1.0]:
			var g := Appearance.new()
			g.outfit = o
			g.build = build
			small = minf(small, g.girth())
			big = maxf(big, g.girth())
	_check(small >= 0.95 and big <= 1.35, "girth stays in a sane range (%.2f..%.2f)" % [small, big])
	_check(a.mentor_remark() != "", "the mentor has something to say")


func _random() -> void:
	_check(Appearance.random(42).equals(Appearance.random(42)), "same seed, same look")
	var distinct := {}
	var valid := true
	for s in 200:
		var r := Appearance.random(s)
		distinct[JSON.stringify(r.to_dict())] = true
		valid = valid and Appearance.from_dict(r.to_dict()).equals(r)
		valid = valid and r.secondary != r.primary and r.accent != r.primary
	_check(distinct.size() > 190, "random looks differ (%d/200)" % distinct.size())
	_check(valid, "random looks are valid and keep the dyes apart")
	var outfits := {}
	var hairs := {}
	for s in 300:
		var r := Appearance.random(s)
		outfits[r.outfit] = true
		hairs[r.hair] = true
	_check(outfits.size() == Appearance.OUTFITS.size() and hairs.size() == Appearance.HAIR_STYLES.size(),
		"random reaches every outfit and hair style")


func _names() -> void:
	var rng := RandomNumberGenerator.new()
	var ok := true
	for i in 300:
		rng.seed = i
		var n := Appearance.random_name(rng)
		ok = ok and n.length() >= 3 and n.length() <= 9 and not (n.to_lower() in Appearance._AVOID)
	_check(ok, "generated names are short and original")


func _dressing() -> void:
	var model: Node3D = load("res://assets/characters/xbot/xbot.glb").instantiate()
	root.add_child(model)
	var pose := ProceduralPose.new()
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	skel.add_child(pose)
	var look := Appearance.random(7)
	look.outfit = 3
	look.hair = 3
	look.belt = 1
	look.height = 1.0
	var dresser := CharacterDresser.dress(model, look)
	await process_frame
	_check(dresser != null and dresser.look.equals(look), "dress() returns a dresser wearing the look")
	_check(is_equal_approx(model.scale.x, look.height_scale()), "height scales the model")
	_check(skel.get_child(0) is BodyShape, "BodyShape runs before the other modifiers")
	var meshes := 0
	var painted := 0
	for mi: MeshInstance3D in skel.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and (n as MeshInstance3D).skin != null and n.name.begins_with("Beta")):
		meshes += 1
		if mi.get_surface_override_material(0) is ShaderMaterial and mi.material_override == null and mi.mesh.has_meta("rest_baked"):
			painted += 1
	_check(meshes == 2 and painted == 2, "both body meshes baked and painted, material_override left free")
	var ribbons := dresser.find_children("*", "ClothRibbon", true, false).size()
	_check(ribbons >= 7 + 2 + 1, "coat panels, sash ends and the tail swing (%d)" % ribbons)
	_check(skel.get_node_or_null(^"HairShell") != null, "hair shell built")
	_check(is_equal_approx(CharacterDresser.appearance_scale(skel), dresser.look.girth()) and CharacterDresser.of(model) == dresser,
		"read-only hooks")
	# Re-dressing replaces the pieces and keeps one dresser and one BodyShape.
	var plain := Appearance.new()
	plain.hair = 0
	plain.belt = 0
	plain.outfit = 6
	CharacterDresser.dress(model, plain)
	await process_frame
	await process_frame
	var shapes := skel.get_children().filter(func(n: Node) -> bool: return n is BodyShape).size()
	var dressers := skel.get_children().filter(func(n: Node) -> bool: return n is CharacterDresser).size()
	_check(shapes == 1 and dressers == 1, "re-dressing reuses the dresser")
	_check(dresser.find_children("*", "ClothRibbon", true, false).is_empty() and skel.get_node_or_null(^"HairShell") == null,
		"old pieces are gone")
	model.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])
