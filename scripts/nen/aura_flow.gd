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
## - Gyo: a share gathers in the eyes, which lets you see aura hidden with In.
## - En: the shroud is stretched into a sphere around the body; anything inside
##   is felt. Cost grows with the square of the radius.
##
## Density is what the rest of the game reads: 1.0 means "this region is
## covered like in a steady Ten", 0 means bare, above 1 means reinforced.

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
var ko_region := Region.RIGHT_ARM
var ko_charge := 0.0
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


## Ends a Ko strike: returns how charged it was (0..1) and drops the charge.
## The reserve cost is reported through `ko_spent` (AP = ko_strike_cost * charge).
func consume_ko() -> float:
	var charge := ko_charge
	ko_charge = 0.0
	ko_held = false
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
		clear_ryu()

	if ko_held:
		# A novice can't hold everything in one point: some spills back out.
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
	var t := 1.0 - exp(-stats.ryu_flow_rate * delta)
	var eye_rate := stats.gyo_flow_rate
	if eye_rate <= 0.0 or is_equal_approx(eye_rate, stats.ryu_flow_rate):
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
	var target := BASE_SHARE.duplicate()
	# Each focused region takes its amount of the whole aura; everything else
	# keeps its resting proportion of what is left. Ko overrides Ryu once it
	# has gathered more than Ryu is moving.
	var focus := ryu_focus if ryu_enabled else {}
	if ko_charge > (ryu_amount if ryu_enabled else 0.0):
		focus = {ko_region: ko_charge}
	var moved := 0.0
	for region: int in focus:
		moved += focus[region]
	if moved > 0.0:
		for region: int in target:
			target[region] = target[region] * (1.0 - moved) + focus.get(region, 0.0)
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
