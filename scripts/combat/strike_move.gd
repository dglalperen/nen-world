class_name StrikeMove
extends Resource
## One strike's timing and force. The pose for it lives in CombatPose; the
## hit sweep and feedback in PlayerCombat.
##
## Timeline: windup (anticipation) -> extend (the snap, hits land here) ->
## hold (follow-through, still live for the first half) -> recover (back to guard).
##
## Lights (jab, cross, lead hook) string together; heavies (a planted power
## straight from neutral, a rising uppercut as a string's finisher) wind up
## longer, hit harder and can put a body on the floor (`knockdown`).
##
## Kicks are thrown off the rear (right) leg, so the lead leg stays planted:
## a fast low kick to the lead leg, a roundhouse with reach to body or head,
## a slow axe kick that breaks guards and floors. Ryu goes into the kicking
## leg exactly as it goes into a fist, so leg density decides kick damage.
## The rest: a dash-in strike out of the aura step, an air strike and a
## downward stomp from a jump, and the grab with its throw (unblockable).
##
## Every move carries an `id` (&"jab", &"low_kick", ...) that sound and AI code
## key on, and the Strike contract fields it hands to receivers
## (`strike_kind`, `guard_wear`, `unblockable`, knockback).
## Kind values are sent over the network (snapshots, hits): only append.

enum Kind { JAB, CROSS, KO, HOOK, HEAVY, UPPERCUT, LOW_KICK, ROUNDHOUSE, AXE_KICK, DASH, AIR, STOMP, GRAB, THROW }
## What strikes: a fist, the kicking leg (shin and foot), or both open hands.
enum Limb { FIST, FOOT, HANDS }

@export var kind := Kind.JAB
## Stable name for sounds, AI reactions and logs.
@export var id := &"jab"
## Which fist (or leg) throws it: 0 = left, 1 = right.
@export var side := 0
@export var limb := Limb.FIST
@export_group("Timing (s)")
@export var windup := 0.07
@export var extend := 0.075
@export var hold := 0.05
@export var recover := 0.17
@export_group("Force")
## Damage at Ten vs Ten with strength 1 (see DamageModel).
@export var damage := 6.0
## Knock-back impulse (N·s) at Ten density with strength 1.
@export var impulse := 22.0
## Forward step-in speed (m/s) during the extension.
@export var lunge_speed := 1.3
## Ryu requested into the striking arm during windup and extension (0..0.55).
@export var ryu := 0.45
@export_group("Feel")
@export var trauma := 0.16
@export var fov_kick := 1.2
## Freeze on contact (s) for a normal hit; scaled up by how hard it landed.
@export var hit_stop := 0.05
## A clean (unblocked) hit of at least this much damage floors the target
## (0 = never). Ko floors on a real charge regardless (see PlayerCombat).
@export var knockdown_damage := 0.0
## Heavy strikes (the heavy button) rather than lights.
@export var heavy := false
@export_group("Contract (Strike)")
## Strike.kind: &"punch", &"kick", &"grab", &"air".
@export var strike_kind := &"punch"
## How much a guard that blocks it is worn (GuardState meter, 1 = full).
@export var guard_wear := 0.15
## Grabs and throws: a guard (or a parry) doesn't stop it.
@export var unblockable := false
## Launch on a clean hit (m/s): along the blow, and straight up.
@export var knock_forward := 0.0
@export var knock_up := 0.0
## A clean hit launches (Strike.launch): the receiver is lifted at this
## speed (m/s, replacing knock_up) and can be juggled. 0 = never on its own
## (a Ko heavy launches anyway, see PlayerCombat.KO_LAUNCH_UP).
@export var launch_up := 0.0
## Holding the button through the windup charges it (PlayerCombat: up to
## CHARGE_TIME, guard-break power at full); a tap throws it plain.
@export var chargeable := false
@export_group("Recovery")
## Extra recovery (s) when it misses everything: a whiffed heavy or kick
## leaves the body open long enough to be punished.
@export var whiff_recover := 0.0
## Extra reach (m) over a punch for the strike assist and the step-in.
@export var reach := 0.0


var duration: float:
	get: return windup + extend + hold + recover

## AuraFlow region of the striking limb (the kicking leg for kicks).
var region: int:
	get:
		if limb == Limb.FOOT:
			return AuraFlow.Region.LEFT_LEG if side == 0 else AuraFlow.Region.RIGHT_LEG
		return AuraFlow.Region.LEFT_ARM if side == 0 else AuraFlow.Region.RIGHT_ARM

var is_kick: bool:
	get: return limb == Limb.FOOT

## Launch velocity (m/s) for a blow travelling along `direction`.
func knockback_along(direction: Vector3) -> Vector3:
	var flat := Vector3(direction.x, 0.0, direction.z)
	flat = flat.normalized() if flat.length_squared() > 1e-6 else Vector3.ZERO
	return flat * knock_forward + Vector3.UP * knock_up

## Seconds into the move when the fist starts to count as a hit.
var active_start: float:
	get: return windup + extend * 0.4

## Seconds into the move when the fist stops counting.
var active_end: float:
	get: return windup + extend + hold * 0.5

## Seconds into the move when recovery starts.
var recover_start: float:
	get: return windup + extend + hold


func is_active(t: float) -> bool:
	return t >= active_start and t <= active_end


static func jab() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.JAB
	m.id = &"jab"
	m.side = 0
	m.guard_wear = 0.1
	return m


static func cross() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.CROSS
	m.id = &"cross"
	m.side = 1
	m.guard_wear = 0.16
	m.windup = 0.10
	m.extend = 0.09
	m.hold = 0.06
	m.recover = 0.24
	m.damage = 10.0
	m.impulse = 34.0
	m.lunge_speed = 1.8
	m.ryu = 0.55
	m.trauma = 0.24
	m.fov_kick = 2.0
	m.hit_stop = 0.065
	return m


## Light #3: the lead hook, a short arc that turns the whole body over.
static func hook() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.HOOK
	m.id = &"hook"
	m.side = 0
	m.guard_wear = 0.18
	m.windup = 0.11
	m.extend = 0.095
	m.hold = 0.06
	m.recover = 0.24
	m.damage = 9.0
	m.impulse = 30.0
	m.lunge_speed = 1.4
	m.ryu = 0.5
	m.trauma = 0.22
	m.fov_kick = 1.6
	m.hit_stop = 0.06
	return m


## Heavy from neutral: a planted power straight with a long, readable load.
static func heavy_straight() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.HEAVY
	m.id = &"heavy"
	m.side = 1
	m.heavy = true
	m.guard_wear = 0.4
	m.whiff_recover = 0.16
	m.knock_forward = 2.0
	m.chargeable = true
	m.windup = 0.24
	m.extend = 0.1
	m.hold = 0.1
	m.recover = 0.34
	m.damage = 15.0
	m.impulse = 62.0
	m.lunge_speed = 2.6
	m.ryu = 0.55
	m.trauma = 0.36
	m.fov_kick = 3.0
	m.hit_stop = 0.085
	m.knockdown_damage = 13.0
	return m


## Heavy as a string's finisher: a rising rear uppercut out of the last light.
static func uppercut() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.UPPERCUT
	m.id = &"uppercut"
	m.side = 1
	m.heavy = true
	m.guard_wear = 0.35
	m.whiff_recover = 0.16
	m.knock_up = 2.5
	m.launch_up = 6.0
	m.chargeable = true
	m.windup = 0.17
	m.extend = 0.1
	m.hold = 0.1
	m.recover = 0.36
	m.damage = 14.0
	m.impulse = 58.0
	m.lunge_speed = 1.6
	m.ryu = 0.55
	m.trauma = 0.34
	m.fov_kick = 2.6
	m.hit_stop = 0.085
	m.knockdown_damage = 11.0
	return m


static func ko() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.KO
	m.id = &"ko"
	m.side = 1
	m.guard_wear = 0.7
	m.knock_forward = 3.0
	m.windup = 0.10
	m.extend = 0.12
	m.hold = 0.18
	m.recover = 0.48
	m.damage = 16.0
	m.impulse = 90.0
	m.lunge_speed = 3.0
	m.ryu = 0.0 # Ko already holds everything in the fist.
	m.trauma = 0.6
	m.fov_kick = 7.0
	m.hit_stop = 0.09
	m.heavy = true
	m.knockdown_damage = 12.0
	return m


# --- Kicks (rear leg) ---------------------------------------------------------

## Low kick to the lead leg: quick, cheap on the guard it meets, buckles legs.
## Thrown from neutral; a jab's speed with a kick's reach.
static func low_kick() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.LOW_KICK
	m.id = &"low_kick"
	m.side = 1
	m.limb = Limb.FOOT
	m.strike_kind = &"kick"
	m.windup = 0.09
	m.extend = 0.08
	m.hold = 0.05
	m.recover = 0.2
	m.damage = 7.0
	m.impulse = 16.0
	m.lunge_speed = 1.2
	m.ryu = 0.45
	m.trauma = 0.16
	m.fov_kick = 1.0
	m.hit_stop = 0.05
	m.guard_wear = 0.2
	m.whiff_recover = 0.08
	m.reach = 0.25
	return m


## Roundhouse: the hip turns over, the shin swings in level at body or head
## height (aim). Medium speed, the longest reach of the standing moves.
static func roundhouse() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.ROUNDHOUSE
	m.id = &"roundhouse"
	m.side = 1
	m.limb = Limb.FOOT
	m.strike_kind = &"kick"
	m.windup = 0.15
	m.extend = 0.1
	m.hold = 0.07
	m.recover = 0.27
	m.damage = 12.0
	m.impulse = 42.0
	m.lunge_speed = 1.7
	m.ryu = 0.55
	m.trauma = 0.26
	m.fov_kick = 2.0
	m.hit_stop = 0.07
	m.guard_wear = 0.3
	m.whiff_recover = 0.16
	m.knock_forward = 1.5
	m.reach = 0.55
	return m


## Axe kick: the straight leg rises high (a long, readable load), then the heel
## chops down. Breaks guards, floors a body it lands on cleanly; a miss leaves
## the kicker standing on one leg, wide open.
static func axe_kick() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.AXE_KICK
	m.id = &"axe_kick"
	m.side = 1
	m.limb = Limb.FOOT
	m.strike_kind = &"kick"
	m.heavy = true
	m.windup = 0.3
	m.extend = 0.12
	m.hold = 0.1
	m.recover = 0.4
	m.damage = 17.0
	m.impulse = 50.0
	m.lunge_speed = 1.8
	m.ryu = 0.55
	m.trauma = 0.4
	m.fov_kick = 3.0
	m.hit_stop = 0.09
	m.knockdown_damage = 13.0
	m.guard_wear = 0.65
	m.whiff_recover = 0.28
	m.knock_up = -1.5
	m.reach = 0.35
	return m


# --- Movement strikes -----------------------------------------------------------

## Out of the aura step: a lunging rear straight that keeps the step's speed
## (PlayerCombat carries it), so a step in becomes the strike's approach.
static func dash_strike() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.DASH
	m.id = &"dash_strike"
	m.side = 1
	m.windup = 0.07
	m.extend = 0.1
	m.hold = 0.08
	m.recover = 0.3
	m.damage = 11.0
	m.impulse = 48.0
	m.lunge_speed = 2.4
	m.ryu = 0.55
	m.trauma = 0.3
	m.fov_kick = 2.6
	m.hit_stop = 0.075
	m.guard_wear = 0.3
	m.whiff_recover = 0.14
	m.knock_forward = 2.0
	m.reach = 0.6
	return m


## In the air: a flying front kick, knee chambered then driven out.
static func air_strike() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.AIR
	m.id = &"air_strike"
	m.side = 1
	m.limb = Limb.FOOT
	m.strike_kind = &"air"
	m.windup = 0.07
	m.extend = 0.09
	m.hold = 0.1
	m.recover = 0.22
	m.damage = 9.0
	m.impulse = 36.0
	m.lunge_speed = 0.0
	m.ryu = 0.5
	m.trauma = 0.22
	m.fov_kick = 1.6
	m.hit_stop = 0.06
	m.guard_wear = 0.25
	m.knock_forward = 1.5
	m.reach = 0.3
	return m


## From a jump: the leg rises, then the body drives straight down heel first.
## Live all the way down; the landing shakes the ground around it and leaves
## the body crouched and open (PlayerMoves.land_recovery).
static func air_stomp() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.STOMP
	m.id = &"air_stomp"
	m.side = 1
	m.limb = Limb.FOOT
	m.strike_kind = &"air"
	m.heavy = true
	m.windup = 0.16
	m.extend = 0.1
	m.hold = 0.7
	m.recover = 0.3
	m.damage = 14.0
	m.impulse = 40.0
	m.lunge_speed = 0.0
	m.ryu = 0.55
	m.trauma = 0.42
	m.fov_kick = 3.0
	m.hit_stop = 0.085
	m.knockdown_damage = 10.0
	m.guard_wear = 0.5
	m.whiff_recover = 0.15
	m.knock_up = -2.0
	m.reach = 0.2
	return m


# --- Grappling ------------------------------------------------------------------

## Both hands reach for the collar. Unblockable, so it beats a turtle; slow to
## start (a strike in its windup stops it) and a miss is long to recover.
static func grab() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.GRAB
	m.id = &"grab"
	m.side = 1
	m.limb = Limb.HANDS
	m.strike_kind = &"grab"
	m.unblockable = true
	m.windup = 0.18
	m.extend = 0.08
	m.hold = 0.1
	m.recover = 0.34
	m.damage = 2.0
	m.impulse = 0.0
	m.lunge_speed = 1.4
	m.ryu = 0.3
	m.trauma = 0.12
	m.fov_kick = 0.8
	m.hit_stop = 0.05
	m.guard_wear = 0.0
	m.whiff_recover = 0.2
	m.knock_up = 2.6
	m.reach = 0.0
	return m


## What follows a grab that held: lift (windup) and hurl (extension).
static func throw_move() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.THROW
	m.id = &"throw"
	m.side = 1
	m.limb = Limb.HANDS
	m.strike_kind = &"grab"
	m.unblockable = true
	m.heavy = true
	m.windup = 0.22
	m.extend = 0.12
	m.hold = 0.1
	m.recover = 0.3
	m.damage = 11.0
	m.impulse = 60.0
	m.lunge_speed = 0.0
	m.ryu = 0.45
	m.trauma = 0.38
	m.fov_kick = 2.6
	m.hit_stop = 0.08
	m.knockdown_damage = 4.0
	m.guard_wear = 0.0
	m.knock_forward = 6.5
	m.knock_up = 4.0
	m.launch_up = 4.0
	return m
