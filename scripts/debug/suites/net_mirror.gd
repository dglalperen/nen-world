extends RefCounted
## Replication fidelity in one process, no network: a puppet (RemotePlayer)
## 1.6 m to the player's left is fed the player's own snapshots, encoded and
## decoded every 2nd tick, plus its events, and plays them ~100 ms late like
## a remote player. Each screenshot shows the local body and its mirror side
## by side in the same frame (mi_*), so any difference is the replication.

var t
var driver: RemotePlayer
var _seq := 0
const SHIFT := Vector3(-1.6, 0, 0)


func run(t_) -> void:
	t = t_
	var player: Player = t.player
	var container := Node3D.new()
	container.name = "MirrorAvatars"
	t.get_tree().current_scene.add_child(container)
	driver = RemotePlayer.spawn(container, 99, "Mirror")
	t.get_tree().physics_frame.connect(_feed)
	var nen := player.nen
	nen.ren_burst.connect(func(s: float) -> void: _event(RemotePlayer.Event.REN_BURST, [s]))
	nen.ken_broke.connect(func() -> void: _event(RemotePlayer.Event.KEN_BROKE, []))
	nen.flow.ko_spent.connect(func(c: float) -> void: _event(RemotePlayer.Event.KO_SPENT, [c]))
	player.combat.strike_started.connect(func(m: StrikeMove) -> void: _event(RemotePlayer.Event.STRIKE, [m.kind]))

	player.teleport(Vector3(0, 0, 6), PI)
	var rig := player.camera_rig
	rig.set_view(deg_to_rad(180), deg_to_rad(-8))
	rig.distance = 4.6
	await t.wait(1.2)
	await _shot("mi01_ten")
	t.press_once("ten_toggle")
	await t.wait(1.0)
	await _shot("mi02_leak")
	t.press_once("ten_toggle")
	await t.wait(0.8)
	t.press_once("zetsu")
	await t.wait(2.0)
	await _shot("mi03_zetsu")
	t.press_once("zetsu")
	await t.wait(1.2)
	Input.action_press("ren")
	await t.wait(0.2)
	await _shot("mi04_ren_burst")
	await t.wait(1.3)
	await _shot("mi05_ren_full")
	Input.action_release("ren")
	await t.wait(1.2)
	t.press_once("gyo")
	await t.wait(1.2)
	await _shot("mi06_gyo")
	t.press_once("gyo")
	await t.wait(0.6)
	Input.action_press("ko")
	await t.wait(1.0)
	await _shot("mi07_ko")
	Input.action_press("attack")
	await t.wait(0.04)
	Input.action_release("attack")
	await t.wait(0.3)
	await _shot("mi08_ko_strike")
	Input.action_release("ko")
	await t.wait(1.2)
	Input.action_press("attack")
	await t.wait(0.04)
	Input.action_release("attack")
	await t.wait(0.2)
	await _shot("mi09_jab")
	await t.wait(0.6)
	Input.action_press("guard")
	await t.wait(0.6)
	await _shot("mi10_guard")
	Input.action_release("guard")
	await t.wait(0.6)
	t.press_once("ken")
	await t.wait(1.0)
	await _shot("mi11_ken")
	t.press_once("ken")
	await t.wait(0.8)
	t.press_once("in")
	await t.wait(1.5)
	await _shot("mi12_in")
	t.press_once("in")
	await t.wait(0.8)
	rig.distance = 7.0
	Input.action_press("en")
	await t.wait(1.8)
	await _shot("mi13_en")
	Input.action_release("en")
	await t.wait(1.0)
	t.get_tree().physics_frame.disconnect(_feed)
	container.queue_free()
	await t.wait(0.2)


func _feed() -> void:
	if Engine.get_physics_frames() % 2 != 0:
		return
	_seq += 1
	var s := RemotePlayer.capture(t.player, _seq, Net.clock_ms())
	s.position += SHIFT
	driver.push_snapshot(s.encode())


func _event(kind: int, data: Array) -> void:
	driver.push_event(Net.clock_ms(), kind, data)


## Waits until the mirror has played the moment (~delay), then shoots.
func _shot(label: String) -> void:
	await t.wait(0.12)
	await t.shot(label)
	var a: AuraState = t.player.nen.aura
	var b: AuraState = driver.player.nen.aura
	t.log_line("%s local %s I=%.2f ren=%.2f | mirror %s I=%.2f ren=%.2f" % [label,
		AuraState.MODE_NAMES[a.mode], a.intensity, a.ren_power, AuraState.MODE_NAMES[b.mode], b.intensity, b.ren_power])
