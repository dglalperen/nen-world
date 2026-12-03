extends RefCounted
## Visual check of the advanced techniques: Ryu, Ko (charge and release), Gyo,
## En (growing, sensing the props) and Ren + Ko. Run with
##   godot --path . -- --autotest=<dir> --suite=techniques
## Ryu has no input of its own, so it's driven through nen.flow directly.

const R := AuraFlow.Region


func run(t) -> void:
	var nen: NenController = t.player.nen
	var flow := nen.flow
	var rig = t.player.camera_rig
	var sense: EnSense = t.get_tree().get_first_node_in_group("en_sense")
	var fps := []

	t.player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(160), deg_to_rad(-8))
	rig.distance = 3.0
	await t.wait(1.2)
	await t.shot("t01_ten")
	fps.append(["ten", Engine.get_frames_per_second()])

	# Ryu: most of the aura into the right arm, then into the legs.
	flow.set_ryu(R.RIGHT_ARM, 0.55)
	await t.wait(0.12)
	await t.shot("t02a_ryu_arm_flowing")
	await t.wait(0.8)
	await t.shot("t02_ryu_right_arm")
	t.log_line("ryu arm: right_arm=%.2f torso=%.2f left_arm=%.2f" % [nen.density(R.RIGHT_ARM), nen.density(R.TORSO), nen.density(R.LEFT_ARM)])
	flow.set_ryu(R.LEFT_LEG, 0.55)
	await t.wait(0.9)
	await t.shot("t03_ryu_left_leg")
	flow.clear_ryu()
	await t.wait(0.8)

	# Ko: partial, then full charge; then the release.
	rig.set_view(deg_to_rad(200), deg_to_rad(-6))
	Input.action_press("ko")
	await t.wait(0.45)
	await t.shot("t04_ko_partial")
	t.log_line("ko partial: charge=%.2f right_arm=%.2f torso=%.2f" % [flow.ko_charge, nen.density(R.RIGHT_ARM), nen.density(R.TORSO)])
	await t.wait(1.1)
	await t.shot("t05_ko_full")
	fps.append(["ko", Engine.get_frames_per_second()])
	rig.set_view(deg_to_rad(110), deg_to_rad(-12))
	rig.distance = 1.9
	await t.wait(0.3)
	await t.shot("t05b_ko_fist_close")
	rig.set_view(deg_to_rad(200), deg_to_rad(-6))
	rig.distance = 3.0
	await t.wait(0.3)
	t.log_line("ko full: charge=%.2f right_arm=%.2f torso=%.2f" % [flow.ko_charge, nen.density(R.RIGHT_ARM), nen.density(R.TORSO)])
	Input.action_release("ko")
	var spent := flow.consume_ko()
	t.log_line("ko spent %.2f" % spent)
	await t.wait(0.05)
	await t.shot("t06a_ko_release")
	await t.wait(0.1)
	await t.shot("t06b_ko_release_later")
	await t.wait(1.2)

	# Gyo, close on the face, then turning the head (body) for the trails.
	rig.set_view(deg_to_rad(180), deg_to_rad(-4))
	rig.distance = 1.6
	t.press_once("gyo")
	await t.wait(1.0)
	await t.shot("t07_gyo_face")
	t.log_line("gyo strength=%.2f eyes=%.2f head=%.2f" % [flow.gyo_strength, nen.density(R.EYES), nen.density(R.HEAD)])
	rig.set_view(deg_to_rad(140), deg_to_rad(-4))
	await t.wait(0.3)
	await t.shot("t07b_gyo_three_quarter")
	rig.distance = 3.0
	rig.set_view(deg_to_rad(180), deg_to_rad(-8))
	for i in 10:
		t.player.face(PI + sin(i * 0.6) * 0.9)
		await t.wait(0.02)
	await t.shot("t08_gyo_head_turn")
	t.player.face(PI)
	Input.action_press("move_right")
	await t.wait(0.35)
	await t.shot("t08b_gyo_moving")
	Input.action_release("move_right")
	t.press_once("gyo")
	await t.wait(0.6)

	# En near the props (crates, pyramid and balls around x = -16, z = -4),
	# seen from behind the player looking west at them.
	t.player.teleport(Vector3(-8.5, 0, -3.5), deg_to_rad(90) + PI)
	rig.set_view(deg_to_rad(80), deg_to_rad(-16))
	rig.distance = 4.5
	# A stand-in Nen user hidden behind the heavy block (the combat agent's
	# dummies may not exist yet): its ping must show through the block.
	var stand_in := _make_nen_user(Vector3(-13.2, 0, -7.4))
	t.get_tree().current_scene.add_child(stand_in)
	await t.wait(0.6)
	var pings := []
	sense.sensed.connect(func(node: Node3D) -> void: pings.append(node.name))
	Input.action_press("en")
	await t.wait(0.5)
	await t.shot("t09a_en_growing")
	await t.wait(0.7)
	await t.shot("t09b_en_growing_props")
	await t.wait(0.5)
	await t.shot("t09c_en_pings")
	await t.wait(0.3)
	await t.shot("t09d_en_nen_user_ping")
	await t.wait(1.7)
	await t.shot("t10_en_full")
	fps.append(["en", Engine.get_frames_per_second()])
	t.log_line("en radius=%.2f detected=%d pings=%d nen_user_sensed=%s" % [sense.radius, sense.detected.size(), pings.size(), sense.detected.has(stand_in)])
	rig.set_view(deg_to_rad(100), deg_to_rad(-38))
	rig.distance = 8.0
	await t.wait(0.4)
	await t.shot("t10b_en_full_wide")
	# Walk away so props leave the sphere and new ones enter.
	rig.distance = 4.5
	rig.set_view(deg_to_rad(80), deg_to_rad(-16))
	Input.action_release("en")
	await t.wait(0.25)
	await t.shot("t11_en_collapse")
	t.log_line("en after release radius=%.2f detected=%d" % [sense.radius, sense.detected.size()])
	await t.wait(0.8)
	stand_in.queue_free()

	# Ren + Ko together.
	t.player.teleport(Vector3(0, 0, 6), PI)
	rig.set_view(deg_to_rad(200), deg_to_rad(-6))
	rig.distance = 3.2
	await t.wait(0.6)
	nen.aura.reserve = nen.aura.stats.reserve_max
	Input.action_press("ren")
	await t.wait(0.8)
	Input.action_press("ko")
	await t.wait(1.4)
	await t.shot("t12_ren_ko")
	fps.append(["ren_ko", Engine.get_frames_per_second()])
	t.log_line("ren+ko: I=%.2f charge=%.2f right_arm=%.2f torso=%.2f" % [nen.aura.intensity, flow.ko_charge, nen.density(R.RIGHT_ARM), nen.density(R.TORSO)])
	Input.action_release("ko")
	flow.consume_ko()
	await t.wait(0.06)
	await t.shot("t13_ren_ko_release")
	Input.action_release("ren")
	await t.wait(1.0)
	t.log_line("fps " + str(fps))


## A capsule body in group "nen_user", for checking the stronger En ping.
func _make_nen_user(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "EnTestNenUser"
	body.add_to_group("nen_user")
	body.position = at
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position = Vector3.UP * 0.9
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = 0.3
	capsule_mesh.height = 1.8
	mesh.mesh = capsule_mesh
	mesh.position = Vector3.UP * 0.9
	body.add_child(mesh)
	return body
