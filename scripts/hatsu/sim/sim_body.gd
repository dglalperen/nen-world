extends CharacterBody3D
## A fighter in the headless duel simulator (duel_sim.gd): health, a real
## AuraState and a receive path through DamageModel, on a line (x only).
## NenTarget reads it as a sparring partner (a CharacterBody3D with
## nen_push), so HatsuEffects and NenEffects act on it exactly as on the
## real partner: pulls drag it by the distance they would, binds hold it,
## seals shut its aura (its defence falls to bare skin), drains move AP.
##
## Its `nen.hatsu` reports full concealment, so the one-off visuals
## (captions, bursts, hit flashes) skip themselves: the simulator runs
## thousands of contacts without drawing anything.

## Stand-in for NenFx.concealment_of(): what an onlooker sees of its Hatsu.
class QuietHatsu:
	extends RefCounted
	var concealment := 1.0
	func visibility() -> float:
		return 0.0


class Link:
	extends RefCounted
	var aura: AuraState
	var hatsu := QuietHatsu.new()


var health := 100.0
var max_health := 100.0
var aura: AuraState
var nen := Link.new()
## Raised forearms: blows from the front land at DamageModel.BLOCK_FACTOR.
var guarding := false
var facing := 0.0
## Damage taken, by kind (&"hatsu", &"melee"), for the report.
var taken := {}
## Last receive (for riposte and "struck" bookkeeping).
var last_hit_by: Node3D
var struck_count := 0
## Extra defence (foresight's evasion folds in here as a share of blows missed).
var evade := 0.0
var rng: RandomNumberGenerator
## What the next blow is (set by the simulator before a melee strike).
var hit_kind := &"hatsu"


func _init(nen_type := NenType.Type.ENHANCER, hp := 100.0) -> void:
	var stats := NenStats.new()
	stats.nen_type = nen_type
	aura = AuraState.new(stats)
	aura.reserve = stats.reserve_max
	nen.aura = aura
	health = hp
	max_health = hp
	add_to_group(&"strike_target")


func get_aura_state() -> AuraState:
	return aura


## Aura density on the skin right now: Ten 1, bare 0 (Zetsu, sealed, spent).
func density() -> float:
	if aura.mode == AuraState.Mode.ZETSU or aura.is_exhausted or aura.mode == AuraState.Mode.DORMANT:
		return 0.0
	return aura.intensity


func take_strike(strike: Strike) -> DamageModel.Result:
	var fx := NenEffects.find(self)
	if evade > 0.0 and rng and rng.randf() < evade:
		var miss := DamageModel.Result.new()
		miss.damage = 0.0
		return miss
	var defence := density() * (fx.defence_scale() if fx else 1.0)
	var result := DamageModel.resolve(strike.base_damage, strike.attacker_density, defence, strike.strength, guarding)
	health = maxf(0.0, health - result.damage)
	taken[hit_kind] = float(taken.get(hit_kind, 0.0)) + result.damage
	hit_kind = &"hatsu"
	if strike.attacker is Node3D:
		last_hit_by = strike.attacker
	struck_count += 1
	if fx:
		fx.notify_struck(strike) # With the Strike: a Covenant knows who broke it.
	return result


## A shove (N·s) as the partner takes it: a ground velocity that friction
## eats (the simulator moves it).
func nen_push(impulse: Vector3) -> void:
	velocity += Vector3(impulse.x, 0.0, impulse.z) / NenTarget.PARTNER_MASS


func place(at: Vector3, yaw := 0.0) -> void:
	global_position = at
	facing = yaw
	velocity = Vector3.ZERO
