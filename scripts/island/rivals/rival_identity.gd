class_name RivalIdentity
extends WandererIdentity
## Who an AI rival hunter on Fudajima is: a wandering Nen user (the same
## WandererIdentity generation: an original name, a home, a Nen type, a tier
## and a composed Hatsu they really fight with) who came to the island for
## the slips, plus the hunter's side of them:
##
## - a hunting temperament (Hunt) that weights every choice the brain makes:
##   how much a slip is worth to them against the risk of getting it, how
##   readily they fight, bargain or steal, how early they yield, and how fast
##   they work (their pace),
## - an epithet the island's other visitors know them by,
## - which Nen techniques they can really bring to a slip (Gyo for one hidden
##   under In, En for one buried, Ko for a seal), by tier: a novice has no Ko
##   to break a seal and no En worth the name,
## - their voice on the island (RivalLines).
##
## Deterministic: island seed + index is the same person on every visit, so a
## rival who survived your last trip is the one waiting on the next.
## Pure logic: tests/test_island_rivals.gd.

## How a rival hunts. Distinct per island (three of five), so the three feel
## different in the same race.
enum Hunt { GREEDY, CAUTIOUS, RUTHLESS, SCHOLAR, SLY }
const HUNT_NAMES := ["greedy", "cautious", "ruthless", "scholar", "sly"]
const EPITHETS := ["the Magpie", "the Lantern", "the Hook", "the Ledger", "the Fox"]
const HUNT_KANJI := ["鵲", "灯", "鉤", "帳", "狐"]

## Voice: which valley temperament each hunting temperament speaks with
## (WandererIdentity.Temper), so their bout lines fit.
const VOICE := [WandererIdentity.Temper.PROUD, WandererIdentity.Temper.CALM,
	WandererIdentity.Temper.GRUFF, WandererIdentity.Temper.CURIOUS, WandererIdentity.Temper.PLAYFUL]
## Archetypes a hunter can be (never the watcher: watchers don't fight).
const HUNTER_ARCHETYPES := [WandererIdentity.Archetype.RIVAL, WandererIdentity.Archetype.BOUNTY,
	WandererIdentity.Archetype.TRAVELLER, WandererIdentity.Archetype.HERMIT, WandererIdentity.Archetype.PILGRIM]

## Health share at which they give a bout (OpponentTier yield_at): a cautious
## hunter keeps their loose slips' worth of pride low; a ruthless one fights
## nearly to the end, and so is the one most likely to die.
const YIELD_SHARE := [0.2, 0.32, 0.08, 0.25, 0.18]
## Multiplier on RivalBrain.PACE_MINUTES (lower = faster).
const PACE := [0.86, 1.1, 0.95, 1.15, 1.0]
## Brain weights, per temperament:
##   greed   how much a slip in reach outweighs a detour or a risk
##   risk    how much danger (night forest, a stronger rival) puts them off
##   fight   how readily they challenge and how long they stay in a bout
##   social  how readily they talk and bargain instead of passing by
##   steal   how readily they spend a lift or a trace on someone
const WEIGHTS := [
	{"greed": 1.5, "risk": 0.8, "fight": 0.6, "social": 0.5, "steal": 0.7},
	{"greed": 0.9, "risk": 1.6, "fight": 0.2, "social": 0.6, "steal": 0.2},
	{"greed": 1.1, "risk": 0.5, "fight": 1.0, "social": 0.1, "steal": 0.8},
	{"greed": 1.0, "risk": 1.1, "fight": 0.35, "social": 0.9, "steal": 0.3},
	{"greed": 1.2, "risk": 1.0, "fight": 0.3, "social": 0.7, "steal": 1.0},
]
## Overall Nen level by tier (SlipSource skills "power"): seals and trials
## scale with it.
const POWER := [0.35, 0.6, 0.85, 1.0]

var hunt := Hunt.GREEDY
## 0.. index on the island ("rival:<index>").
var index := 0
var visitor_id := ""
var island_seed := 0
## Techniques they bring to a slip: {"gyo", "en", "ko", "ren", "zetsu", "in": bool}.
var can := {}
var power := 0.5
var yield_share := 0.2
var pace := 1.0
var weights := {}
var hunter_line := ""


var hunt_name: String:
	get: return HUNT_NAMES[hunt]

var epithet: String:
	get: return EPITHETS[hunt]

## How the island knows them: "Saeko the Magpie".
var island_name: String:
	get: return "%s %s" % [given, epithet]


## A stable seed for rival `index_` on the island with seed `island_seed_`.
static func seed_for(island_seed_: int, index_: int) -> int:
	var s := island_seed_ * 1103515245 + (index_ + 1) * 2654435761 + 0x9E3779B9
	s = (s ^ (s >> 15)) * 2246822519
	return (s ^ (s >> 13)) & 0x7fffffff


## The hunter level for a player at `player_level` (OpponentTier.Level):
## around theirs, one step either side by the seed, never past Adept (a
## Master rival would crush a first visit). `roll` 0..1.
static func level_near(player_level: int, roll: float) -> int:
	var step := -1 if roll < 0.25 else (1 if roll > 0.75 else 0)
	return clampi(player_level + step, OpponentTier.Level.NOVICE, OpponentTier.Level.ADEPT)


## Builds rival `index_` of the island (`taken`: given names already used on
## this island, kept distinct). Same arguments, same hunter.
static func make(island_seed_: int, index_: int, player_level: int, taken: Array = []) -> RivalIdentity:
	var s := seed_for(island_seed_, index_)
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var arch: int = HUNTER_ARCHETYPES[rng.randi() % HUNTER_ARCHETYPES.size()]
	var base := WandererIdentity.generate(s, arch)
	var tries := 0
	while base.given in taken and tries < 12:
		tries += 1
		s = seed_for(s, index_ + 31 * tries)
		base = WandererIdentity.generate(s, arch)
	var out := RivalIdentity.new()
	out._copy_from(base)
	out.index = index_
	out.visitor_id = "rival:%d" % index_
	out.island_seed = island_seed_
	# Three different temperaments per island: a rotation picked by the seed.
	var offset := absi(island_seed_) % Hunt.size()
	var stride := 1 + (absi(island_seed_) >> 3) % 2
	out.hunt = ((offset + index_ * stride) % Hunt.size()) as Hunt
	out.temper = VOICE[out.hunt]
	var want := level_near(player_level, rng.randf())
	if want != out.level:
		out.level = want as OpponentTier.Level
		out.chant = [1.3, 1.0, 0.65][out.level] * rng.randf_range(0.9, 1.15)
		var hatsu_rng := RandomNumberGenerator.new()
		hatsu_rng.seed = s ^ 0x6c8e9cf5
		WandererIdentity._build_hatsu(out, hatsu_rng)
		WandererIdentity._assign_mastery(out)
	out.fights = true
	out.power = POWER[out.level]
	out.yield_share = YIELD_SHARE[out.hunt]
	out.pace = PACE[out.hunt]
	out.weights = WEIGHTS[out.hunt].duplicate()
	out.can = techniques_for(out.level)
	out.habits = {"meditate": 1.0, "train": 0.0, "wander": 1.0, "pause": 1.0, "watch": 0.0}
	out.hunter_line = _hunter_background(out, rng)
	return out


## What a hunter of `level_` can really do at a slip. Gyo is the first
## applied technique anyone learns; En and Ko come with Steady; only an
## Adept hides their own aura under In.
static func techniques_for(level_: int) -> Dictionary:
	return {"gyo": true, "ren": true, "zetsu": true,
		"en": level_ >= OpponentTier.Level.STEADY, "ko": level_ >= OpponentTier.Level.STEADY,
		"in": level_ >= OpponentTier.Level.ADEPT}


## Copies every generated field (name, home, type, Hatsu, look, mastery).
func _copy_from(base: WandererIdentity) -> void:
	for p: Dictionary in base.get_property_list():
		if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var key: StringName = p.name
		if key in [&"full_name", &"kanji", &"archetype_name", &"type_name", &"possessive"]:
			continue
		set(key, base.get(key))


static func _hunter_background(id: RivalIdentity, rng: RandomNumberGenerator) -> String:
	var options: Array = []
	match id.hunt:
		Hunt.GREEDY:
			options = ["Came for the whole register and says so to anyone who asks. Counts slips in %s sleep." % id.possessive,
				"Sold a house in %s for the crossing. Means to come back with every slip on the island." % id.place]
		Hunt.CAUTIOUS:
			options = ["Walks the island in daylight only and pockets every slip the moment it is in hand.",
				"Lost a friend to the island's rules once. Hunts slowly, and never with loose slips."]
		Hunt.RUTHLESS:
			options = ["Fights for slips rather than looking for them. The island's rules suit %s." % {"she": "her", "he": "him", "they": "them"}[id.pronoun],
				"Collects slips the short way: from other people's cases."]
		Hunt.SCHOLAR:
			options = ["Keeps a notebook of every source on the island and how its seals answer.",
				"Came to study the master who made the island. The slips are notes in the margin."]
		Hunt.SLY:
			options = ["Never seems to be where the slips are, and always leaves with some.",
				"Smiles a great deal, trades fairly when watched, and carries more lift slips than anyone."]
	return options[rng.randi() % options.size()]


# --- Voice (Wanderer reads these) -----------------------------------------------------

## Bout lines (the valley voice for their temper) plus the island's moments.
func lines() -> Dictionary:
	var out := super()
	var island := RivalLines.lines_for(hunt)
	for key: StringName in island:
		out[key] = island[key]
	return out


func greeting() -> Array[String]:
	return RivalLines.greeting(self)


func idle_line(rng: RandomNumberGenerator) -> String:
	return RivalLines.idle(self, rng)
