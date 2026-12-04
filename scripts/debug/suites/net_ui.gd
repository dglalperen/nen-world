extends RefCounted
## The multiplayer entry points, in one process: the start screen's "Play
## together" panel, hosting from it (free training starts first), the HUD
## while hosting, the pause menu's Multiplayer page in a session, and the
## apprenticeship gate (starting one ends the session; the page refuses).

func run(t) -> void:
	var director: StoryDirector = t.get_tree().current_scene.get_node(^"Story")
	var start := StartScreen.new()
	start.name = "StartScreenTest"
	start.director = director
	director.add_child(start)
	await t.wait(1.2)
	start._choose("together")
	await t.wait(0.4)
	await t.shot("n01_start_play_together")

	# Host from the panel: the title closes into free training, then Net hosts.
	var panel := start.find_children("*", "NetPanel", true, false)[0] as NetPanel
	panel._host_port.text = "24712"
	panel._name.text = "Haru"
	panel._on_host()
	await t.wait(1.6)
	t.log_line("after host: state=%d sandbox=%s roster=%s start_screen=%s" % [Net.state, Progress.data.sandbox,
		str(Net.roster), is_instance_valid(start)])
	await t.shot("n02_hosting_hud")

	var menu: CanvasLayer = t.get_node("/root/SettingsMenu")
	menu.open()
	menu._show_page(menu.PAGES.find("Multiplayer"))
	await t.wait(0.4)
	await t.shot("n03_menu_hosting")
	menu.close()
	await t.wait(0.3)

	# The apprenticeship is single-player: starting one ends the session.
	Progress.start_apprenticeship()
	await t.wait(0.3)
	t.log_line("after apprenticeship: state=%d online=%s" % [Net.state, Net.online])
	await t.shot("n04_left_for_story")
	menu.open()
	menu._show_page(menu.PAGES.find("Multiplayer"))
	await t.wait(0.4)
	await t.shot("n05_menu_gated")
	t.log_line("gated host refused: %s" % (Net.host(24712, "Haru") != OK))
	menu.close()
	Progress.start_free_training()
	await t.wait(0.5)
