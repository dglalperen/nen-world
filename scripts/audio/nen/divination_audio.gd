class_name DivinationAudio
extends Node
## The glass of water's sounds during divination, read from the vessel:
## - while aura pours in (`flow`), the water trembles: fine ripples and a
##   faint ring of the glass, rising and falling with the flow;
## - when the sign starts, its sound plays (each one timed to the vessel's
##   own sign timeline): the Enhancer's rise, spill and drips, the
##   Transmuter's pearly shimmer (the fingertip's dip is hooked in DivinationVessel.dip), the
##   Emitter's colour blooming, the Conjurer's crystals tinkling down, the
##   Manipulator's leaf gliding, the Specialist's water lifting into a sphere
##   that then wobbles in the air;
## - as everything settles back, a soft slosh.

const LOOPS := "res://assets/audio/nen/loops/"

var vessel: Node3D
var _tremble: AuraLoop
var _orb: AuraLoop
var _sign := -1
var _settling := false
var _drips_left := 0
var _drip_wait := 0.0


static func attach(vessel_: Node3D) -> DivinationAudio:
	var node := DivinationAudio.new()
	node.name = "DivinationAudio"
	node.vessel = vessel_
	vessel_.add_child(node)
	return node


func _ready() -> void:
	_tremble = AuraLoop.create(self, LOOPS + "water_tremble.ogg", &"Nen", -4.0, true, 1.5, 14.0)
	_tremble.anchor = vessel
	_tremble.rise = 3.0
	_tremble.fall = 2.0
	_orb = AuraLoop.create(self, LOOPS + "orb_wobble.ogg", &"Nen", -4.0, true, 1.5, 14.0)
	_orb.anchor = vessel


func _process(delta: float) -> void:
	if vessel == null:
		return
	var flow: float = vessel.get(&"flow")
	var sign_type: int = vessel.get(&"sign_type")
	var settle: float = vessel.get(&"settle")
	var strength: float = vessel.call(&"_strength")
	_tremble.drive(smoothstep(0.02, 0.6, flow) * (1.0 - 0.4 * (strength if sign_type >= 0 else 0.0)),
		0.95 + 0.1 * flow)

	if sign_type != _sign:
		if sign_type >= 0:
			_play_sign(sign_type)
		_sign = sign_type
		_settling = false
	if sign_type >= 0 and settle > 0.02 and not _settling:
		_settling = true
		NenSfx.play(&"div_settle", _surface())
	var orb := 0.0
	if sign_type == NenType.Type.SPECIALIST:
		orb = float(vessel.call(&"_orb_lift")) * strength
	_orb.drive(smoothstep(0.3, 0.9, orb))

	# A few late drips off the table after the spill.
	if _drips_left > 0 and sign_type == NenType.Type.ENHANCER:
		_drip_wait -= delta
		if _drip_wait <= 0.0:
			NenSfx.play(&"div_drip", vessel.to_global(Vector3(randf_range(-0.08, 0.08), 0.0, randf_range(-0.08, 0.08))),
				randf_range(-8.0, 0.0))
			_drips_left -= 1
			_drip_wait = randf_range(0.5, 1.3)


func _play_sign(sign_type: int) -> void:
	var at := _surface()
	match sign_type:
		NenType.Type.ENHANCER:
			NenSfx.play(&"div_spill", at)
			_drips_left = 4
			_drip_wait = 4.4
		NenType.Type.TRANSMUTER:
			NenSfx.play(&"div_shimmer", at)
		NenType.Type.EMITTER:
			NenSfx.play(&"div_dye", at)
		NenType.Type.CONJURER:
			NenSfx.play(&"div_crystals", at)
		NenType.Type.MANIPULATOR:
			NenSfx.play(&"div_leaf", at)
		NenType.Type.SPECIALIST:
			NenSfx.play(&"div_orb_lift", at)


func _surface() -> Vector3:
	if vessel.has_method(&"surface_world"):
		return vessel.surface_world()
	return vessel.global_position
