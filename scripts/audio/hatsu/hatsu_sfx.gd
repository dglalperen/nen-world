class_name HatsuSfx
extends RefCounted
## The sounds of composed Hatsu, by part: carriers, properties and effects.
## Carriers and effects call a few helpers; the mix (file set, bus, level,
## how far it carries) lives in the tables here, like NenSfx's.
##
## Palette (assets from tools/audio/gen_hatsu.py, res://assets/audio/hatsu/):
## - A carrier has a lifecycle: `form` (taking shape), phases of its own
##   (`open`, `throw`, `latch`, `yank`, `snap`, `set`, `trip`), `contact`
##   (reaching something), `end` (letting go), and sustained loops (`loop`,
##   `fly`) that hum in 3D while it lasts. Built from breath, pressure and
##   displaced air: white aura, not sci-fi.
## - A property colours every carrier: a layer on form-like phases and on
##   contacts, and a texture under its loops. Elastic stretches and twangs,
##   adhesive is tacky and wet, edged rings thin and metallic, electric
##   crackles, heavy thuds and rumbles, mist is nearly silent.
## - An effect has an onset (`on`), lasting ones a quiet loop while they hold
##   (bind creak, drain siphon, seal hush, stun ring, slow drag, compel tug,
##   shield hum, a mark's chime only heard under Gyo) and a release (`off`);
##   shield also `hit`, heal `tick`.
##
## How to call it (all positional; `where` is a Node3D the sound follows or
## a Vector3; null = the carrier's user):
##   HatsuSfx.carrier(self, &"form")                    # a carrier's phase (+ property layer)
##   HatsuSfx.carrier_loop(self, gain, pitch, anchor)   # every frame while it sustains
##   HatsuSfx.effect(&"bind", &"on", target, strength)
##   HatsuSfx.effect_loop(owner, &"bind", target, gain)
##   HatsuSfx.gather(owner, anchor, charge, armed, property)   # the charge trigger / armed moves
##   HatsuSfx.duck(1.0)                                 # a big moment: the world steps back
## Loops are driven every frame and fade on their own once nobody drives
## them (the carrier ended or was freed), so remote players' puppets and
## Tsumugi's carriers hum exactly like the local player's.
##
## Effects code reaches this through NenFx.hatsu() (loaded only when the Sfx
## autoload exists, so pure-logic tests never load audio).
##
## Every play is recorded in NenSfx.history and printed in autotest runs
## ("[nen_audio] ... hatsu/<id> db=.. pitch=.."), loops on start and end.

const DIR := "res://assets/audio/hatsu/"
const LOOP_DIR := "res://assets/audio/hatsu/loops/"

## event: [bus, volume_db, pitch jitter, unit_size (m), max_distance (m)].
## The folder is DIR + event.
const EVENTS := {
	# Triggers and shared
	&"charge_in": [&"Nen", -9.0, 0.04, 3.0, 25.0],
	&"armed_set": [&"Nen", -8.0, 0.05, 3.0, 25.0],
	&"form_generic": [&"Nen", -7.0, 0.06, 4.0, 30.0],
	&"contact_generic": [&"Combat", -6.0, 0.07, 4.0, 40.0],
	&"end_generic": [&"Nen", -9.0, 0.05, 4.0, 30.0],
	&"vow_break": [&"Nen", -2.0, 0.02, 6.0, 50.0],
	# Carriers
	&"body_form": [&"Nen", -7.0, 0.04, 4.0, 30.0],
	&"body_pulse": [&"Nen", -4.0, 0.05, 5.0, 45.0],
	&"strike_form": [&"Nen", -8.0, 0.05, 3.0, 25.0],
	&"strike_contact": [&"Combat", -7.0, 0.06, 4.0, 40.0],
	&"strike_end": [&"Nen", -11.0, 0.05, 3.0, 25.0],
	&"one_point_form": [&"Nen", -9.0, 0.04, 3.0, 25.0],
	&"one_point_contact": [&"Combat", -6.0, 0.05, 5.0, 50.0],
	&"current_form": [&"Nen", -7.0, 0.05, 3.0, 30.0],
	&"mine_set": [&"Nen", -6.0, 0.05, 4.0, 35.0],
	&"mine_trip": [&"Nen", -4.0, 0.04, 5.0, 40.0],
	&"beam_open": [&"Nen", -2.0, 0.03, 6.0, 70.0],
	&"beam_contact": [&"Combat", -9.0, 0.08, 4.0, 40.0],
	&"beam_end": [&"Nen", -5.0, 0.04, 5.0, 45.0],
	&"field_throw": [&"Nen", -7.0, 0.05, 4.0, 30.0],
	&"field_bloom": [&"Nen", -3.0, 0.03, 7.0, 60.0],
	&"field_pulse": [&"Nen", -12.0, 0.06, 6.0, 35.0],
	&"field_close": [&"Nen", -6.0, 0.04, 6.0, 45.0],
	&"pillar_erupt": [&"Combat", -2.0, 0.04, 7.0, 70.0],
	&"bulwark_set": [&"Nen", -4.0, 0.04, 6.0, 50.0],
	&"tether_throw": [&"Nen", -6.0, 0.05, 4.0, 35.0],
	&"tether_latch": [&"Combat", -5.0, 0.05, 4.0, 40.0],
	&"tether_yank": [&"Nen", -5.0, 0.04, 4.0, 40.0],
	&"tether_snap": [&"Nen", -4.0, 0.05, 5.0, 45.0],
	&"tether_slack": [&"Nen", -10.0, 0.05, 3.0, 25.0],
	&"weapon_form": [&"Nen", -7.0, 0.04, 3.0, 25.0],
	&"weapon_set": [&"Nen", -7.0, 0.04, 3.0, 30.0],
	&"weapon_contact": [&"Combat", -6.0, 0.06, 4.0, 40.0],
	&"weapon_vanish": [&"Nen", -8.0, 0.05, 3.0, 30.0],
	&"sentinel_form": [&"Nen", -7.0, 0.04, 4.0, 30.0],
	&"rewind_form": [&"Nen", -6.0, 0.03, 4.0, 30.0],
	&"rewind_snap": [&"Nen", -5.0, 0.03, 4.0, 35.0],
	&"relay_send": [&"Nen", -6.0, 0.05, 4.0, 35.0],
	&"relay_burst": [&"Combat", -4.0, 0.05, 5.0, 50.0],
	&"relay_fizzle": [&"Nen", -10.0, 0.06, 2.5, 18.0],
	# The echo trigger: the second casting answering, before its carrier speaks.
	&"echo_return": [&"Nen", -9.0, 0.04, 4.0, 30.0],
	# Properties (layers: under the carrier's own sound)
	&"prop_elastic_form": [&"Nen", -10.0, 0.08, 3.0, 25.0],
	&"prop_elastic_contact": [&"Combat", -8.0, 0.1, 4.0, 35.0],
	&"prop_adhesive_form": [&"Nen", -10.0, 0.08, 3.0, 25.0],
	&"prop_adhesive_contact": [&"Combat", -8.0, 0.08, 4.0, 35.0],
	&"prop_edged_form": [&"Nen", -11.0, 0.05, 3.0, 30.0],
	&"prop_edged_contact": [&"Combat", -8.0, 0.06, 4.0, 40.0],
	&"prop_electric_form": [&"Nen", -10.0, 0.08, 3.0, 30.0],
	&"prop_electric_contact": [&"Combat", -8.0, 0.08, 4.0, 40.0],
	&"prop_heavy_form": [&"Nen", -9.0, 0.05, 4.0, 35.0],
	&"prop_heavy_contact": [&"Combat", -8.0, 0.05, 5.0, 50.0],
	&"prop_mist_form": [&"Nen", -12.0, 0.06, 2.0, 15.0],
	&"prop_mist_contact": [&"Combat", -12.0, 0.06, 2.0, 15.0],
	&"prop_barbed_form": [&"Nen", -10.0, 0.08, 3.0, 25.0],
	&"prop_barbed_contact": [&"Combat", -8.0, 0.08, 4.0, 35.0],
	# Effects
	&"heal_on": [&"Nen", -6.0, 0.03, 4.0, 30.0],
	&"heal_tick": [&"Nen", -12.0, 0.06, 3.0, 20.0],
	&"shield_on": [&"Nen", -6.0, 0.03, 4.0, 30.0],
	&"shield_hit": [&"Combat", -7.0, 0.06, 4.0, 35.0],
	&"shield_off": [&"Nen", -10.0, 0.04, 3.0, 25.0],
	&"knock_burst": [&"Combat", -4.0, 0.05, 5.0, 50.0],
	&"pull_draw": [&"Nen", -5.0, 0.05, 4.0, 35.0],
	&"compel_on": [&"Nen", -6.0, 0.04, 4.0, 30.0],
	&"mark_on": [&"Nen", -12.0, 0.04, 2.0, 15.0],
	&"bind_on": [&"Nen", -4.0, 0.05, 4.0, 35.0],
	&"bind_off": [&"Nen", -9.0, 0.05, 3.0, 25.0],
	&"seal_on": [&"Nen", -2.0, 0.03, 5.0, 45.0],
	&"seal_off": [&"Nen", -7.0, 0.04, 4.0, 30.0],
	&"slow_on": [&"Nen", -6.0, 0.04, 4.0, 30.0],
	&"stun_on": [&"Combat", -6.0, 0.04, 4.0, 35.0],
	&"drain_on": [&"Nen", -6.0, 0.04, 4.0, 30.0],
	&"drain_off": [&"Nen", -10.0, 0.04, 3.0, 25.0],
	&"swap": [&"Nen", -3.0, 0.03, 6.0, 55.0],
	&"reveal_on": [&"Nen", -5.0, 0.03, 6.0, 45.0],
	&"pact_on": [&"Nen", -5.0, 0.03, 4.0, 35.0],
	&"pact_break": [&"Combat", -3.0, 0.03, 6.0, 55.0],
	&"pact_off": [&"Nen", -10.0, 0.04, 3.0, 25.0],
	&"barb_sting": [&"Combat", -11.0, 0.1, 3.0, 25.0],
}

## loop: [path, bus, base_db, unit_size, max_distance, rise (1/s), fall (1/s)].
const LOOPS := {
	&"charge_loop": [LOOP_DIR + "charge_loop.ogg", &"Nen", -7.0, 3.0, 25.0, 8.0, 7.0],
	&"armed_loop": [LOOP_DIR + "armed_loop.ogg", &"Nen", -10.0, 2.5, 20.0, 3.0, 3.0],
	&"beam_loop": [LOOP_DIR + "beam_loop.ogg", &"Nen", -3.0, 6.0, 55.0, 14.0, 5.0],
	&"field_loop": [LOOP_DIR + "field_loop.ogg", &"Nen", -4.0, 7.0, 40.0, 2.5, 2.0],
	&"tether_fly": [LOOP_DIR + "tether_fly.ogg", &"Nen", -6.0, 4.0, 30.0, 14.0, 9.0],
	&"tether_taut": [LOOP_DIR + "tether_taut.ogg", &"Nen", -5.0, 4.0, 30.0, 8.0, 5.0],
	&"puppet_strings": [LOOP_DIR + "puppet_strings.ogg", &"Nen", -6.0, 4.0, 25.0, 5.0, 3.0],
	&"puppet_thread": ["res://assets/audio/nen/loops/puppet_thread.ogg", &"Nen", -9.0, 4.0, 25.0, 5.0, 4.0],
	&"sentinel_loop": [LOOP_DIR + "sentinel_loop.ogg", &"Nen", -6.0, 4.0, 30.0, 3.0, 2.0],
	&"seeker_loop": [LOOP_DIR + "seeker_loop.ogg", &"Nen", -5.0, 4.0, 40.0, 12.0, 8.0],
	&"mine_loop": [LOOP_DIR + "mine_loop.ogg", &"Nen", -9.0, 2.5, 18.0, 2.0, 4.0],
	&"weapon_loop": [LOOP_DIR + "weapon_loop.ogg", &"Nen", -9.0, 2.5, 18.0, 4.0, 4.0],
	&"prop_elastic_loop": [LOOP_DIR + "prop_elastic_loop.ogg", &"Nen", -8.0, 3.0, 20.0, 5.0, 4.0],
	&"prop_adhesive_loop": [LOOP_DIR + "prop_adhesive_loop.ogg", &"Nen", -8.0, 3.0, 20.0, 5.0, 4.0],
	&"prop_edged_loop": [LOOP_DIR + "prop_edged_loop.ogg", &"Nen", -7.0, 3.0, 20.0, 5.0, 4.0],
	&"prop_electric_loop": [LOOP_DIR + "prop_electric_loop.ogg", &"Nen", -8.0, 3.0, 25.0, 6.0, 5.0],
	&"prop_heavy_loop": [LOOP_DIR + "prop_heavy_loop.ogg", &"Nen", -7.0, 4.0, 30.0, 4.0, 3.0],
	&"prop_mist_loop": [LOOP_DIR + "prop_mist_loop.ogg", &"Nen", -9.0, 2.0, 12.0, 4.0, 3.0],
	&"prop_barbed_loop": [LOOP_DIR + "prop_barbed_loop.ogg", &"Nen", -9.0, 3.0, 20.0, 5.0, 4.0],
	&"relay_spark": [LOOP_DIR + "relay_spark.ogg", &"Nen", -6.0, 4.0, 40.0, 20.0, 10.0],
	&"shield_hum": [LOOP_DIR + "shield_hum.ogg", &"Nen", -7.0, 3.0, 20.0, 4.0, 3.0],
	&"bind_creak": [LOOP_DIR + "bind_creak.ogg", &"Nen", -5.0, 3.0, 25.0, 5.0, 4.0],
	&"seal_hush": [LOOP_DIR + "seal_hush.ogg", &"Nen", -7.0, 3.0, 20.0, 3.0, 3.0],
	&"slow_drag": [LOOP_DIR + "slow_drag.ogg", &"Nen", -6.0, 3.0, 20.0, 4.0, 3.0],
	&"stun_ring": [LOOP_DIR + "stun_ring.ogg", &"Nen", -9.0, 2.5, 18.0, 10.0, 4.0],
	&"drain_siphon": [LOOP_DIR + "drain_siphon.ogg", &"Nen", -5.0, 3.0, 25.0, 4.0, 3.0],
	&"compel_tug": [LOOP_DIR + "compel_tug.ogg", &"Nen", -7.0, 3.0, 20.0, 4.0, 3.0],
	&"mark_chime": [LOOP_DIR + "mark_chime.ogg", &"Nen", -9.0, 2.0, 15.0, 3.0, 3.0],
	&"pact_cord": [LOOP_DIR + "pact_cord.ogg", &"Nen", -8.0, 2.5, 18.0, 3.0, 3.0],
	&"barb_seep": [LOOP_DIR + "barb_seep.ogg", &"Nen", -9.0, 2.5, 18.0, 4.0, 3.0],
}

## carrier -> phase -> event (one-shots) or loop (phases `loop`, `fly`).
## A phase left out is silent for that carrier (its classic technique, or
## the old shot / slab voices, already speak there); the property layer
## still plays on form-like and contact phases.
const CARRIERS := {
	&"body": {&"form": &"body_form", &"contact": &"body_pulse", &"end": &"end_generic"},
	&"strike": {&"form": &"strike_form", &"contact": &"strike_contact", &"end": &"strike_end"},
	&"one_point": {&"form": &"one_point_form", &"contact": &"one_point_contact"},
	&"cling": {},
	&"current": {&"form": &"current_form", &"contact": &"contact_generic"},
	&"shot": {},
	&"seeker": {&"fly": &"seeker_loop"},
	&"mine": {&"set": &"mine_set", &"loop": &"mine_loop", &"trip": &"mine_trip"},
	&"beam": {&"form": &"charge_in", &"open": &"beam_open", &"loop": &"beam_loop", &"contact": &"beam_contact",
		&"end": &"beam_end"},
	&"field": {&"form": &"charge_in", &"throw": &"field_throw", &"open": &"field_bloom", &"loop": &"field_loop",
		&"contact": &"field_pulse", &"end": &"field_close"},
	&"slab": {},
	&"bulwark": {&"form": &"bulwark_set"},
	&"pillar": {&"open": &"pillar_erupt"},
	&"tether": {&"throw": &"tether_throw", &"fly": &"tether_fly", &"latch": &"tether_latch", &"loop": &"tether_taut",
		&"yank": &"tether_yank", &"snap": &"tether_snap", &"end": &"tether_slack"},
	&"weapon": {&"form": &"weapon_form", &"set": &"weapon_set", &"loop": &"weapon_loop", &"contact": &"weapon_contact",
		&"end": &"weapon_vanish"},
	&"puppet_line": {&"loop": &"puppet_thread"},
	&"sentinel": {&"form": &"sentinel_form", &"loop": &"sentinel_loop", &"end": &"end_generic"},
	&"puppet": {&"loop": &"puppet_strings"},
	&"foresight": {},
	&"rewind": {&"form": &"rewind_form", &"end": &"rewind_snap"},
	&"relay": {&"form": &"relay_send", &"fly": &"relay_spark", &"contact": &"relay_burst", &"fizzle": &"relay_fizzle"},
}
## Which property layer a carrier phase carries (none for the rest).
const PROPERTY_PHASE := {
	&"form": &"form", &"open": &"form", &"set": &"form", &"throw": &"form",
	&"contact": &"contact", &"latch": &"contact", &"trip": &"form",
}
const PROPERTIES: Array[StringName] = [&"elastic", &"adhesive", &"edged", &"electric", &"heavy", &"mist", &"barbed"]

## effect -> phase (on / off / hit / tick / loop) -> event or loop.
const EFFECTS := {
	&"heal": {&"on": &"heal_on", &"tick": &"heal_tick"},
	&"shield": {&"on": &"shield_on", &"hit": &"shield_hit", &"off": &"shield_off", &"loop": &"shield_hum"},
	&"knockback": {&"on": &"knock_burst"},
	&"pull": {&"on": &"pull_draw"},
	&"compel": {&"on": &"compel_on", &"loop": &"compel_tug"},
	&"mark": {&"on": &"mark_on", &"loop": &"mark_chime"},
	&"bind": {&"on": &"bind_on", &"off": &"bind_off", &"loop": &"bind_creak"},
	&"seal": {&"on": &"seal_on", &"off": &"seal_off", &"loop": &"seal_hush"},
	&"slow": {&"on": &"slow_on", &"loop": &"slow_drag"},
	&"stun": {&"on": &"stun_on", &"loop": &"stun_ring"},
	&"drain": {&"on": &"drain_on", &"off": &"drain_off", &"loop": &"drain_siphon"},
	&"swap": {&"on": &"swap"},
	&"reveal": {&"on": &"reveal_on"},
	&"pact": {&"on": &"pact_on", &"break": &"pact_break", &"off": &"pact_off", &"loop": &"pact_cord"},
	# Barbed's hooks (laid by the property; its contact layer is the onset).
	&"barb": {&"tick": &"barb_sting", &"loop": &"barb_seep"},
}

## Big moments: the world (Ambience, Music, Foley) steps back (0..1 depth).
const DUCKS := {
	&"beam_open": 0.7, &"field_bloom": 0.5, &"pillar_erupt": 0.8, &"seal_on": 0.6, &"swap": 0.6,
	&"vow_break": 1.0, &"knock_burst": 0.4, &"pact_break": 0.6, &"relay_burst": 0.3, &"one_point_contact": 0.5, &"prop_heavy_contact": 0.4,
}
## Strength 0..1 maps onto this many dB below the table level.
const STRENGTH_RANGE_DB := 8.0
## A user hidden by In is this much quieter at full concealment; mist on top
## (hatsu_effects.gd passes -14 dB × NenFx.hidden for contacts: keep in step).
const IN_HUSH_DB := -14.0
const MIST_DB := -5.0
## An echo's carrier sounds this much fainter (and 6 dB more per halving of
## its fidelity): a memory of the first, not a second blow.
const ECHO_DB := -3.0
## Layers (property one-shots) are dropped when this many pooled 3D voices
## are busy: the carrier's own sound and the impacts come first.
const LAYER_VOICE_LIMIT := 44
## The same event within this many seconds of itself, at the same spot, is
## dropped (a dozen pulses of a lasting carrier landing on one frame).
const EVENT_GAP := 0.05

static var _last_play := {}


# --- One-shots -------------------------------------------------------------------

## Plays event `id` at `where`, `volume_offset` dB from its table level.
static func play(id: StringName, where: Variant = null, volume_offset := 0.0, pitch := 1.0) -> Node:
	var entry: Array = EVENTS.get(id, [])
	var sfx := _sfx()
	if entry.is_empty() or sfx == null:
		if entry.is_empty():
			push_warning("HatsuSfx: unknown event %s" % id)
		return null
	if where is Object and not (is_instance_valid(where) and where is Node3D and (where as Node3D).is_inside_tree()):
		return null # A body out of the world: nowhere to play it.
	var now := Time.get_ticks_msec() * 0.001
	var at: Variant = (where as Node3D).global_position if where is Node3D else where
	var last: Array = _last_play.get(id, [-1.0, null])
	if now - float(last[0]) < EVENT_GAP and (at == null or last[1] == null or (at as Vector3).distance_to(last[1]) < 1.5):
		return null
	_last_play[id] = [now, at]
	var db: float = entry[1] + volume_offset
	var path := DIR + String(id)
	var player: Node = null
	if where is Node3D and is_instance_valid(where) and (where as Node3D).is_inside_tree():
		player = sfx.play_on(path, where, entry[0], db, pitch, entry[2], entry[3], entry[4])
	elif where is Vector3:
		player = sfx.play_at(path, where, entry[0], db, pitch, entry[2], entry[3], entry[4])
	else:
		player = sfx.play_2d(path, entry[0], db, pitch, entry[2])
	NenSfx._record(StringName("hatsu/" + String(id)), where, db, pitch, player != null)
	var depth: float = DUCKS.get(id, 0.0)
	if depth > 0.0 and player != null:
		duck(depth * clampf(db_to_linear(volume_offset), 0.3, 1.0))
	return player


## A carrier's phase: its own sound and its property's layer. `c` is the
## HatsuCarrier (its id, property and In are read off it); `where` defaults
## to its user. `strength` 0..1 lowers it (STRENGTH_RANGE_DB).
static func carrier(c: Object, phase: StringName, where: Variant = null, strength := 1.0, pitch := 1.0) -> void:
	if c == null or not is_instance_valid(c):
		return
	if where == null:
		where = c.get(&"player")
	carrier_id(carrier_of(c), phase, property_of(c), where, strength, pitch, hush_db(c))


## The same by ids, for code that has no carrier at hand (the shaper).
static func carrier_id(id: StringName, phase: StringName, property: StringName, where: Variant, strength := 1.0,
		pitch := 1.0, hush := 0.0) -> void:
	var row: Dictionary = CARRIERS.get(id, {})
	var db := NenSfx.strength_db(strength, STRENGTH_RANGE_DB) + hush + (MIST_DB if property == &"mist" else 0.0)
	var event: StringName = row.get(phase, &"")
	if event != &"" and EVENTS.has(event):
		play(event, where, db, pitch)
	var layer: StringName = PROPERTY_PHASE.get(phase, &"")
	if layer != &"":
		property_layer(property, layer, where, strength, pitch, hush)


## The property's own layer (`kind` &"form" or &"contact").
static func property_layer(property: StringName, kind: StringName, where: Variant, strength := 1.0, pitch := 1.0,
		hush := 0.0) -> void:
	if property == &"plain" or property == &"" or not property in PROPERTIES:
		return
	var sfx := _sfx()
	if sfx and sfx.has_method(&"busy_3d") and int(sfx.call(&"busy_3d")) >= LAYER_VOICE_LIMIT:
		return
	play(StringName("prop_%s_%s" % [property, kind]), where, NenSfx.strength_db(strength, STRENGTH_RANGE_DB) + hush, pitch)


## An effect's moment: phase &"on", &"off", &"hit", &"tick" (or its own, as
## a covenant's &"break").
static func effect(id: StringName, phase: StringName, where: Variant, strength := 1.0, pitch := 1.0) -> void:
	var event: StringName = (EFFECTS.get(id, {}) as Dictionary).get(phase, &"")
	if event != &"":
		play(event, where, NenSfx.strength_db(clampf(strength, 0.0, 1.0), 6.0), pitch)


# --- Loops ---------------------------------------------------------------------------

## Drives loop `loop_id` for (`owner`, `key`) this frame at `gain` (0..~1.2):
## call every frame while it should sound. `anchor` is a Node3D it follows
## or a Vector3. Undriven, it fades out by itself and is freed.
static func loop(owner: Object, key: StringName, loop_id: StringName, anchor: Variant, gain: float, pitch := 1.0) -> void:
	if owner == null or not LOOPS.has(loop_id):
		return
	var bank := HatsuLoopBank.get_bank()
	if bank:
		bank.drive(owner, key, loop_id, anchor, gain, pitch)


## A carrier's sustain (`phase` &"loop" or &"fly") and its property's
## texture underneath, at `anchor` (default: its user). `owner` keys the
## loop when the carrier has several things out at once (each ball of a
## seeker or mine); by default it is the carrier.
static func carrier_loop(c: Object, gain: float, pitch := 1.0, anchor: Variant = null, phase := &"loop",
		owner: Object = null) -> void:
	if c == null or not is_instance_valid(c):
		return
	if anchor == null:
		anchor = c.get(&"player")
	if owner == null:
		owner = c
	var hush := db_to_linear(hush_db(c))
	var row: Dictionary = CARRIERS.get(carrier_of(c), {})
	var id: StringName = row.get(phase, &"")
	if id == &"":
		return
	loop(owner, phase, id, anchor, gain * hush, pitch)
	var property := property_of(c)
	if property in PROPERTIES:
		loop(owner, StringName(String(phase) + "_property"), StringName("prop_%s_loop" % property), anchor, gain * hush * 0.8, 1.0)


## A lasting effect's loop on its body (the effect's visual drives it).
static func effect_loop(owner: Object, id: StringName, anchor: Variant, gain: float, pitch := 1.0) -> void:
	var loop_id: StringName = (EFFECTS.get(id, {}) as Dictionary).get(&"loop", &"")
	if loop_id != &"":
		loop(owner, &"effect", loop_id, anchor, gain, pitch)


## The hands of a user of composed Hatsu: the gather of a charge (`charge`
## 0..1, or < 0 when not charging) and the low held breath of moves lying
## armed; the property's texture rides the charge.
static func gather(owner: Object, anchor: Variant, charge: float, armed: bool, property := &"plain") -> void:
	if owner == null:
		return
	if charge >= 0.0:
		loop(owner, &"charge", &"charge_loop", anchor, 0.35 + 0.65 * charge, 0.75 + 0.55 * charge)
		if property in PROPERTIES:
			loop(owner, &"charge_property", StringName("prop_%s_loop" % property), anchor, 0.25 + 0.5 * charge, 1.0)
	if armed:
		loop(owner, &"armed", &"armed_loop", anchor, 0.9, 1.0)


## A big moment: the world's buses step back for a beat (0..1 depth).
static func duck(depth := 1.0, hold := 0.35) -> void:
	var bank := HatsuLoopBank.get_bank()
	if bank:
		bank.duck(depth, hold)


# --- Helpers ---------------------------------------------------------------------------

static func carrier_of(c: Object) -> StringName:
	var move: Variant = c.get(&"move")
	if move is Dictionary and (move as Dictionary).has("carrier"):
		return StringName(str(move["carrier"]))
	var script: Script = c.get_script()
	return StringName(script.resource_path.get_file().get_basename()) if script else &""


static func property_of(c: Object) -> StringName:
	var p: Variant = c.get(&"property")
	return StringName(str(p)) if p != null and str(p) != "" else &"plain"


## dB a carrier is hushed by its user's In (concealment 0..1), and an echo
## (the echo trigger's second casting) by how little of the first it keeps.
static func hush_db(c: Object) -> float:
	var v: Variant = c.get(&"concealment")
	var db := IN_HUSH_DB * clampf(float(v), 0.0, 1.0) if v is float or v is int else 0.0
	if c.has_meta(&"hatsu_echo"):
		db += ECHO_DB + 6.0 * log(clampf(float(c.get_meta(&"hatsu_echo")), 0.2, 1.0)) / log(2.0)
	return db


## Every event and loop file exists (tests).
static func missing_assets() -> Array[String]:
	var out: Array[String] = []
	for id: StringName in EVENTS:
		if not DirAccess.dir_exists_absolute(DIR + String(id)) and not ResourceLoader.exists(DIR + String(id)):
			out.append(String(id))
	for id: StringName in LOOPS:
		if not ResourceLoader.exists(LOOPS[id][0]):
			out.append(String(id))
	return out


static func _sfx() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Sfx") if tree else null
