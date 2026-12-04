extends "res://scripts/hatsu/compose/carriers/shot.gd"
## Seeker (Emission): a slow, heavy ball that turns after the nearest target
## ahead and holds together for seconds rather than metres (the classic
## Seeker Orb's flight), reaching whatever it finally strikes.
##
## Thrown softer than a shot (half the recoil), it curls onto a target the
## aim missed; its aura halves every few seconds in flight, more slowly for
## an Emitter.

## Share of a shot's speed it flies at.
const SEEKER_SPEED := 0.36


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"tracking", "label": "Tracking", "description": "How sharply it turns after its target.", "cost": 14.0, "default": 0.5},
		{"id": &"persistence", "label": "Persistence", "description": "How long it holds together in flight.", "cost": 10.0, "default": 0.5},
		{"id": &"velocity", "label": "Velocity", "description": "How fast it drifts toward its target.", "cost": 6.0, "default": 0.4},
	]


func _configure(shot: AuraShot) -> void:
	shot.speed_scale = SEEKER_SPEED * lerpf(0.75, 1.5, param(&"velocity"))
	shot.seek_rate = lerpf(1.2, 4.2, param(&"tracking"))
	shot.half_life = lerpf(1.8, 5.0, param(&"persistence")) * _power() * sqrt(maxf(potency, 0.1))


func _recoil_share() -> float:
	return 0.5 * HatsuProperty.impact_scale(property)


func status_text() -> String:
	if _state == State.IDLE and not _shots.is_empty():
		return "Seeking"
	return super()
