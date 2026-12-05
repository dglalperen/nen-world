extends BtHostedCarrier
## Cling as a carrier: the aura on palms and soles turned tacky. Hold at a
## wall to stick and crawl, kick off into wall-jumps, exactly as the Cling
## form (Transmutation's technique runs it). What the palms stick to is
## reached: hang off a dummy, the partner or a loose crate and it is touched
## again and again while you hold on (a lasting contact, so drains and binds
## build), and a blow landed with tacky palms leaves its contact where it hit.

## Seconds between contacts while clinging to something reachable.
const DWELL_EVERY := 0.3

var _held_target: Node3D
var _dwell := 0.0
var _next := 0.0
var _count := 0
var _bound := false


static func part_params() -> Array[Dictionary]:
	return HatsuForms.params(&"cling")


func _technique_path() -> String:
	return "res://scripts/nen/hatsu/transmutation.gd"


## The tell: the colour flares in both palms as they turn tacky.
func _begin(charge: float) -> void:
	super(charge)
	for side in 2:
		cast_flash(BtPose.hand_point(player, side), 0.32)


func _on_hosted() -> void:
	if player.combat and not _bound:
		_bound = true
		player.combat.struck.connect(_on_struck)


func _tick(delta: float) -> void:
	super(delta)
	var target: Node3D = null
	if technique.call(&"is_clinging"):
		target = reachable_of(technique.get("_surface"))
	if target != _held_target:
		_held_target = target
		_dwell = 0.0
		_next = 0.0
		_count = 0
	if target == null or not is_instance_valid(target):
		return
	_dwell += delta
	_next -= delta
	if _next <= 0.0:
		_next = DWELL_EVERY
		var n: Vector3 = technique.call(&"surface_normal")
		touch(target, technique.get("_plane_point"), n, -n, 0.6, _dwell, _count == 0)
		_count += 1


## A blow landed with the palms tacky: it sticks where it hit.
func _on_struck(target: Object, _result: DamageModel.Result) -> void:
	if not technique.get("_held") or not (target is Node3D):
		return
	var combat: PlayerCombat = player.combat
	var side: int = combat.seq.current.side if combat.seq.current else 1
	var at := combat.fist_position(side)
	var away := (at - player.global_position).normalized()
	touch(target as Node3D, at, -away, away, 0.7)


func _cancel() -> void:
	super()
	_held_target = null
	_dwell = 0.0
