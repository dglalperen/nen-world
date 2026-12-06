class_name IslandSkills
extends RefCounted
## What a visitor is doing with their aura right now, as the plain dictionary
## SlipSource.can_take / take read: the same shape for the player and for AI
## rivals, so a slip never cares who is reaching for it.
##
##   gyo, en, ko, ren, zetsu, in: bool   the technique is up *and working*
##                                       (aura really in the eyes, En really
##                                       spread, Ko really gathered), not just
##                                       the key held: a slip under In answers
##                                       to sight, not to intention.
##   power: float 0..1                   overall Nen level (seals and trials
##                                       scale with it)
##   ko_charge: float                    the gathered Ko (0 when none)
##   en_radius: float                    metres of En
##   gyo_strength: float                 0..1 aura in the eyes
##   ryu_bias: float                     -1..1 Ryu lean (offence +)
##   hatsu: bool                         a Hatsu input is being used
##   shu: float                          0..1 coat on what is in hand
##   visitor: String                     who (tasks and trials keep progress
##                                       per visitor)
##   offer: StringName                   what they would trade at a stall
##                                       (SlipSource.offer_for)
##
## Rivals build the same dict themselves (agent D); `base()` gives the shape.

## Below these the technique is not really there yet (a flicker of the key).
const GYO_MIN := 0.15
const EN_MIN := 0.6
const KO_MIN := 0.15


## Every key, off.
static func base(visitor := "") -> Dictionary:
	return {"gyo": false, "en": false, "ko": false, "ren": false, "zetsu": false, "in": false,
		"power": 0.0, "ko_charge": 0.0, "en_radius": 0.0, "gyo_strength": 0.0, "ryu_bias": 0.0,
		"hatsu": false, "shu": 0.0, "visitor": visitor, "offer": &""}


## The skills dict for the local player (`player` is a Player, typed loosely
## so tests and rivals can pass anything with the same members).
static func of_player(player: Node) -> Dictionary:
	var out := base(_local_id())
	if player == null or not is_instance_valid(player):
		return out
	var nen: Variant = player.get(&"nen")
	if nen == null or not is_instance_valid(nen):
		return out
	var flow: AuraFlow = nen.get(&"flow")
	var aura: AuraState = nen.get(&"aura")
	if flow:
		out.gyo_strength = flow.gyo_strength
		out.gyo = flow.gyo and flow.gyo_strength >= GYO_MIN
		out.en_radius = flow.en_radius
		out.en = flow.en_radius >= EN_MIN
		out.ko_charge = flow.ko_charge
		out.ko = flow.ko_charge >= KO_MIN
		out.ryu_bias = flow.bias_applied
	if aura:
		out.ren = aura.mode == AuraState.Mode.REN
		out.zetsu = aura.mode == AuraState.Mode.ZETSU
	out["in"] = bool(nen.get(&"in_active"))
	if nen.has_method(&"hatsu_input_held"):
		out.hatsu = bool(nen.hatsu_input_held())
	var combat: Variant = player.get(&"combat")
	if combat and combat.get(&"hands"):
		out.shu = float(combat.hands.coat)
	out.power = power_of(nen.get(&"progress"))
	var island := _session()
	if island and island.get(&"active") and island.has_method(&"local_case"):
		out.offer = SlipSource.offer_for(island.local_case())
	return out


## 0..1 overall Nen level from a NenProgress: the mean of the three
## qualities, or a seasoned 0.7 in free training (sandbox reads no levels).
static func power_of(progress: Variant) -> float:
	if progress == null:
		return 0.5
	if progress.get(&"sandbox"):
		return 0.7
	var q := NenProgress.Quality
	return clampf((progress.level(q.QUANTITY) + progress.level(q.OUTPUT) + progress.level(q.CONTROL)) / 3.0, 0.0, 1.0)


## The visitor id behind a body (the player, a rival registered with
## Island.register_body), "" for anything else.
static func visitor_of(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	var island := _session()
	if island:
		var bodies: Dictionary = island.get(&"bodies") if island.get(&"bodies") is Dictionary else {}
		for id: String in bodies:
			if bodies[id] == node:
				return id
	if node.is_in_group(&"player") and not bool(node.get(&"remote")):
		return _local_id()
	if node.has_meta(&"visitor"):
		return str(node.get_meta(&"visitor"))
	return ""


static func _local_id() -> String:
	var island := _session()
	return str(island.get(&"local_id")) if island else "you"


static func _session() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Island") if tree else null
