extends RefCounted
## Smoke test for the AuraFlow wiring: Gyo, En and Ko driven by input.


func run(t) -> void:
	var nen: NenController = t.player.nen
	t.player.teleport(Vector3(0, 0, 6), PI)
	await t.wait(0.8)
	t.press_once("gyo")
	await t.wait(0.8)
	t.log_line("gyo=%s eyes=%.2f strength=%.2f drain=%.2f" % [nen.flow.gyo, nen.density(AuraFlow.Region.EYES), nen.flow.gyo_strength, nen.aura.technique_drain])
	t.press_once("gyo")
	Input.action_press("en")
	await t.wait(1.5)
	t.log_line("en radius=%.2f drain=%.2f" % [nen.flow.en_radius, nen.aura.technique_drain])
	Input.action_release("en")
	Input.action_press("ko")
	await t.wait(1.2)
	t.log_line("ko charge=%.2f right_arm=%.2f torso=%.2f" % [nen.flow.ko_charge, nen.density(AuraFlow.Region.RIGHT_ARM), nen.density(AuraFlow.Region.TORSO)])
	Input.action_release("ko")
	await t.wait(1.0)
	t.log_line("after ko right_arm=%.2f en=%.2f AP=%.1f" % [nen.density(AuraFlow.Region.RIGHT_ARM), nen.flow.en_radius, nen.aura.reserve])
