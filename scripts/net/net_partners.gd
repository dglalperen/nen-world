class_name NetPartners
extends RefCounted
## The host's sparring partners in a shared valley (NetWorld owns one).
##
## Host-only partners: Tsumugi and the wandering Nen users are the host's.
## Their brains run on the host's machine and they bout the host; a client
## shows them as puppets and sees every bout: the tells, the blows thrown
## (act, move, target and its timing ride in the state), each blow's damage
## number and spark, the bow-in and the outcome. A client walking up to one
## is told so (a prompt over them) instead of being offered a bout; their
## blows on a partner only make it flinch, as on a wanderer's puppet.
## (One brain fighting two machines' players would need the partner code to
## take its opponent from the network; host-only keeps every bout honest.)
##
## State: `state_of` packs a partner into floats (position, facing, phase,
## life, the pose goals, aura mode and intensity, health, the act in
## progress with its move, target, time and tell length, Ko, the training
## spot in use); wanderers send it in the spawner's list, Tsumugi in
## `_partners` (~10 Hz). `apply_state` / `drive` play it back on a puppet.
## On the wire a state is `pack`ed to WIRE_SIZE bytes (position as floats,
## facing as 16 bits, small numbers as bytes, the rest as half floats), and a
## state that hasn't changed (but for the act's clock, which the puppet runs
## itself) is sent again only every RESEND s.
##
## Defence and grabs ride in the same state: the act carries PARRIED, HELD,
## GRAB_HOLD and CHECK (an s8, room to spare) and the move LOW_KICK,
## HIGH_KICK and GRAB, so the puppet poses them. The STRUCK and BLOW events
## carry the guard's outcome (GuardState: block, parry, break) and STRUCK the
## blow's id and launch, so a client sees the parry flash, the guard
## shattering, the spin of a roundhouse and the throw. Older peers read the
## first fields and ignore the rest (no wire-size change).
##
## Round 6 rides in the Ko slot (index 21, an s8) as bit flags (FLAG_*): Ko,
## a charged heavy, launched (tumbling), the tech roll, a wall splat and a
## Ren flare, so a client's puppet coils, tumbles, rolls up, splats and
## flares with the host's. The puppet runs those clocks itself. The moves
## LAUNCH and AIR travel as any move does.

const STATE_SIZE := 24
## How each state value travels: f float32, a angle (u16), i small int (s8),
## h half float.
const WIRE := "fffaiihhhhhihhihiihhiihi"
const RESEND := 1.0
## Bits of state[21] (see the header).
const FLAG_KO := 1
const FLAG_CHARGE := 2
const FLAG_LAUNCHED := 4
const FLAG_TECH := 8
const FLAG_SPLAT := 16
const FLAG_FLARE := 32
## Partner events (host -> clients, reliable): a blow taken, a blow landed
## on the host's player, a bout begun / ended.
enum Kind { STRUCK, BLOW, BEGUN, ENDED }

var tsumugis: Array[SparringPartner] = []
## Counters (tests and logs).
var sent := 0
var received := 0
var events_sent := 0
var events_received := 0
## Size of the last `_partners` packet (logs).
var last_size := 0
## index -> [packed state, time sent (s)]
var _last_sent := {}
var _hooked := {}
var _prompts := {}


# --- Packing -----------------------------------------------------------------------------

static func wire_size() -> int:
	var n := 0
	for c in WIRE.substr(0, STATE_SIZE):
		n += 4 if c == "f" else (2 if c == "a" or c == "h" else 1)
	return n


## A state (STATE_SIZE floats) in WIRE_SIZE bytes.
static func pack(state: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(wire_size())
	var at := 0
	for i in STATE_SIZE:
		var v: float = state[i] if i < state.size() else 0.0
		match WIRE[i]:
			"f":
				out.encode_float(at, v)
				at += 4
			"a":
				out.encode_u16(at, int(roundf(fposmod(v, TAU) / TAU * 65535.0)) & 0xFFFF)
				at += 2
			"i":
				out.encode_s8(at, clampi(roundi(v), -128, 127))
				at += 1
			_:
				out.encode_half(at, v)
				at += 2
	return out


static func unpack(bytes: PackedByteArray) -> PackedFloat32Array:
	if bytes.size() != wire_size():
		return PackedFloat32Array()
	var state := PackedFloat32Array()
	state.resize(STATE_SIZE)
	var at := 0
	for i in STATE_SIZE:
		match WIRE[i]:
			"f":
				state[i] = bytes.decode_float(at)
				at += 4
			"a":
				state[i] = wrapf(bytes.decode_u16(at) / 65535.0 * TAU, -PI, PI)
				at += 2
			"i":
				state[i] = bytes.decode_s8(at)
				at += 1
			_:
				state[i] = bytes.decode_half(at)
				at += 2
	return state


## Whether `packed` is worth sending after `last` ([packed, time] or null):
## anything but the act's clock (index 18) changed, or RESEND s passed.
## `packed` may hold several records of `lead` bytes then a state each.
static func changed(last: Variant, packed: PackedByteArray, now: float, lead := 0) -> bool:
	if not (last is Array) or now - float(last[1]) >= RESEND:
		return true
	var before: PackedByteArray = last[0]
	if before.size() != packed.size():
		return true
	var stride := lead + wire_size()
	var clock := lead + _offset_of(18)
	for i in packed.size():
		var r := i % stride
		if (r < clock or r >= clock + 2) and packed[i] != before[i]:
			return true
	return false


static func _offset_of(index: int) -> int:
	var n := 0
	for c in WIRE.substr(0, index):
		n += 4 if c == "f" else (2 if c == "a" or c == "h" else 1)
	return n


static func state_of(p: SparringPartner) -> PackedFloat32Array:
	var at := p.global_position
	var opponent := 1.0 if p.in_bout and p.opponent != null else 0.0
	return PackedFloat32Array([at.x, at.y, at.z, p.facing, p.phase, -1.0,
		p._goal.post, p._goal.seiza, p._goal.fight, p._goal.guard, p._goal.bow,
		p.aura.mode, p.aura.intensity, p.health / maxf(p.profile.max_health, 1.0), p.act, p._tell_u,
		p._move, p._target, p._act_time, p._goal.ik, -1.0, flags_of(p), p._tell, opponent])


## The round-6 bit flags of a partner (state[21]).
static func flags_of(p: SparringPartner) -> int:
	var f := 0
	if p._ko:
		f |= FLAG_KO
	if p._charge:
		f |= FLAG_CHARGE
	if p._launched or p._tumble_finish >= 0.0:
		f |= FLAG_LAUNCHED
	if p._tech_t >= 0.0:
		f |= FLAG_TECH
	if p._splat_t >= 0.0:
		f |= FLAG_SPLAT
	if p._flare_pose > 0.0:
		f |= FLAG_FLARE
	return f


## Takes a state that just arrived (the host's): far off, the puppet is
## placed there at once; the act in progress is followed (a new one starts
## at the host's time into it, a running one is nudged back in step).
static func apply_state(p: SparringPartner, state: PackedFloat32Array) -> void:
	if state.size() < 16:
		return
	var at := Vector3(state[0], state[1], state[2])
	if not p.has_meta(&"net_state") or at.distance_to(p.global_position) > 4.0:
		p.place(at, state[3])
	p.set_meta(&"net_state", state)
	if state.size() < STATE_SIZE:
		return
	var act := int(state[14])
	var move := int(state[16])
	var flags := int(state[21])
	p._charge = flags & FLAG_CHARGE != 0
	if act != p.act or move != p._move:
		p.act = act as SparringPartner.Act
		p._move = move
		p._act_time = state[18]
		match move if act == SparringPartner.Act.TELL or act == SparringPartner.Act.STRIKE else -1:
			SparringPartner.Move.JAB: p._strike = p._jab_move()
			SparringPartner.Move.HEAVY: p._strike = p._heavy_move(flags & FLAG_KO != 0, p._charge)
			SparringPartner.Move.KICK, SparringPartner.Move.LOW_KICK, SparringPartner.Move.HIGH_KICK:
				p._strike = p._kick_move(move)
			SparringPartner.Move.LAUNCH: p._strike = p._launch_move()
			SparringPartner.Move.AIR: p._strike = p._air_move()
			_: p._strike = null
	elif absf(p._act_time - state[18]) > 0.08:
		p._act_time = state[18]
	p._target = int(state[17])
	p._ko = flags & FLAG_KO != 0
	p._tell = maxf(state[22], 0.05)
	apply_flags(p, flags)


## Starts and ends the puppet's own clocks for the round-6 reactions as the
## host's flags turn on and off (the tumble's progress runs on a nominal
## air time; it finishes onto the back when the flag clears).
static func apply_flags(p: SparringPartner, flags: int) -> void:
	var launched := flags & FLAG_LAUNCHED != 0
	if launched and not p._launched and p._tumble_finish < 0.0:
		p._launched = true
		p._tumble_t = 0.0
		p._tumble_t0 = 0.0
		p._tumble_p0 = 0.0
		p._tumble_len = 0.8
	elif not launched and p._launched:
		p._launched = false
		p._tumble_finish = 0.0
	var tech := flags & FLAG_TECH != 0
	if tech and p._tech_t < 0.0:
		p._tech_t = 0.0
	elif not tech:
		p._tech_t = -1.0
	var splat := flags & FLAG_SPLAT != 0
	if splat and p._splat_t < 0.0:
		p._splat_t = 0.0
	elif not splat:
		p._splat_t = -1.0
	if flags & FLAG_FLARE != 0 and p._flare_pose <= 0.0:
		p._flare_pose = SparringPartner.FLARE_POSE_TIME


## One tick of a puppet partner (the host's state, eased).
static func drive(p: SparringPartner, delta: float) -> void:
	var state: PackedFloat32Array = p.get_meta(&"net_state", PackedFloat32Array())
	if state.size() < 16:
		return
	var before := p.global_position
	var at := Vector3(state[0], state[1], state[2])
	p.global_position = before.lerp(at, 1.0 - exp(-10.0 * delta))
	var v := (p.global_position - before) / maxf(delta, 1e-4)
	p.velocity = Vector3(v.x, 0.0, v.z)
	p.facing = lerp_angle(p.facing, state[3], 1.0 - exp(-10.0 * delta))
	p.visual.rotation.y = p.facing
	p.phase = int(state[4]) as SparringPartner.Phase
	p._set_goal({"post": state[6], "seiza": state[7], "fight": state[8], "guard": state[9],
		"bow": state[10], "ik": state[19] if state.size() >= STATE_SIZE else state[8]})
	var mode := int(state[11])
	if mode != p.aura.mode:
		p.aura.force_mode(mode as AuraState.Mode)
	p.health = state[13] * p.profile.max_health
	if state.size() >= STATE_SIZE:
		p._act_time += delta
		if p.act == SparringPartner.Act.TELL:
			p._tell_u = clampf(p._act_time / maxf(p._tell, 0.05), 0.0, 1.0)
		else:
			p._tell_u = state[15]
	else:
		p.act = int(state[14]) as SparringPartner.Act
		p._tell_u = state[15]
	# The round-6 reaction clocks (started and ended by apply_flags).
	if p._launched:
		p._tumble_t += delta
	if p._tumble_finish >= 0.0:
		p._tumble_finish += delta
		if p._tumble_finish >= 0.12:
			p._tumble_finish = -1.0
	if p._tech_t >= 0.0:
		p._tech_t = minf(p._tech_t + delta, SparringPartner.TECH_TIME * 0.99)
	if p._splat_t >= 0.0:
		p._splat_t = minf(p._splat_t + delta, SparringPartner.SPLAT_TIME * 0.99)
	p._flare_pose = maxf(0.0, p._flare_pose - delta)
	p.aura.step(delta)
	p.aura_view.intensity = p.aura.intensity
	p.aura_view.gyo_reveal = p.gyo_seen
	p.aura_view.sight = p._sight()
	p._step_body(delta)


## Who a partner is to the network: [NetRef.PARTNER, id] or [NONE, 0].
func ref_of(node: Node) -> Array:
	if node is Wanderer:
		return [NetRef.PARTNER, NetRef.WANDERER_BASE + (node as Wanderer).net_id]
	if node is SparringPartner:
		var i := tsumugis.find(node)
		if i >= 0:
			return [NetRef.PARTNER, i]
	return [NetRef.NONE, 0]


func node_of(id: int) -> SparringPartner:
	if id >= NetRef.WANDERER_BASE:
		var spawner := Net.get_tree().get_first_node_in_group(&"wanderer_spawner")
		if spawner == null:
			return null
		for child in spawner.get_children():
			if child is Wanderer and (child as Wanderer).net_id == id - NetRef.WANDERER_BASE \
					and not child.is_queued_for_deletion():
				return child
		return null
	return tsumugis[id] if id >= 0 and id < tsumugis.size() and is_instance_valid(tsumugis[id]) else null


# --- Session ------------------------------------------------------------------------------

## The scene's partners (NetWorld.ensure): a client's become puppets.
func collect(scene: Node) -> void:
	release()
	if scene == null:
		return
	var found: Array[Node] = Net.get_tree().get_nodes_in_group(&"sparring_partner")
	found.sort_custom(func(a: Node, b: Node) -> bool: return str(a.get_path()) < str(b.get_path()))
	for node in found:
		if node is SparringPartner and not (node is Wanderer):
			tsumugis.append(node)
	if not Net.is_host:
		for p in tsumugis:
			_puppetize(p, true)


## Hands the partners back (session over).
func release() -> void:
	for p in tsumugis:
		if is_instance_valid(p) and p.has_meta(&"net_puppet"):
			_puppetize(p, false)
	for p: Variant in _hooked.keys():
		if is_instance_valid(p):
			for pair: Array in _hooked[p]:
				var sig: Signal = pair[0]
				if sig.is_connected(pair[1]):
					sig.disconnect(pair[1])
	_hooked.clear()
	for p: Variant in _prompts.keys():
		if is_instance_valid(_prompts[p]):
			(_prompts[p] as Node).queue_free()
	_prompts.clear()
	tsumugis.clear()


## A client's Tsumugi: no brain, no interact, untouchable but for a flinch
## (a stand-in body takes blows); she follows the host's.
func _puppetize(p: SparringPartner, on: bool) -> void:
	p.set_physics_process(not on)
	p.set_process_unhandled_input(not on)
	if on:
		p.set_meta(&"net_puppet", true)
		p.set_meta(&"net_layer", p.collision_layer)
		p.collision_layer = 0
		p.remove_from_group(&"strike_target")
		var box := NetPartnerBox.attach(p)
		box.name = "NetPartnerBox"
		if p.hud:
			p.hud.show_bout(false)
	else:
		p.remove_meta(&"net_puppet")
		p.collision_layer = int(p.get_meta(&"net_layer", 1))
		p.remove_meta(&"net_layer")
		p.remove_meta(&"net_state")
		if not p.is_in_group(&"strike_target"):
			p.add_to_group(&"strike_target")
		var box := p.get_node_or_null(^"NetPartnerBox")
		if box:
			box.queue_free()
		p.reset_to(p.home if p.home != Vector3.ZERO else p.global_position, p.home_yaw)


# --- Every tick ----------------------------------------------------------------------------

func tick(delta: float) -> void:
	if Net.is_host:
		_hook_all()
	else:
		for p in tsumugis:
			if is_instance_valid(p) and p.has_meta(&"net_puppet"):
				drive(p, delta)
		_update_prompts()


## Host: Tsumugi's state for the clients (with the world, ~10 Hz).
func send() -> void:
	if tsumugis.is_empty():
		return
	var out := PackedByteArray()
	var now := Time.get_ticks_msec() / 1000.0
	for i in tsumugis.size():
		if not is_instance_valid(tsumugis[i]):
			continue
		var packed := pack(state_of(tsumugis[i]))
		if not changed(_last_sent.get(i), packed, now):
			continue
		_last_sent[i] = [packed, now]
		out.append(i)
		out.append_array(packed)
	if out.is_empty():
		return
	Net._partners.rpc(out)
	sent += 1
	last_size = out.size()


## `_partners` (client): [index u8, packed state] for each partner that changed.
func on_state(bytes: PackedByteArray) -> void:
	var size := wire_size()
	if bytes.size() % (size + 1) != 0:
		return
	received += 1
	for at in range(0, bytes.size(), size + 1):
		var state := unpack(bytes.slice(at + 1, at + 1 + size))
		var p := node_of(bytes[at])
		if p and p.has_meta(&"net_puppet") and state.size() == STATE_SIZE:
			apply_state(p, state)


# --- Bouts, seen by everyone ------------------------------------------------------------

## Host: listens to every partner's bout (wanderers come and go).
func _hook_all() -> void:
	var all: Array[SparringPartner] = []
	all.append_array(tsumugis)
	var spawner := Net.get_tree().get_first_node_in_group(&"wanderer_spawner")
	if spawner:
		for child in spawner.get_children():
			if child is Wanderer and not (child as Wanderer).net_puppet:
				all.append(child)
	for p in all:
		if not is_instance_valid(p) or _hooked.has(p):
			continue
		var pairs: Array = [
			[p.hit_taken, _on_hit_taken.bind(p)],
			[p.strike_resolved, _on_strike_resolved.bind(p)],
			[p.bout_started, _on_bout_started.bind(p)],
			[p.bout_ended, _on_bout_ended.bind(p)],
		]
		for pair: Array in pairs:
			(pair[0] as Signal).connect(pair[1])
		_hooked[p] = pairs


func _send_event(p: SparringPartner, kind: int, data: Array) -> void:
	if not Net.online or Net.roster.size() < 2:
		return
	var ref := ref_of(p)
	if ref[0] == NetRef.NONE:
		return
	Net._partner_event.rpc(kind, ref[1], data)
	events_sent += 1


func _on_hit_taken(result: DamageModel.Result, p: SparringPartner) -> void:
	var strike_from := p.opponent.global_position if p.opponent and is_instance_valid(p.opponent) else p.global_position - p.visual.global_basis.z
	# [7] outcome, [8] how it reacted (floored, held), [9] launch up (m/s).
	var reaction := 2 if p.act == SparringPartner.Act.HELD else (1 if p.is_floored else 0)
	_send_event(p, Kind.STRUCK, [result.damage, result.region, result.blocked, result.ratio, result.verdict,
		strike_from.x, strike_from.z, result.outcome, reaction, p.velocity.y if p.velocity.y > 0.3 else 0.0])


func _on_strike_resolved(result: DamageModel.Result, target: int, _move: int, p: SparringPartner) -> void:
	if result == null:
		return
	_send_event(p, Kind.BLOW, [result.damage, result.region, result.blocked, result.ratio, result.verdict, target,
		result.outcome])


func _on_bout_started(p: SparringPartner) -> void:
	_send_event(p, Kind.BEGUN, [])


func _on_bout_ended(outcome: String, p: SparringPartner) -> void:
	_send_event(p, Kind.ENDED, [outcome])


## `_partner_event` (client): a moment of a bout on the host.
func on_event(kind: int, id: int, data: Array) -> void:
	var p := node_of(id)
	if p == null:
		return
	events_received += 1
	var root := Net.get_tree().current_scene
	var host_name: String = Net.roster.get(1, "the host")
	match kind:
		Kind.STRUCK:
			if data.size() < 7:
				return
			var result := _result(data)
			var from := Vector3(float(data[5]), p.global_position.y, float(data[6]))
			var direction := p.global_position - from
			direction.y = 0.0
			direction = direction.normalized() if direction.length_squared() > 1e-4 else -p.visual.global_basis.z
			var point := p.global_position + Vector3.UP * _zone_height(result.region) - direction * 0.25
			var strike := Strike.new()
			strike.point = point
			strike.direction = direction
			if data.size() >= 8:
				result.outcome = int(data[7])
			if result.outcome == GuardState.Outcome.PARRY:
				# Turned aside: the flash, no number.
				if root:
					FeelFx.parry_flash(root, point, -direction)
				NenSfx.play(&"parry", point, 0.0)
				return
			p._react(strike, result)
			if result.outcome == GuardState.Outcome.BREAK and root:
				FeelFx.guard_shatter(root, point)
				NenSfx.play(&"guard_break", point, 0.0)
			_show(root, point, direction, result)
		Kind.BLOW:
			if data.size() < 6:
				return
			var avatar: RemotePlayer = Net.avatars.get(1)
			if avatar == null:
				return
			var body := avatar.player
			var direction := body.global_position - p.global_position
			direction.y = 0.0
			direction = direction.normalized() if direction.length_squared() > 1e-4 else Vector3.FORWARD
			var point := body.global_position + Vector3.UP * float(SparringPartner.ZONE_HEIGHT.get(int(data[5]), 1.2)) - direction * 0.2
			var blow := _result(data)
			if data.size() >= 7:
				blow.outcome = int(data[6])
			if blow.outcome == GuardState.Outcome.PARRY:
				if root:
					FeelFx.parry_flash(root, point, -direction)
				NenSfx.play(&"parry", point, 0.0)
				return
			if blow.outcome == GuardState.Outcome.BREAK and root:
				FeelFx.guard_shatter(root, point)
				NenSfx.play(&"guard_break", point, 0.0)
			_show(root, point, direction, blow)
		Kind.BEGUN:
			Net.notice.emit("%s and %s bow in" % [p.display_name, host_name])
		Kind.ENDED:
			var outcome := str(data[0]) if data.size() > 0 else ""
			match outcome:
				"yielded": Net.notice.emit("%s yields to %s" % [p.display_name, host_name])
				"time": Net.notice.emit("Time: %s and %s bow out" % [p.display_name, host_name])
				_: Net.notice.emit("%s and %s bow out" % [p.display_name, host_name])


static func _result(data: Array) -> DamageModel.Result:
	var r := DamageModel.Result.new()
	r.damage = float(data[0])
	r.region = int(data[1])
	r.blocked = bool(data[2])
	r.ratio = float(data[3])
	r.verdict = int(data[4]) as DamageModel.Verdict
	return r


static func _zone_height(region: int) -> float:
	match region:
		AuraFlow.Region.HEAD: return 1.62
		AuraFlow.Region.LEFT_LEG, AuraFlow.Region.RIGHT_LEG: return 0.55
	return 1.2


static func _show(root: Node, point: Vector3, direction: Vector3, result: DamageModel.Result) -> void:
	if root == null:
		return
	DamageNumber.spawn(root, point, result)
	var power := clampf(result.damage / 30.0, 0.0, 1.0)
	HitEffect.spawn(root, point, -direction, 0.45 + 0.5 * power, false)
	var strike := Strike.new()
	strike.point = point
	strike.direction = direction
	NenSfx.strike_landed(strike, result, power)


# --- A client's prompt ----------------------------------------------------------------------

## Over a host's partner the client walks up to: they spar with the host.
func _update_prompts() -> void:
	var me: Player = Net.local_player()
	var near: Array = []
	if me:
		for p in tsumugis:
			if is_instance_valid(p):
				near.append(p)
		var spawner := Net.get_tree().get_first_node_in_group(&"wanderer_spawner")
		if spawner:
			for child in spawner.get_children():
				if child is Wanderer and (child as Wanderer).net_puppet:
					near.append(child)
	var shown := {}
	for p: SparringPartner in near:
		var flat := Vector2(p.global_position.x - me.global_position.x, p.global_position.z - me.global_position.z).length()
		if flat > 3.0:
			continue
		shown[p] = true
		var label: Label3D = _prompts.get(p)
		if label == null or not is_instance_valid(label):
			label = Label3D.new()
			label.name = "NetPrompt"
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.font_size = 30
			label.pixel_size = 0.0025
			label.outline_size = 8
			label.modulate = Color(0.92, 0.95, 1.0, 0.85)
			label.position = Vector3(0, 2.15, 0)
			p.add_child(label)
			_prompts[p] = label
		var host_name: String = Net.roster.get(1, "the host")
		label.text = ("In a bout with %s" % host_name) if p.in_bout else ("Spars with %s in a shared valley" % host_name)
		label.visible = true
	for p: Variant in _prompts.keys():
		if not shown.has(p) and is_instance_valid(_prompts[p]):
			(_prompts[p] as Label3D).visible = false
