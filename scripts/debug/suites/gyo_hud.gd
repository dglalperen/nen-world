extends RefCounted
## Visual check for the technique HUD, Gyo vision and the In-hidden secrets.
## Drives AuraFlow fields directly (input reading off) and screenshots each
## state; then visits every secret with Gyo off and on.


func run(t) -> void:
	var nen: NenController = t.player.nen
	var flow := nen.flow
	var rig: CameraRig = t.player.camera_rig
	nen.read_input = false

	# --- HUD states, standing near spawn, front three-quarter view.
	t.player.teleport(Vector3(0, 0, 4), PI)
	rig.set_view(deg_to_rad(160), deg_to_rad(-10))
	rig.distance = 3.4
	await t.wait(1.2)
	await t.shot("h01_hud_ten")

	flow.set_ryu(AuraFlow.Region.RIGHT_ARM, 0.55)
	await t.wait(1.0)
	t.log_line("ryu R arm share=%.2f density=%.2f" % [flow.share[AuraFlow.Region.RIGHT_ARM], flow.density(AuraFlow.Region.RIGHT_ARM)])
	await t.shot("h02_hud_ryu")
	flow.clear_ryu()

	flow.ko_held = true
	await t.wait(0.5)
	await t.shot("h03_hud_ko_charging")
	await t.wait(1.2)
	t.log_line("ko charge=%.2f torso=%.2f" % [flow.ko_charge, flow.density(AuraFlow.Region.TORSO)])
	await t.shot("h04_hud_ko_full")
	flow.ko_held = false
	await t.wait(1.0)

	flow.gyo = true
	await t.wait(0.12)
	await t.shot("h05_gyo_pulse")
	await t.wait(1.0)
	t.log_line("gyo strength=%.2f drain=%.2f" % [flow.gyo_strength, flow.drain_per_second()])
	await t.shot("h06_hud_gyo")
	flow.gyo = false
	await t.wait(1.0)

	flow.en_held = true
	await t.wait(2.0)
	await t.shot("h07_hud_en")
	var sense: Node = t.get_tree().get_first_node_in_group("en_sense")
	t.log_line("en radius=%.2f sense=%s" % [flow.en_radius, sense != null])

	flow.gyo = true
	flow.set_ryu(AuraFlow.Region.RIGHT_ARM, 0.3)
	flow.ko_held = true
	await t.wait(1.0)
	t.log_line("all drain=%.2f AP=%.1f" % [flow.drain_per_second(), nen.aura.reserve])
	await t.shot("h08_hud_all")
	flow.ko_held = false
	flow.en_held = false
	flow.gyo = false
	flow.clear_ryu()
	nen.aura.reserve = nen.aura.stats.reserve_max
	await t.wait(1.2)

	# --- Secrets: each from a good angle, Gyo off then on.
	# Wall message, seen from the middle of the field.
	await _secret(t, "s1_message", Vector3(0, 0, 10.5), deg_to_rad(180), deg_to_rad(-4), 5.0)
	# Footprint trail from spawn, looking west-northwest along it.
	await _secret(t, "s2_footprints", Vector3(0.5, 0, 1.0), deg_to_rad(140), deg_to_rad(-26), 5.0)
	# The pebble and its thread.
	await _secret(t, "s3_stone", Vector3(-6.6, 0, 9.4), deg_to_rad(152), deg_to_rad(4), 3.4)
	await _secret(t, "s3b_stone_close", Vector3(-8.5, 0, 11.0), deg_to_rad(155), deg_to_rad(-16), 2.4)
	# The crate with the needle.
	await _secret(t, "s4_needle", Vector3(-10.4, 0, 9.2), deg_to_rad(66), deg_to_rad(-24), 2.6)

	# Mid-reveal (as Gyo comes up), for the condensing look.
	t.player.teleport(Vector3(0, 0, 10.5), 0.0)
	rig.set_view(deg_to_rad(180), deg_to_rad(-4))
	rig.distance = 5.0
	await t.wait(0.6)
	for node in t.get_tree().get_nodes_in_group("in_hidden"):
		node.set_gyo_reveal(0.45)
	await t.wait(0.8)
	await t.shot("s5_message_half")
	for node in t.get_tree().get_nodes_in_group("in_hidden"):
		node.set_gyo_reveal(0.0)

	# A wide view of the whole area under Gyo, for the screen treatment.
	t.player.teleport(Vector3(-2, 0, 2), 0.0)
	rig.set_view(deg_to_rad(155), deg_to_rad(-14))
	rig.distance = 6.0
	flow.gyo = true
	await t.wait(1.5)
	await t.shot("s6_gyo_wide")
	flow.gyo = false
	await t.wait(1.2)
	await t.shot("s7_gyo_released")

	# Input path: G toggles Gyo through the controller again.
	nen.read_input = true
	t.press_once("gyo")
	await t.wait(0.8)
	t.log_line("input gyo=%s strength=%.2f" % [flow.gyo, flow.gyo_strength])
	t.press_once("gyo")
	await t.wait(0.8)


func _secret(t, label: String, at: Vector3, yaw: float, pitch: float, distance: float) -> void:
	var flow: AuraFlow = t.player.nen.flow
	var rig: CameraRig = t.player.camera_rig
	t.player.teleport(at, yaw + PI)
	rig.set_view(yaw, pitch)
	rig.distance = distance
	flow.gyo = false
	await t.wait(1.2)
	await t.shot(label + "_off")
	flow.gyo = true
	await t.wait(1.6)
	await t.shot(label + "_on")
	flow.gyo = false
	await t.wait(0.9)
