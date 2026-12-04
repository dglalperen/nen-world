class_name NetPvp
extends RefCounted
## Blows between players (Net owns one while online).
##
## Authority: the attacker's machine finds the hit (its sweep, shot or thrown
## stone reaches a puppet's NetHurtbox) and sends it (`_hit`) to the struck
## player's machine, which resolves it against that player's real aura,
## guard, Ryu, Ken and Nen shield (PlayerCombat.receive_strike): defence is
## always decided by the defender. The defender then shows it and tells
## everyone what came of it (`_hit_result`) for damage numbers and hit sparks.
## The attacker feels the hit at once (hit-stop, shake, spark) from the
## result the puppet's replicated aura predicts, exactly as on a dummy.
##
## The host's training dummies spar with anyone: a counter aimed at a
## client's puppet goes to that client the same way.
##
## At zero health a player yields (NetYield): kneels, bows, gets up with some
## health back. Nothing lands on a yielding player.

## Blows sent / received this session (logs and tests).
var hits_sent := 0
var hits_taken := 0
var results_seen := 0
var yields := 0
var _yield: NetYield



func install() -> void:
	PlayerCombat.remote_strike_hook = _on_remote_strike


func uninstall() -> void:
	PlayerCombat.remote_strike_hook = Callable()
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
	if combat.guarding and not combat.striking and forward.dot(-strike.direction) > 0.3 \
			and region != R.LEFT_LEG and region != R.RIGHT_LEG:
		blocked = true
		region = PlayerCombat.GUARD_REGION
	var effects := NenEffects.find(puppet)
	var defence := effects.defence_scale() if effects else 1.0
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density,
		puppet.nen.density(region) * defence, strike.strength, blocked)
	result.region = region
	return result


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
	Net._hit.rpc_id(driver.peer_id, ref[0], ref[1], hit.encode(), strike.caption)
	hits_sent += 1
	return result


## `_hit`: a blow from another machine on our own body.
func on_hit(attacker_type: int, attacker_id: int, bytes: PackedByteArray, caption: String) -> void:
	var local: Player = Net.local_player()
	if local == null or yielding:
		return
	if attacker_type == NetRef.PLAYER and not Net.pvp:
		return
	var hit := NetHit.decode(bytes, caption)
	if hit == null:
		return
	var attacker: Node3D = Net.node_of(attacker_type, attacker_id)
	var frame := NetHit.frame_of(local.global_position, local.visual.rotation.y)
	var strike := hit.to_strike(frame, attacker)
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
