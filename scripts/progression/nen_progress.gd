class_name NenProgress
extends RefCounted
## What a Nen user has learned, and how far they have grown. Pure logic: no
## nodes, no input. The NenController asks it what is unlocked and derives
## the live NenStats from it; gameplay reports training to it.
##
## Power is three qualities, not one level (canon: raw power rarely decides
## a fight, control and information do):
##   QUANTITY  how much aura is held          reserve_max, regen
##   OUTPUT    how much can be pushed at once ren_ceiling, ren_charge_rate, ren_cost
##   CONTROL   how precisely and fast it moves flare_rate, settle_rate, ryu_*, gyo, en, ko_charge_rate
## Each grows from training near the user's limit, with diminishing returns
## (soft caps), and training tires: gains fall off within a session and come
## back after rest (sleep, or meditating in Zetsu).
##
## Techniques start locked and open one by one (a mentor's trial, or a
## first success); each also has a proficiency 0..1 that changes how it
## behaves (a novice's Gyo is slow and faint, a master's instant and crisp).
##
## SANDBOX mode (free training, and every scripted test) is everything
## unlocked at the base stats: exactly the game as it was before progression.
##
## Growth model
## - A quality's level is 1 - exp(-experience / SOFT_CAP[q]): early training
##   moves it fast, late training slowly. Derived stats run from a novice
##   value at level 0 to a master value at level 1; the NenStats defaults (the
##   sandbox) sit around level 0.5-0.6, a seasoned user.
## - train() turns strain into experience. Strain below STRAIN_FLOOR teaches
##   nothing; above it the gain grows with the square of how close to the
##   limit it was. Fatigue scales every gain by (1 - fatigue) and rises with
##   effort, so a session tapers off; rest() brings it back.
## - Proficiency climbs toward 1 the same way (each step a share of what is
##   left), per technique.

signal technique_unlocked(technique: int)
signal proficiency_changed(technique: int, value: float)
signal quality_grew(quality: int, value: float)
signal awakened_changed(awakened: bool)
## A move of the user's own Hatsu grew (`key`: move_key()) / crossed a
## mastery milestone (index into HatsuParts.MASTERY_MILESTONES).
signal move_mastery_changed(key: String, value: float)
signal move_milestone(key: String, milestone: int)

enum Technique { TEN, ZETSU, REN, KEN, GYO, IN, SHU, EN, RYU, KO, HATSU }
enum Quality { QUANTITY, OUTPUT, CONTROL }
## How the nodes were opened (canon: slowly by meditation, or forced open
## by someone else's aura).
enum Awakening { NONE, SLOW, FORCED }

const TECHNIQUE_NAMES := ["Ten", "Zetsu", "Ren", "Ken", "Gyo", "In", "Shu", "En", "Ryu", "Ko", "Hatsu"]
const TECHNIQUE_KANJI := ["纏", "絶", "練", "堅", "凝", "隠", "周", "円", "流", "硬", "発"]
const QUALITY_NAMES := ["Quantity", "Output", "Control"]
const QUALITY_KANJI := ["量", "出", "制"]
## One line per technique, for the journal.
const TECHNIQUE_LINES := [
	"Hold the aura around the body instead of letting it drift away.",
	"Close every node: the shroud vanishes, the body hides and recovers.",
	"Push more aura out than the body normally makes.",
	"Hold Ren steady around the whole body, as a guard.",
	"Gather aura in the eyes to see aura that is hidden.",
	"Hide your own aura from sight, even while it works.",
	"Extend the shroud into a held object.",
	"Spread the shroud into a sphere and feel what it touches.",
	"Move aura around the body as a fight demands.",
	"Everything into one point: devastating there, bare elsewhere.",
	"Your own ability, born of your type.",
]
## Techniques that must be unlocked before a technique can be (canon order).
const PREREQUISITES := {
	Technique.TEN: [],
	Technique.ZETSU: [Technique.TEN],
	Technique.REN: [Technique.TEN],
	Technique.KEN: [Technique.REN],
	Technique.GYO: [Technique.TEN, Technique.REN],
	Technique.IN: [Technique.ZETSU, Technique.GYO],
	Technique.SHU: [Technique.TEN],
	Technique.EN: [Technique.TEN, Technique.REN],
	Technique.RYU: [Technique.GYO, Technique.KEN],
	Technique.KO: [Technique.TEN, Technique.ZETSU, Technique.REN, Technique.GYO],
	Technique.HATSU: [Technique.REN],
}

## Experience that brings a quality to ~63 % of its range (1 - 1/e).
const SOFT_CAP := {Quality.QUANTITY: 240.0, Quality.OUTPUT: 220.0, Quality.CONTROL: 300.0}
## Experience per second of training at full strain while fresh.
const XP_RATE := 1.0
## Strain below this teaches nothing (repetition without effort).
const STRAIN_FLOOR := 0.3
## Proficiency gained per second at full strain while fresh, as a share of
## what is left to learn (a technique learnt at 0.05 reaches 0.5 after
## ~70 s of hard, fresh practice and 0.9 after ~5 min).
const PROFICIENCY_RATE := 0.009
## Proficiency a technique starts at when unlocked.
const UNLOCK_PROFICIENCY := 0.05
## Fatigue per second of full-strain training (spent after ~100 s of it).
const FATIGUE_RATE := 0.01
## Fatigue recovered per second of rest at depth 1 (Zetsu meditation: ~30 s
## from spent to fresh). Plain time passing is rest at a shallow depth.
const REST_RATE := 0.033
## Techniques that rest the body while they are trained (no fatigue).
const RESTFUL := [Technique.ZETSU]
## Starting experience from how the nodes were opened.
const AWAKENING_GRANT := {
	Awakening.SLOW: {Quality.QUANTITY: 0.0, Quality.OUTPUT: 0.0, Quality.CONTROL: 60.0},
	Awakening.FORCED: {Quality.QUANTITY: 85.0, Quality.OUTPUT: 25.0, Quality.CONTROL: 0.0},
}

var sandbox := true
var awakening := Awakening.NONE
## Technique -> true once learned.
var unlocked := {}
## Technique -> 0..1.
var proficiency := {}
## Quality -> accumulated training (unbounded; the stats saturate).
var experience := {Quality.QUANTITY: 0.0, Quality.OUTPUT: 0.0, Quality.CONTROL: 0.0}
## 0 = fresh, 1 = spent: scales training gains down.
var fatigue := 0.0
## The user's own Hatsu (HatsuDesign.to_dict()), {} until one is made.
var hatsu_design := {}
## Memory capacity scarred for good by rewriting a Hatsu (story mode).
var hatsu_scar := 0.0
## Mastery of each move of the user's own (composed) Hatsu: move_key() ->
## 0..1. See "Move mastery" below.
var hatsu_mastery := {}
## Last whole percent reported per quality / technique (signals fire on change).
var _reported_level := {}
var _reported_skill := {}


## A fresh, unawakened apprentice (story mode).
static func apprentice() -> NenProgress:
	var progress := NenProgress.new()
	progress.sandbox = false
	return progress


var awakened: bool:
	get: return sandbox or awakening != Awakening.NONE


func is_unlocked(technique: int) -> bool:
	return sandbox or unlocked.get(technique, false)


## True if every prerequisite of `technique` is unlocked.
func can_learn(technique: int) -> bool:
	for required: int in PREREQUISITES[technique]:
		if not is_unlocked(required):
			return false
	return awakened


## Prerequisites of `technique` that are still locked.
func missing_prerequisites(technique: int) -> Array[int]:
	var missing: Array[int] = []
	for required: int in PREREQUISITES[technique]:
		if not is_unlocked(required):
			missing.append(required)
	return missing


## Opens `technique` at a low proficiency. Refused (returns false) while its
## prerequisites are locked or the nodes are still closed; true if it is
## unlocked afterwards (also when it already was).
func unlock(technique: int) -> bool:
	if unlocked.get(technique, false):
		return true
	if not can_learn(technique):
		push_warning("NenProgress: %s can't be learned yet (needs %s)" % [
			TECHNIQUE_NAMES[technique], ", ".join(missing_prerequisites(technique).map(
				func(t: int) -> String: return TECHNIQUE_NAMES[t]))])
		return false
	unlocked[technique] = true
	proficiency[technique] = maxf(proficiency.get(technique, 0.0), UNLOCK_PROFICIENCY)
	_reported_skill[technique] = _percent(proficiency[technique])
	technique_unlocked.emit(technique)
	return true


## 0..1 skill with `technique` (1 in sandbox mode, 0 while locked).
func skill(technique: int) -> float:
	if sandbox:
		return 1.0
	if not unlocked.get(technique, false):
		return 0.0
	return float(proficiency.get(technique, 0.0))


## 0..1 level of a quality (soft-capped experience). Sandbox reads 0: it uses
## the base stats, not a level (see `derive_stats`).
func level(quality: int) -> float:
	return 1.0 - exp(-float(experience.get(quality, 0.0)) / SOFT_CAP[quality])


## Opens the nodes. The first awakening sets the starting qualities: a slow
## awakening (meditation) gives better control, a forced one (someone else's
## aura) more quantity and output but sloppy control and a gushing leak
## until Ten is found.
func awaken(path: int) -> void:
	var first := awakening == Awakening.NONE and path != Awakening.NONE
	awakening = path as Awakening
	if first and AWAKENING_GRANT.has(path):
		var grant: Dictionary = AWAKENING_GRANT[path]
		for quality: int in grant:
			experience[quality] = float(experience.get(quality, 0.0)) + grant[quality]
			_reported_level[quality] = _percent(level(quality))
	awakened_changed.emit(awakened)


## Reports training. `technique` is the one practised (-1 for none),
## `quality` the quality it strains (-1 for none), `strain` how close to the
## limit it was (0..1, near 1 = at the limit), `seconds` how long. Returns the
## experience gained (0 in sandbox, while unawakened, or below the strain floor).
## `tiring` false leaves fatigue alone: for a caller that reports several
## sides of one effort in the same moment and tires the body once (tire()).
func train(technique: int, quality: int, strain: float, seconds: float, tiring := true) -> float:
	if sandbox or not awakened or seconds <= 0.0:
		return 0.0
	var effort := strain_effect(strain)
	if effort <= 0.0:
		return 0.0
	var freshness := 1.0 - fatigue
	var gain := 0.0
	if quality >= 0 and SOFT_CAP.has(quality):
		gain = XP_RATE * effort * seconds * freshness
		experience[quality] = float(experience.get(quality, 0.0)) + gain
		var percent := _percent(level(quality))
		if percent > int(_reported_level.get(quality, -1)):
			_reported_level[quality] = percent
			quality_grew.emit(quality, level(quality))
	if technique >= 0 and unlocked.get(technique, false):
		var p: float = proficiency.get(technique, 0.0)
		p += (1.0 - p) * (1.0 - exp(-PROFICIENCY_RATE * effort * seconds * freshness))
		proficiency[technique] = minf(p, 1.0)
		var percent := _percent(p)
		if percent > int(_reported_skill.get(technique, -1)):
			_reported_skill[technique] = percent
			proficiency_changed.emit(technique, p)
	if tiring and technique not in RESTFUL:
		tire(strain, seconds)
	return gain


## Adds the fatigue of `seconds` of effort at `strain` (see train()).
func tire(strain: float, seconds: float) -> void:
	if sandbox or not awakened:
		return
	fatigue = minf(1.0, fatigue + FATIGUE_RATE * strain_effect(strain) * seconds)


## 0..1 how much a given strain teaches: nothing below STRAIN_FLOOR, rising
## with the square of the distance into the limit above it.
static func strain_effect(strain: float) -> float:
	var t := clampf((strain - STRAIN_FLOOR) / (1.0 - STRAIN_FLOOR), 0.0, 1.0)
	return t * t


## Rest (sleep, Zetsu meditation): fatigue recovers. `depth` 1 is meditating
## in Zetsu; ordinary time passing is a shallow rest (~0.1).
func rest(seconds: float, depth := 1.0) -> void:
	if seconds <= 0.0 or depth <= 0.0:
		return
	fatigue = maxf(0.0, fatigue - REST_RATE * depth * seconds)


## The live stats: `base` grown by experience. Sandbox mode returns `base`
## unchanged (as a copy). Never modifies `base`.
##
## Story mode: each stat runs from a novice value (level 0) to a master value
## (level 1) as a multiple of `base`. Technique stats blend the technique's
## proficiency with CONTROL; a locked technique counts as proficiency 0.
func derive_stats(base: NenStats) -> NenStats:
	var stats := base.duplicate() as NenStats
	if sandbox:
		return stats
	var q := level(Quality.QUANTITY)
	var o := level(Quality.OUTPUT)
	var c := level(Quality.CONTROL)
	# Forced awakening: the flood of aura makes control sloppy until trained.
	var sloppy := lerpf(0.75, 1.0, c) if awakening == Awakening.FORCED else 1.0
	# Slow awakening: less aura to begin with, until trained.
	var slight := lerpf(0.85, 1.0, q) if awakening == Awakening.SLOW else 1.0

	stats.reserve_max = base.reserve_max * lerpf(0.45, 2.2, q) * slight
	stats.regen = base.regen * lerpf(0.55, 2.0, q)

	var ten := 0.7 * skill(Technique.TEN) + 0.3 * c
	stats.ten_upkeep = base.ten_upkeep * lerpf(2.0, 0.6, ten)
	stats.ten_stability = clampf(lerpf(0.2, 1.0, pow(ten, 0.8)) * sloppy, 0.0, base.ten_stability)
	if is_unlocked(Technique.TEN):
		stats.leak_rate = base.leak_rate * lerpf(1.2, 0.8, c)
	else:
		# Open nodes and no Ten: a forced awakening gushes like steam; a slow
		# one seeps.
		var forced := awakening == Awakening.FORCED
		stats.leak_rate = base.leak_rate * (1.6 if forced else 0.6)
		stats.leak_intensity = base.leak_intensity * (2.0 if forced else 0.8)

	var ren := skill(Technique.REN)
	stats.ren_ceiling = 1.0 + (base.ren_ceiling - 1.0) * lerpf(0.24, 1.6, o)
	stats.ren_charge_rate = base.ren_charge_rate * lerpf(0.35, 1.5, 0.6 * o + 0.4 * ren)
	var ken := skill(Technique.KEN)
	stats.ren_cost = base.ren_cost * lerpf(1.7, 0.7, 0.5 * o + 0.5 * c) * lerpf(1.0, 0.85, ken)

	stats.flare_rate = base.flare_rate * lerpf(0.35, 1.4, c) * sloppy
	stats.settle_rate = base.settle_rate * lerpf(0.4, 1.4, c) * sloppy
	var zetsu := skill(Technique.ZETSU)
	stats.zetsu_rate = base.zetsu_rate * lerpf(0.3, 1.6, zetsu)
	stats.zetsu_regen_multiplier = base.zetsu_regen_multiplier * lerpf(0.6, 1.3, zetsu)
	stats.exhaustion_time = base.exhaustion_time * lerpf(1.6, 0.6, 0.5 * q + 0.5 * c)

	var ryu := 0.6 * skill(Technique.RYU) + 0.4 * c
	stats.ryu_flow_rate = base.ryu_flow_rate * lerpf(0.3, 1.5, ryu) * sloppy
	stats.ryu_max_focus = minf(base.ryu_max_focus * lerpf(0.45, 1.3, ryu), 0.8)
	stats.ryu_cost = base.ryu_cost * lerpf(1.8, 0.6, ryu)

	var ko := 0.65 * skill(Technique.KO) + 0.35 * c
	stats.ko_charge_rate = base.ko_charge_rate * lerpf(0.3, 1.4, ko) * sloppy
	stats.ko_charge_cost = base.ko_charge_cost * lerpf(1.6, 0.7, ko)
	stats.ko_strike_cost = base.ko_strike_cost * lerpf(1.3, 0.8, ko)
	stats.ko_spill = lerpf(0.85, 0.0, smoothstep(0.0, 0.8, ko))

	var gyo := 0.7 * skill(Technique.GYO) + 0.3 * c
	var eye_rate := base.gyo_flow_rate if base.gyo_flow_rate > 0.0 else base.ryu_flow_rate
	stats.gyo_flow_rate = eye_rate * lerpf(0.5, 1.6, gyo)
	stats.gyo_ramp_time = lerpf(0.75, 0.0, smoothstep(0.0, 0.85, gyo))
	stats.gyo_clarity = lerpf(0.58, 1.0, pow(gyo, 0.8))
	stats.gyo_cost = base.gyo_cost * lerpf(2.0, 0.6, gyo)

	var en := 0.75 * skill(Technique.EN) + 0.25 * c
	stats.en_max_radius = lerpf(2.5, 18.0, pow(en, 1.25))
	stats.en_expand_rate = base.en_expand_rate * lerpf(0.45, 1.6, en)
	stats.en_cost = base.en_cost * lerpf(2.0, 0.6, en)
	stats.en_cost_per_m2 = base.en_cost_per_m2 * lerpf(2.5, 0.5, en)
	stats.en_steadiness = lerpf(0.25, 1.0, smoothstep(0.0, 0.8, en))

	# Ken: endurance is the skill (a novice holds it for seconds, a master for
	# minutes: ~5 s to ~5 min here, the canon ratio scaled down); how much
	# it holds is output, how cheaply it holds is quantity.
	var ken_mix := 0.6 * ken + 0.25 * q + 0.15 * o
	stats.ken_endurance = base.ken_endurance * lerpf(0.13, 5.0, pow(ken_mix, 2.2))
	stats.ken_output = clampf(base.ken_output * lerpf(0.55, 1.35, 0.5 * o + 0.5 * ken), 0.1, 0.95)
	stats.ken_cost = base.ken_cost * lerpf(1.8, 0.55, 0.5 * ken + 0.5 * q)
	stats.ken_recovery = base.ken_recovery * lerpf(0.8, 0.4, 0.5 * ken + 0.5 * q)

	# In: a novice's In settles slowly and leaves a thin shroud showing.
	var veil := 0.75 * skill(Technique.IN) + 0.25 * c
	stats.in_strength_max = clampf(lerpf(0.45, 1.05, pow(veil, 0.7)), 0.0, 1.0)
	stats.in_settle_time = base.in_settle_time * lerpf(3.2, 0.4, veil)
	stats.in_cost = base.in_cost * lerpf(2.0, 0.5, veil)

	# Shu: a novice's coat is thin and slow to cover the object.
	var shu := 0.7 * skill(Technique.SHU) + 0.3 * c
	stats.shu_density = base.shu_density * lerpf(0.45, 1.4, shu)
	stats.shu_coat_time = base.shu_coat_time * lerpf(3.0, 0.45, shu)
	stats.shu_cost = base.shu_cost * lerpf(2.0, 0.6, shu)
	return stats


# --- Move mastery (round 3) -----------------------------------------------------
# Every move of the user's own Hatsu has its own mastery, 0..1, grown by
# meaningful use and saved: a contact that matters (a person reached, not a
# prop or thin air), used under pressure (just struck, wounded), near the
# limit (aura running low, a full charge). It goes through the same strain
# model as everything else (strain_effect: repetition without effort teaches
# nothing; fatigue tapers a session), at MASTERY_RATE. HatsuParts says what
# mastery does (MASTERY_ASPECTS, refined_move).
#
# Story mode: a freshly written move starts clumsy (MASTERY_START).
# Free training (sandbox): every move starts as written (HatsuParts.
# MASTERY_BASE, exactly the numbers it had before mastery existed) and
# never reads below that; use can still refine it past, so mastery can be
# seen and tried in free training. Nothing there is punished or scarred.
#
# Rewriting the Hatsu (carry_mastery): what is kept of a move depends on how
# much of it survives: the same move under another name keeps everything;
# the same carrier with the same effects (another property or trigger)
# MASTERY_CARRY.same_effects of what was learned above the start; the same
# carrier MASTERY_CARRY.same_carrier; a move sharing an effect and the way it
# reaches MASTERY_CARRY.kindred; anything else starts over. Moves no longer
# in the design are forgotten.

## Mastery gained per second of fully strained, fresh use, as a share of
## what is left (one-off contacts count CONTACT_SECONDS). Hard bouts against
## Tsumugi (~20 contacts at strain 0.7-0.9) take a fresh move to "adept" in
## ~4 bouts, "skilled" in ~9, "mastered" in ~20; plinking a dummy, ten
## times as long.
const MASTERY_RATE := 0.016
const MASTERY_START := 0.15
const MASTERY_CARRY := {"same_effects": 0.75, "same_carrier": 0.45, "kindred": 0.2}


## The key a move's mastery is kept under: what it is, not what it is called.
static func move_key(move: Dictionary) -> String:
	var effects: Array[String] = []
	for e in HatsuParts.effects_of(move):
		effects.append(String(e.get("id", "")))
	effects.sort()
	return "%s|%s|%s|%s" % [HatsuParts.carrier_of(move), HatsuParts.property_of(move), HatsuParts.trigger_of(move), ",".join(effects)]


## 0..1 how well the user knows `move` (see above).
func move_mastery(move: Dictionary) -> float:
	var key := move_key(move)
	if sandbox:
		return maxf(HatsuParts.MASTERY_BASE, float(hatsu_mastery.get(key, 0.0)))
	return float(hatsu_mastery.get(key, MASTERY_START))


## Reports a use of `move`: `strain` 0..1 how much it mattered and how near
## the limit (as train()), `seconds` how long. Returns the mastery gained.
## Tiring is the caller's (it reports through NenController, which tires
## the body once per effort).
func train_move(move: Dictionary, strain: float, seconds: float) -> float:
	if not awakened or seconds <= 0.0 or move.is_empty():
		return 0.0
	var effort := strain_effect(strain)
	if effort <= 0.0:
		return 0.0
	var key := move_key(move)
	var before := move_mastery(move)
	var freshness := 1.0 - fatigue
	var after := minf(1.0, before + (1.0 - before) * (1.0 - exp(-MASTERY_RATE * effort * seconds * freshness)))
	hatsu_mastery[key] = after
	var step_before := HatsuParts.mastery_milestone(before)
	var step_after := HatsuParts.mastery_milestone(after)
	if _percent(after) > _percent(before):
		move_mastery_changed.emit(key, after)
	if step_after > step_before:
		move_milestone.emit(key, step_after)
	return after - before


## Sets a move's mastery outright (tests, the mentor, debug).
func set_move_mastery(move: Dictionary, value: float) -> void:
	hatsu_mastery[move_key(move)] = clampf(value, 0.0, 1.0)


## A rewrite: `new_moves` replace `old_moves`; each new move keeps what
## survives of the old ones (see above), the rest is forgotten.
func carry_mastery(old_moves: Array, new_moves: Array) -> void:
	var start := HatsuParts.MASTERY_BASE if sandbox else MASTERY_START
	var kept := {}
	for move: Dictionary in new_moves:
		var key := move_key(move)
		if hatsu_mastery.has(key):
			kept[key] = hatsu_mastery[key]
			continue
		var best := start
		for old: Dictionary in old_moves:
			var learned := float(hatsu_mastery.get(move_key(old), start)) - start
			if learned <= 0.0:
				continue
			best = maxf(best, start + learned * _carry_share(old, move))
		if best > start:
			kept[key] = best
	hatsu_mastery = kept


static func _carry_share(old: Dictionary, new: Dictionary) -> float:
	var same_carrier := HatsuParts.carrier_of(old) == HatsuParts.carrier_of(new)
	var old_effects := {}
	for e in HatsuParts.effects_of(old):
		old_effects[StringName(e.get("id", &""))] = true
	var shared := 0
	var new_count := 0
	for e in HatsuParts.effects_of(new):
		new_count += 1
		if old_effects.has(StringName(e.get("id", &""))):
			shared += 1
	if same_carrier and shared == new_count and shared == old_effects.size():
		return MASTERY_CARRY.same_effects
	if same_carrier:
		return MASTERY_CARRY.same_carrier
	if shared > 0 and HatsuParts.reach(HatsuParts.carrier_of(old)) == HatsuParts.reach(HatsuParts.carrier_of(new)):
		return MASTERY_CARRY.kindred
	return 0.0


func to_dict() -> Dictionary:
	return {
		"sandbox": sandbox, "awakening": awakening, "unlocked": unlocked.keys(),
		"proficiency": proficiency, "experience": experience, "fatigue": fatigue,
		"hatsu_design": hatsu_design, "hatsu_scar": hatsu_scar, "hatsu_mastery": hatsu_mastery,
	}


static func from_dict(data: Dictionary) -> NenProgress:
	var progress := NenProgress.new()
	progress.sandbox = data.get("sandbox", true)
	progress.awakening = int(data.get("awakening", Awakening.NONE)) as Awakening
	for technique in data.get("unlocked", []):
		progress.unlocked[int(technique)] = true
	for technique in data.get("proficiency", {}):
		progress.proficiency[int(technique)] = float(data.proficiency[technique])
	for quality in data.get("experience", {}):
		progress.experience[int(quality)] = float(data.experience[quality])
	progress.fatigue = float(data.get("fatigue", 0.0))
	progress.hatsu_design = data.get("hatsu_design", {})
	progress.hatsu_scar = float(data.get("hatsu_scar", 0.0))
	var mastery: Variant = data.get("hatsu_mastery", {})
	if mastery is Dictionary:
		for key: Variant in mastery:
			progress.hatsu_mastery[str(key)] = clampf(float(mastery[key]), 0.0, 1.0)
	for quality: int in progress.experience:
		progress._reported_level[quality] = _percent(progress.level(quality))
	for technique: int in progress.proficiency:
		progress._reported_skill[technique] = _percent(progress.proficiency[technique])
	return progress


static func _percent(value: float) -> int:
	return floori(value * 100.0 + 0.0001)
