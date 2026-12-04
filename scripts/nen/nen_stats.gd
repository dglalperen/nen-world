class_name NenStats
extends Resource
## A Nen user's trained capacities. Aura is measured in aura points (AP).
## Shroud intensity is relative: 1.0 is a steady Ten, 0.0 is no aura at all.

## The category this user was born with (see NenType). Fixed per character;
## water divination reveals it.
@export var nen_type: NenType.Type = NenType.Type.ENHANCER

@export_group("Reserve")
## Total aura the body can hold.
@export var reserve_max := 100.0
## Aura the body produces per second while resting.
@export var regen := 2.0
## Closed nodes stop all loss, so the body recovers faster in Zetsu.
@export var zetsu_regen_multiplier := 4.0

@export_group("Ten")
## Net cost of holding aura around the body. Below regen, so Ten is sustainable.
@export var ten_upkeep := 0.5
## 1 = a settled Ten. Below 1 the shroud flickers and leaks under strain
## (a novice's Ten); AuraState adds the leak, AuraVisual the flicker.
@export_range(0.0, 1.0) var ten_stability := 1.0

@export_group("Leaking (open nodes, no control)")
## Aura escaping per second when nodes are open but not held in Ten.
@export var leak_rate := 3.0
## How visible leaking aura is, relative to Ten.
@export var leak_intensity := 0.35

@export_group("Ren")
## Shroud intensity at full Ren. Limited by how much aura the body can push out at once.
@export var ren_ceiling := 3.5
## Cost per second of Ren above Ten, scaled by (intensity - 1)^1.5.
@export var ren_cost := 3.0
## How fast Ren power builds while the input is held (fraction per second).
@export var ren_charge_rate := 1.6

@export_group("Control")
## How quickly the shroud flares up (higher is snappier).
@export var flare_rate := 9.0
## How quickly the shroud settles down.
@export var settle_rate := 3.0
## How quickly the nodes close when entering Zetsu.
@export var zetsu_rate := 2.5
## Seconds the nodes stay shut after the reserve runs dry.
@export var exhaustion_time := 4.0

@export_group("Enhancement")
## How much each unit of intensity above Ten strengthens the body.
@export var enhancement_gain := 0.6

@export_group("Ryu (moving aura around the body)")
## How quickly aura flows between body regions (higher is faster; ~1/seconds).
@export var ryu_flow_rate := 7.0
## The largest share of the whole aura Ryu can pull into one region (0..1).
@export var ryu_max_focus := 0.55
## AP per second for holding a full Ryu focus.
@export var ryu_cost := 0.6

@export_group("Ko (everything into one point)")
## Charge per second while gathering Ko (1 = complete).
@export var ko_charge_rate := 0.9
## AP per second while a full Ko is held.
@export var ko_charge_cost := 5.0
## AP spent by a fully charged Ko strike.
@export var ko_strike_cost := 18.0
## 0..1: how much of a gathered Ko spills out of the fist (a novice's can't
## be held whole). Caps the charge and costs extra while charging.
@export_range(0.0, 1.0) var ko_spill := 0.0

@export_group("Gyo (aura in the eyes)")
## Share of the whole aura gathered in the eyes.
@export var gyo_share := 0.12
## AP per second while Gyo is held.
@export var gyo_cost := 0.6
## How quickly aura flows into the eyes (~1/seconds). 0 = as fast as Ryu
## (ryu_flow_rate).
@export var gyo_flow_rate := 0.0
## Seconds a novice needs to gather the aura before it starts reaching the
## eyes (0 = at once).
@export var gyo_ramp_time := 0.0
## 0..1: how clearly Gyo shows hidden aura (a novice sees it faintly).
@export_range(0.0, 1.0) var gyo_clarity := 1.0

@export_group("En (spreading the shroud into a sphere)")
## Largest radius (m) this user can spread En to.
@export var en_max_radius := 10.0
## Metres per second the sphere grows while held, and shrinks when let go.
@export var en_expand_rate := 3.5
@export var en_collapse_rate := 14.0
## AP per second: a fixed part plus a part that grows with radius².
@export var en_cost := 0.4
@export var en_cost_per_m2 := 0.06
## 0..1: how steady the sphere is held (a novice's wavers at its edge).
@export_range(0.0, 1.0) var en_steadiness := 1.0

@export_group("Ken (Ren held steady as a guard)")
## Share of Ren's headroom above Ten that Ken holds (0..1): intensity in Ken
## is 1 + ken_output * (ren_ceiling - 1), the same over the whole body.
@export_range(0.0, 1.0) var ken_output := 0.55
## AP per second for holding Ken, on top of Ten's upkeep (the body makes none
## meanwhile, as in Ren).
@export var ken_cost := 1.3
## Seconds Ken can be held from fresh before it gives out. The real skill:
## a novice manages a few seconds, a master minutes.
@export var ken_endurance := 60.0
## Seconds out of Ken to win a spent endurance fully back (half in Zetsu).
@export var ken_recovery := 15.0

@export_group("In (hiding the aura)")
## 0..1: how much a settled In hides of the shroud and techniques from eyes
## without Gyo.
@export_range(0.0, 1.0) var in_strength_max := 0.92
## Seconds for In to settle from nothing to its full strength.
@export var in_settle_time := 0.7
## AP per second while In is held.
@export var in_cost := 0.5

@export_group("Shu (the shroud extended into an object)")
## How dense a settled Shu coat is, relative to the arm holding it (1 = as
## dense as the arm, so Ryu into the arm reaches the object too).
@export var shu_density := 1.0
## Seconds for the coat to cover a held object.
@export var shu_coat_time := 0.45
## AP per second while an object is coated (scaled by its size).
@export var shu_cost := 0.4

@export_group("Dormant (nodes never opened)")
## Aura an unawakened body lets seep away per second, unseen (most of what it
## makes: ordinary people lose aura all the time without knowing).
@export var dormant_seep := 2.6


## Copies every stat from `other` into this resource, keeping this one's
## `nen_type` (the type belongs to the character, not to training). Lets the
## live stats object, shared by AuraState / AuraFlow / visuals, take new
## values in place.
func assign(other: NenStats) -> void:
	for property in get_property_list():
		if not (property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var key: String = property.name
		if key == "nen_type":
			continue
		set(key, other.get(key))
