class_name UiSounds
## Menu sounds in the dojo's materials: a tiny wooden tick on hover and
## focus, a wooden "tok" on press, a latch for toggles, ticks along sliders,
## and a paper screen sliding for the pause menu opening and closing.
## Played through Sfx on the UI bus (they keep playing while paused).
##
## `attach(root)` wires every control under `root`, including ones added
## later, so a menu only needs that call plus open() / close().

const DIR := "res://assets/audio/ui/"
## Seconds after opening during which focus changes stay quiet (the menu
## grabs focus itself as it opens).
const OPEN_QUIET := 0.2

static var _last_hover := 0.0
static var _last_tick := 0.0
static var _quiet_until := 0.0
## Roots given to attach() (freed ones are dropped as they are met).
static var _roots: Array = []


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001


static func _play(name: String, db := 0.0, pitch := 1.0) -> void:
	Sfx.play_2d(DIR + name, &"UI", db, pitch, 0.02)
	WorldAudioLog.add("ui", name, "", db)


static func hover() -> void:
	var now := _now()
	if now < _quiet_until or now - _last_hover < 0.05:
		return
	_last_hover = now
	_play("hover", -4.0)


static func press() -> void:
	_play("press")


static func back() -> void:
	_play("back")


static func toggle(on: bool) -> void:
	_play("toggle_on" if on else "toggle_off")


## A slider moved: a tick, slightly higher toward the top of its range.
static func tick(ratio := 0.5) -> void:
	var now := _now()
	if now - _last_tick < 0.045:
		return
	_last_tick = now
	_play("tick", -2.0, lerpf(0.9, 1.15, clampf(ratio, 0.0, 1.0)))


static func open() -> void:
	_quiet_until = _now() + OPEN_QUIET
	_play("open.wav", -1.0)


static func close() -> void:
	_play("close.wav", -2.0)


## Connects every control under `root` (now and later) to the sounds above.
## Later controls are caught by one static `node_added` handler that knows
## the attached roots (no lambda capturing a root, so nothing calls back into
## a menu once it is freed; freed roots are simply dropped from the list).
static func attach(root: Node) -> void:
	for node in root.find_children("*", "Control", true, false):
		_wire(node)
	if not root in _roots:
		_roots.append(root)
	var tree := Engine.get_main_loop() as SceneTree
	if tree and not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)


static func _on_node_added(node: Node) -> void:
	if not node is Control:
		return
	for k in range(_roots.size() - 1, -1, -1):
		var root: Variant = _roots[k]
		if not is_instance_valid(root):
			_roots.remove_at(k)
		elif (root as Node).is_ancestor_of(node):
			_wire(node)
			return


static func _wire(node: Node) -> void:
	if node.has_meta(&"ui_sounds"):
		return
	node.set_meta(&"ui_sounds", true)
	if node is BaseButton:
		var button := node as BaseButton
		button.mouse_entered.connect(func() -> void:
			if not button.disabled and button.is_visible_in_tree():
				hover())
		button.focus_entered.connect(hover)
		if node is OptionButton:
			button.pressed.connect(press)
			(node as OptionButton).item_selected.connect(func(_i: int) -> void: press())
			(node as OptionButton).get_popup().id_focused.connect(func(_i: int) -> void: hover())
		elif button.toggle_mode and (node is CheckButton or node is CheckBox):
			button.pressed.connect(func() -> void: toggle(button.button_pressed))
		else:
			button.pressed.connect(press)
	elif node is Range and node is Slider:
		var slider := node as Slider
		slider.focus_entered.connect(hover)
		slider.value_changed.connect(func(value: float) -> void:
			if slider.has_focus() or slider.get_global_rect().has_point(slider.get_global_mouse_position()):
				tick(inverse_lerp(slider.min_value, slider.max_value, value)))
