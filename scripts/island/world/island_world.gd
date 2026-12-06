class_name IslandWorld
extends Node3D
## Root of scenes/island.tscn: Fudajima, the Isle of Slips. The scene holds
## the same player, camera rig, Nen controller, HUD panels and Gyo overlay
## as the valley (scenes/sandbox.tscn), the valley's sky and sun, and the
## island's own world: the land and its shore wall (IslandGround), the sea
## and the seam on the horizon (IslandSea), what grows (IslandVegetation),
## the town and the pier (IslandTown), the shrine, the watchtower and the
## fishing hut (IslandLandmarks), the ferry home (IslandFerry), the markers
## for slips and beasts (IslandSites), and the clock, weather, lanterns and
## sounds (IslandSystems). Settings applies its quality, HUD scale and hints
## to it as to the valley (it finds WorldEnvironment, Sun and HUD by name).
##
## Once the children are built this:
##   - registers every IslandLayout place with Island (its ground point,
##     facing the island's centre),
##   - stands the player on the pier, registers their body and has them
##     arrive (Island.request_arrive),
##   - adds the island's systems in order: SlipSpawner, RivalSpawner,
##     IslandHud,
##   - reports the player's arrival at places (Island.request_visit),
##   - opens the scene out of black.
## Launched straight into this scene (tests, the editor) with no island
## running, it starts one first without changing scenes.

const VISIT_CHECK := 0.4

var player: Player
var ground: IslandGround
var _inside := {}
var _check := 0.0


func _ready() -> void:
	ground = get_node_or_null(^"Ground") as IslandGround
	player = get_node_or_null(^"Player") as Player
	var island := _island()
	if island and not bool(island.get(&"active")):
		var change: bool = island.get(&"change_scenes")
		island.set(&"change_scenes", false)
		island.call(&"go_to_island")
		island.set(&"change_scenes", change)
	_register_places()
	_place_player()
	if island and player:
		island.call(&"request_arrive", local_id(), player_name())
		island.call(&"register_body", local_id(), player)
	_add_systems()
	_ignore_walls_for_camera.call_deferred()
	IslandFade.fade_in(self)


func _island() -> Node:
	return get_node_or_null(^"/root/Island")


func local_id() -> String:
	var island := _island()
	return str(island.get(&"local_id")) if island else "you"


## The name the player chose in the creator ("Visitor" if none).
static func player_name() -> String:
	var look := AppearanceStore.current() if AppearanceStore.has_saved() else null
	return look.name if look and not look.name.is_empty() else "Visitor"


## Every place, at its ground point, turned to face the island's centre.
func _register_places() -> void:
	var island := _island()
	if island == null:
		return
	for id: StringName in IslandLayout.PLACES:
		island.call(&"register_place", id, str(IslandLayout.PLACES[id].name), place_transform(id))


static func place_transform(id: StringName) -> Transform3D:
	var p := IslandLayout.place_point(id)
	if id == &"pier":
		# The pier faces up the main street.
		return Transform3D(Basis(Vector3.UP, PI), p)
	var to_centre := Vector3(-p.x, 0, -p.z)
	var yaw := atan2(to_centre.x, to_centre.z) if to_centre.length() > 1.0 else 0.0
	return Transform3D(Basis(Vector3.UP, yaw), p)


## On the pier, just off the boat, facing the town.
func _place_player() -> void:
	if player == null:
		return
	player.teleport(IslandLayout.ARRIVAL + Vector3.UP * 0.05, PI)
	player.camera_rig.set_view(0.0, deg_to_rad(-12.0))


func _add_systems() -> void:
	var slips: Node = load("res://scripts/island/slips/slip_spawner.gd").new()
	slips.name = "SlipSpawner"
	add_child(slips)
	var rivals: Node = load("res://scripts/island/rivals/rival_spawner.gd").new()
	rivals.name = "RivalSpawner"
	add_child(rivals)
	var hud: Node = load("res://scripts/island/ui/island_hud.gd").new()
	hud.name = "IslandHud"
	add_child(hud)


## The shore wall and the pier's rails stop bodies, not the camera: its
## spring arm ignores them, so it never snaps in along the beach.
func _ignore_walls_for_camera() -> void:
	if player == null:
		return
	var arm := player.camera_rig.find_children("*", "SpringArm3D", true, false)
	if arm.is_empty():
		return
	var spring := arm[0] as SpringArm3D
	if ground and ground.wall:
		spring.add_excluded_object(ground.wall.get_rid())
	for node in find_children("PierRails", "StaticBody3D", true, false):
		spring.add_excluded_object((node as StaticBody3D).get_rid())


func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0 or player == null:
		return
	_check = VISIT_CHECK
	var p := player.global_position
	for id: StringName in IslandLayout.PLACES:
		var place: Dictionary = IslandLayout.PLACES[id]
		var at: Vector3 = place.at
		var inside := Vector2(p.x - at.x, p.z - at.z).length() <= float(place.radius)
		if inside and not _inside.get(id, false):
			_visit(id)
		_inside[id] = inside


## Tells the island the player reached `id` (ferry slips can take them back).
func _visit(id: StringName) -> void:
	var island := _island()
	if island == null:
		return
	if island.has_method(&"request_visit"):
		island.call(&"request_visit", local_id(), id)
	elif island.has_method(&"visit"):
		island.call(&"visit", local_id(), id)
