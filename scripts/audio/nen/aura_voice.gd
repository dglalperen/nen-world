class_name AuraVoice
extends Node3D
## The aura of a Nen user who isn't a Player (Tsumugi, the sparring partner),
## heard on their body: the same continuous layers NenAudio gives the player
## (Ten's breathing hum, the unsettled drift of leaking, Ren's rumble and
## roar, the Ko crackle, Gyo's shimmer) as positional loops at the chest.
## Reads the body's `aura` (AuraState) and `flow` (AuraFlow, optional) every
## frame, duck-typed, so a body that swaps its AuraState is followed.
## Mode changes get the same one-shots as the player's, on the body.

const LOOPS := "res://assets/audio/nen/loops/"
const M := AuraState.Mode

var body: Node3D
var _ten: AuraLoop
var _leak: AuraLoop
var _ren_low: AuraLoop
var _ren_high: AuraLoop
var _ko: AuraLoop
var _gyo: AuraLoop
var _mode := -1
var _was_exhausted := false


## Gives `body_` its aura voice (once; returns the existing one).
static func attach(body_: Node3D) -> AuraVoice:
	if body_ == null:
		return null
	var existing := body_.get_node_or_null(^"AuraVoice") as AuraVoice
	if existing:
		return existing
	var voice := AuraVoice.new()
	voice.name = "AuraVoice"
	voice.body = body_
	voice.position = Vector3.UP * 1.1
	body_.add_child(voice)
	return voice


func _ready() -> void:
	_ten = _loop("ten_hum.ogg", -9.0)
	_ten.rise = 2.5
	_ten.fall = 4.0
	_leak = _loop("leak_drift.ogg", -10.0)
	_ren_low = _loop("ren_low.ogg", -4.0)
	_ren_low.rise = 5.0
	_ren_high = _loop("ren_high.ogg", -7.0)
	_ko = _loop("ko_tension.ogg", -7.0)
	_gyo = _loop("gyo_shimmer.ogg", -12.0)


func _loop(file: String, base_db: float) -> AuraLoop:
	var loop := AuraLoop.create(self, LOOPS + file, &"Nen", base_db, true, 3.5, 35.0)
	loop.anchor = self
	return loop


func _process(_delta: float) -> void:
	var aura := body.get(&"aura") as AuraState if is_instance_valid(body) else null
	if aura == null:
		for loop in [_ten, _leak, _ren_low, _ren_high, _ko, _gyo]:
			loop.drive(0.0)
		return
	var intensity := aura.intensity
	var ren_t := clampf((intensity - 1.0) / maxf(aura.stats.ren_ceiling - 1.0, 0.01), 0.0, 1.0)
	var held := aura.mode == M.TEN or aura.mode == M.REN
	var ten := clampf(intensity, 0.0, 1.0) * (1.0 if held else 0.25) * (1.0 - 0.55 * ren_t)
	_ten.drive(ten, 1.0 + 0.03 * ren_t)
	_leak.drive(smoothstep(0.0, aura.stats.leak_intensity, intensity) if aura.mode == M.LEAK else 0.0)
	_ren_low.drive(smoothstep(0.0, 0.45, ren_t), 0.85 + 0.25 * ren_t)
	_ren_high.drive(smoothstep(0.35, 1.0, ren_t) * 0.9, 0.9 + 0.18 * ren_t)
	var flow: Variant = body.get(&"flow")
	var ko := 0.0
	var gyo := 0.0
	if flow is AuraFlow:
		ko = (flow as AuraFlow).ko_charge
		gyo = (flow as AuraFlow).gyo_strength
	_ko.drive(ko, 0.85 + 0.35 * ko)
	_gyo.drive(gyo)
	_step_mode(aura)


func _step_mode(aura: AuraState) -> void:
	var mode := int(aura.mode)
	if aura.is_exhausted and not _was_exhausted:
		NenSfx.play(&"exhaust", self, -4.0)
	elif _mode >= 0 and mode != _mode:
		match mode:
			M.ZETSU:
				if not aura.is_exhausted:
					NenSfx.play(&"zetsu_close", self, -2.0)
			M.TEN:
				if _mode == M.ZETSU:
					NenSfx.play(&"recover" if _was_exhausted else &"zetsu_open", self, -2.0)
				elif _mode == M.REN:
					NenSfx.play(&"ren_release", self, NenSfx.strength_db(aura.ren_power, 10.0) - 2.0)
			M.LEAK:
				NenSfx.play(&"leak_start", self, -2.0)
	_was_exhausted = aura.is_exhausted if aura.is_exhausted else (_was_exhausted and mode == M.ZETSU)
	_mode = mode


## Current loop levels (tests).
func levels() -> Dictionary:
	return {"ten": _ten.gain, "leak": _leak.gain, "ren_low": _ren_low.gain, "ren_high": _ren_high.gain,
		"ko": _ko.gain, "gyo": _gyo.gain}
