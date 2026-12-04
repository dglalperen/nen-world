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
##   offence  = BODY_OFFENCE + attacker_density, flattened above a Ten fist:
##              REF · (1 + OFFENCE_LOG · ln(offence / REF))      (REF = 1.5)
##   defence  = BODY_TOUGHNESS + defender_density               (linear)
##   physical = strength ^ PHYSICAL_EXP                          (strength = NenController.strength_multiplier)
##   mult     = physical × offence / defence, soft-capped above MULT_KNEE toward MULT_CEILING
##   damage   = base × mult × (BLOCK_FACTOR if blocked)
##
## Why the striking side is flattened and the defending side is not: aura
## hardens a fist far more than it adds to the wound. Doubling the aura in a
## fist doesn't double what it breaks, but a body with no aura has nothing to
## stop any of it. So the defence side of the contest keeps its full weight
## (a thin spot, a Zetsu body, a body left bare by Ko, a Ryu guard), and the
## offence side gives diminishing returns. Before this, Ren (×3.5 density in
## the fist) times Ryu (×6.5) times Ren's strength (√6.25) stacked to ~40×
## base: a Ren heavy did ~510 against a 100-health body.
##
## strength_multiplier is a force multiplier (physical_multiplier squared, used
## for pushing). Ren already thickens the aura in the fist, so damage only takes
## its fourth root: Ren isn't counted twice.
##
## What falls out of it (base damage at 1; see tests/test_damage_balance.gd):
## - Ten fist on Ten:                    1.0   the baseline
## - Ryu fist (~4) on Ten:               ~1.55
## - Ryu fist (~4) on a Ryu guard (~6):  ~0.36 does little
## - Ten fist on a Zetsu body (0):       3.0   very vulnerable (defence is linear)
## - Zetsu fist on Ten:                  0.33  barely hurts a Ten user
## - full Ko (~11) on a bare spot:       ~5.8  devastating (near the ceiling)
## - Ren + Ryu heavy (~23, strength 6.25) on Ten: ~3.5 (was ~39)
## The defender's side covers Ko too: while charging Ko every region but the
## fist is nearly bare, so any hit taken then lands at roughly 3× (see tests).
## Nothing lands harder than MULT_CEILING × base (a heavy ~105, a full Ko ~112).

##
## Held and thrown objects (Shu). An object carries no aura of its own:
## bare, it strikes with its own hardness (in the same Ten-density units: a
## stick ~0.6, a stone ~0.9) and breaks easily. Coated with Shu the arm's
## aura runs into it:
##   object density = hardness + coat × shu_density × arm_density × SHU_GAIN
##   toughness      = base toughness × (1 + SHU_TOUGHNESS × coat × shu_density)
## - Ten arm, settled Shu stick:  0.6 + 1.6 = 2.2   ~1.8× a Ten fist, and it holds
## - Ryu arm (~4), Shu stick:     0.6 + 6.4 = 7.0   hits like steel
## - bare stick on a dummy: stress 1.25 against toughness 0.55: it snaps

enum Verdict { NORMAL, WEAK_SPOT, REINFORCED }

## What the bare body adds to a strike, in Ten-density units.
const BODY_OFFENCE := 0.5
## What the bare body resists on its own, in Ten-density units.
const BODY_TOUGHNESS := 0.5
## Aura a Shu coat carries into an object, per unit of the arm's density.
const SHU_GAIN := 1.6
## How much a full Shu coat toughens an object, per unit of shu_density.
const SHU_TOUGHNESS := 6.0
## Offence above a Ten fist (BODY_OFFENCE + 1) grows with this share of its
## log: diminishing returns for piling aura into the fist.
const OFFENCE_LOG := 0.5
## Damage grows with strength_multiplier to this power (force -> wound, and
## Ren already counted in the fist's density).
const PHYSICAL_EXP := 0.25
## The total multiplier over base runs linear up to the knee, then eases
## toward the ceiling: the hardest blow in the game stays inside a health bar.
const MULT_KNEE := 4.0
const MULT_CEILING := 7.0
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
	## Raw offence / defence: above 1 the fist wins, below 1 the defence does.
	var ratio := 1.0
	## What the blow landed at, as a multiple of the move's base (after the
	## offence flattening, strength and the soft cap; before a block).
	var multiplier := 1.0
	var verdict := Verdict.NORMAL
	var region := -1
	var attacker_density := 1.0
	var defender_density := 1.0
	var blocked := false
	## How the defender's guard met it (GuardState.Outcome: HIT, BLOCK, PARRY,
	## BREAK). Receivers set it; HIT when there was no guard.
	var outcome := 0


## Resolves a strike. `base` is the move's damage at Ten vs Ten with strength 1.
static func resolve(base: float, attacker_density: float, defender_density: float,
		strength: float = 1.0, blocked: bool = false) -> Result:
	var result := Result.new()
	result.attacker_density = maxf(attacker_density, 0.0)
	result.defender_density = maxf(defender_density, 0.0)
	result.blocked = blocked
	var defence := BODY_TOUGHNESS + result.defender_density
	# `ratio` stays the raw contest (what Gyo would read, what the HUD logs).
	result.ratio = (BODY_OFFENCE + result.attacker_density) / defence
	result.multiplier = multiplier(result.attacker_density, result.defender_density, strength)
	result.damage = base * result.multiplier * (BLOCK_FACTOR if blocked else 1.0)
	result.verdict = verdict_for(result.defender_density)
	return result


## How many times the base a blow lands at (before a block): the flattened
## offence over the linear defence, times the body's strength, soft-capped.
static func multiplier(attacker_density: float, defender_density: float, strength: float = 1.0) -> float:
	var m := pow(maxf(strength, 0.0), PHYSICAL_EXP) * effective_offence(attacker_density) \
		/ (BODY_TOUGHNESS + maxf(defender_density, 0.0))
	return soft_cap(m)


## The striking side of the contest: linear up to a Ten fist, log-shaped above.
static func effective_offence(attacker_density: float) -> float:
	var raw := BODY_OFFENCE + maxf(attacker_density, 0.0)
	var ref := BODY_OFFENCE + 1.0
	if raw <= ref:
		return raw
	return ref * (1.0 + OFFENCE_LOG * log(raw / ref))


## Linear up to MULT_KNEE, then eases (tanh) toward MULT_CEILING, continuous
## and with the same slope at the knee so there is no step in feel.
static func soft_cap(m: float) -> float:
	if m <= MULT_KNEE:
		return m
	var room := MULT_CEILING - MULT_KNEE
	return MULT_KNEE + room * tanh((m - MULT_KNEE) / room)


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


## Strike density of a held or thrown object (see the header): its own
## hardness plus what a Shu coat (`coat` 0..1 at `shu_density`) carries over
## from an arm at `arm_density`.
static func object_density(hardness: float, coat: float, shu_density: float, arm_density: float) -> float:
	return maxf(hardness, 0.0) + clampf(coat, 0.0, 1.0) * maxf(shu_density, 0.0) * maxf(arm_density, 0.0) * SHU_GAIN


## How much stress an object takes before it breaks, coated or not.
static func object_toughness(base_toughness: float, coat: float, shu_density: float) -> float:
	return base_toughness * (1.0 + SHU_TOUGHNESS * clampf(coat, 0.0, 1.0) * maxf(shu_density, 0.0))


## Stress on an object striking a surface of `target_hardness` with `force`
## (1 = a cross at Ten, strength 1; scales with sqrt(strength) and the blow).
static func object_stress(target_hardness: float, force: float) -> float:
	return maxf(target_hardness, 0.0) * maxf(force, 0.0)
