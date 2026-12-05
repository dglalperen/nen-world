class_name OpponentMoves
extends RefCounted
## The opponents' blows as data (Tsumugi, the wanderers, Oboro): tell
## length, damage, push, guard wear, what kind of blow it is, whether a guard
## stops it, and the launch it gives on a clean hit. SparringPartner carries
## them out; OpponentBrain picks them; tests/test_damage_balance.gd pins what
## they do to the player. Pure data, no autoloads (headless tests read it).
##
## LAUNCH is a rising uppercut that lifts a clean hit off its feet
## (Strike.launch); AIR is the hop-up blow that follows a launched body into
## the air (a juggle, at most profile.juggle_hits of them).
##
## A partner pulls its blows a little: damages are below the player's moves
## (jab 6, heavy 15), so a bout against Tsumugi takes a dozen clean hits on
## the player, not three.

const Move := OpponentBrain.Move

## Base tell (wind-up) per move, before the tier's tell_scale.
const TELL := {Move.JAB: 0.4, Move.HEAVY: 0.75, Move.KICK: 0.55, Move.FEINT: 0.5,
	Move.LOW_KICK: 0.45, Move.HIGH_KICK: 0.8, Move.GRAB: 0.38, Move.LAUNCH: 0.5, Move.AIR: 0.12}
## Damage at Ten vs Ten (DamageModel base).
const DAMAGE := {Move.JAB: 3.0, Move.HEAVY: 4.5, Move.KICK: 4.0, Move.LOW_KICK: 3.2,
	Move.HIGH_KICK: 5.5, Move.GRAB: 1.0, Move.LAUNCH: 4.0, Move.AIR: 2.6}
## The throw that ends a grab that held.
const THROW_DAMAGE := 6.0
## Knock-back impulse (N·s) at Ten (DamageModel.impulse).
const IMPULSE := {Move.JAB: 18.0, Move.HEAVY: 40.0, Move.KICK: 30.0, Move.LOW_KICK: 18.0,
	Move.HIGH_KICK: 42.0, Move.GRAB: 0.0, Move.LAUNCH: 12.0, Move.AIR: 10.0}
## How much a guard that blocks it wears (GuardState.resolve).
const GUARD_WEAR := {Move.JAB: 0.12, Move.HEAVY: 0.32, Move.KICK: 0.24, Move.LOW_KICK: 0.12,
	Move.HIGH_KICK: 0.42, Move.GRAB: 0.0, Move.LAUNCH: 0.3, Move.AIR: 0.12}
## Strike.kind per move.
const KIND := {Move.JAB: &"punch", Move.HEAVY: &"punch", Move.KICK: &"kick", Move.LOW_KICK: &"kick",
	Move.HIGH_KICK: &"kick", Move.GRAB: &"grab", Move.LAUNCH: &"punch", Move.AIR: &"air"}
## Move ids the receivers read (Strike.move.id where StrikeMove has one).
const ID := {Move.JAB: &"jab", Move.HEAVY: &"heavy", Move.KICK: &"kick", Move.LOW_KICK: &"low_kick",
	Move.HIGH_KICK: &"roundhouse", Move.GRAB: &"grab", Move.FEINT: &"feint", Move.LAUNCH: &"uppercut",
	Move.AIR: &"air_strike"}
## Launch on a clean hit, in the attacker's frame: x = sideways (+ to the
## attacker's left), y = up, z = forward (m/s, added to the target's velocity).
const KNOCKBACK := {Move.JAB: Vector3.ZERO, Move.HEAVY: Vector3(0.0, 0.0, 1.6), Move.KICK: Vector3(0.0, 0.0, 0.8),
	Move.LOW_KICK: Vector3(0.0, 0.4, 0.4), Move.HIGH_KICK: Vector3(1.4, 0.3, 2.2), Move.GRAB: Vector3.ZERO,
	Move.LAUNCH: Vector3(0.0, 5.2, 0.7), Move.AIR: Vector3(0.0, 2.6, 0.5)}
## Moves whose clean hit lifts the body off its feet (Strike.launch).
const LAUNCHES := [Move.LAUNCH]
## The hop of an air follow-up (m/s up) and the beat (s) after a launch it
## waits before jumping after the body (it rises first).
const AIR_HOP := 4.6
const THROW_KNOCKBACK := Vector3(0.0, 3.2, 4.2)
## Kick timelines (s): chamber, extend, hold, retract.
const KICK_TIMES := {Move.KICK: [0.14, 0.09, 0.1, 0.24], Move.LOW_KICK: [0.1, 0.08, 0.08, 0.2],
	Move.HIGH_KICK: [0.2, 0.11, 0.12, 0.3]}
## Where it stands to throw it, relative to the tier's reach (m): a kick
## at the thigh or shin reaches past a fist; one at the head rises more than
## it reaches, so the roundhouse is thrown from closer in.
const STANCE_OFFSET := {Move.JAB: -0.05, Move.HEAVY: -0.05, Move.KICK: 0.1, Move.LOW_KICK: 0.1,
	Move.HIGH_KICK: -0.35, Move.FEINT: 0.2, Move.LAUNCH: -0.2, Move.AIR: -0.1}
## Kick height for the pose: -1 a low sweep at the shin, 0 the thigh, 1 the head.
const KICK_HEIGHT := {Move.KICK: 0.0, Move.LOW_KICK: -1.0, Move.HIGH_KICK: 1.0}
## Grab: reach (m) at which the hands close, seconds held before the throw,
## and the window (s) in which the held one can break out.
const GRAB_REACH := 1.05
const GRAB_HOLD := 0.5
const GRAB_BREAK_WINDOW := 0.32


static func is_kick(move: int) -> bool:
	return move == Move.KICK or move == Move.LOW_KICK or move == Move.HIGH_KICK


## Knock-back on a clean hit of `move` thrown along `forward` (flat).
## Lift of the nth juggle blow (Strike.juggle_count): each keeps them up a
## little less, and from Strike.JUGGLE_CAP on the body is let fall.
static func juggle_lift(count: int) -> float:
	if count >= Strike.JUGGLE_CAP:
		return 0.0
	return KNOCKBACK[Move.AIR].y * (1.0 - 0.18 * maxi(count - 1, 0))


static func knockback(move: int, forward: Vector3, throw := false) -> Vector3:
	var k: Vector3 = THROW_KNOCKBACK if throw else KNOCKBACK.get(move, Vector3.ZERO)
	var f := Vector3(forward.x, 0.0, forward.z).normalized() if Vector3(forward.x, 0.0, forward.z).length_squared() > 1e-6 else Vector3.FORWARD
	var left := Vector3.UP.cross(f)
	return f * k.z + Vector3.UP * k.y + left * k.x
