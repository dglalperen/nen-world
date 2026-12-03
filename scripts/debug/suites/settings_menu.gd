extends RefCounted
## Screens of the pause/settings menu: every page, the controller bindings
## view and the "press a key" capture overlay. Leaves the menu closed.


func run(t) -> void:
	var menu: CanvasLayer = t.get_node("/root/SettingsMenu")
	t.player.teleport(Vector3(0, 0, 6), PI)
	t.player.camera_rig.set_view(deg_to_rad(160), deg_to_rad(-8))
	await t.wait(0.8)
	menu.open()
	await t.wait(0.5)
	t.log_line("paused=%s" % t.get_tree().paused)
	await t.shot("m01_controls_keyboard")
	menu._device = Settings.Device.CONTROLLER
	menu._refresh_controls()
	await t.wait(0.2)
	await t.shot("m02_controls_controller")
	menu._device = Settings.Device.KEYBOARD_MOUSE
	menu._refresh_controls()
	menu._begin_capture(&"jump", 0, "Jump")
	await t.wait(0.3)
	await t.shot("m03_capture")
	menu._end_capture()
	for i in range(1, menu.PAGES.size()):
		menu._show_page(i)
		await t.wait(0.2)
		await t.shot("m%02d_%s" % [i + 3, menu.PAGES[i].to_lower()])
	menu.close()
	await t.wait(0.4)
	t.log_line("paused=%s" % t.get_tree().paused)
	await t.shot("m09_closed")
