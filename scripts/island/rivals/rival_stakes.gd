class_name RivalStakes
extends RefCounted
## The island's stakes for an AI rival, as pure rules (the player's side is
## the island core's; this follows the same IslandRules for rivals):
##
## - A rival gives a bout at its own yield point (RivalIdentity.yield_share):
##   it yields, and the island dissolves its loose slips (Island.report_yield).
## - A blow that takes it to 0 health yields it too, unless the blow is hard
##   and clean (Island.is_lethal_blow: a Ko, a heavy, a Hatsu strike)
##   and the island is lethal (IslandRules.ISLAND_LETHAL) and it is not in
##   its arrival grace: then it dies (Island.report_death), its whole case
##   dissolves and it is barred for good.
##
## Off-screen (far from the player) a fight is not simulated blow by blow:
## resolve() decides it from the two fighters' power and health, the way a
## bout between them would most likely go, and beast_exchange() wears down a
## beast. Pure logic: tests/test_island_rivals.gd.

## Off-screen: how sharply power decides a fight (logistic slope).
const FIGHT_SLOPE := 6.0
## Off-screen: chance a ruthless winner kills a loser who is already badly
## hurt (others never kill off-screen: a death is a scene, not a rumour).
const OFFSCREEN_LETHAL := 0.1
## Off-screen: seconds an abstract bout takes (both stand there meanwhile).
const OFFSCREEN_BOUT_SECONDS := 25.0
## Off-screen: beast damage per exchange per unit of power, and the
## health share a beast takes per exchange at threat 1.
const BEAST_DAMAGE := 22.0
const BEAST_BITE := 0.07


## True if `strike` landing as `result` is hard and clean enough to kill:
## the island core's rule (Island.is_lethal_blow) restated for a session-less
## test: clean, unblocked, damaging, and a Ko, a heavy or Kind.KO move, a
## Hatsu strike, or a moveless blow of at least IslandRules.LETHAL_HIT_DAMAGE.
## Rivals ask the session first (RivalHunter.is_lethal) so the two never drift.
static func is_hard_clean(strike: Strike, result: DamageModel.Result) -> bool:
	if not IslandRules.ISLAND_LETHAL or strike == null or result == null:
		return false
	if result.blocked or result.damage <= 0.0:
		return false
	if strike.ko_charge > 0.0 or strike.kind == &"hatsu":
		return true
	if strike.move:
		return strike.move.heavy or strike.move.kind == StrikeMove.Kind.KO
	return result.damage >= IslandRules.LETHAL_HIT_DAMAGE


## What a landed blow (`damage` > 0) means for a rival: &"die", &"yield" or
## &"" (fight on). `health_after` / `max_health` after the blow; `lethal`:
## the blow was hard and clean; `protected`: in arrival grace (a death
## becomes a yield, as the island rules it).
static func verdict(health_after: float, max_health: float, damage: float, lethal: bool,
		protected: bool, yield_share: float) -> StringName:
	if damage <= 0.0:
		return &""
	if health_after <= 0.0:
		return &"die" if lethal and not protected else &"yield"
	if health_after <= max_health * maxf(yield_share, IslandRules.YIELD_AT):
		return &"yield"
	return &""


## A fighter's weight in an off-screen fight: power, worn by injury.
static func strength(power: float, health_share: float) -> float:
	return power * (0.45 + 0.55 * clampf(health_share, 0.0, 1.0))


## Chance A beats B.
static func win_chance(a_power: float, a_health: float, b_power: float, b_health: float) -> float:
	var d := strength(a_power, a_health) - strength(b_power, b_health)
	return 1.0 / (1.0 + exp(-FIGHT_SLOPE * d))


## Resolves an off-screen fight. Returns {"a_wins": bool, "loser_dies": bool,
## "winner_health": float, "loser_health": float} (health as shares).
static func resolve(a_power: float, a_health: float, b_power: float, b_health: float,
		rng: RandomNumberGenerator, a_ruthless := false, b_ruthless := false) -> Dictionary:
	var a_wins := rng.randf() < win_chance(a_power, a_health, b_power, b_health)
	var w_health := a_health if a_wins else b_health
	var l_health := b_health if a_wins else a_health
	var ruthless := a_ruthless if a_wins else b_ruthless
	# The winner pays for it, more against someone close to their strength.
	var close := 1.0 - absf(win_chance(a_power, a_health, b_power, b_health) - 0.5) * 2.0
	w_health = clampf(w_health - (0.15 + 0.35 * close) * rng.randf_range(0.7, 1.2), 0.08, 1.0)
	var dies := ruthless and l_health < 0.6 and rng.randf() < OFFSCREEN_LETHAL
	return {"a_wins": a_wins, "loser_dies": dies, "winner_health": w_health, "loser_health": 0.0 if dies else 0.15}


## One off-screen exchange with a beast: the damage dealt to it, and the
## health share lost. `threat` 0..1+ (the beast's strength, 0.5 if unknown).
static func beast_exchange(power: float, threat: float, rng: RandomNumberGenerator) -> Dictionary:
	return {"damage": BEAST_DAMAGE * (0.5 + power) * rng.randf_range(0.8, 1.2),
		"bite": BEAST_BITE * threat * rng.randf_range(0.5, 1.3) * (1.3 - 0.6 * power)}
