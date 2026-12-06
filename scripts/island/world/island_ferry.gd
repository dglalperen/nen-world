class_name IslandFerry
extends IslandBuilder
## The island end of the crossing, at the pier's head: the ferry boat moored
## alongside (planked hull, stern pole and paper lantern, bow and stern lines
## to the pier), riding the swell, and the ferryman on the deck beside it.
##
## Ask him (interact) and he checks you mean it: leaving keeps your case
## (the island remembers it), so a second ask within a few seconds casts
## off. The screen eases to black and Island.return_to_valley(LEFT) takes
## you home to the valley's pier.

const BOAT_AT := Vector3(3.55, 0.0, 165.0)
const FERRYMAN_AT := Vector3(1.05, 0.0, 166.2)
const CONFIRM_TIME := 7.0

const LINES := {
	&"arrive": ["Fudajima. Keep your slips close; the island counts every one.",
		"Mind the pockets. A loose slip won't wait for you.",
		"The island's awake. Off you go, and come back on your own feet."],
	&"ask": ["Back to the valley? Your case stays as it is. Ask again and we cast off.",
		"Leaving? The island keeps your pockets for you. Say the word again."],
	&"depart": ["Hold the rail.", "Sit low. The mist's thick past the gate."],
}

var boat: Node3D
var ferryman: IslandFerryman
var _confirm_left := 0.0
var _time := 0.0
var _leaving := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	boat = Node3D.new()
	boat.name = "FerryBoat"
	boat.position = BOAT_AT
	add_child(boat)
	var mesh: ArrayMesh = IslandArch.boat(5.6, 1.7, true)
	mesh_at(mesh, Transform3D.IDENTITY, 0.0, boat)
	var lantern: Vector3 = mesh.get_meta(&"lantern")
	lantern_point(BOAT_AT + lantern, 0.8, 7.0)
	solid_box(Transform3D(Basis.IDENTITY, BOAT_AT), Vector3(1.6, 0.8, 5.4), Vector3(0, 0.1, 0), "wood")
	_lines()
	ferryman = IslandFerryman.new()
	ferryman.name = "Ferryman"
	ferryman.position = Vector3(FERRYMAN_AT.x, IslandLayout.PIER_Y, FERRYMAN_AT.z)
	ferryman.rotation.y = -PI * 0.5
	ferryman.prompt = "ferry to the valley"
	add_child(ferryman)
	ferryman.interacted.connect(_on_asked)
	_greet.call_deferred()


## Bow and stern lines from the boat to the pier, sagging a little.
func _lines() -> void:
	var m := ArchMesh.Merger.new()
	var pier_x := IslandLayout.PIER_RECT.end.x
	var y := IslandLayout.PIER_Y
	var pairs := [[BOAT_AT + Vector3(-0.1, 0.62, -2.6), Vector3(pier_x, y + 0.5, BOAT_AT.z - 3.5)],
		[BOAT_AT + Vector3(-0.3, 0.6, 2.5), Vector3(1.5, y + 0.85, IslandLayout.PIER_RECT.end.y - 0.6)]]
	for pair: Array in pairs:
		var a: Vector3 = pair[0]
		var b: Vector3 = pair[1]
		var pts := PackedVector3Array()
		for i in 11:
			var t := i / 10.0
			pts.append(a.lerp(b, t) + Vector3.DOWN * sin(t * PI) * 0.18)
		m.tube(pts, 0.022, Transform3D.IDENTITY, IslandArch.mat("rope"), 6)
	mesh_at(m.commit(), Transform3D.IDENTITY, 80.0, null, false)


func _say(key: StringName) -> void:
	var options: Array = LINES[key]
	ferryman.say(options[_rng.randi() % options.size()])


func _greet() -> void:
	await get_tree().create_timer(1.6).timeout
	if is_instance_valid(ferryman) and not _leaving:
		_say(&"arrive")


func _on_asked() -> void:
	if _leaving:
		return
	if _confirm_left <= 0.0:
		_say(&"ask")
		_confirm_left = CONFIRM_TIME
		ferryman.prompt = "cast off"
		return
	leave()


## Casts off: the fade, then back to the valley with the case kept.
func leave() -> void:
	_leaving = true
	ferryman.available = false
	_say(&"depart")
	var scene := get_tree().current_scene
	IslandFade.fade_out(scene if scene else self, func() -> void:
		Island.return_to_valley(IslandRules.Outcome.LEFT))


func _process(delta: float) -> void:
	_time += delta
	if _confirm_left > 0.0:
		_confirm_left -= delta
		if _confirm_left <= 0.0:
			ferryman.prompt = "ferry to the valley"
	# The boat rides the swell.
	boat.position.y = BOAT_AT.y + 0.035 * sin(_time * 0.9) + 0.015 * sin(_time * 2.1)
	boat.rotation.z = 0.018 * sin(_time * 0.7 + 0.5)
	boat.rotation.x = 0.008 * sin(_time * 0.55)
