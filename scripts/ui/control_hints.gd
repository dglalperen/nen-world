extends Label
## The control reference at the top of the screen, built from the live
## bindings (Settings) for the device in use, so a rebound key or a picked-up
## controller shows straight away.


var _nen: NenController


func _ready() -> void:
	Settings.bindings_changed.connect(_rebuild)
	Settings.device_changed.connect(_rebuild)
	Settings.changed.connect(_rebuild)
	_connect_nen.call_deferred()
	_rebuild()


## In an apprenticeship only what has been learned is listed.
func _connect_nen() -> void:
	var player := get_tree().current_scene.get_node_or_null(^"Player") if get_tree().current_scene else null
	_nen = player.get(&"nen") if player else null
	if _nen == null:
		return
	_nen.progress_changed.connect(func(_p: NenProgress) -> void: _rebuild())
	_nen.awakened.connect(func(_path: int) -> void: _rebuild())
	_nen.progress.technique_unlocked.connect(func(_t: int) -> void: _rebuild())
	_nen.progress_changed.connect(func(p: NenProgress) -> void:
		p.technique_unlocked.connect(func(_t: int) -> void: _rebuild()))
	_rebuild()


func _knows(technique: int) -> bool:
	return _nen == null or _nen.knows(technique)


func _rebuild() -> void:
	var s := Settings
	var pad := s.active_device == Settings.Device.CONTROLLER
	var lines: Array[String] = []
	var move := [
		"" if pad else "Click to capture mouse",
		"%s move" % s.move_hint(),
		"%s look" % ("Right Stick" if pad else "Mouse"),
		"%s sprint" % s.hint(&"sprint"),
		"%s walk" % s.hint(&"walk") if not pad else "",
		"%s jump (hold = higher)" % s.hint(&"jump"),
		"Jump at a ledge to grab: forward/%s climb, back drop" % s.hint(&"jump"),
		"" if pad else "Wheel zoom",
		"%s menu" % s.hint(&"menu"),
	]
	lines.append(_join(move))
	var T := NenProgress.Technique
	var sandbox := _nen == null or _nen.progress.sandbox
	lines.append(_join([
		"%s hold Ren" % s.hint(&"ren") if _knows(T.REN) else "",
		"%s Zetsu" % s.hint(&"zetsu") if _knows(T.ZETSU) else "",
		"%s release Ten" % s.hint(&"ten_toggle") if _knows(T.TEN) else "",
		"%s Gyo" % s.hint(&"gyo") if _knows(T.GYO) else "",
		"hold %s En" % s.hint(&"en") if _knows(T.EN) else "",
		"hold %s Ko" % s.hint(&"ko") if _knows(T.KO) else "",
		"%s strike" % s.hint(&"attack"),
		"%s guard" % _guard_hint(),
		"%s journal" % s.hint(&"journal") if not sandbox else "",
	]))
	lines.append(_join([
		"%s use Hatsu" % s.hint(&"hatsu") if _knows(T.HATSU) else "",
		"%s–%s try other types" % [s.hint(&"hatsu_select_1"), s.hint(&"hatsu_select_6")] if sandbox and not pad else "",
		"%s change type (debug)" % s.hint(&"nen_type_cycle") if sandbox else "",
		"Hold %s at the glass of water to learn your type" % s.hint(&"ren") if sandbox else "",
	]))
	# The held techniques: their own keys on a keyboard, guard + the base
	# technique on a pad (no spare buttons there).
	var guard := s.hint(&"guard")
	lines.append(_join([
		("%s+%s Ken" % [guard, s.hint(&"ren")] if pad else "%s Ken" % s.hint(&"ken")) if _knows(T.KEN) else "",
		("%s+%s In" % [guard, s.hint(&"zetsu")] if pad else "%s In" % s.hint(&"in")) if _knows(T.IN) else "",
		("%s+%s Shu" % [guard, s.hint(&"ten_toggle")] if pad else "%s Shu" % s.hint(&"shu")) if _knows(T.SHU) else "",
		"%s pick up/set down" % s.hint(&"interact") if _knows(T.SHU) else "",
		("%s+%s throw" % [guard, s.hint(&"attack")] if pad else "%s throw" % s.hint(&"throw")) if _knows(T.SHU) else "",
	]))
	while not lines.is_empty() and lines.back().is_empty():
		lines.pop_back()
	text = "\n".join(lines)


## Guard has two keyboard bindings by default (RMB and F); show both.
func _guard_hint() -> String:
	var events := Settings.events_for(&"guard", Settings.active_device)
	if events.size() < 2:
		return Settings.hint(&"guard")
	return "%s/%s" % [Settings.event_label(events[0]), Settings.event_label(events[1])]


static func _join(parts: Array) -> String:
	var kept: Array[String] = []
	for part: String in parts:
		if not part.is_empty():
			kept.append(part)
	return " · ".join(kept)
