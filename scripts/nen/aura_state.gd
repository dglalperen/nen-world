class_name AuraState
extends RefCounted
## Aura simulation for one Nen user. Pure logic: no nodes, no rendering, so it
## can be stepped and tested on its own.
##
## The model: the body produces aura into a reserve. With the nodes open and
## uncontrolled the aura drifts away (LEAK). Ten holds it around the body as a
## shroud at a small upkeep. Zetsu closes the nodes: the shroud vanishes, nothing
## is lost and the body recovers faster. Ren pushes extra aura out: the shroud
## grows past Ten, at a cost that rises steeply with intensity. If the reserve
## runs dry the nodes slam shut and stay shut for a while (exhaustion).
##
## DORMANT is a body whose nodes were never opened (no Nen at all): no shroud
## anyone could see, aura seeping away unnoticed about as fast as it is made.
## A novice's Ten (stats.ten_stability below 1) leaks a little extra under
## strain: Ren, techniques held on top, or a fight.

enum Mode { LEAK, TEN, ZETSU, REN, DORMANT }

const MODE_NAMES := {
	Mode.LEAK: "Leaking",
	Mode.TEN: "Ten",
	Mode.ZETSU: "Zetsu",
	Mode.REN: "Ren",
	Mode.DORMANT: "Dormant",
}

signal mode_changed(previous: Mode, current: Mode)
## Ren was started; `strength` is 0..1, how full the reserve was.
signal ren_burst(strength: float)
signal exhausted
signal recovered

var stats: NenStats
var mode := Mode.TEN
var reserve := 0.0
## Shroud intensity: 0 = none, 1 = Ten, up to stats.ren_ceiling at full Ren.
var intensity := 1.0
## How hard Ren is being pushed, 0..1 (input).
var ren_drive := 0.0
## Actual Ren power after charging up toward ren_drive.
var ren_power := 0.0
var exhaustion_left := 0.0
## Reserve change over the last step, in AP per second (negative = draining).
var net_flow := 0.0
## Extra AP per second for techniques held on top of Ten/Ren (set by AuraFlow's owner).
var technique_drain := 0.0
## Scales Ren's intensity cost. Below 1 for a calm, steady Ren that isn't
## pushed outward (the divination ceremony); set by whoever asks for it.
var ren_cost_scale := 1.0
## The mode the body settles back into after exhaustion: TEN normally,
## LEAK for someone whose nodes are open but who hasn't found Ten yet.
var rest_mode := Mode.TEN
## 0..1 extra strain on the shroud from outside (taking blows), reported by
## the owner; with stats.ten_stability below 1 it makes Ten leak.
var strain := 0.0
## AP per second lost through an unstable Ten during the last step.
var ten_leak := 0.0


func _init(stats_: NenStats = null) -> void:
	stats = stats_ if stats_ else NenStats.new()
	reserve = stats.reserve_max


var is_exhausted: bool:
	get: return exhaustion_left > 0.0

var reserve_ratio: float:
	get: return reserve / stats.reserve_max

## Multiplier on physical strength relative to a steady Ten. Reinforcing the
## body is Enhancement, so it scales with the user's affinity for it.
var physical_multiplier: float:
	get:
		var gain := stats.enhancement_gain * NenType.affinity(stats.nen_type, NenType.Type.ENHANCER)
		return maxf(0.85, 1.0 + (intensity - 1.0) * gain)


## 0..1 how hard the shroud is being worked right now: Ren, techniques held
## on top of it, blows taken. An unstable Ten leaks and flickers with it.
var shroud_strain: float:
	get:
		var load := technique_drain / maxf(stats.regen, 0.5)
		return clampf(maxf(maxf(ren_power, strain), 0.15 + 0.35 * load), 0.0, 1.0)


## Requests a mode. Returns false if the body can't do it right now.
func set_mode(new_mode: Mode) -> bool:
	if new_mode == mode:
		return true
	if is_exhausted and new_mode != Mode.ZETSU:
		return false
	var previous := mode
	mode = new_mode
	if new_mode == Mode.REN:
		ren_burst.emit(reserve_ratio)
	elif previous == Mode.REN:
		ren_power = 0.0 if new_mode == Mode.ZETSU else ren_power
		ren_drive = 0.0
	mode_changed.emit(previous, mode)
	return true


## Puts the body straight into `new_mode`, whatever it was doing (exhaustion
## and Ren are dropped): progression changing what the user can do at all.
func force_mode(new_mode: Mode) -> void:
	exhaustion_left = 0.0
	ren_drive = 0.0
	if new_mode != Mode.REN:
		ren_power = 0.0
	if new_mode == Mode.DORMANT:
		intensity = 0.0 # Closed nodes: there is no shroud to fade.
	if new_mode == mode:
		return
	var previous := mode
	mode = new_mode
	mode_changed.emit(previous, mode)


func step(delta: float) -> void:
	_update_exhaustion(delta)
	_update_ren_power(delta)
	_update_intensity(delta)
	_update_reserve(delta)


func target_intensity() -> float:
	match mode:
		Mode.LEAK: return stats.leak_intensity
		Mode.TEN: return 1.0
		Mode.REN: return 1.0 + ren_power * (stats.ren_ceiling - 1.0)
	return 0.0


func _update_exhaustion(delta: float) -> void:
	if not is_exhausted:
		return
	exhaustion_left = maxf(0.0, exhaustion_left - delta)
	if not is_exhausted:
		set_mode(rest_mode)
		recovered.emit()


func _update_ren_power(delta: float) -> void:
	var drive := ren_drive if mode == Mode.REN else 0.0
	if drive > ren_power:
		ren_power = minf(drive, ren_power + stats.ren_charge_rate * delta)
	else:
		ren_power = maxf(drive, ren_power - stats.ren_charge_rate * 2.0 * delta)


func _update_intensity(delta: float) -> void:
	var target := target_intensity()
	var rate := stats.flare_rate if target > intensity else stats.settle_rate
	if mode == Mode.ZETSU:
		rate = stats.zetsu_rate
	intensity = lerpf(intensity, target, 1.0 - exp(-rate * delta))


func _update_reserve(delta: float) -> void:
	var drain := 0.0
	var regen := stats.regen
	match mode:
		Mode.LEAK:
			drain = stats.leak_rate
		Mode.TEN:
			drain = stats.ten_upkeep
		Mode.ZETSU:
			regen *= stats.zetsu_regen_multiplier
		Mode.REN:
			drain = stats.ten_upkeep + stats.ren_cost * ren_cost_scale * pow(maxf(intensity - 1.0, 0.0), 1.5)
			regen = 0.0
		Mode.DORMANT:
			# Seeps faster the fuller it is: an ordinary body settles part-full.
			drain = stats.dormant_seep * reserve_ratio
	ten_leak = 0.0
	if mode == Mode.TEN or mode == Mode.REN:
		drain += technique_drain
		if stats.ten_stability < 1.0:
			ten_leak = (1.0 - stats.ten_stability) * stats.leak_rate * 0.5 * shroud_strain
			drain += ten_leak
	var before := reserve
	reserve = clampf(reserve + (regen - drain) * delta, 0.0, stats.reserve_max)
	net_flow = (reserve - before) / delta if delta > 0.0 else 0.0
	if drain > 0.0 and mode != Mode.DORMANT:
		_check_depletion()


## Spends a lump of aura at once (a Ko strike). Returns false if there wasn't
## enough; the reserve is emptied either way and the body gives out.
func spend(amount: float) -> bool:
	var enough := reserve >= amount
	reserve = maxf(0.0, reserve - amount)
	_check_depletion()
	return enough


func _check_depletion() -> void:
	if reserve <= 0.0 and not is_exhausted:
		exhaustion_left = stats.exhaustion_time
		set_mode(Mode.ZETSU)
		exhausted.emit()
