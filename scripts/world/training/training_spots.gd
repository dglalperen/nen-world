class_name TrainingSpots
extends Node3D
## The valley's training spots (WorldSites), and a small API for anyone who
## wants to use one (the wandering Nen users):
##   TrainingSpots.nearest(kind, from, free_only := true) -> TrainingSpot
##   TrainingSpots.all(kind := &"") -> Array[TrainingSpot]
##   spot.occupy(who) -> bool, spot.release(who), spot.is_free()
##   spot.seat() -> Transform3D (where to stand or sit, facing +Z of the basis)
##   spot.pose_hint() -> &"seiza" / &"stand" / &"lift"
##
## Spots and what they train (NenProgress qualities):
##   meditation  the meditation stone: breathe with the circle in Zetsu (rest,
##               faster recovery) or Ten (CONTROL, Ten)
##   waterfall   under the falls: hold the shroud against the surges (QUANTITY
##               and CONTROL, Ten); the water parts round the aura
##   boulders    lifting stones of 60 to 650 kg: Ren (and Ryu into the arms)
##               lifts what the body can't (OUTPUT, Ren, Ryu)
##   candles     the candle shrine: turn a floating leaf with a thread of aura
##               without stirring the flames (CONTROL; Gyo or In finesse)

const KIND_MEDITATION := &"meditation"
const KIND_WATERFALL := &"waterfall"
const KIND_BOULDERS := &"boulders"
const KIND_CANDLES := &"candles"
const KINDS := [KIND_MEDITATION, KIND_WATERFALL, KIND_BOULDERS, KIND_CANDLES]

static var _instance: TrainingSpots

var spots: Array[TrainingSpot] = []


func _enter_tree() -> void:
	_instance = self


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


func _ready() -> void:
	for spot: TrainingSpot in [MeditationStone.new(), WaterfallSpot.new(), BoulderYard.new(), CandleShrine.new()]:
		add_child(spot)
		spot.name = String(spot.kind).capitalize().replace(" ", "")
		spots.append(spot)


## Every spot (of `kind`, if given).
static func all(kind: StringName = &"") -> Array[TrainingSpot]:
	var out: Array[TrainingSpot] = []
	if _instance == null:
		return out
	for s in _instance.spots:
		if kind == &"" or s.kind == kind:
			out.append(s)
	return out


## The spot of `kind` nearest `from` (free ones only, unless `free_only` is false).
static func nearest(kind: StringName, from: Vector3, free_only := true) -> TrainingSpot:
	var best: TrainingSpot = null
	var best_d := INF
	for s in all(kind):
		if free_only and not s.is_free():
			continue
		var d := s.seat().origin.distance_to(from)
		if d < best_d:
			best_d = d
			best = s
	return best


## The spot of `kind` (the first).
static func get_spot(kind: StringName) -> TrainingSpot:
	var list := all(kind)
	return list[0] if not list.is_empty() else null
