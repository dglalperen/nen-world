class_name RemotePlayer
extends Node
## Drives another player's avatar: a real Player scene in puppet mode
## (Player.remote), so every animation, pose layer and aura visual is the
## same code as the local body. Input, locomotion and the Nen simulation are
## off; each physics tick this node samples the snapshot buffer ~100 ms in
## the past and writes the result into the body, the pose, the AuraState,
## AuraFlow and InVeil. Events (Ren burst, Ko release, Ken giving out) are
## replayed on the same delayed clock, so a burst lands with the stance.
##
## Created by Net with `spawn`; lives as a child of the puppet, named "Net".

## Reliable, time-stamped moments sent alongside the snapshots (Net._event).
enum Event { REN_BURST, STRIKE, KO_SPENT, KEN_BROKE }

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const NAMEPLATE_HEIGHT := 2.12

var peer_id := 0
var display_name := ""
var player: Player
var buffer := SnapshotBuffer.new()
## Last state written into the puppet (null until the first snapshot).
var shown: NetSnapshot
## The owner's clock (ms) the puppet shows right now.
var shown_ms := -INF
## Snapshots received / dropped as stale, for logs.
var received := 0
var stale := 0

var _events: Array = [] # [time_ms, kind, data]
var _nameplate: Label3D
var _placed := false
var _was_floor := true
var _last_vy := 0.0
var _ken := false
var _in := false
var _mode := AuraState.Mode.TEN


## Builds a puppet for `peer_id` under `parent` and returns its driver.
static func spawn(parent: Node, peer_id_: int, display_name_: String) -> RemotePlayer:
	var puppet := PLAYER_SCENE.instantiate() as Player
	puppet.name = "Remote%d" % peer_id_
	puppet.remote = true
	# Keeps moving while the local game is paused (the pause menu): the
	# others are still playing.
	puppet.process_mode = Node.PROCESS_MODE_ALWAYS
	puppet.visible = false
	# Never take over the view. Must be cleared before entering the tree.
	var camera := puppet.get_node(^"CameraRig/Yaw/Pitch/SpringArm3D/Camera3D") as Camera3D
	camera.current = false
	# The aura's own loops are non-positional sounds of "my body": a puppet
	# gets a few positional one-shots from here instead.
	var audio := puppet.get_node_or_null(^"NenAudio")
	if audio:
		puppet.remove_child(audio)
		audio.free()
	var driver := RemotePlayer.new()
	driver.name = "Net"
	driver.peer_id = peer_id_
	driver.display_name = display_name_
	driver.player = puppet
	puppet.add_child(driver)
	parent.add_child(puppet)
	driver._settle_puppet()
	return driver


## Reads everything a remote copy needs from a live (local) Player.
static func capture(player: Player, seq_: int, time_ms_: float) -> NetSnapshot:
	var s := NetSnapshot.new()
	s.seq = seq_
	s.time_ms = time_ms_
	s.position = player.global_position
	s.velocity = player.velocity
	s.facing = player.visual.rotation.y
	s.lean = Vector2(player.lean_pivot.rotation.x, player.lean_pivot.rotation.z)
	s.visual_offset = player.visual.position
	s.on_floor = player.is_on_floor()
	s.ledge = player.ledge.state
	s.movement_override = player.has_movement_override()
	var combat := player.combat
	s.guarding = combat.guarding
	s.health = combat.health / maxf(combat.max_health, 1.0)
	if combat.seq.current:
		s.strike_kind = combat.seq.current.kind
		s.strike_time = combat.seq.time
	var p := player.animator.pose
	s.strike_aim = p.strike_aim
	for i in NetSnapshot.POSE_KEYS.size():
		s.pose[i] = p.get(NetSnapshot.POSE_KEYS[i])

	var nen := player.nen
	var aura := nen.aura
	var flow := nen.flow
	s.mode = aura.mode
	s.intensity = aura.intensity
	s.ren_power = aura.ren_power
	s.reserve = aura.reserve_ratio
	s.ken = aura.ken
	s.ken_fatigue = aura.ken_fatigue
	s.exhausted = aura.is_exhausted
	s.strain = aura.strain
	s.technique_drain = aura.technique_drain
	s.available = flow.available
	for region in NetSnapshot.REGIONS:
		s.shares[region] = flow.share.get(region, 0.0)
	s.gyo = flow.gyo
	s.gyo_ramp = flow.gyo_ramp
	s.en_held = flow.en_held
	s.en_radius = flow.en_radius
	s.ko_held = flow.ko_held
	s.ko_charge = flow.ko_charge
	s.ko_region = flow.ko_region
	s.in_held = nen.in_active
	s.in_strength = nen.in_strength
	return s


func _settle_puppet() -> void:
	player.camera_rig.process_mode = Node.PROCESS_MODE_DISABLED
	var nen := player.nen
	# The Nen simulation runs on the owner's machine; here it only holds what
	# the snapshots say. Unhook it from the local Progress, too.
	nen.process_mode = Node.PROCESS_MODE_DISABLED
	var store := get_node_or_null(^"/root/Progress")
	if store and store.replaced.is_connected(nen.set_progress):
		store.replaced.disconnect(nen.set_progress)
	nen.set_progress(NenProgress.new())
	# En's sensing is the owner's perception (markers through walls): only
	# the sphere is drawn here.
	var visual := player.get_node_or_null(^"AuraVisual") as AuraVisual
	if visual and visual.en_sense:
		visual.en_sense.set_physics_process(false)
	_nameplate = Label3D.new()
	_nameplate.name = "Nameplate"
	_nameplate.text = display_name
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.font_size = 44
	_nameplate.outline_size = 12
	_nameplate.pixel_size = 0.0032
	_nameplate.modulate = Color(0.94, 0.96, 1.0, 0.92)
	_nameplate.outline_modulate = Color(0.02, 0.03, 0.05, 0.7)
	_nameplate.position = Vector3.UP * NAMEPLATE_HEIGHT
	_nameplate.fixed_size = false
	player.add_child(_nameplate)


func set_display_name(text: String) -> void:
	display_name = text
	if _nameplate:
		_nameplate.text = text


func push_snapshot(bytes: PackedByteArray) -> void:
	var s := NetSnapshot.decode(bytes)
	if s == null:
		return
	received += 1
	if not buffer.push(s, Net.arrival_ms()):
		stale += 1


func push_event(time_ms: float, kind: int, data: Array) -> void:
	_events.append([time_ms, kind, data])


## The owner's stats (and type) as they changed on their side.
func apply_profile(profile: Dictionary) -> void:
	var stats: Dictionary = profile.get("stats", {})
	var target := player.nen.aura.stats
	for property in target.get_property_list():
		if not (property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var key: String = property.name
		if stats.has(key) and typeof(stats[key]) == typeof(target.get(key)):
			target.set(key, stats[key])
	player.nen.stats_changed.emit()
	if profile.has("name"):
		set_display_name(str(profile.name))


func _physics_process(delta: float) -> void:
	if buffer.is_empty() or delta <= 0.0:
		return
	var render_ms := buffer.render_time(Net.clock_ms())
	shown_ms = render_ms
	var s := buffer.sample(render_ms)
	_apply(s, delta)
	_fire_events(render_ms)


func _apply(s: NetSnapshot, delta: float) -> void:
	var jumped_far := shown != null and shown.position.distance_to(s.position) > buffer.teleport_distance
	shown = s
	var first := not _placed
	_place_body(s)
	if jumped_far:
		player.reset_physics_interpolation()
	if first:
		_placed = true
		player.visible = true
		player.reset_physics_interpolation()
	player.visual.rotation.y = s.facing
	player.lean_pivot.rotation.x = s.lean.x
	player.lean_pivot.rotation.z = s.lean.y
	player.visual.position = s.visual_offset
	player.ledge.state = s.ledge as LedgeClimber.State

	var combat := player.combat
	combat.guarding = s.guarding
	combat.health = s.health * combat.max_health
	var move := _move_for(s.strike_kind)
	if move and s.strike_time >= move.duration:
		move = null
	combat.seq.current = move
	combat.seq.time = s.strike_time if move else 0.0

	var busy := s.ledge != LedgeClimber.State.NONE or s.movement_override
	if busy:
		player.animator.update_locomotion(0.0, true, delta)
	else:
		var gait := maxf(0.0, Vector2(s.velocity.x, s.velocity.z).length() - combat.lunge_speed())
		player.animator.update_locomotion(gait, s.on_floor, delta)
	var pose := player.animator.pose
	for i in NetSnapshot.POSE_KEYS.size():
		pose.set(NetSnapshot.POSE_KEYS[i], s.pose[i])
	pose.strike_move = move
	pose.strike_time = s.strike_time if move else 0.0
	pose.strike_aim = s.strike_aim

	_apply_aura(s)
	_landing_sounds(s)
	_update_nameplate(s)


## Moves the body to the snapshot. A tiny move_and_slide toward (or away from)
## the floor keeps is_on_floor() true to the owner's, which footsteps, the
## Ren ground dust and the strike step-in read; then the exact spot is restored.
func _place_body(s: NetSnapshot) -> void:
	player.global_position = s.position
	player.velocity = Vector3(0.0, -0.6 if s.on_floor else 0.6, 0.0)
	player.move_and_slide()
	player.global_position = s.position
	player.velocity = s.velocity


func _apply_aura(s: NetSnapshot) -> void:
	var nen := player.nen
	var aura := nen.aura
	var flow := nen.flow
	if s.mode != _mode:
		var previous := aura.mode
		aura.mode = s.mode
		_mode = s.mode
		aura.mode_changed.emit(previous, s.mode)
	aura.intensity = s.intensity
	aura.ren_power = s.ren_power
	aura.reserve = s.reserve * aura.stats.reserve_max
	aura.exhaustion_left = 1.0 if s.exhausted else 0.0
	aura.ken_time = s.ken_fatigue * aura.stats.ken_endurance
	aura.strain = s.strain
	aura.technique_drain = s.technique_drain
	if s.ken != _ken:
		_ken = s.ken
		aura.ken = s.ken
		aura.ken_changed.emit(s.ken) # NenController relays it to KenVisual.
	flow.intensity = s.intensity
	flow.available = s.available
	for region in NetSnapshot.REGIONS:
		flow.share[region] = s.shares[region]
	flow.gyo = s.gyo
	flow.gyo_ramp = s.gyo_ramp
	flow.en_held = s.en_held
	flow.en_radius = s.en_radius
	flow.ko_held = s.ko_held
	flow.ko_charge = s.ko_charge
	flow.ko_region = s.ko_region as AuraFlow.Region
	var veil := nen.veil
	if veil:
		veil.held = s.in_held
		veil.flare = 0.0
		veil.settle = clampf(s.in_strength / maxf(veil.stats.in_strength_max, 0.001), 0.0, 1.0)
		if s.in_held != _in:
			_in = s.in_held
			nen.in_changed.emit(s.in_held)


## Jump and landing signals for the footstep foley, from floor contact.
func _landing_sounds(s: NetSnapshot) -> void:
	if s.ledge == LedgeClimber.State.NONE and not s.movement_override:
		if _was_floor and not s.on_floor and s.velocity.y > 1.0:
			player.jumped.emit()
		elif not _was_floor and s.on_floor:
			player.landed.emit(maxf(-_last_vy, 0.0))
	_was_floor = s.on_floor
	_last_vy = s.velocity.y


func _update_nameplate(s: NetSnapshot) -> void:
	# Zetsu hides a presence: the name fades with it.
	var hidden := s.mode == AuraState.Mode.ZETSU and not s.exhausted
	var alpha := 0.3 if hidden else 0.92
	_nameplate.modulate.a = lerpf(_nameplate.modulate.a, alpha, 0.1)
	_nameplate.position = Vector3.UP * (NAMEPLATE_HEIGHT + s.visual_offset.y)


func _move_for(kind: int) -> StrikeMove:
	var seq := player.combat.seq
	match kind:
		StrikeMove.Kind.JAB: return seq.jab
		StrikeMove.Kind.CROSS: return seq.cross
		StrikeMove.Kind.KO: return seq.ko
	return null


func _fire_events(render_ms: float) -> void:
	while not _events.is_empty():
		var event: Array = _events[0]
		# Long-stale events (a gap, a pause) still fire, just late.
		if event[0] > render_ms and event[0] - render_ms < 2000.0:
			return
		_events.pop_front()
		_fire(event[1], event[2])


func _fire(kind: int, data: Array) -> void:
	var nen := player.nen
	match kind:
		Event.REN_BURST:
			var strength := float(data[0]) if data.size() > 0 else 1.0
			nen.ren_burst.emit(strength)
			NenSfx.play(&"ren_burst", player, NenSfx.strength_db(strength, 8.0), 1.06 - 0.1 * strength)
		Event.STRIKE:
			var kind_: int = int(data[0]) if data.size() > 0 else 0
			var sound: StringName = [&"swish_jab", &"swish_cross", &"swish_ko"][clampi(kind_, 0, 2)]
			NenSfx.play(sound, player)
		Event.KO_SPENT:
			var charge := float(data[0]) if data.size() > 0 else 1.0
			# KoVisual's release; NenController also books the cost on the
			# puppet's aura, which the next snapshot overwrites anyway.
			nen.aura.reserve = nen.aura.stats.reserve_max
			nen.flow.ko_spent.emit(charge)
		Event.KEN_BROKE:
			nen.ken_broke.emit()
