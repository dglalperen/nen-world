class_name NetPvp
extends RefCounted
## Blows between players (Net owns one while online).
##
## Authority: the attacker's machine finds the hit (its sweep, shot or thrown
## stone reaches a puppet's NetHurtbox) and sends it (`_hit`) to the struck
## player's machine, which resolves it against that player's real aura,
## guard, Ryu, Ken and Nen shield (PlayerCombat.receive_strike): defence is
## always decided by the defender (parry window, guard wear and break, grab
## break-outs: GuardState and Grapple there). The defender then shows it and tells
## everyone what came of it (`_hit_result`) for damage numbers and hit sparks.
## The attacker feels the hit at once (hit-stop, shake, spark) from the
## result the puppet's replicated aura predicts, exactly as on a dummy.
##
## The host's training dummies spar with anyone: a counter aimed at a
## client's puppet goes to that client the same way.
##
## At zero health a player yields (NetYield): kneels, bows, gets up with some
## health back. Nothing lands on a yielding player.
##
## Lag compensation: the attacker hits the puppet it sees, which is the
## defender as they were a little while ago (the defender's clock time the
## puppet shows, `shown_ms`, rides with the blow, with where the puppet
## stood). The defender rewinds its own body to that moment from a short
## history and accepts the blow if the attacker's picture matches it (within
## REWIND_SLACK m): favour the attacker, as everyone's view is late. Bounded:
## a blow seen more than MAX_REWIND_MS ago, or a picture that doesn't match
## (the defender had already dashed away), is refused.
##
## Round 6: the hit carries what the attacker decided (NetHit format 2:
## launch, juggle count, counter-hit, charged guard wear, knockback), so a
## Ko kick, a juggle or a wall-bound throw land on the defender exactly as
## thrown. A Ren flare that reaches a puppet goes to its owner as
## RemotePlayer.Event.REN_FLARE (the defender's machine shoves its own
## body, PlayerCombat.on_ren_flare); a wall splat is shown to everyone as
## Event.WALL_SPLAT.

## How far back a blow may reach (ms), and how far the attacker's picture of
## the defender may be off from the defender's own record of that moment (m).
const MAX_REWIND_MS := 600.0
const REWIND_SLACK := 1.1
const HISTORY_MS := 1000.0

## Blows sent / received this session (logs and tests).
var hits_sent := 0
var hits_taken := 0
var results_seen := 0
var yields := 0
var refused_late := 0
var refused_far := 0
## Ren flares sent to / taken from other players (logs, tests).
var flares_sent := 0
var flares_taken := 0
## Rewind depth (ms) of the last accepted blow (logs, tests).
var last_rewind_ms := 0.0
var _yield: NetYield
## Our own body's recent positions: [clock ms, position] (oldest first).
var _history: Array = []



func install() -> void:
	PlayerCombat.remote_strike_hook = _on_remote_strike
	PlayerCombat.remote_parry_hook = _on_local_parry
	PlayerCombat.remote_grab_break_hook = _on_local_grab_break
	PlayerCombat.remote_flare_hook = _on_local_flare
	PlayerCombat.remote_splat_hook = _on_local_splat


func uninstall() -> void:
	PlayerCombat.remote_strike_hook = Callable()
	PlayerCombat.remote_parry_hook = Callable()
	PlayerCombat.remote_grab_break_hook = Callable()
	PlayerCombat.remote_flare_hook = Callable()
	PlayerCombat.remote_splat_hook = Callable()
	if _yield and is_instance_valid(_yield):
		_yield.stop()
	_yield = null


var yielding: bool:
	get: return _yield != null and is_instance_valid(_yield)


## What `strike` would do to `puppet` on its owner's machine, from the
## replicated aura and guard (no side effects): the attacker's feedback.
static func predict(puppet: Player, strike: Strike) -> DamageModel.Result:
	var combat := puppet.combat
	var R := AuraFlow.Region
	var region := combat.region_at(strike.point)
	var blocked := false
	var forward := puppet.visual.global_basis.z
	var leg_shot := region == R.LEFT_LEG or region == R.RIGHT_LEG
	# A parry can't be predicted (its timing is the defender's): a raised
	# guard reads as a block until the defender's verdict comes back.
	if combat.guarding and not combat.striking and not strike.unblockable and forward.dot(-strike.direction) > 0.3 \
			and (not leg_shot or strike.kind == &"kick"):
		blocked = true
		region = PlayerCombat.GUARD_REGION
	var effects := NenEffects.find(puppet)
	var defence := effects.defence_scale() if effects else 1.0
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density,
		puppet.nen.density(region) * defence, strike.strength, blocked)
	result.region = region
	result.outcome = GuardState.Outcome.BLOCK if blocked else GuardState.Outcome.HIT
	return result


## The local player parried a blow from another player's puppet: that
## player's machine staggers them (RemotePlayer.Event.PARRIED).
func _on_local_parry(attacker: Node3D) -> void:
	var ref: Array = Net.ref_of(attacker)
	if Net.online and ref[0] == NetRef.PLAYER and ref[1] != Net.my_id():
		Net.send_event(RemotePlayer.Event.PARRIED, [ref[1]])


## The local player broke out of another player's grab (Event.GRAB_BREAK).
func _on_local_grab_break(grabber: Object) -> void:
	var ref: Array = Net.ref_of(grabber as Node)
	if Net.online and ref[0] == NetRef.PLAYER and ref[1] != Net.my_id():
		Net.send_event(RemotePlayer.Event.GRAB_BREAK, [ref[1]])


## Our Ren flare reached another player's puppet: their machine shoves
## them (RemotePlayer.Event.REN_FLARE: [victim peer id, strength]).
## `puppet` null: the flare itself, sent once so everyone sees the burst.
func _on_local_flare(puppet: Node3D, strength: float) -> void:
	if puppet == null:
		if Net.online:
			Net.send_event(RemotePlayer.Event.REN_FLARE, [0, strength])
		return
	var ref: Array = Net.ref_of(puppet)
	if Net.online and Net.pvp and ref[0] == NetRef.PLAYER and ref[1] != Net.my_id():
		Net.send_event(RemotePlayer.Event.REN_FLARE, [ref[1], strength])
		flares_sent += 1


## We were slammed into a wall: everyone else sees it on our puppet.
func _on_local_splat(point: Vector3) -> void:
	if Net.online:
		var local: Player = Net.local_player()
		var rel := point - local.global_position if local else Vector3.ZERO
		Net.send_event(RemotePlayer.Event.WALL_SPLAT, [rel.x, rel.y, rel.z])


## A flare from player `from` (their puppet here) reached us: our own body
## takes it, as from anyone (PlayerCombat.on_ren_flare).
func on_flare(from: Node3D, strength: float) -> void:
	var local: Player = Net.local_player()
	if local == null or yielding or not Net.pvp:
		return
	flares_taken += 1
	local.combat.on_ren_flare(from, clampf(strength, 0.0, 1.5))


## PlayerCombat.remote_strike_hook: a blow on a puppet on this machine.
func _on_remote_strike(puppet: Player, strike: Strike) -> DamageModel.Result:
	var result := predict(puppet, strike)
	var driver := puppet.get_node_or_null(^"Net") as RemotePlayer
	if driver == null or not Net.online:
		return result
	var ref: Array = Net.ref_of(strike.attacker)
	var mine: bool = strike.attacker != null and strike.attacker == Net.local_player()
	var host_dummy: bool = Net.is_host and ref[0] == NetRef.DUMMY
	if not (mine or host_dummy):
		return result # Another player's blow, seen here: its owner sends it.
	if mine and not Net.pvp:
		return result
	var frame := NetHit.frame_of(puppet.global_position, puppet.visual.rotation.y)
	var hit := NetHit.from_strike(strike, frame)
	# What we saw: the defender's clock time the puppet shows, and where.
	var seen_ms := driver.shown_ms if mine else -1.0
	Net._hit.rpc_id(driver.peer_id, ref[0], ref[1], hit.encode(), strike.caption, seen_ms, puppet.global_position)
	hits_sent += 1
	return result


## Each tick (NetWorld.tick): where our own body is, for rewinding.
func record(now_ms: float, position: Vector3) -> void:
	_history.append([now_ms, position])
	while _history.size() > 2 and now_ms - float(_history[0][0]) > HISTORY_MS:
		_history.pop_front()


## Our body at `at_ms` (interpolated in the history; INF if not covered).
func position_at(at_ms: float) -> Vector3:
	if _history.is_empty() or at_ms < float(_history[0][0]):
		return Vector3.INF
	for i in range(_history.size() - 1, -1, -1):
		var a: Array = _history[i]
		if float(a[0]) <= at_ms:
			if i == _history.size() - 1:
				return a[1]
			var b: Array = _history[i + 1]
			var t := (at_ms - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001)
			return (a[1] as Vector3).lerp(b[1], t)
	return Vector3.INF


## The verdict on a blow aimed at what the attacker saw (pure on its inputs):
## "" accepts it, "late" / "far" refuse it.
static func judge(now_ms: float, seen_ms: float, seen_at: Vector3, then_at: Vector3) -> String:
	if seen_ms < 0.0:
		return "" # Not a player's view (a dummy's counter): nothing to rewind.
	if now_ms - seen_ms > MAX_REWIND_MS:
		return "late"
	if then_at == Vector3.INF:
		return ""
	var off := Vector2(seen_at.x - then_at.x, seen_at.z - then_at.z).length()
	return "far" if off > REWIND_SLACK or absf(seen_at.y - then_at.y) > 1.5 else ""


## `_hit`: a blow from another machine on our own body.
func on_hit(attacker_type: int, attacker_id: int, bytes: PackedByteArray, caption: String,
		seen_ms := -1.0, seen_at := Vector3.ZERO) -> void:
	var local: Player = Net.local_player()
	if local == null or yielding:
		return
	if attacker_type == NetRef.PLAYER and not Net.pvp:
		return
	var hit := NetHit.decode(bytes, caption)
	if hit == null:
		return
	var now := Net.clock_ms()
	var verdict := judge(now, seen_ms, seen_at, position_at(seen_ms) if seen_ms >= 0.0 else Vector3.INF)
	if verdict == "late":
		refused_late += 1
		if Net.verbose:
			print("[net] blow refused: seen %.0f ms ago (max %.0f)" % [now - seen_ms, MAX_REWIND_MS])
		return
	if verdict == "far":
		refused_far += 1
		if Net.verbose:
			print("[net] blow refused: we weren't where the attacker saw us")
		return
	last_rewind_ms = now - seen_ms if seen_ms >= 0.0 else 0.0
	var attacker: Node3D = Net.node_of(attacker_type, attacker_id)
	var frame := NetHit.frame_of(local.global_position, local.visual.rotation.y)
	var strike := hit.to_strike(frame, attacker)
	# The move kind rides with the hit: the receiver contract (kick, grab,
	# guard wear, unblockable, knockback) comes from the same move here.
	strike.move = local.combat.seq.move_of_kind(hit.move_kind)
	# The contract (kind, unblockable) comes from the same move here; what
	# the attacker decided on top (wear, knockback, flags) rides in the hit.
	var wear := strike.guard_wear
	var knock := strike.knockback
	strike.take_contract(strike.move)
	strike.guard_wear = wear
	strike.knockback = knock
	strike.counter = hit.counter and attacker_type == NetRef.PLAYER
	var result := local.combat.receive_strike(strike)
	hits_taken += 1
	# The shove rides on NenEffects so walking doesn't cancel it at once.
	var push := strike.direction * strike.impulse / local.body_mass
	NenEffects.of(local).add_shove(Vector3(push.x, 0.0, push.z) * 0.7)
	show_hit(strike.point, strike.direction, result, strike.caption, hit.ko_charge, true, strike)
	Net._hit_result.rpc(attacker_type, attacker_id, NetHit.encode_result(result, hit.point, hit.ko_charge > 0.0), strike.caption)
	check_yield()


## `_hit_result`: what a blow did to player `victim` (shown on their puppet).
func on_hit_result(victim: int, attacker_type: int, attacker_id: int, bytes: PackedByteArray, caption: String) -> void:
	var decoded := NetHit.decode_result(bytes)
	var avatar: RemotePlayer = Net.avatars.get(victim)
	if decoded.is_empty() or avatar == null:
		return
	results_seen += 1
	var result: DamageModel.Result = decoded[0]
	var body := avatar.player
	var point: Vector3 = NetHit.frame_of(body.global_position, body.visual.rotation.y) * (decoded[1] as Vector3)
	var attacker: Node3D = Net.node_of(attacker_type, attacker_id)
	var direction := (point - attacker.global_position) if attacker else -body.visual.global_basis.z
	direction.y = 0.0
	direction = direction.normalized() if direction.length_squared() > 1e-4 else Vector3.FORWARD
	# The attacker already sparked and felt it; everyone else sees it now.
	var mine: bool = attacker != null and attacker == Net.local_player()
	var strike := Strike.new()
	strike.point = point
	strike.direction = direction
	strike.attacker = attacker
	show_hit(point, direction, result, caption, 1.0 if decoded[2] else 0.0, not mine, strike)


## Damage number, spark and sound for a blow that landed at `point`.
func show_hit(point: Vector3, direction: Vector3, result: DamageModel.Result, caption: String, ko: float,
		spark: bool, strike: Strike) -> void:
	var root: Node = Net.get_tree().current_scene
	if root == null:
		return
	var extra := caption if caption != "" or ko <= 0.0 else "KO"
	DamageNumber.spawn(root, point, result, extra)
	if spark:
		var power := clampf(result.damage / 60.0, 0.0, 1.0)
		HitEffect.spawn(root, point, -direction, clampf(0.5 + power * 0.8, 0.5, 1.3) + 1.4 * ko, ko > 0.3)
		NenSfx.strike_landed(strike, result, power)


## Yields if a blow from another player took the last of our health.
func check_yield() -> void:
	var local: Player = Net.local_player()
	if local == null or yielding or local.combat.health > 0.5:
		return
	yields += 1
	_yield = NetYield.begin(local)
	_yield.finished.connect(_on_yield_finished)
	Net.send_event(RemotePlayer.Event.YIELD, [1])
	Net.notice.emit("You yield. Breathe, then stand.")
	Net.send_notice("%s yields" % Net.player_name)


func _on_yield_finished() -> void:
	_yield = null
	Net.send_event(RemotePlayer.Event.YIELD, [0])
