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
## Others reach the puppet through its NetHurtbox (blows, abilities; see
## NetPvp and NetHatsu). Its Hatsu is the owner's design (profile) and
## replays the owner's use (HATSU events) with the owner's aim: while the
## technique runs, a camera of its own at the viewer's eye, turned toward the
## owner's aim point, is the viewport's camera (`with_aim`), so carriers that
## aim along "the camera" aim where the owner aimed, and whatever they draw
## facing "the camera" still faces the viewer.
##
## Created by Net with `spawn`; lives as a child of the puppet, named "Net".

## Reliable, time-stamped moments sent alongside the snapshots (Net._event).
## HATSU: [kind (NetHatsu.KINDS), category, move, amount, target kind, id].
## YIELD: [1 = sinks down, 0 = stood up] (NetYield).
## SPOT: [TrainingSpots.KINDS index, -1 = none]: the training spot they use.
## EMOTE: [NetEmote.Kind].
## PARRIED: [victim peer id]: the sender parried that player's blow; the
## victim's machine staggers its player (PlayerCombat.on_parried).
## GRAB_BREAK: [grabber peer id]: the sender broke out of that player's grab;
## the grabber's machine drops its hold (PlayerCombat.on_grab_broken).
## REN_FLARE: [victim peer id, strength]: the sender's Ren flare reached that
## player; the victim's machine shoves its own body (NetPvp.on_flare). Every
## machine shows the burst on the sender's puppet (once per flare).
## WALL_SPLAT: [x, y, z] (contact point relative to the body): the sender
## was slammed into a wall; shown on their puppet.
enum Event { REN_BURST, STRIKE, KO_SPENT, KEN_BROKE, HATSU, YIELD, SPOT, EMOTE, PARRIED, GRAB_BREAK, REN_FLARE, WALL_SPLAT }

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const NAMEPLATE_HEIGHT := 2.12
## Name tags fade out beyond this distance from the camera (m).
const NAMEPLATE_RANGE := 45.0
## A chat line stays over the head this long (s).
const BUBBLE_TIME := 6.0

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
## What others' blows and abilities find (NetHurtbox).
var hurtbox: NetHurtbox
## Key of the owner's design (NetEffect.design_key_of), from the profile.
var design_key := 0
## Hatsu events replayed (tests, logs).
var hatsu_events := 0

var _events: Array = [] # [time_ms, kind, data]
var _nameplate: Label3D
var _placed := false
var _was_floor := true
var _last_vy := 0.0
var _ken := false
var _in := false
var _mode := AuraState.Mode.TEN
var _aim_camera: Camera3D
## A classic technique's input is held on the owner's side.
var _hatsu_held := false
var _yield: NetYield
var _bubble: Label3D
var _bubble_left := 0.0
## The training spot they use here (occupied by this driver), its pose.
var spot: TrainingSpot
var _spot_w := 0.0
var _spot_t := 0.0
var _spot_layer := Callable()
## What the ease-out of a correction still owes the drawn body (m): after
## extrapolating, the real path takes over smoothly instead of with a hop.
var _correction := Vector3.ZERO
var _expected := Vector3.INF
## Last flare burst shown on this puppet (one per flare, whoever it hit).
var _flare_shown_at_ms := 0
## Seconds the puppet's Ren flare pose is still held.
var _flare_pose := 0.0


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
	# The aura's loops hum on the puppet's body (NenAudio's positional mode);
	# its Ren burst and swishes are played from the owner's events here.
	var audio := puppet.get_node_or_null(^"NenAudio")
	if audio:
		audio.set(&"positional", true)
	var driver := RemotePlayer.new()
	driver.name = "Net"
	driver.peer_id = peer_id_
	driver.display_name = display_name_
	driver.player = puppet
	puppet.add_child(driver)
	parent.add_child(puppet)
	driver._settle_puppet()
	driver.hurtbox = NetHurtbox.attach(puppet, peer_id_)
	driver.hurtbox.set_enabled(Net.pvp)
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
		# The pose's time: a whiffed move's stretched recovery fits the
		# move's own length, so the puppet shows the same slow return.
		s.strike_time = combat.seq.pose_time()
	var p := player.animator.pose
	s.strike_aim = p.strike_aim
	for i in NetSnapshot.POSE_KEYS.size():
		s.pose[i] = p.get(NetSnapshot.POSE_KEYS[i])
	for i in NetSnapshot.COMBAT_KEYS.size():
		var key: String = NetSnapshot.COMBAT_KEYS[i]
		s.combat_pose[i] = float(p.get(key)) if key in p else 0.0
	s.flying = combat.striking and combat.seq.flying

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
	s.aim = aim_point(player)
	s.bias = flow.bias
	return s


## What the player aims at: the screen centre's ray (the camera the Hatsu
## carriers aim along), what it hits within 90 m, or the far end.
static func aim_point(player: Player) -> Vector3:
	var viewport := player.get_viewport()
	var camera := viewport.get_camera_3d() if viewport else null
	if camera == null:
		return player.global_position + Vector3.UP * 1.4 + player.visual.global_basis.z * 20.0
	var centre := viewport.get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(centre)
	var normal := camera.project_ray_normal(centre)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + normal * 90.0)
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() else origin + normal * 90.0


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
	_bubble = Label3D.new()
	_bubble.name = "ChatBubble"
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.font_size = 36
	_bubble.outline_size = 10
	_bubble.pixel_size = 0.0023
	_bubble.width = 520.0
	_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_bubble.modulate = Color(1.0, 0.97, 0.86, 0.0)
	_bubble.outline_modulate = Color(0.02, 0.03, 0.05, 0.75)
	_bubble.visible = false
	player.add_child(_bubble)
	_spot_layer = _spot_overlay
	player.animator.pose.add_overlay(_spot_layer)
	_aim_camera = Camera3D.new()
	_aim_camera.name = "AimCamera"
	_aim_camera.top_level = true
	_aim_camera.current = false
	add_child(_aim_camera)


func set_display_name(text: String) -> void:
	display_name = text
	if _nameplate:
		_nameplate.text = text


## A chat line over their head for a few seconds.
func say(text: String) -> void:
	if _bubble == null:
		return
	_bubble.text = text
	_bubble.visible = true
	_bubble_left = BUBBLE_TIME


## The training spot they use (TrainingSpots.KINDS index, -1 none): held
## here too (so our prompt says it's taken), and its pose shown on them.
func set_spot(kind: int) -> void:
	var next: TrainingSpot = null
	if kind >= 0 and kind < TrainingSpots.KINDS.size():
		next = TrainingSpots.get_spot(TrainingSpots.KINDS[kind])
	if next == spot:
		return
	if spot and is_instance_valid(spot):
		spot.release(self)
	spot = null
	if next and next.occupy(self):
		spot = next
		_spot_t = 0.0


## The spot's training pose on the puppet (its body drop already rides in
## the snapshot's model offset).
func _spot_overlay(pose: ProceduralPose, delta: float) -> void:
	var on := spot != null and is_instance_valid(spot)
	_spot_w = move_toward(_spot_w, 1.0 if on else 0.0, delta * 1.5)
	_spot_t += delta
	if _spot_w > 0.001 and on:
		spot.visitor_pose(pose, _spot_w, _spot_t)


func _exit_tree() -> void:
	set_spot(-1)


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
	if profile.has("spot"):
		set_spot(int(profile.spot))
	_apply_hatsu_profile(profile)
	# The owner's Appearance (CharacterDresser), when their side sends one.
	if profile.get("look") is Dictionary:
		var look := player.get_node_or_null(^"Look") as PlayerLook
		if look:
			look.wear(Appearance.from_dict(profile.look))
	# Oboro's cord on a graduate's wrist (after the look: re-dressing keeps it).
	if profile.has("cord"):
		if bool(profile.cord):
			GraduationCord.attach(player)
		else:
			GraduationCord.detach(player)


## The owner's Hatsu: the same design (so the same carriers) and category.
func _apply_hatsu_profile(profile: Dictionary) -> void:
	var nen := player.nen
	if profile.has("design"):
		var key := int(profile.get("design_key", 0))
		var data: Variant = profile.design
		if key != design_key:
			design_key = key
			_hatsu_held = false
			nen.apply_design(HatsuDesign.from_dict(data) if data is Dictionary and not (data as Dictionary).is_empty() else null, false)
	if profile.has("hatsu_category"):
		var category := int(profile.hatsu_category)
		if category >= 0 and category != nen.hatsu_category:
			_hatsu_held = false
			nen.select_hatsu(category)


func _physics_process(delta: float) -> void:
	if buffer.is_empty() or delta <= 0.0:
		return
	var render_ms := buffer.render_time(Net.clock_ms())
	shown_ms = render_ms
	var s := buffer.sample(render_ms)
	_apply(s, delta)
	with_aim(_step_hatsu.bind(render_ms, delta))


## Events, then the puppet's Hatsu, with the owner's aim (see the header).
func _step_hatsu(render_ms: float, delta: float) -> void:
	_fire_events(render_ms)
	var technique := player.nen.hatsu
	if technique == null or not is_instance_valid(technique):
		return
	var concealment := shown.in_strength if shown else 0.0
	if absf(concealment - technique.concealment) > 0.01 or (concealment == 0.0 and technique.concealment != 0.0):
		technique.concealment = concealment
		technique.on_concealment_changed()
	if technique.has_method(&"remote_drive"):
		technique._hold(delta) # Acts only between a press and its release.
	elif _hatsu_held:
		technique._hold(delta)
	technique.tick(delta)


## Calls `f` with this puppet's aim camera as the viewport's camera: at the
## viewer's eye, turned toward the owner's aim point. Restores the view's own
## camera before returning (nothing is drawn in between). Meanwhile the
## puppet's hurtbox stands down, so its own carriers' aim rays and casts
## (which skip only the puppet's body) don't stop on it.
func with_aim(f: Callable) -> void:
	var layer := hurtbox.collision_layer if hurtbox and is_instance_valid(hurtbox) else 0
	if layer:
		hurtbox.collision_layer = 0
	_with_aim_camera(f)
	if layer and is_instance_valid(hurtbox):
		hurtbox.collision_layer = layer
	_shield_own_shots()


## Classic shots fly on their own (AuraShot._process), skipping only their
## shooter's body: make them skip this puppet's hurtbox too.
func _shield_own_shots() -> void:
	var technique := player.nen.hatsu
	if hurtbox == null or technique == null or not is_instance_valid(technique) or not (&"_shots" in technique):
		return
	var rid := hurtbox.get_rid()
	var shots: Array = (technique.get(&"_shots") as Array).duplicate()
	shots.append(technique.get(&"_shot"))
	for shot: Variant in shots:
		if not is_instance_valid(shot) or not (&"_query" in shot):
			continue
		var query := (shot as Object).get(&"_query") as PhysicsShapeQueryParameters3D
		if query and not query.exclude.has(rid):
			var exclude := query.exclude
			exclude.append(rid)
			query.exclude = exclude


func _with_aim_camera(f: Callable) -> void:
	var viewport := get_viewport()
	var own := viewport.get_camera_3d() if viewport else null
	if shown == null or _aim_camera == null or own == _aim_camera:
		f.call()
		return
	# The viewer's eye keeps camera-facing ribbons facing the viewer; but a
	# viewer past the aim point (the target looking back at the caster) would
	# aim the carriers backwards: then an eye over the caster's shoulder, as
	# the owner's own camera sits.
	var head := shown.position + Vector3.UP * 1.6
	var eye := own.global_position if own else head
	if own == null or (shown.aim - eye).dot(shown.aim - head) <= 0.0:
		var ahead := shown.aim - head
		ahead = ahead.normalized() if ahead.length_squared() > 0.01 else player.visual.global_basis.z
		eye = head - ahead * 2.6 + Vector3.UP * 0.5
	var look := shown.aim - eye
	if look.length_squared() < 0.01:
		look = player.visual.global_basis.z
	look = look.normalized()
	var up := Vector3.UP if absf(look.y) < 0.98 else Vector3.BACK
	_aim_camera.global_transform = Transform3D(Basis.looking_at(look, up), eye)
	if own:
		_aim_camera.fov = own.fov
	_aim_camera.make_current()
	f.call()
	if own and is_instance_valid(own):
		own.make_current()
	else:
		_aim_camera.clear_current(false)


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
	player.visual.position = s.visual_offset + _correction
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
	# Round 6 combat poses, where the pose has them (agent C's fields).
	for i in NetSnapshot.COMBAT_KEYS.size():
		var key: String = NetSnapshot.COMBAT_KEYS[i]
		if key in pose:
			pose.set(key, s.combat_pose[i])
	combat.seq.flying = s.flying and move != null
	if "flying" in pose:
		pose.flying = combat.seq.flying
	if "airborne" in pose:
		pose.airborne = 1.0 if move != null and not s.on_floor else 0.0
	if "strike_ko" in pose:
		var ko_move := move != null and move.kind != StrikeMove.Kind.KO and move.limb != StrikeMove.Limb.HANDS
		pose.strike_ko = s.ko_charge if ko_move and s.ko_charge >= StrikeSequencer.KO_MIN_CHARGE else 0.0
	_flare_pose = maxf(0.0, _flare_pose - delta)
	if "ren_flare" in pose:
		pose.ren_flare = 1.0 if _flare_pose > 0.0 else 0.0

	_apply_aura(s)
	_landing_sounds(s)
	_update_nameplate(s)


## Where the body was heading by its last velocity vs where the snapshot
## puts it: a small miss (the end of an extrapolation, a late correction)
## is eased out over ~0.12 s on the drawn model; the body itself (what blows
## find) is always exactly where the snapshot says.
func _smooth_correction(s: NetSnapshot) -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	_correction = _correction.lerp(Vector3.ZERO, 1.0 - exp(-dt / 0.12))
	if _expected != Vector3.INF and buffer.last_extrapolated_ms == 0.0:
		var miss := _expected - s.position
		if miss.length() > 0.03 and miss.length() < buffer.teleport_distance * 0.5:
			# The puppet's root never turns (the model does): a world offset.
			_correction += miss
	_expected = s.position + s.velocity * dt
	if _correction.length() > 1.0:
		_correction = Vector3.ZERO


## Moves the body to the snapshot. A tiny move_and_slide toward (or away from)
## the floor keeps is_on_floor() true to the owner's, which footsteps, the
## Ren ground dust and the strike step-in read; then the exact spot is restored.
func _place_body(s: NetSnapshot) -> void:
	_smooth_correction(s)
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
	flow.bias = s.bias
	flow.target_bias = s.bias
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
	# Zetsu hides a presence: the name fades with it; so does distance.
	var hidden := s.mode == AuraState.Mode.ZETSU and not s.exhausted
	var alpha := 0.3 if hidden else 0.92
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport else null
	if camera:
		var far := camera.global_position.distance_to(s.position)
		alpha *= clampf((NAMEPLATE_RANGE - far) / 10.0, 0.0, 1.0)
	_nameplate.modulate.a = lerpf(_nameplate.modulate.a, alpha, 0.1)
	_nameplate.visible = _nameplate.modulate.a > 0.02
	var top := NAMEPLATE_HEIGHT + s.visual_offset.y
	_nameplate.position = Vector3.UP * top
	if _bubble and _bubble.visible:
		_bubble_left -= 1.0 / Engine.physics_ticks_per_second
		_bubble.position = Vector3.UP * (top + 0.22)
		_bubble.modulate.a = clampf(_bubble_left / 0.6, 0.0, 1.0) * clampf((BUBBLE_TIME - _bubble_left) / 0.15, 0.0, 1.0)
		if _bubble_left <= 0.0:
			_bubble.visible = false


## The swish a strike kind makes (StrikeMove.Kind): light, rear or heavy.
static func swish_for(kind: int) -> StringName:
	match kind:
		StrikeMove.Kind.JAB, StrikeMove.Kind.LOW_KICK, StrikeMove.Kind.AIR, StrikeMove.Kind.GRAB:
			return &"swish_jab"
		StrikeMove.Kind.CROSS, StrikeMove.Kind.HOOK, StrikeMove.Kind.ROUNDHOUSE, StrikeMove.Kind.DASH:
			return &"swish_cross"
	return &"swish_ko"


func _move_for(kind: int) -> StrikeMove:
	return player.combat.seq.move_of_kind(kind)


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
			NenSfx.play(swish_for(kind_), player)
		Event.PARRIED, Event.GRAB_BREAK:
			var victim := int(data[0]) if data.size() > 0 else 0
			var local: Player = Net.local_player()
			if local == null or victim != Net.my_id():
				return
			if kind == Event.PARRIED:
				local.combat.on_parried(player)
			else:
				local.combat.on_grab_broken(player)
		Event.KO_SPENT:
			var charge := float(data[0]) if data.size() > 0 else 1.0
			# KoVisual's release; NenController also books the cost on the
			# puppet's aura, which the next snapshot overwrites anyway.
			nen.aura.reserve = nen.aura.stats.reserve_max
			nen.flow.ko_spent.emit(charge)
		Event.KEN_BROKE:
			nen.ken_broke.emit()
		Event.REN_FLARE:
			var victim := int(data[0]) if data.size() > 0 else 0
			var strength := float(data[1]) if data.size() > 1 else 0.8
			if _flare_shown_at_ms == 0 or Time.get_ticks_msec() - _flare_shown_at_ms > 500:
				_flare_shown_at_ms = Time.get_ticks_msec()
				_flare_pose = 0.35
				FeelFx.ren_flare(player.get_tree().current_scene, player.global_position, strength, NenController.FLARE_RADIUS)
				NenSfx.play(&"ren_flare", player, -2.0, 1.0)
				nen.ren_flare.emit(strength, 1)
			if victim == Net.my_id() and Net.pvp_link:
				Net.pvp_link.on_flare(player, strength)
		Event.WALL_SPLAT:
			var rel := Vector3(float(data[0]), float(data[1]), float(data[2])) if data.size() > 2 else Vector3.UP
			var point := player.global_position + rel
			var normal := -rel
			normal.y = 0.0
			FeelFx.wall_splat(player.get_tree().current_scene, point, normal.normalized() if normal.length_squared() > 1e-4 else Vector3.BACK)
			NenSfx.play(&"wall_splat", point)
		Event.HATSU:
			_fire_hatsu(data)
		Event.SPOT:
			set_spot(int(data[0]) if data.size() > 0 else -1)
		Event.EMOTE:
			NetEmote.play(player, int(data[0]) if data.size() > 0 else 0)
		Event.YIELD:
			var down := data.size() > 0 and int(data[0]) == 1
			if down and not (_yield and is_instance_valid(_yield)):
				_yield = NetYield.for_puppet(player)
			elif not down and _yield and is_instance_valid(_yield):
				_yield.stop()
				_yield = null


## A use of the owner's Hatsu (NetHatsu): replayed on the puppet's technique.
func _fire_hatsu(data: Array) -> void:
	if data.size() < 6:
		return
	var nen := player.nen
	var kind_index := int(data[0])
	if kind_index < 0 or kind_index >= NetHatsu.KINDS.size():
		return
	var kind: StringName = NetHatsu.KINDS[kind_index]
	var category := int(data[1])
	if category >= 0 and category != nen.hatsu_category:
		_hatsu_held = false
		nen.select_hatsu(category)
	var technique := nen.hatsu
	if technique == null or not is_instance_valid(technique):
		return
	hatsu_events += 1
	var index := int(data[2])
	var amount := float(data[3])
	var target: Node3D = Net.node_of(int(data[4]), int(data[5]))
	if technique.has_method(&"remote_drive"):
		technique.call(&"remote_drive", kind, index, amount, target)
		return
	# A classic (form) technique: press, hold and release as the owner did.
	match kind:
		&"press":
			_hatsu_held = true
			technique._press()
		&"release":
			_hatsu_held = false
			if amount > 0.0 and &"_charge" in technique:
				technique.set(&"_charge", amount)
			technique._release()
		&"cancel":
			_hatsu_held = false
			technique.cancel()
