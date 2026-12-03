class_name FootSurface
## What is underfoot (or under the hands): reads the `surface` metadata the
## world's builders put on their bodies. The value is a String ("grass",
## "earth", "gravel", "stone", "rock", "wood", "tatami", "plaster", and for
## props "rattan" / "leather"), or a Callable `func(point: Vector3, normal:
## Vector3) -> String` for big bodies whose surface changes from place to
## place (the valley floor, the foothills).

const DEFAULT := "earth"
## Surfaces that have their own footstep sets; anything else maps onto one.
const STEP_SETS := ["grass", "earth", "gravel", "stone", "rock", "wood", "tatami"]
## Raked gravel round the divination glass (WorldLayout: centre and radius).
const GRAVEL_BED := Vector3(-3.5, 0.0, 4.0)
const GRAVEL_RADIUS := 1.42


## Surface tag of `collider` at `point`.
static func of(collider: Object, point: Vector3, normal := Vector3.UP) -> String:
	if collider == null or not is_instance_valid(collider):
		return DEFAULT
	# Tagged on the collider, or on an owner up the tree (a dummy's body parts).
	var tagged: Object = collider
	while tagged is Node and not tagged.has_meta(&"surface") and (tagged as Node).get_parent() != null \
			and not ((tagged as Node).get_parent() is Window):
		tagged = (tagged as Node).get_parent()
	if tagged.has_meta(&"surface"):
		var tag: Variant = tagged.get_meta(&"surface")
		if tag is Callable and (tag as Callable).is_valid():
			return str((tag as Callable).call(point, normal))
		if tag is String or tag is StringName:
			return str(tag)
	return "wood" if collider is RigidBody3D else DEFAULT


## The footstep set for a surface tag (plaster wall tops are tiled: stone).
static func step_set(tag: String) -> String:
	if tag in STEP_SETS:
		return tag
	match tag:
		"plaster":
			return "stone"
		"rattan", "leather":
			return "wood"
	return DEFAULT


## The hand set for a ledge grab.
static func hand_set(tag: String) -> String:
	match tag:
		"wood", "tatami", "rattan":
			return "wood"
		"plaster":
			return "plaster"
		"rock", "gravel", "earth", "grass":
			return "rock"
	return "stone"


## The valley floor at `p`: trodden earth on the paths and round the training
## areas and pillars (as the ground shader draws them), raked gravel round the
## divination glass and along the dojo's drip line, the dojo's paving, and
## meadow grass everywhere else.
static func valley(p: Vector3, _normal := Vector3.UP) -> String:
	if Vector2(p.x - GRAVEL_BED.x, p.z - GRAVEL_BED.z).length() < GRAVEL_RADIUS:
		return "gravel"
	# Dojo pavilion (centre (13, 10)): paving ring, then the gravel drip line.
	var dojo := maxf(absf(p.x - 13.0), absf(p.z - 10.0))
	if dojo >= 4.95 and dojo <= DojoPavilion.SPAN + 0.45:
		return "stone"
	if dojo >= DojoPavilion.EAVE_D - 0.45 and dojo <= DojoPavilion.EAVE_D + 0.45:
		return "gravel"
	if WorldLayout.path_amount(p.x, p.z) > 0.45 or WorldLayout.blocked(p.x, p.z, 0.4):
		return "earth"
	return "grass"


## The foothills at `p`: grass, scree on the steeper slopes higher up, bare
## rock on the steepest (matching the ground shader's layers).
static func foothills(p: Vector3, normal := Vector3.UP) -> String:
	var slope := 1.0 - normal.y
	if slope > 0.24:
		return "rock"
	if slope > 0.14 and p.y > 6.0:
		return "gravel"
	if Vector2(p.x, p.z).length() < WorldLayout.VALLEY_RADIUS + 1.0:
		return valley(p, normal)
	return "grass"
