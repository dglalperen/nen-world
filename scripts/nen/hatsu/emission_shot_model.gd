class_name AuraShotModel
extends RefCounted
## The numbers behind an Aura Shot. Pure logic, unit-tested in
## tests/test_hatsu_body.gd.
##
## Emission is the art of keeping aura alive once it has left the body. A
## gathered ball carries a density like a Ryu fist does (1 = Ten, more with
## charge), scaled by the user's affinity. Off the body it starts coming apart:
## its density halves every `half_distance(power)` metres, and an Emitter's aura
## holds together far longer than anyone else's. Below FIZZLE_BELOW of what it
## left with, the ball is only smoke.

## Seconds an Emitter needs to gather a full ball.
const CHARGE_TIME := 1.25
## A less adept user gathers more slowly: rate × lerp(SLOW_GATHER, 1, power).
const SLOW_GATHER := 0.5
## Charge below which there is nothing to throw: the ball falls apart in the palms.
const MIN_CHARGE := 0.12
## AP poured into a full ball, paid while it builds.
const FULL_COST := 16.0
## AP per second to keep a full ball from fraying while it is held.
const HOLD_COST := 1.2
## Ball radius (m) from the first wisp to a full charge.
const RADIUS_MIN := 0.06
const RADIUS_MAX := 0.17
## Flight speed (m/s): a denser ball is thrown harder.
const SPEED_MIN := 15.0
const SPEED_MAX := 25.0
## Damage at Ten vs Ten with strength 1 (a jab is 6, a cross 10).
## 15 since the round-5 damage curve compresses dense offence: at 10 a full
## shot fell to under 3 jabs, below a plain Ten heavy.
const BASE_DAMAGE := 15.0
## Extra attacker density at full charge (on top of a Ten's 1).
const DENSITY_GAIN := 6.0
## Distance (m) over which an Emitter's ball loses half its density.
const HALF_DISTANCE := 11.0
## Share of the launch density below which the ball dissolves.
const FIZZLE_BELOW := 0.15
## Knock-back (N·s) of a full ball at the palms.
const BASE_IMPULSE := 80.0


## Charge gained per second at affinity `power`.
static func charge_rate(power: float) -> float:
	return lerpf(SLOW_GATHER, 1.0, clampf(power, 0.0, 1.0)) / CHARGE_TIME


## AP per second while gathering (nothing once full but the hold cost).
static func gather_cost(charge: float, power: float) -> float:
	if charge >= 1.0:
		return HOLD_COST
	return FULL_COST * charge_rate(power)


static func radius(charge: float) -> float:
	return lerpf(RADIUS_MIN, RADIUS_MAX, sqrt(clampf(charge, 0.0, 1.0)))


static func speed(charge: float) -> float:
	return lerpf(SPEED_MIN, SPEED_MAX, clampf(charge, 0.0, 1.0))


## Aura density the ball leaves the palms with.
static func launch_density(charge: float, power: float) -> float:
	return (1.0 + DENSITY_GAIN * clampf(charge, 0.0, 1.0)) * clampf(power, 0.0, 1.0)


## Metres for the ball to lose half its density. Scales with affinity: an
## Enhancer (80%) keeps it together for 80% of an Emitter's distance.
static func half_distance(power: float) -> float:
	return HALF_DISTANCE * clampf(power, 0.0, 1.0)


## Share of the launch density left after `distance` metres (1 at the palms).
static func retention(distance: float, power: float) -> float:
	var half := half_distance(power)
	if half <= 0.0:
		return 0.0
	return pow(0.5, maxf(distance, 0.0) / half)


## Distance (m) after which the ball has faded to smoke.
static func max_range(power: float) -> float:
	return half_distance(power) * log(1.0 / FIZZLE_BELOW) / log(2.0)


## Attacker density of a ball `distance` metres out.
static func density_at(charge: float, power: float, distance: float) -> float:
	return launch_density(charge, power) * retention(distance, power)


## Knock-back (N·s) a ball delivers `distance` metres out.
static func impulse_at(charge: float, power: float, distance: float) -> float:
	return BASE_IMPULSE * clampf(charge, 0.0, 1.0) * clampf(power, 0.0, 1.0) * retention(distance, power)
