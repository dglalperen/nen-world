class_name RivalSlipWisps
extends RefCounted
## The moment a rival's slips are lost, shown: a few paper slips lift out of
## its case and fray away into white smoke (the slip agent's SlipFuda and its
## dissolve()). On a yield, its loose slips; on a death, the whole case.
## Loaded at run time so the rivals never fail to load with the slips' look.
## At most MAX slips, fewer on Low effects quality.

const FUDA := "res://scripts/island/slips/slip_fuda.gd"
const MAX := 6


## Lifts `count` slips (kanji from `ids` where known) from `at` and dissolves them.
static func spawn(parent: Node, at: Vector3, count: int, ids: Array = []) -> void:
	if parent == null or not parent.is_inside_tree() or count <= 0:
		return
	var script: Variant = load(FUDA) if ResourceLoader.exists(FUDA) else null
	if not (script is GDScript) or not (script as GDScript).can_instantiate():
		return
	var n := mini(count, MAX if GraphicsQuality.level(&"effects") > GraphicsQuality.LOW else 3)
	for i in n:
		var kanji := "札"
		var rarity := 0
		if i < ids.size():
			var e := SlipCatalog.entry(StringName(str(ids[i])))
			kanji = str(e.get("kanji", kanji))
			rarity = int(e.get("rarity", 0))
		var fuda: Node3D = (script as GDScript).call(&"make", kanji, rarity)
		if fuda == null:
			return
		parent.add_child(fuda)
		var a := TAU * float(i) / float(n) + randf() * 0.5
		fuda.global_position = at + Vector3(cos(a) * 0.35, 1.0 + randf() * 0.4, sin(a) * 0.35)
		var tween := fuda.create_tween()
		tween.tween_property(fuda, "global_position", fuda.global_position + Vector3(cos(a) * 0.4, 0.7, sin(a) * 0.4), 0.9) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_callback(func() -> void:
			if is_instance_valid(fuda) and fuda.has_method(&"dissolve"):
				fuda.call(&"dissolve"))
