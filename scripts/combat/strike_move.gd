class_name StrikeMove
extends Resource
## One strike's timing and force. The pose for it lives in CombatPose; the
## hit sweep and feedback in PlayerCombat.
##
## Timeline: windup (anticipation) -> extend (the snap, hits land here) ->
## hold (follow-through, still live for the first half) -> recover (back to guard).

enum Kind { JAB, CROSS, KO }

@export var kind := Kind.JAB
## Which fist throws it: 0 = left, 1 = right.
@export var side := 0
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


var duration: float:
	get: return windup + extend + hold + recover

## AuraFlow region of the striking fist.
var region: int:
	get: return AuraFlow.Region.LEFT_ARM if side == 0 else AuraFlow.Region.RIGHT_ARM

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
	m.side = 0
	return m


static func cross() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.CROSS
	m.side = 1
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


static func ko() -> StrikeMove:
	var m := StrikeMove.new()
	m.kind = Kind.KO
	m.side = 1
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
	return m
