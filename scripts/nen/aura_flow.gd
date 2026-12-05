class_name AuraFlow
extends RefCounted
## Where on the body the aura sits, and the advanced techniques that move it.
## Pure logic, like AuraState: no nodes, so it can be stepped and tested alone.
##
## The shroud is split between body regions. At rest each region holds a share
## proportional to its surface (BASE_SHARE). The techniques move those shares:
## - Ryu: shift part of the aura into one region or a few (a striking fist,
##   both guarding forearms, legs for a jump). Limited by skill (`ryu_max_focus`) and it takes
##   time to flow (`ryu_flow_rate`).
## - Ko: everything into one region. That region becomes devastating and every
##   other region is left as bare as in Zetsu. Builds up while charging.
##   Ko gathers into `ko_gather_region` (the right fist for an apprentice;
##   the core, TORSO, once Ko is learned: NenController sets it) and is then
##   released into whichever limb strikes (`release_ko(region)`): the
##   gathered share snaps into that fist or leg at KO_SNAP_GAIN times the
##   Ryu flow rate, with the charge held while it travels (`ko_locked`). A
##   master's snap arrives whole by the time the blow lands; a novice's
##   (slow ryu_flow_rate) only partly, so the blow lands thinner
##   (`ko_arrival`). consume_ko ends it.
## - Gyo: a share gathers in the eyes, which lets you see aura hidden with In.
## - En: the shroud is stretched into a sphere around the body; anything inside
##   is felt. Cost grows with the square of the radius.
##
## Density is what the rest of the game reads: 1.0 means "this region is
## covered like in a steady Ten", 0 means bare, above 1 means reinforced.
##
## Ryu split (`set_bias`, `bias`, `target_bias`): on top of the automatic Ryu
## of strikes and guards, the user chooses how the whole shroud leans between
## offence and defence, the percentages two Nen users read off each other.
## -1 is all defence, +1 all offence, 0 the even split; shown as offence /
## defence percentages (`split_percent`: bias 0.4 reads "70 / 30").
## - Offence: arms and legs carry more of the resting shroud, torso and head
##   less; strike and kick requests (one limb, or both legs for a step)
##   deliver more and the guard less.
## - Defence: torso and head thicken, the limbs thin; the guard (a request on
##   both forearms) is reinforced and strikes carry less.
## - Skill: `bias_limit` (how far it can lean) and `bias_rate` (how fast it
##   moves) come from ryu_max_focus and ryu_flow_rate. A novice leans 60/40
##   and slowly; free training 80/20; a master 90/10, quickly. Leaning toward
##   a request lets Ryu move up to BIAS_CAP_GAIN more than ryu_max_focus.
## - It costs nothing (drain_per_second ignores it), Ko overrides it, and it
##   does nothing until Ryu is learned (`ryu_enabled`) or while the nodes are
##   shut (it relaxes to 0 and returns afterwards).
## The existing Ryu API (set_ryu, set_ryu_split, clear_ryu, ryu_amount) keeps
## its meaning: requests are stored as asked, the bias is applied when the
## target shares are worked out.
##
## Reading someone else's split: `AuraFlow.read_bias(flow, gyo, hidden_by_in)`
## is what an observer gets. With Gyo and no In in the way it is the true
## bias; with Gyo against In, a blurred half of it; without Gyo only a vague
## lean (aura brightness) under heavy noise; without Gyo against In, nothing
## but a near-neutral guess. The noise drifts slowly (it doesn't flicker
## per frame) and differs per observed flow. OpponentBrain fills Seen with
## `read_bias(player.nen.flow, me.gyo, player.nen.in_active)`.

enum Region { HEAD, EYES, TORSO, LEFT_ARM, RIGHT_ARM, LEFT_LEG, RIGHT_LEG }

const REGION_NAMES := {
	Region.HEAD: "Head",
	Region.EYES: "Eyes",
	Region.TORSO: "Torso",
	Region.LEFT_ARM: "Left arm",
	Region.RIGHT_ARM: "Right arm",
	Region.LEFT_LEG: "Left leg",
	Region.RIGHT_LEG: "Right leg",
}

## Resting share of the shroud per region (sums to 1), roughly by surface area.
const BASE_SHARE := {
	Region.HEAD: 0.08,
	Region.EYES: 0.01,
	Region.TORSO: 0.37,
	Region.LEFT_ARM: 0.09,
	Region.RIGHT_ARM: 0.09,
	Region.LEFT_LEG: 0.18,
	Region.RIGHT_LEG: 0.18,
}

## The Ko snap (release_ko): shares flow this many times faster than Ryu
## while a released Ko travels from the gather point into the striking limb.
const KO_SNAP_GAIN := 4.0

## Ryu split tuning (see the header).
## One HUD snap point: 10 percentage points of the offence / defence split.
const BIAS_STEP := 0.2
## Fraction of torso and head share a full offence lean moves into the limbs.
const BIAS_STAND_OFFENCE := 0.55
## Fraction of the limbs' share a full defence lean moves into torso and head.
const BIAS_STAND_DEFENCE := 0.45
## Arms take this much more of the offence lean than legs (per unit of share):
## the fists are what strike most.
const BIAS_ARM_WEIGHT := 1.3
## A full lean toward a request scales it by 1 + this (strikes in offence,
## the guard in defence); away from it by 1 - BIAS_REQUEST_CUT.
const BIAS_REQUEST_GAIN := 0.4
const BIAS_REQUEST_CUT := 0.5
## Leaning toward a request raises the Ryu cap by this fraction of
## ryu_max_focus at a full lean (never past BIAS_CAP_MAX).
const BIAS_CAP_GAIN := 0.3
const BIAS_CAP_MAX := 0.9
## Leaning fully into defence, torso and head give up this much less of
## their share to a Ryu request (the limbs pay instead).
const BIAS_CORE_SPARE := 0.6
## Bias units per second, per unit of ryu_flow_rate.
const BIAS_RATE_SCALE := 0.3

signal ko_spent(charge: float)

var stats: NenStats
## Current share per region (sums to 1).
var share := {}
## Shroud intensity from AuraState, as of the last step.
var intensity := 1.0
## False while the nodes are shut or leaking: no technique can be held.
var available := true

## Ryu request: region -> share of the whole aura to move there. The total is
## capped by stats.ryu_max_focus.
var ryu_focus := {}
## Ko: held while charging; `ko_charge` builds 0..1 toward a full Ko.
var ko_held := false
## Where Ko sits now: the gather region while charging, the striking limb
## once released.
var ko_region := Region.RIGHT_ARM
var ko_charge := 0.0
## Where a held Ko gathers before it is released (see the header).
var ko_gather_region := Region.RIGHT_ARM
## A released Ko on its way into a limb: the charge neither grows nor fades
## until consume_ko (the blow lands, misses or is cut off).
var ko_locked := false
var gyo := false
## 0..1: how far a novice has got gathering aura for Gyo (stats.gyo_ramp_time);
## the eyes only fill as it rises. Always 1 when the ramp time is 0.
var gyo_ramp := 0.0
## False while Ryu hasn't been learned: requests are remembered but the aura
## doesn't move (a strike or guard lands at plain Ten density).
var ryu_enabled := true
## En: held to spread; the radius grows toward stats.en_max_radius.
var en_held := false
var en_radius := 0.0
## Ryu split: where the lean is now (-1 defence .. +1 offence), flowing
## toward `target_bias` at `bias_rate`. Set it with set_bias.
var bias := 0.0
var target_bias := 0.0


func _init(stats_: NenStats = null) -> void:
	stats = stats_ if stats_ else NenStats.new()
	share = BASE_SHARE.duplicate()


## Total share of the aura Ryu is moving (0..stats.ryu_max_focus).
var ryu_amount: float:
	get:
		var total := 0.0
		for region: int in ryu_focus:
			total += ryu_focus[region]
		return total

## The region receiving the most Ryu, or -1 when Ryu is off.
var ryu_region: int:
	get:
		var best := -1
		for region: int in ryu_focus:
			if best < 0 or ryu_focus[region] > ryu_focus[best]:
				best = region
		return best


## Starts shifting `amount` (0..1) of the aura into `region`. Stays until changed.
func set_ryu(region: int, amount: float) -> void:
	set_ryu_split({region: amount})


## Spreads Ryu over several regions at once, e.g. both forearms for a guard:
## {Region.LEFT_ARM: 0.3, Region.RIGHT_ARM: 0.25}. If the total is above
## stats.ryu_max_focus, every part is scaled down to fit.
func set_ryu_split(amounts: Dictionary) -> void:
	ryu_focus.clear()
	var total := 0.0
	for region: int in amounts:
		total += maxf(0.0, amounts[region])
	var scale := minf(1.0, stats.ryu_max_focus / total) if total > 0.0 else 0.0
	for region: int in amounts:
		var amount: float = maxf(0.0, amounts[region]) * scale
		if amount > 0.0:
			ryu_focus[region] = amount


func clear_ryu() -> void:
	ryu_focus.clear()


## Leans the whole shroud toward offence (+) or defence (-), value in
## [-1, 1]. Kept inside `bias_limit`; `bias` flows there at `bias_rate`.
func set_bias(value: float) -> void:
	target_bias = clampf(value, -bias_limit, bias_limit)


## Moves the target one snap point (BIAS_STEP, 10% of the split) up (+1) or
## down (-1), landing on the grid. Returns the new target.
func step_bias(direction: int) -> float:
	var grid := target_bias / BIAS_STEP
	var next := floorf(grid + 0.001) + 1.0 if direction > 0 else ceilf(grid - 0.001) - 1.0
	set_bias(next * BIAS_STEP)
	return target_bias


## How far this user can lean (0.2 .. 1), on the 10% grid: a novice's Ryu
## (ryu_max_focus ~0.25) manages 60/40, free training (0.55) 80/20, a
## master (0.7+) 90/10.
var bias_limit: float:
	get:
		var reach := (stats.ryu_max_focus - 0.15) / 0.6
		return clampf(floorf(reach / BIAS_STEP + 0.0001) * BIAS_STEP, BIAS_STEP, 1.0)

## Bias units per second: a novice needs about a third of a second per snap
## point, a master well under a tenth.
var bias_rate: float:
	get: return maxf(stats.ryu_flow_rate * BIAS_RATE_SCALE, 0.05)

## The lean that shapes the shroud now. `bias` itself relaxes to 0 while
## Ryu is unknown or the nodes are shut (step), so this is simply `bias`;
## a puppet's flow (never stepped) carries the sender's lean as received.
var bias_applied: float:
	get: return bias


## Offence and defence percentages of a bias, on the 10% grid: 0.4 -> [70, 30].
static func split_percent(value: float) -> Vector2i:
	var offence := clampi(roundi((50.0 + 50.0 * clampf(value, -1.0, 1.0)) / 10.0) * 10, 0, 100)
	return Vector2i(offence, 100 - offence)


## Resting shares (summing to 1) for a lean of `value`: BASE_SHARE with part
## of torso and head moved into the limbs (offence), or the reverse (defence).
## The eyes keep their share.
static func bias_profile(value: float) -> Dictionary:
	var shares := BASE_SHARE.duplicate()
	var b := clampf(value, -1.0, 1.0)
	if absf(b) < 0.0001:
		return shares
	var core := [Region.TORSO, Region.HEAD]
	var limbs := [Region.LEFT_ARM, Region.RIGHT_ARM, Region.LEFT_LEG, Region.RIGHT_LEG]
	var freed := 0.0
	if b > 0.0:
		var cut := BIAS_STAND_OFFENCE * b
		for region: int in core:
			freed += shares[region] * cut
			shares[region] *= 1.0 - cut
		var weight := 0.0
		for region: int in limbs:
			weight += BASE_SHARE[region] * _arm_weight(region)
		for region: int in limbs:
			shares[region] += freed * BASE_SHARE[region] * _arm_weight(region) / weight
	else:
		var cut := BIAS_STAND_DEFENCE * -b
		for region: int in limbs:
			freed += shares[region] * cut
			shares[region] *= 1.0 - cut
		var core_total := 0.0
		for region: int in core:
			core_total += BASE_SHARE[region]
		for region: int in core:
			shares[region] += freed * BASE_SHARE[region] / core_total
	return shares


static func _arm_weight(region: int) -> float:
	return BIAS_ARM_WEIGHT if region == Region.LEFT_ARM or region == Region.RIGHT_ARM else 1.0


## Ryu requests as the lean shapes them. A request on both forearms is a
## guard (defence leans into it); anything else (a fist, a foot, both legs
## for a step) is offence's. Toward the request it grows, and may pass
## ryu_max_focus by up to BIAS_CAP_GAIN; away from it it shrinks.
func biased_focus(focus: Dictionary, value: float) -> Dictionary:
	if focus.is_empty() or absf(value) < 0.0001:
		return focus
	var guard := focus.has(Region.LEFT_ARM) and focus.has(Region.RIGHT_ARM)
	var lean := -value if guard else value
	var scale := 1.0 + (BIAS_REQUEST_GAIN * lean if lean > 0.0 else BIAS_REQUEST_CUT * lean)
	var cap := minf(BIAS_CAP_MAX, stats.ryu_max_focus * (1.0 + BIAS_CAP_GAIN * maxf(lean, 0.0)))
	var out := {}
	var total := 0.0
	for region: int in focus:
		out[region] = focus[region] * scale
		total += out[region]
	if total > cap and total > 0.0:
		for region: int in out:
			out[region] *= cap / total
	return out


## What an observer reads of `flow`'s split (-1 .. 1). `gyo`: the observer
## looks with Gyo; `hidden_by_in`: the observed hides with In (and the
## observer's Gyo doesn't see through it). See the header. `time` (seconds)
## drives the noise; leave it negative to use the clock.
static func read_bias(flow: AuraFlow, gyo: bool, hidden_by_in: bool, time := -1.0) -> float:
	if flow == null:
		return 0.0
	var b := flow.bias_applied
	if gyo and not hidden_by_in:
		return b
	var t := time if time >= 0.0 else Time.get_ticks_msec() * 0.001
	var seed := float(flow.get_instance_id() % 997)
	# Two slow sines: a guess that wanders over a few seconds, never jitters.
	var noise := 0.6 * sin(t * 0.9 + seed) + 0.4 * sin(t * 2.3 + seed * 1.7)
	if gyo:
		return clampf(0.5 * b + 0.25 * noise, -1.0, 1.0)
	if hidden_by_in:
		return clampf(0.1 * noise, -1.0, 1.0)
	return clampf(0.35 * b + 0.3 * noise, -1.0, 1.0)


## Sends the gathered Ko into `region` (a striking fist or leg): it snaps
## there fast (KO_SNAP_GAIN) and the charge is held until consume_ko. Does
## nothing without a charge.
func release_ko(region: int) -> void:
	if ko_charge <= 0.0:
		return
	ko_region = region as Region
	ko_locked = true


## Sets where Ko sits right now without releasing it (AI, tests, the trial).
func set_ko_region(region: int) -> void:
	ko_region = region as Region


## 0..1: how much of the Ko charge has reached `region` (1 = all of it, the
## snap complete). What a novice's slow Ryu loses on a quick blow.
func ko_arrival(region: int) -> float:
	if ko_charge <= 0.001 or not share.has(region):
		return 0.0
	var rest: float = BASE_SHARE[region] * (1.0 - ko_charge)
	return clampf((share[region] - rest) / maxf(ko_charge, 0.001), 0.0, 1.0)


## Ends a Ko strike: returns how charged it was (0..1) and drops the charge.
## The reserve cost is reported through `ko_spent` (AP = ko_strike_cost * charge).
func consume_ko() -> float:
	var charge := ko_charge
	ko_charge = 0.0
	ko_held = false
	ko_locked = false
	if charge > 0.0:
		ko_spent.emit(charge)
	return charge


func step(delta: float, intensity_: float, available_: bool) -> void:
	intensity = intensity_
	available = available_
	if not available:
		gyo = false
		en_held = false
		ko_held = false
		ko_locked = false
		clear_ryu()

	# The lean flows toward its target; shut nodes (or no Ryu) let it relax
	# to even, and it returns once the aura can be moved again.
	target_bias = clampf(target_bias, -bias_limit, bias_limit)
	var lean_to := target_bias if available and ryu_enabled else 0.0
	bias = move_toward(bias, lean_to, bias_rate * delta)
	if absf(bias) < 0.0005 and lean_to == 0.0:
		bias = 0.0

	if ko_locked:
		pass # Released: travelling into the limb, held until it lands.
	elif ko_held:
		# A novice can't hold everything in one point: some spills back out.
		ko_region = ko_gather_region
		ko_charge = minf(ko_limit, ko_charge + stats.ko_charge_rate * delta)
	else:
		ko_charge = maxf(0.0, ko_charge - stats.ko_charge_rate * 3.0 * delta)

	var en_target := stats.en_max_radius if en_held else 0.0
	var en_rate := stats.en_expand_rate if en_target > en_radius else stats.en_collapse_rate
	en_radius = move_toward(en_radius, en_target, en_rate * delta)

	if gyo:
		gyo_ramp = 1.0 if stats.gyo_ramp_time <= 0.0 else minf(1.0, gyo_ramp + delta / stats.gyo_ramp_time)
	else:
		gyo_ramp = 0.0

	var target := target_share()
	var rate := stats.ryu_flow_rate * (KO_SNAP_GAIN if ko_locked else 1.0)
	var t := 1.0 - exp(-rate * delta)
	var eye_rate := stats.gyo_flow_rate
	if eye_rate <= 0.0 or is_equal_approx(eye_rate, rate):
		for region: int in share:
			share[region] = lerpf(share[region], target[region], t)
	else:
		# The eyes fill at their own pace; the rest follows at Ryu's, then
		# everything is rescaled so the shares still add up to the whole.
		var total := 0.0
		for region: int in share:
			var k := t if region != Region.EYES else 1.0 - exp(-eye_rate * delta)
			share[region] = lerpf(share[region], target[region], k)
			total += share[region]
		for region: int in share:
			share[region] /= total


## Where the aura is heading, given the current requests.
func target_share() -> Dictionary:
	# Each focused region takes its amount of the whole aura; everything else
	# keeps its resting proportion of what is left (leaned by the split).
	# Ko overrides Ryu and the split once it has gathered more than Ryu is moving.
	var lean := bias_applied if ryu_enabled else 0.0
	var focus := biased_focus(ryu_focus, lean) if ryu_enabled else {}
	if ko_charge > (ryu_amount if ryu_enabled else 0.0):
		focus = {ko_region: ko_charge}
		lean = 0.0
	var target := bias_profile(lean)
	var moved := 0.0
	for region: int in focus:
		moved += focus[region]
	if moved > 0.0:
		# What Ryu moves comes from every region by its share. Leaning into
		# defence, torso and head give up less of theirs (the limbs, legs
		# most, pay for the guard), so the core stays wrapped behind it.
		var spare := 1.0 - BIAS_CORE_SPARE * maxf(-lean, 0.0)
		var weight := {}
		var total := 0.0
		for region: int in target:
			weight[region] = target[region] * (spare if region == Region.TORSO or region == Region.HEAD else 1.0)
			total += weight[region]
		var sum := 0.0
		for region: int in target:
			var value: float = target[region] - moved * weight[region] / total + focus.get(region, 0.0)
			target[region] = maxf(value, 0.0)
			sum += target[region]
		for region: int in target:
			target[region] /= sum
	if gyo:
		var gathered := stats.gyo_share * smoothstep(0.0, 1.0, gyo_ramp)
		for region: int in target:
			target[region] *= 1.0 - gathered
		target[Region.EYES] += gathered
	return target


## How strongly `region` is covered: 1 = like a steady Ten, 0 = bare.
func density(region: int) -> float:
	if not share.has(region):
		return 0.0 # No region (e.g. -1: nothing guarded right now).
	return intensity * share[region] / BASE_SHARE[region]


## AP per second the held techniques cost on top of Ten/Ren.
func drain_per_second() -> float:
	var drain := 0.0
	if gyo:
		drain += stats.gyo_cost
	if en_radius > 0.01:
		drain += stats.en_cost + stats.en_cost_per_m2 * en_radius * en_radius
	drain += stats.ko_charge_cost * ko_charge * (1.0 + 0.6 * stats.ko_spill)
	if ryu_enabled:
		drain += stats.ryu_cost * ryu_amount
	return drain


## The most Ko charge this user can hold (1 unless it spills).
var ko_limit: float:
	get: return 1.0 - 0.45 * stats.ko_spill


## 0..1, how much aura has gathered in the eyes beyond rest (drives Gyo vision).
var gyo_strength: float:
	get: return clampf((share[Region.EYES] - BASE_SHARE[Region.EYES]) / stats.gyo_share, 0.0, 1.0)


## Body region for a skeleton bone name ("mixamorig_LeftForeArm" or "LeftForeArm").
## EYES has no bones of its own; eye visuals hang off the head.
static func region_for_bone(bone_name: String) -> int:
	var name := bone_name.trim_prefix("mixamorig_")
	if name.begins_with("Head") or name == "Neck" or name.begins_with("LeftEye") or name.begins_with("RightEye"):
		return Region.HEAD
	if name.begins_with("Left"):
		if name.contains("Leg") or name.contains("Foot") or name.contains("Toe") or name.contains("UpLeg"):
			return Region.LEFT_LEG
		return Region.LEFT_ARM  # Shoulder, Arm, ForeArm, Hand, fingers.
	if name.begins_with("Right"):
		if name.contains("Leg") or name.contains("Foot") or name.contains("Toe") or name.contains("UpLeg"):
			return Region.RIGHT_LEG
		return Region.RIGHT_ARM
	return Region.TORSO  # Hips, Spine*, anything unnamed.
