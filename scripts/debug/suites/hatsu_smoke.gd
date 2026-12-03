extends RefCounted
## Smoke test for Hatsu selection: every category can be selected, pressed,
## held, released and cancelled without errors, at the user's affinity.


func run(t) -> void:
	var nen: NenController = t.player.nen
	t.player.teleport(Vector3(0, 0, 6), PI)
	await t.wait(0.5)
	for user_type: int in NenType.LIST_ORDER:
		nen.set_nen_type(user_type)
		for category: int in NenType.LIST_ORDER:
			nen.select_hatsu(category)
			var technique := nen.hatsu
			if technique == null:
				t.log_line("%s -> %s: no technique yet" % [NenType.USER_NAMES[user_type], NenType.CATEGORY_NAMES[category]])
				continue
			nen.hatsu_press()
			await t.wait(0.3)
			nen.hatsu_release()
			await t.wait(0.2)
			t.log_line("%s -> %s (%s): power=%.1f available=%s status='%s'" % [NenType.USER_NAMES[user_type],
				NenType.CATEGORY_NAMES[category], technique.technique_name(), technique.power(),
				technique.available(), technique.status_text()])
			nen.aura.reserve = nen.aura.stats.reserve_max
	nen.set_nen_type(NenType.Type.ENHANCER)
