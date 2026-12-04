extends "res://scripts/hatsu/compose/carriers/slab.gd"
## Bulwark (Conjuration): a curved rampart of panels rising out of the
## ground at once in an arc round the user, facing the aim (the classic
## Bulwark's placement). It blocks what is thrown or walks into it as a
## solid; whoever presses against a panel is reached, with dwell. A new
## rampart replaces the old one whole.


static func part_params() -> Array[Dictionary]:
	return [
		{"id": &"durability", "label": "Durability", "description": "How long the rampart holds.", "cost": 12.0, "default": 0.5},
		{"id": &"breadth", "label": "Breadth", "description": "How far around you it reaches (more panels).", "cost": 10.0, "default": 0.5},
	]


func _configure(s: ConjurationShaper) -> void:
	s.form = &"bulwark"
	s.life_scale = lerpf(0.6, 1.4, param(&"durability"))
	var breadth := param(&"breadth")
	s.bulwark_panels = 3 if breadth < 0.34 else (4 if breadth < 0.67 else 5)
	s.bulwark_arc = lerpf(90.0, 170.0, breadth)
	s.count = s.bulwark_panels
