extends "res://scripts/hatsu/compose/carriers/slab.gd"
## Pillar (Conjuration): a column that erupts from the ground where the aim
## falls (under whoever the aim is on), fast enough to throw up whatever
## stands there, then crumbles (the classic Rising Pillar). Whoever it
## erupts under is reached once, hard; the throw upward is the column's own
## push (heavier aura throws harder).


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"force", "label": "Force", "description": "How hard it erupts and throws what stands on it.", "cost": 14.0, "default": 0.5},
		{"id": &"height", "label": "Height", "description": "How tall it rises.", "cost": 8.0, "default": 0.5},
	]


func _configure(s: ConjurationShaper) -> void:
	s.form = &"pillar"
	s.life_scale = 1.0
	s.pillar_height = lerpf(1.6, 3.2, param(&"height"))
	s.pillar_force = lerpf(0.6, 1.4, param(&"force"))
	s.count = 2


func _touches() -> bool:
	return false
