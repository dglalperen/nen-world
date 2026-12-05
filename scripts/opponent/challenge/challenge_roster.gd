class_name ChallengeRoster
extends RefCounted
## Who the challenge board offers: Tsumugi, a handful of strong wanderers of
## different styles (fixed seeds of WandererIdentity, so each is always the
## same person with the same Hatsu and temper), and Oboro for a free rematch
## (MentorFighter's bout body, no chapter). Pure data
## (tests/test_challenge.gd checks the seeds still make fighters).
##
## The wanderer seeds were picked for variety: each an adept by their own
## training (two or three moves), a different temper (so a different fighting
## style, WandererIdentity.season) and a different Nen type.

enum Kind { TSUMUGI, WANDERER, OBORO }

const LEVEL_WORDS := [
	"Honest and readable: long tells, slow guard, no Hatsu tricks.",
	"Strings blows, starts to read you, uses a Hatsu.",
	"Hides its aura with In, reads yours with Gyo, punishes what you repeat.",
	"A skilled human's eye: parries your beat, punishes every whiff, breaks a held guard. Beatable only with all of it.",
]

## The wanderers on the board: seed, and the style it fights in.
const WANDERERS := [
	{"seed": 1105, "style": "a patient counter-fighter"},
	{"seed": 1455, "style": "pressure and high kicks"},
	{"seed": 1007, "style": "a grappler who walks through blows"},
	{"seed": 1189, "style": "feints, launches and false tells"},
	{"seed": 1217, "style": "a reader who looks with Gyo"},
]


## Every opponent: {id, kind, name, kanji, style, seed}.
static func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({"id": "tsumugi", "kind": Kind.TSUMUGI, "name": SparringPartner.NAME, "kanji": SparringPartner.KANJI,
		"style": "Oboro's other apprentice: Raw Silk, a thread and a cocoon", "seed": -1})
	for w: Dictionary in WANDERERS:
		var id := WandererIdentity.generate(int(w.seed))
		var ability := id.design.ability_name if id.design else ""
		out.append({"id": "wanderer_%d" % int(w.seed), "kind": Kind.WANDERER, "name": id.given, "kanji": id.kanji,
			"style": "%s %s, %s%s" % [String(WandererIdentity.TEMPER_NAMES[id.temper]).capitalize(), id.type_name.to_lower(), String(w.style),
				(": " + ability) if not ability.is_empty() else ""], "seed": int(w.seed)})
	out.append({"id": "oboro", "kind": Kind.OBORO, "name": StoryMentor.NAME, "kanji": StoryMentor.KANJI,
		"style": "a free rematch: Veiled Moon, in three phases, ending in one exchange", "seed": -1})
	return out


static func find(id: String) -> Dictionary:
	for e in entries():
		if String(e.id) == id:
			return e
	return {}
