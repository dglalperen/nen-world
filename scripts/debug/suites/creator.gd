extends RefCounted
## Character looks and the creator. Run with
##   godot --path . -- --autotest=<dir> --suite=creator
## CREATOR_ONLY=<parts> (comma list) limits it:
##   looks    every outfit / hair style on the player, front and back
##   motion   random looks doing Ren, a strike, a ledge hang and climb, a sprint
##   extremes the smallest / largest bodies on the ledge and in a strike
##   ui       the creator screen (at the window size; run again with
##            --resolution 1280x720 for the small screen)
##   net      a dressed remote puppet from a profile dict

var t
var player: Player
var rig


func run(t_) -> void:
	t = t_
	player = t.player
	rig = player.camera_rig
	var only := OS.get_environment("CREATOR_ONLY").to_lower()
	var hud := player.get_tree().current_scene.get_node_or_null(^"HUD")
	if hud:
		hud.set(&"visible", false)
	if only == "" or "looks" in only:
		await _looks()
	if only == "" or "motion" in only:
		await _motion()
	if only == "" or "extremes" in only:
		await _extremes()
	if only == "" or "net" in only:
		await _net()
	if only == "" or "ui" in only:
		await _ui()
	PlayerLookReset.reset(player)


func _frame(yaw_deg: float, pitch_deg: float, distance: float) -> void:
	# Other systems bring the HUD back; keep the body in clear view.
	var hud := player.get_tree().current_scene.get_node_or_null(^"HUD")
	if hud:
		hud.set(&"visible", false)
	rig.set_view(deg_to_rad(yaw_deg), deg_to_rad(pitch_deg))
	rig.distance = distance


func _wear(look: Appearance) -> void:
	(player.get_node(^"Look") as PlayerLook).wear(look)


func _looks() -> void:
	player.teleport(Vector3(0, 0, 6), PI)
	# Zetsu: the clothes without the shroud over them.
	t.press_once("zetsu")
	await t.wait(1.8)
	for i in Appearance.OUTFITS.size():
		var look := Appearance.random(100 + i)
		look.outfit = i
		look.hair = i % Appearance.HAIR_STYLES.size()
		look.belt = [1, 2, 3, 4, 1, 4, 0][i]
		_wear(look)
		t.log_line("look %d: %s" % [i, JSON.stringify(look.to_dict())])
		_frame(165, -6, 2.9)
		await t.wait(0.7)
		await t.shot("cr_look%d_front" % i)
		_frame(-20, -6, 2.9)
		await t.wait(0.3)
		await t.shot("cr_look%d_back" % i)
		_frame(80, -6, 2.9)
		await t.wait(0.3)
		await t.shot("cr_look%d_side" % i)
	# Hair styles close up.
	var height: float = rig.height_offset
	for h in Appearance.HAIR_STYLES.size():
		var look := Appearance.random(300 + h)
		look.hair = h
		look.face = 1 + h % 4
		_wear(look)
		rig.height_offset = height + 0.05
		_frame(155, -4, 1.6)
		await t.wait(0.4)
		await t.shot("cr_hair%d_front" % h)
		_frame(-30, -4, 1.6)
		await t.wait(0.25)
		await t.shot("cr_hair%d_back" % h)
	rig.height_offset = height
	t.press_once("zetsu")
	await t.wait(1.0)


func _motion() -> void:
	for i in 3:
		var look := Appearance.random(7 + i * 13)
		look.outfit = [3, 0, 5][i]
		look.hair = [3, 5, 4][i]
		_wear(look)
		t.log_line("motion look %d: %s" % [i, JSON.stringify(look.to_dict())])
		# Ren.
		player.teleport(Vector3(0, 0, 6), PI)
		player.nen.aura.reserve = player.nen.aura.stats.reserve_max
		_frame(150, -8, 3.2)
		await t.wait(0.6)
		Input.action_press("ren")
		await t.wait(1.0)
		await t.shot("cr_m%d_ren" % i)
		Input.action_release("ren")
		await t.wait(0.8)
		# A strike from the side.
		_frame(90, -10, 2.8)
		Input.action_press("attack")
		await t.wait(0.05)
		Input.action_release("attack")
		await t.wait(0.12)
		await t.shot("cr_m%d_strike" % i)
		await t.wait(0.8)
		# Sprint, from the side.
		player.teleport(Vector3(-4, 0, 2), PI * 0.5)
		_frame(-60, -8, 3.6)
		Input.action_press("move_forward")
		Input.action_press("sprint")
		await t.wait(1.0)
		await t.shot("cr_m%d_sprint" % i)
		Input.action_release("sprint")
		Input.action_release("move_forward")
		await t.wait(0.5)
		await _ledge("cr_m%d" % i)


func _ledge(label: String) -> void:
	# Approach with the camera behind (movement is camera-relative), then turn it.
	player.teleport(Vector3(0, 0, -19), PI)
	_frame(0, -5, 4.2)
	await t.wait(0.2)
	Input.action_press("move_forward")
	await t.wait(0.3)
	Input.action_press("jump")
	await t.wait(0.45)
	Input.action_release("jump")
	Input.action_release("move_forward")
	await t.wait(0.4)
	# From behind and to the side, clear of the wall.
	_frame(40, -12, 3.4)
	await t.wait(0.2)
	await t.shot(label + "_hang")
	var hands: Vector3 = _hands_height()
	t.log_line("%s hang: ledge=%s y=%.2f hands above the edge by %.3f m (body scale %.2f)" % [label,
		LedgeClimber.State.keys()[player.ledge.state], player.global_position.y, hands.y - (player.global_position.y + player.ledge.hang_depth),
		CharacterDresser.height_of(_skeleton())])
	await t.press_once("jump")
	await t.wait(0.3)
	await t.shot(label + "_climb")
	await t.wait(1.2)
	t.log_line("%s after climb: y=%.2f state=%s" % [label, player.global_position.y, LedgeClimber.State.keys()[player.ledge.state]])


func _skeleton() -> Skeleton3D:
	return player.get_node(^"Visual/LeanPivot/Model").find_children("*", "Skeleton3D", true, false)[0]


func _hands_height() -> Vector3:
	# The posed hands (after the modifiers), as combat sees them.
	return (player.combat.fist_position(0) + player.combat.fist_position(1)) * 0.5


func _extremes() -> void:
	for extreme in 2:
		var look := Appearance.random(55)
		look.height = float(extreme)
		look.build = float(extreme)
		look.shoulders = float(extreme)
		look.hips = float(extreme)
		look.outfit = 3 if extreme == 1 else 6
		_wear(look)
		await _ledge("cr_x%d" % extreme)
		player.teleport(Vector3(2.0, 0, 11.0), PI)
		_frame(-90, -10, 2.8)
		await t.wait(0.6)
		Input.action_press("attack")
		await t.wait(0.05)
		Input.action_release("attack")
		await t.wait(0.13)
		var reach := 0.0
		for side in 2:
			var fist: Vector3 = player.combat.fist_position(side) - player.global_position
			reach = maxf(reach, Vector2(fist.x, fist.z).length())
		t.log_line("extreme %d (scale %.2f) strike reach %.2f m" % [extreme, look.height_scale(), reach])
		await t.shot("cr_x%d_strike" % extreme)
		# Let the guard drop before the next hang.
		await t.wait(3.0)


func _net() -> void:
	var hud := player.get_tree().current_scene.get_node_or_null(^"HUD")
	if hud:
		hud.set(&"visible", false)
	var parent := player.get_parent()
	var driver := RemotePlayer.spawn(parent, 9999, "Visitor")
	var look := Appearance.random(4242)
	driver.apply_profile({"name": "Visitor", "look": look.to_dict()})
	var puppet := driver.player
	puppet.visible = true
	puppet.global_position = Vector3(1.2, 0, 6)
	player.teleport(Vector3(-0.4, 0, 6), PI)
	_frame(160, -6, 3.6)
	await t.wait(0.8)
	var worn := CharacterDresser.of(puppet)
	t.log_line("remote look applied: %s" % (worn != null and worn.look.equals(look)))
	await t.shot("cr_net_remote")
	puppet.queue_free()
	await t.wait(0.2)


func _ui() -> void:
	var creator := CreatorUI.open(Callable())
	await t.wait(1.2)
	await t.shot("cr_ui_open")
	creator.select_category(2)
	await t.wait(0.6)
	await t.shot("cr_ui_head")
	creator.randomize_all()
	await t.wait(0.6)
	creator.select_category(3)
	await t.wait(0.6)
	await t.shot("cr_ui_outfit")
	creator.select_category(4)
	creator.set_preview_pose("ren")
	await t.wait(1.2)
	await t.shot("cr_ui_colours_ren")
	creator.undo()
	creator.select_category(0)
	await t.wait(0.5)
	await t.shot("cr_ui_name")
	creator.cancel()
	await t.wait(0.5)


## Puts the default look back on the player after the suite.
class PlayerLookReset:
	static func reset(p: Player) -> void:
		var look := p.get_node_or_null(^"Look") as PlayerLook
		if look:
			look.wear(AppearanceStore.current())
