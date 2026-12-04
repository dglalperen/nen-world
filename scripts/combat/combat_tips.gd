class_name CombatTips
extends Control
## Short first-time prompts for fighting and moving, in the HUD's own style
## (UiStyle key caps on a glass plate, low in the middle of the screen):
## - something to fight in reach: strike, heavy, lock on;
## - first lock-on: step around it, guard, let go;
## - first time floored: get up;
## - first long jump: the air dash;
## - once striking is known: kicks, the axe kick and the grab;
## - first blow blocked: parry (raise the guard just before it lands);
## - first parry: counter (strike now);
## - first guard broken: what wears it, what to do instead;
## - first strike of the player's that an opponent blocks: grab the turtle.
## The event tips (parry, counter, guard broken, blocked) wait for the moment
## that teaches them, from PlayerCombat's signals.
## Each shows once (remembered in user://combat_tips.cfg; an autotest run
## shows them but doesn't mark them seen), fades in and out, and goes early
## once its keys have been used. Created by PlayerCombat for the local player.

const PATH := "user://combat_tips.cfg"
const SHOW_TIME := 5.0
const SIZE := 14
const FIGHT_RANGE := 4.5

var _player: Player
var _seen := {}
## The tip on screen: {id, title, items: [[key, label]], age, actions}.
var _tip := {}
var _alpha := 0.0
var _check := 0.0
var _airborne := 0.0
var _persist := true
## Event tips waiting for the screen ({id: true}).
var _pending := {}


static func create(player: Player) -> CombatTips:
	var layer := CanvasLayer.new()
	layer.name = "CombatTips"
	layer.layer = 4
	var tips := CombatTips.new()
	tips._player = player
	layer.add_child(tips)
	player.add_child(layer)
	var combat := player.combat
	if combat:
		combat.hurt.connect(tips._on_hurt)
		combat.parried.connect(func(_a: Node3D) -> void: tips._pending["counter"] = true)
		combat.guard_broken.connect(func() -> void: tips._pending["broken"] = true)
		combat.struck.connect(tips._on_struck)
	return tips


func _on_hurt(result: DamageModel.Result) -> void:
	if result and result.outcome == GuardState.Outcome.BLOCK:
		_pending["parry"] = true


func _on_struck(_target: Object, result: DamageModel.Result) -> void:
	if result and result.outcome == GuardState.Outcome.BLOCK:
		_pending["turtle"] = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--autotest="):
			_persist = false
	var file := ConfigFile.new()
	if _persist and file.load(PATH) == OK:
		for key in file.get_section_keys("seen") if file.has_section("seen") else PackedStringArray():
			_seen[key] = true


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_airborne = 0.0 if _player.is_on_floor() else _airborne + delta
	_check -= delta
	if _tip.is_empty() and _check <= 0.0:
		_check = 0.3
		_pick()
	if not _tip.is_empty():
		_tip.age += delta
		var used := false
		for action: StringName in _tip.actions:
			if Input.is_action_just_pressed(action):
				used = true
		if used or not _still_relevant(_tip.id):
			_tip.age = maxf(_tip.age, SHOW_TIME - 0.8)
		var showing: bool = _tip.age < SHOW_TIME
		_alpha = move_toward(_alpha, 1.0 if showing else 0.0, delta / UiStyle.FADE_TIME)
		if not showing and _alpha <= 0.0:
			_tip = {}
		queue_redraw()


## False once the situation a tip is about has passed (got up, let go).
func _still_relevant(id: String) -> bool:
	match id:
		"down":
			return _player.moves != null and _player.moves.is_down
		"locked":
			return _player.combat != null and _player.combat.lock_target() != null
		"air":
			return not _player.is_on_floor()
	return true


## Whether the tip `id` was already shown (tests, other prompts).
func has_seen(id: String) -> bool:
	return _seen.has(id)


func _pick() -> void:
	var combat := _player.combat
	var moves := _player.moves
	var kick := Settings.hint(&"kick")
	var grab := Settings.hint(&"attack") + "+" + kick
	if _pending.has("counter") and not _seen.has("counter"):
		_pending.erase("counter")
		_show("counter", "Parried: they're open", [[Settings.hint(&"attack") + " / " + kick, "strike now to counter (more damage, sure stagger)"]],
			[&"attack", &"kick"])
	elif _pending.has("broken") and not _seen.has("broken"):
		_pending.erase("broken")
		_show("broken", "Guard broken", [[_guard_hint(), "holding guard pulls Ryu into the forearms: it wears slower"],
			[Settings.hint(&"dodge"), "or step out of heavy blows"]], [&"dodge"])
	elif _pending.has("parry") and not _seen.has("parry"):
		_pending.erase("parry")
		_show("parry", "Blocked", [[_guard_hint(), "raise the guard just as a blow lands to parry it"]], [&"guard"])
	elif _pending.has("turtle") and not _seen.has("turtle"):
		_pending.erase("turtle")
		_show("turtle", "They're guarding", [[grab, "grab: a guard can't stop it"], [_guard_hint() + "+" + kick, "axe kick breaks guards"]],
			[&"grab", &"kick"])
	elif moves and moves.is_down:
		_show("down", "Knocked down", [[Settings.hint(&"jump"), "get up quickly"], [Settings.hint(&"dodge"), "or step away"]],
			[&"jump", &"dodge"])
	elif combat and combat.lock_target() != null:
		_show("locked", "Locked on", [[Settings.hint(&"dodge"), "aura step around"], [_guard_hint(), "guard"],
			[Settings.hint(&"lock_on"), "let go"]], [&"dodge", &"lock_on"])
	elif _fight_nearby():
		_show("fight", "Fighting", [[Settings.hint(&"attack"), "strike (string them)"],
			[Settings.hint(&"heavy_attack") + " / " + _guard_hint() + "+" + Settings.hint(&"attack"), "heavy"],
			[Settings.hint(&"lock_on"), "lock on"]], [&"lock_on", &"heavy_attack"])
	elif _fight_nearby() and _seen.has("fight") and not _seen.has("kicks"):
		_show("kicks", "Kicks and grabs", [[kick, "kick (after strikes: roundhouse)"], [_guard_hint() + "+" + kick, "axe kick"],
			[grab, "grab and throw"]], [&"kick", &"grab"])
	elif _airborne > 0.3 and _seen.has("fight"):
		_show("air", "In the air", [[Settings.hint(&"dodge"), "air dash (aura, once a jump)"]], [&"dodge"])


func _show(id: String, title: String, items: Array, actions: Array) -> void:
	if _seen.has(id):
		return
	_seen[id] = true
	_tip = {"id": id, "title": title, "items": items, "age": 0.0, "actions": actions}
	if _persist:
		var file := ConfigFile.new()
		file.load(PATH)
		file.set_value("seen", id, true)
		file.save(PATH)


func _guard_hint() -> String:
	return Settings.hint(&"guard")


func _fight_nearby() -> bool:
	var at := _player.global_position
	for node in LockOn.candidates(_player):
		if node.global_position.distance_to(at) < FIGHT_RANGE:
			return true
	return false


func _draw() -> void:
	if _tip.is_empty() or _alpha <= 0.001:
		return
	var font := get_theme_default_font()
	var scale_: float = Settings.hud_scale
	var size_ := int(round(SIZE * scale_))
	var gap := 16.0 * scale_
	var widths: Array[float] = []
	var total := 0.0
	for item: Array in _tip.items:
		var w := UiStyle.key_cap_width(font, item[0], size_) + 6.0 * scale_ \
			+ font.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
		widths.append(w)
		total += w
	total += gap * (widths.size() - 1)
	var title_size := int(round(UiStyle.SIZE_LABEL * scale_))
	var pad := Vector2(18.0, 12.0) * scale_
	var height := size_ * 1.6 + title_size * 1.6 + pad.y * 2.0
	var rise := (1.0 - UiStyle.smooth(_alpha)) * 10.0
	var rect := Rect2((size.x - total) * 0.5 - pad.x, size.y * 0.13 + rise, total + pad.x * 2.0, height)
	var plate := UiStyle.panel()
	plate.bg_color.a *= _alpha
	plate.border_color.a *= _alpha
	draw_style_box(plate, rect)
	var title: String = String(_tip.title).to_upper()
	draw_string(font, Vector2(rect.position.x, rect.position.y + pad.y + title_size), title,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, title_size, Color(UiStyle.COLOR_DIM, _alpha))
	var x := rect.position.x + pad.x
	var baseline := rect.position.y + pad.y + title_size * 1.6 + size_ * 1.15
	for i in _tip.items.size():
		var item: Array = _tip.items[i]
		var w := UiStyle.draw_key_cap(self, font, Vector2(x, baseline), item[0], size_, _alpha, true)
		draw_string(font, Vector2(x + w + 6.0 * scale_, baseline), item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size_,
			Color(UiStyle.COLOR_TEXT, _alpha))
		x += widths[i] + gap
