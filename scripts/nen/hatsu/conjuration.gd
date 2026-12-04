extends HatsuTechnique
## Conjuration: Condensed Slab. Aura is pressed together until it stops being
## aura and becomes a thing: a slab of pale, faintly glowing solid that you
## can stand on, climb with or hide behind.
##
## - Hold V to shape it: a ghost of the slab appears where the camera aims
##   (within 6 m) and snaps to what it touches. On the ground it is a step
##   block, on a wall a shelf jutting out of it, in open air a wall facing you
##   (standing on the ground if there is ground below). The hands work the
##   shape in front of the chest and a thin stream of aura runs from the palms
##   into it; the body turns to face it and walks slowly while concentrating.
## - Release V to make it: a lump of aura (AP) is spent and smoke gathers and
##   condenses into the solid (ConjuredSlab), rising out of the ground or
##   sliding out of the wall. It pushes loose objects as it forms.
## - It lasts about 8 s (less at low power), falters, then dissolves back into
##   smoke. At most two stand at once; making a third dissolves the oldest.
## - Size and lifetime follow power(); with no room (it would trap you) the
##   ghost stutters and releasing V lets it go without cost.
##
## Forms (HatsuForms): "slab" is the above, its durability, size and count
## tuned by the design. "bulwark" raises a curved rampart of panels in an arc
## round the user, facing the aim, all rising out of the ground at once.
## "pillar" makes a column that erupts from the ground where the aim falls,
## fast enough to strike and throw up whatever stands there, then crumbles.
##
## The shaping itself (placement, the ghost, the streams from the palms, the
## pose, condensing and the pillar's eruption) lives in ConjurationShaper,
## shared with the composed slab, bulwark and pillar carriers.

var _shaper: ConjurationShaper


func _ready() -> void:
	_shaper = ConjurationShaper.new()
	_shaper.name = "Shaper"
	_shaper.player = player
	_shaper.nen = nen
	_shaper.potency = potency()
	_shaper.manifested.connect(_on_manifested)
	add_child(_shaper)


func on_design_changed() -> void:
	cancel()
	var s := _shaper
	s.form = form()
	s.designed = design != null
	s.potency = potency()
	s.caption = design.ability_name.to_upper() if design and not design.ability_name.is_empty() else "RISING PILLAR"
	s.life_scale = tuned(&"durability", 0.6, 1.4, 1.0)
	s.size_scale = tuned(&"size", 0.8, 1.2, 1.0)
	s.count = int(tuned(&"count", 1.0, 3.99, float(s.max_slabs)))
	if s.form == &"bulwark":
		var breadth := design.param(&"breadth")
		s.bulwark_panels = 3 if breadth < 0.34 else (4 if breadth < 0.67 else 5)
		s.bulwark_arc = lerpf(90.0, 170.0, breadth)
		s.count = s.bulwark_panels
	elif s.form == &"pillar":
		s.pillar_height = lerpf(1.6, 3.2, design.param(&"height"))
		s.pillar_force = lerpf(0.6, 1.4, design.param(&"force"))
		s.count = 2


func _on_manifested() -> void:
	if concealment > 0.0:
		refresh_concealment()


func _concealable() -> Array[Node]:
	return _shaper.concealable()


func technique_name() -> String:
	return HatsuForms.form_name(_shaper.form)


func _status_text() -> String:
	return _shaper.status_text()


func _press() -> void:
	_shaper.potency = potency()
	_shaper.press()


func _hold(delta: float) -> void:
	_shaper.hold(delta)


func _release() -> void:
	_shaper.potency = potency()
	_shaper.release()


func tick(delta: float) -> void:
	_shaper.tick(delta)


func cancel() -> void:
	if _shaper:
		_shaper.cancel()


func is_active() -> bool:
	return _shaper.is_active()


func drain_per_second() -> float:
	return _shaper.drain_per_second()


func speed_multiplier() -> float:
	return _shaper.speed_multiplier()


## The slabs standing now (oldest first), for tests and other systems.
func slabs() -> Array[ConjuredSlab]:
	return _shaper.slabs()


func is_shaping() -> bool:
	return _shaper.is_shaping()


## What would be made if V were released now: {kind, size, xform, offset, valid}.
func plan() -> Dictionary:
	return _shaper.plan()


## Read by NenAudio for the shaping hum (the state lives in the shaper).
var _shaping: bool:
	get: return _shaper != null and _shaper.is_shaping()
var _plan: Dictionary:
	get: return _shaper.plan() if _shaper else {}
