extends RefCounted
## Screens of the pause/settings menu: the Layout page (the control layout
## drawn for keyboard + mouse, then for a controller, switching with the
## device last used, and once at Retina scale), every other page, the
## controller bindings view and the "press a key" capture overlay. Leaves
## the menu closed and the device on keyboard.
##   godot --path . -- --autotest=<outdir> --suite=settings_menu


func run(t) -> void:
	var menu: CanvasLayer = t.get_node("/root/SettingsMenu")
	t.player.teleport(Vector3(0, 0, 6), PI)
	t.player.camera_rig.set_view(deg_to_rad(160), deg_to_rad(-8))
	await t.wait(0.8)
	Settings.active_device = Settings.Device.KEYBOARD_MOUSE
	menu.open()
	await t.wait(0.6)
	t.log_line("paused=%s" % t.get_tree().paused)
	_check(t, menu._page == 0 and menu.PAGES[0] == "Layout", "the menu opens on the Layout page")
	_check(t, menu._overview.shown_device() == Settings.Device.KEYBOARD_MOUSE, "Layout shows keyboard + mouse")
	await t.shot("m00_layout_keyboard")
	# Picking up the controller switches the picture (the device is set the
	# way Settings does on a pad event).
	Settings.active_device = Settings.Device.CONTROLLER
	Settings.device_changed.emit()
	await t.wait(0.6)
	_check(t, menu._overview.shown_device() == Settings.Device.CONTROLLER, "Layout follows the device to the controller")
	await t.shot("m00_layout_controller")
	Settings.glyphs = Settings.Glyphs.PLAYSTATION
	Settings.changed.emit()
	await t.wait(0.3)
	await t.shot("m00_layout_controller_ps")
	Settings.glyphs = Settings.Glyphs.XBOX
	Settings.active_device = Settings.Device.KEYBOARD_MOUSE
	Settings.device_changed.emit()
	await t.wait(0.6)
	await _retina_shot(t, "m00_layout_keyboard_retina")

	menu._show_page(menu.PAGES.find("Controls"))
	menu._device = Settings.Device.KEYBOARD_MOUSE
	menu._refresh_controls()
	await t.wait(0.3)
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
	for i in range(2, menu.PAGES.size()):
		menu._show_page(i)
		await t.wait(0.2)
		await t.shot("m%02d_%s" % [i + 2, menu.PAGES[i].to_lower()])
	menu._show_page(0)
	menu.close()
	await t.wait(0.4)
	t.log_line("paused=%s" % t.get_tree().paused)
	await t.shot("m09_closed")


## The current screen at a MacBook's 2x pixel density: the window doubled
## (as Settings sizes the first window on Retina) and the UI scaled by 2, so
## text renders as it does there. Restored afterwards.
func _retina_shot(t, label: String) -> void:
	var root: Window = t.get_tree().root
	var before := DisplayServer.window_get_size()
	DisplayServer.window_set_size(before * 2)
	root.content_scale_factor = 2.0
	await t.wait(0.5)
	t.log_line("retina window=%s visible=%s" % [DisplayServer.window_get_size(), root.get_visible_rect().size])
	await t.shot(label)
	root.content_scale_factor = 1.0
	DisplayServer.window_set_size(before)
	await t.wait(0.4)


func _check(t, ok: bool, label: String) -> void:
	t.log_line("%s %s" % ["PASS" if ok else "FAIL", label])
