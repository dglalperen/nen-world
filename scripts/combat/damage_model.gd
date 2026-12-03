class_name DamageModel
extends RefCounted
## How much a blow hurts. Pure logic, unit-tested in tests/test_combat.gd.
##
## In Nen a strike is a contest between the aura in the striking region and the
## aura covering the spot it lands on. Both are read as AuraFlow densities
## (1 = steady Ten, 0 = bare, above 1 = reinforced by Ryu, Ko or Ren). The bare
## body still counts for a little on both sides: an untrained fist can bruise,
## untrained skin can take a tap.
##
##   offence  = BODY_OFFENCE + attacker_density
##   defence  = BODY_TOUGHNESS + defender_density
##   physical = sqrt(strength)          (strength = NenController.strength_multiplier)
##   damage   = base × physical × offence / defence × (BLOCK_FACTOR if blocked)
##
## strength_multiplier is a force multiplier (physical_multiplier squared, used
## for pushing); damage grows with its square root so Ren isn't counted twice:
## Ren already thickens the aura in the fist.
##
## What falls out of it (base damage at 1):
## - Ten fist on Ten:                    1.5 / 1.5 = 1.0   the baseline
## - Ryu fist (~4) on Ten:               4.5 / 1.5 = 3.0
## - Ryu fist (~4) on a Ryu guard (~6):  4.5 / 6.5 = 0.7   does little
## - Ryu fist (~4) on a spot left thin (~0.5) by the defender's Ryu: 4.5
## - Ten fist on a Zetsu body (0):       1.5 / 0.5 = 3.0   very vulnerable
## - Zetsu fist on Ten:                  0.5 / 1.5 = 0.33  barely hurts a Ten user
## - full Ko (~11) on a bare spot:      11.5 / 0.5 = 23    devastating
## The defender's side covers Ko too: while charging Ko every region but the
## fist is nearly bare, so any hit taken then lands at roughly 3× (see tests).

enum Verdict { NORMAL, WEAK_SPOT, REINFORCED }

## What the bare body adds to a strike, in Ten-density units.
const BODY_OFFENCE := 0.5
## What the bare body resists on its own, in Ten-density units.
const BODY_TOUGHNESS := 0.5
## A strike caught on a guard (forearms in the way) keeps this share of its force.
const BLOCK_FACTOR := 0.5
## Defender density below this reads as a weak spot (aura moved elsewhere or shut off).
const WEAK_BELOW := 0.75
## Defender density above this reads as reinforced.
const REINFORCED_ABOVE := 1.5

const VERDICT_LABELS := {
	Verdict.NORMAL: "",
	Verdict.WEAK_SPOT: "WEAK SPOT",
	Verdict.REINFORCED: "REINFORCED",
}


## The outcome of one strike on one body region.
class Result:
	var damage := 0.0
	## offence / defence: above 1 the fist wins, below 1 the defence does.
	var ratio := 1.0
	var verdict := Verdict.NORMAL
	var region := -1
	var attacker_density := 1.0
	var defender_density := 1.0
	var blocked := false


## Resolves a strike. `base` is the move's damage at Ten vs Ten with strength 1.
static func resolve(base: float, attacker_density: float, defender_density: float,
		strength: float = 1.0, blocked: bool = false) -> Result:
	var result := Result.new()
	result.attacker_density = maxf(attacker_density, 0.0)
	result.defender_density = maxf(defender_density, 0.0)
	result.blocked = blocked
	result.ratio = (BODY_OFFENCE + result.attacker_density) / (BODY_TOUGHNESS + result.defender_density)
	result.damage = base * sqrt(maxf(strength, 0.0)) * result.ratio * (BLOCK_FACTOR if blocked else 1.0)
	result.verdict = verdict_for(result.defender_density)
	return result


## How a defended spot reads: thin, normal or reinforced.
static func verdict_for(defender_density: float) -> Verdict:
	if defender_density < WEAK_BELOW:
		return Verdict.WEAK_SPOT
	if defender_density > REINFORCED_ABOVE:
		return Verdict.REINFORCED
	return Verdict.NORMAL


## Knock-back impulse (N·s) of a strike: the move's base impulse scaled by body
## strength and by how much aura backs the fist (square root: aura hardens the
## fist far more than it adds mass behind it).
static func impulse(base_impulse: float, attacker_density: float, strength: float = 1.0) -> float:
	var reference := BODY_OFFENCE + 1.0
	return base_impulse * maxf(strength, 0.0) * sqrt((BODY_OFFENCE + maxf(attacker_density, 0.0)) / reference)
