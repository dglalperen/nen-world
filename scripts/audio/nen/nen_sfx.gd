class_name NenSfx
extends RefCounted
## One-shot sounds of Nen and combat, by event name. Hooks in the techniques,
## combat and divination call `NenSfx.play(&"event", where)`; the mix (file
## set, bus, level, how far it carries) lives here in one table, so levels are
## balanced in one place.
##
## `where` is a Node3D (the sound follows it), a Vector3 (it stays there) or
## null (non-positional: the player's own body, stingers).
##
## Every play is recorded in `history` (and printed during autotest runs) with
## its real and game time, so scripted runs can check what played and when,
## even with Master muted.
##
## Assets: res://assets/audio/nen/<event>/ and res://assets/audio/combat/<event>/
## (one folder per event, every file in it a variant; see Sfx).

const NEN := "res://assets/audio/nen/"
const COMBAT := "res://assets/audio/combat/"

## event: [folder, bus, volume_db, pitch jitter, unit_size (m, full volume
## within it), max_distance (m)]
const EVENTS := {
	# Ten / Zetsu / leaking (non-positional: the player's own body)
	&"zetsu_close": [NEN + "zetsu_close", &"Nen", -7.0, 0.02, 4.0, 40.0],
	&"zetsu_open": [NEN + "zetsu_open", &"Nen", -9.0, 0.03, 4.0, 40.0],
	&"leak_start": [NEN + "leak_start", &"Nen", -10.0, 0.04, 4.0, 40.0],
	&"leak_gather": [NEN + "leak_gather", &"Nen", -10.0, 0.04, 4.0, 40.0],
	# Ren
	&"ren_burst": [NEN + "ren_burst", &"Nen", -1.0, 0.04, 6.0, 70.0],
	&"ren_release": [NEN + "ren_release", &"Nen", -10.0, 0.04, 4.0, 40.0],
	# The Ren flare: the burst's heavy thump of air (Surge's landing, pitched
	# per flare), layered under ren_burst by NenController.try_flare.
	&"ren_flare": [NEN + "surge_land", &"Nen", -3.0, 0.04, 6.0, 60.0],
	# Ren armour taking a light blow: a dull, dense knock.
	&"ren_absorb": [COMBAT + "hit_reinforced", &"Combat", -7.0, 0.05, 5.0, 40.0],
	# A body slammed into a wall.
	&"wall_splat": [COMBAT + "throw_land", &"Combat", -5.0, 0.05, 6.0, 50.0],
	&"exhaust": [NEN + "exhaust", &"Nen", -4.0, 0.0, 4.0, 40.0],
	&"recover": [NEN + "recover", &"Nen", -9.0, 0.0, 4.0, 40.0],
	# Gyo / En / Ko / Ryu
	&"gyo_on": [NEN + "gyo_on", &"Nen", -10.0, 0.03, 4.0, 30.0],
	&"gyo_off": [NEN + "gyo_off", &"Nen", -15.0, 0.03, 4.0, 30.0],
	&"gyo_reveal": [NEN + "gyo_reveal", &"Nen", -14.0, 0.05, 8.0, 45.0],
	&"en_open": [NEN + "en_open", &"Nen", -9.0, 0.03, 6.0, 40.0],
	&"en_ping": [NEN + "en_ping", &"Nen", -15.0, 0.06, 10.0, 40.0],
	&"en_ping_nen": [NEN + "en_ping_nen", &"Nen", -12.0, 0.04, 10.0, 40.0],
	&"ko_full": [NEN + "ko_full", &"Nen", -10.0, 0.03, 4.0, 30.0],
	&"ko_fizzle": [NEN + "ko_fizzle", &"Nen", -12.0, 0.04, 4.0, 30.0],
	&"ryu_whoosh": [NEN + "ryu_whoosh", &"Nen", -17.0, 0.08, 4.0, 25.0],
	# Strikes and impacts (in the world: the Combat bus, which Foresight slows)
	&"swish_jab": [COMBAT + "swish_jab", &"Nen", -11.0, 0.08, 4.0, 30.0],
	&"swish_cross": [COMBAT + "swish_cross", &"Nen", -9.0, 0.07, 4.0, 30.0],
	&"swish_ko": [COMBAT + "swish_ko", &"Nen", -4.0, 0.04, 5.0, 40.0],
	&"guard_up": [COMBAT + "guard_up", &"Nen", -14.0, 0.08, 4.0, 20.0],
	&"hit_normal": [COMBAT + "hit_normal", &"Combat", -4.0, 0.06, 5.0, 50.0],
	&"hit_weak": [COMBAT + "hit_weak", &"Combat", -2.0, 0.05, 5.0, 55.0],
	&"hit_reinforced": [COMBAT + "hit_reinforced", &"Combat", -4.0, 0.05, 5.0, 50.0],
	&"hit_blocked": [COMBAT + "hit_blocked", &"Combat", -5.0, 0.06, 5.0, 45.0],
	&"hit_taken": [COMBAT + "hit_taken", &"Combat", -4.0, 0.06, 5.0, 45.0],
	&"hit_wood": [COMBAT + "hit_wood", &"Combat", -5.0, 0.07, 5.0, 45.0],
	&"hit_tail": [COMBAT + "hit_tail", &"Combat", -8.0, 0.03, 5.0, 45.0],
	&"ko_impact": [COMBAT + "ko_impact", &"Combat", 0.0, 0.03, 8.0, 90.0],
	# Kicks, defence and grabs. A parry is a crisp ring of aura on aura, kept
	# under the hits; a guard breaking is a crunch and a burst; the throw's
	# landing is the heaviest body sound in the set.
	&"swish_kick": [COMBAT + "swish_kick", &"Nen", -10.0, 0.07, 4.0, 30.0],
	&"kick_land": [COMBAT + "kick_land", &"Combat", -6.0, 0.06, 5.0, 45.0],
	&"parry": [COMBAT + "parry", &"Combat", -7.0, 0.04, 5.0, 45.0],
	&"guard_break": [COMBAT + "guard_break", &"Combat", -4.0, 0.04, 6.0, 55.0],
	&"grab": [COMBAT + "grab", &"Combat", -9.0, 0.06, 4.0, 30.0],
	&"grab_break": [COMBAT + "grab_break", &"Combat", -8.0, 0.06, 4.0, 30.0],
	&"grab_throw": [COMBAT + "grab_throw", &"Nen", -9.0, 0.05, 4.0, 30.0],
	&"throw_land": [COMBAT + "throw_land", &"Combat", -4.0, 0.04, 6.0, 55.0],
	# Training dummy
	&"dummy_creak": [COMBAT + "dummy_creak", &"Combat", -14.0, 0.1, 3.0, 25.0],
	&"dummy_spring": [COMBAT + "dummy_spring", &"Combat", -12.0, 0.08, 3.0, 30.0],
	&"dummy_bump": [COMBAT + "dummy_bump", &"Combat", -9.0, 0.08, 3.0, 30.0],
	&"dummy_down": [COMBAT + "dummy_down", &"Combat", -8.0, 0.03, 4.0, 35.0],
	&"dummy_shift": [COMBAT + "dummy_shift", &"Combat", -24.0, 0.06, 2.0, 10.0],
	# Enhancement: Surge
	&"surge_on": [NEN + "surge_on", &"Nen", -4.0, 0.03, 5.0, 40.0],
	&"surge_off": [NEN + "surge_off", &"Nen", -12.0, 0.03, 4.0, 30.0],
	&"surge_land": [NEN + "surge_land", &"Nen", -2.0, 0.05, 6.0, 70.0],
	# Emission: Aura Shot
	&"shot_release": [NEN + "shot_release", &"Nen", -3.0, 0.04, 5.0, 50.0],
	&"shot_splash": [NEN + "shot_splash", &"Nen", -2.0, 0.06, 6.0, 80.0],
	&"shot_fizzle": [NEN + "shot_fizzle", &"Nen", -10.0, 0.06, 4.0, 35.0],
	# Specialization: Foresight (the player's own state: stays clear)
	&"foresight_in": [NEN + "foresight_in", &"Nen", -5.0, 0.0, 4.0, 30.0],
	&"foresight_out": [NEN + "foresight_out", &"Nen", -8.0, 0.0, 4.0, 30.0],
	# Transmutation: Cling
	&"cling_attach": [NEN + "cling_attach", &"Nen", -7.0, 0.07, 4.0, 30.0],
	&"cling_plant": [NEN + "cling_plant", &"Nen", -15.0, 0.1, 3.0, 20.0],
	&"cling_peel": [NEN + "cling_peel", &"Nen", -15.0, 0.1, 3.0, 20.0],
	&"cling_snap": [NEN + "cling_snap", &"Nen", -18.0, 0.12, 3.0, 15.0],
	&"cling_jump": [NEN + "cling_jump", &"Nen", -6.0, 0.06, 4.0, 30.0],
	&"cling_release": [NEN + "cling_release", &"Nen", -12.0, 0.08, 3.0, 20.0],
	# Conjuration: Condensed Slab
	&"slab_condense": [NEN + "slab_condense", &"Nen", -6.0, 0.04, 5.0, 40.0],
	&"slab_set": [NEN + "slab_set", &"Nen", -5.0, 0.05, 5.0, 45.0],
	&"slab_falter": [NEN + "slab_falter", &"Nen", -16.0, 0.08, 3.0, 25.0],
	&"slab_dissolve": [NEN + "slab_dissolve", &"Nen", -9.0, 0.05, 4.0, 35.0],
	&"slab_dissolve_fast": [NEN + "slab_dissolve_fast", &"Nen", -9.0, 0.05, 4.0, 35.0],
	# Manipulation: Puppet Line
	&"puppet_cast": [NEN + "puppet_cast", &"Nen", -12.0, 0.06, 4.0, 25.0],
	&"puppet_latch": [NEN + "puppet_latch", &"Nen", -10.0, 0.05, 5.0, 30.0],
	&"puppet_throw": [NEN + "puppet_throw", &"Nen", -6.0, 0.06, 5.0, 35.0],
	&"puppet_release": [NEN + "puppet_release", &"Nen", -14.0, 0.06, 4.0, 20.0],
	# Water divination and the calligraphy
	&"div_drip": [NEN + "div_drip", &"Nen", -14.0, 0.12, 1.5, 12.0],
	&"div_spill": [NEN + "div_spill", &"Nen", -8.0, 0.0, 1.5, 15.0],
	&"div_taste": [NEN + "div_taste", &"Nen", -12.0, 0.04, 1.5, 10.0],
	&"div_shimmer": [NEN + "div_shimmer", &"Nen", -10.0, 0.0, 1.5, 12.0],
	&"div_dye": [NEN + "div_dye", &"Nen", -9.0, 0.0, 1.5, 12.0],
	&"div_crystals": [NEN + "div_crystals", &"Nen", -8.0, 0.0, 1.5, 12.0],
	&"div_leaf": [NEN + "div_leaf", &"Nen", -9.0, 0.0, 1.5, 12.0],
	&"div_orb_lift": [NEN + "div_orb_lift", &"Nen", -8.0, 0.0, 1.5, 12.0],
	&"div_settle": [NEN + "div_settle", &"Nen", -11.0, 0.03, 1.5, 12.0],
	&"cal_unroll": [NEN + "cal_unroll", &"UI", -10.0, 0.03, 1.0, 1.0],
	&"cal_brush": [NEN + "cal_brush", &"UI", -7.0, 0.06, 1.0, 1.0],
	&"cal_seal": [NEN + "cal_seal", &"UI", -8.0, 0.03, 1.0, 1.0],
}

## Big moments duck the world's buses for a beat (depth 0..1, see HatsuSfx.duck).
const DUCKS := {&"ren_burst": 0.6, &"ren_flare": 0.5, &"ko_impact": 0.8, &"surge_land": 0.35, &"exhaust": 0.5,
	&"guard_break": 0.4, &"throw_land": 0.3}

## How long the impact pitch dips under a hit-stop (real seconds), and how far.
const HIT_STOP_DIP_TIME := 0.16
const HIT_STOP_DIP := 0.88
const HIT_STOP_KEY := &"hit_stop"

## Print every play (scripted runs set this; in play it stays quiet).
static var log_enabled := false
## Recent plays: {id, msec, game (s), where (Vector3 or null), db, pitch}.
static var history: Array[Dictionary] = []
const HISTORY_MAX := 512
static var _game_time := 0.0


## Plays event `id` at `where` (Node3D / Vector3 / null), `volume_offset` dB
## louder or quieter than its table level and at `pitch`.
static func play(id: StringName, where: Variant = null, volume_offset := 0.0, pitch := 1.0) -> Node:
	var entry: Array = EVENTS.get(id, [])
	var sfx := _sfx()
	if entry.is_empty() or sfx == null:
		push_warning("NenSfx: unknown event %s" % id)
		return null
	var db: float = entry[2] + volume_offset
	var player: Node = null
	if where is Node3D and is_instance_valid(where):
		player = sfx.play_on(entry[0], where, entry[1], db, pitch, entry[3], entry[4], entry[5])
	elif where is Vector3:
		player = sfx.play_at(entry[0], where, entry[1], db, pitch, entry[3], entry[4], entry[5])
	else:
		player = sfx.play_2d(entry[0], entry[1], db, pitch, entry[3])
	_record(id, where, db, pitch, player != null)
	if player != null and DUCKS.has(id):
		HatsuSfx.duck(float(DUCKS[id]) * clampf(db_to_linear(volume_offset), 0.3, 1.0))
	return player


## dB for a 0..1 strength over a range (`range_db` quieter at 0).
static func strength_db(strength: float, range_db := 10.0) -> float:
	return -range_db * (1.0 - clampf(strength, 0.0, 1.0))


## A blow landed (fist, thrown object): the impact is chosen by how the
## defended spot read (thin, normal, reinforced, blocked), a Ko by its charge.
## `power` 0..1 is how hard it landed (PlayerCombat's feedback scale). While a
## hit-stop is on, the impact's pitch dips and recovers and a low tail hangs
## under the freeze.
static func strike_landed(strike: Strike, result: DamageModel.Result, power: float) -> void:
	var at := strike.point
	var p := clampf(power, 0.0, 1.0)
	var id := &"hit_wood"
	var pitch := 1.06 - 0.14 * p
	if result:
		if result.blocked:
			id = &"hit_blocked"
		else:
			match result.verdict:
				DamageModel.Verdict.WEAK_SPOT: id = &"hit_weak"
				DamageModel.Verdict.REINFORCED: id = &"hit_reinforced"
				_: id = &"hit_normal"
	var main: Node
	if strike.ko_charge > 0.0:
		main = play(&"ko_impact", at, strength_db(strike.ko_charge, 9.0), 1.08 - 0.12 * strike.ko_charge)
		play(id, at, -5.0, pitch * 0.9)
		if strike.kind == &"kick" or (strike.move and strike.move.is_kick):
			# A Ko kick: the shin's heavy slap under the burst, lower than a fist's.
			play(&"kick_land", at, strength_db(strike.ko_charge, 6.0) - 1.0, 0.82 - 0.08 * strike.ko_charge)
	else:
		# Most blows land at 0.1..0.3 power: a square root keeps a jab audible
		# while a reinforced cross into a thin spot still stands out.
		main = play(id, at, strength_db(sqrt(p), 9.0), pitch)
	_hit_stop_emphasis(main, at, p if strike.ko_charge <= 0.0 else 1.0)


## The Aura Shot landing: `size` 0..1 (how much of the ball arrived).
static func shot_landed(point: Vector3, size: float, on_target: bool) -> void:
	var s := clampf(size, 0.0, 1.0)
	var main := play(&"shot_splash", point, strength_db(s, 10.0) + (0.0 if on_target else -2.0), 1.12 - 0.22 * s)
	if on_target:
		_hit_stop_emphasis(main, point, s)


## A ball left the palms: the thrust, and a flight voice that rides along.
static func shot_fired(shot: Node3D, force: float) -> void:
	play(&"shot_release", shot.global_position, strength_db(force, 9.0), 1.1 - 0.18 * force)
	ShotAudio.attach(shot, force)


static func _hit_stop_emphasis(main: Node, at: Vector3, power: float) -> void:
	if not TimeScaleCoordinator.has_request(HIT_STOP_KEY):
		return
	if main is AudioStreamPlayer3D:
		var target: float = main.pitch_scale
		main.pitch_scale = target * HIT_STOP_DIP
		var tween := main.create_tween()
		tween.set_ignore_time_scale(true)
		tween.tween_property(main, "pitch_scale", target, HIT_STOP_DIP_TIME).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	if power > 0.3:
		play(&"hit_tail", at, strength_db(power, 8.0), 1.1 - 0.25 * power)


## Game seconds (advanced by NenAudio), for logs that line up with visuals.
static func tick(delta: float) -> void:
	_game_time += delta


static func game_time() -> float:
	return _game_time


## Plays of `id` recorded since `since_msec` (all of them with -1).
static func count(id: StringName, since_msec := -1) -> int:
	var n := 0
	for e in history:
		if e.id == id and e.msec >= since_msec:
			n += 1
	return n


static func last(id: StringName) -> Dictionary:
	for i in range(history.size() - 1, -1, -1):
		if history[i].id == id:
			return history[i]
	return {}


static func _record(id: StringName, where: Variant, db: float, pitch: float, played: bool) -> void:
	var pos: Variant = null
	if where is Node3D and is_instance_valid(where):
		pos = (where as Node3D).global_position
	elif where is Vector3:
		pos = where
	var entry := {"id": id, "msec": Time.get_ticks_msec(), "game": _game_time, "where": pos, "db": db,
		"pitch": pitch, "played": played, "frame": Engine.get_process_frames()}
	history.append(entry)
	if history.size() > HISTORY_MAX:
		history.pop_front()
	if log_enabled:
		print("[nen_audio] t=%.3f game=%.3f f=%d %s db=%.1f pitch=%.2f%s%s" % [entry.msec * 0.001, _game_time,
			entry.frame, id, db, pitch, (" at=(%.1f, %.1f, %.1f)" % [pos.x, pos.y, pos.z]) if pos != null else " 2d",
			"" if played else " (skipped)"])


## The play log is for audio runs: an autotest naming an audio suite
## (--suite=audio_*) or asking for it (--audio-log). Elsewhere it would print a
## line per sound, every frame of a fight.
static func verbose_requested() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg == "--audio-log":
			return true
		if arg.begins_with("--suite=") and "audio" in arg:
			return true
	return false


static func _sfx() -> Node:
	var loop := Engine.get_main_loop() as SceneTree
	return loop.root.get_node_or_null(^"Sfx") if loop else null
