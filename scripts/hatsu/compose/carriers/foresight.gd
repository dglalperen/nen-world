extends BtHostedCarrier
## Foresight as a carrier: hold and the world slows around you while your
## own body keeps near its pace; colour drains from the sight and every Nen
## user's next guard shows before they take it. Plays exactly as the
## Foresight form (Specialization's technique runs it).
##
## It works on the user (a SELF carrier): once the state has settled in, it
## is a lasting contact on the user's own body for as long as it holds (a
## shield that stands while the world is slow, eyes that see through In...).

## Depth at which the state counts as settled.
const SETTLED := 0.6
## Seconds between contacts while it holds.
const DWELL_EVERY := 0.25

var _dwell := 0.0
var _next := 0.0
var _count := 0


static func part_params() -> Array[Dictionary]:
	return HatsuForms.params(&"foresight")


func _technique_path() -> String:
	return "res://scripts/nen/hatsu/specialization.gd"


## Latched (a Riposte, lying in wait): the state runs its full length.
func _latch_time() -> float:
	return 6.0


func _latch_done() -> bool:
	return not technique.get("_active")


func _begin(charge: float) -> void:
	_dwell = 0.0
	_next = 0.0
	_count = 0
	super(charge)
	# The tell: a flare of the colour at the eyes as the world slows.
	cast_flash(player.global_position + Vector3.UP * 1.62, 0.4)


func _tick(delta: float) -> void:
	super(delta)
	if not technique.get("_active") or float(technique.get("depth")) < SETTLED:
		return
	# Game time inside the slowed world; the dwell is the user's own (real) time.
	var real := delta / maxf(Engine.time_scale, TimeScaleCoordinator.MIN_SCALE)
	_dwell += real
	_next -= real
	if _next <= 0.0:
		_next = DWELL_EVERY
		touch(player, player.global_position + Vector3.UP * 1.6, Vector3.UP, player.visual.global_basis.z,
			float(technique.get("depth")), _dwell, _count == 0)
		_count += 1
