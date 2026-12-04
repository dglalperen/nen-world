class_name Appearance
extends RefCounted
## How a character looks: pure data, no nodes. CharacterDresser turns it into
## clothes, hair and body shape on any X Bot skeleton (the player, remote
## players, wandering Nen users).
##
## Everything is an index into a curated list (so colours always go together
## and the dict is small enough to travel in the multiplayer profile) or a
## 0..1 slider. `from_dict` clamps every field, so a dict from the network or
## an old save can never break the dressing.
##
## Body sliders stay in ranges the rig can carry: height is a uniform scale of
## the model (0.92..1.08, reach and the ledge hang follow), shoulders and hips
## move the arm / leg roots a few centimetres, build pushes the surface in or
## out along its normals. Nothing changes the collision body.

const VERSION := 1
const NAME_MAX := 18
const HEIGHT_SCALE := Vector2(0.92, 1.08)

## [name, description]
const OUTFITS := [
	["Training gi", "A crossed-collar jacket to the hip and loose trousers to the ankle."],
	["Sleeveless gi", "The gi jacket with the sleeves cut away at the shoulder."],
	["Vest & wrap pants", "An open vest on bare arms, wide pants gathered at the calf."],
	["Travelling coat", "A long coat with a standing collar and tails to the knee."],
	["Field hakama", "A short-sleeved top over wide, pleated trousers."],
	["Belted tunic", "A short-sleeved tunic with a skirt to mid-thigh over fitted leggings."],
	["Fighter's tank", "A fitted sleeveless shirt and knee-length shorts."],
]
const HAIR_STYLES := ["Shaved", "Cropped", "Topknot", "Long tail", "Swept spikes", "Shoulder-length"]
## [name, bone scale of the head (x, y, z)]
const HEADS := [
	["Oval", Vector3(1.0, 1.0, 1.0)],
	["Round", Vector3(1.05, 0.96, 1.03)],
	["Long", Vector3(0.95, 1.07, 0.98)],
	["Broad", Vector3(1.07, 0.99, 1.02)],
	["Narrow", Vector3(0.93, 1.02, 0.97)],
]
const FACES := ["Plain", "Strong brows", "Calm brows", "Scarred", "Cheek marks"]
const BELTS := ["None", "Cloth sash", "Wide obi", "Rope belt", "Leather belt"]
const WRAPS := ["None", "Hands", "Forearms", "Shins", "Hands & shins", "Full"]
const FOOTWEAR := ["Barefoot", "Soft shoes", "Sandals", "Boots"]

const SKIN_TONES := [
	Color(0.96, 0.81, 0.70), Color(0.91, 0.73, 0.60), Color(0.83, 0.63, 0.49), Color(0.72, 0.53, 0.40),
	Color(0.60, 0.42, 0.30), Color(0.48, 0.32, 0.22), Color(0.37, 0.24, 0.17), Color(0.27, 0.17, 0.12),
]
const HAIR_COLORS := [
	["Ink black", Color(0.035, 0.035, 0.045)], ["Dark brown", Color(0.11, 0.07, 0.05)],
	["Chestnut", Color(0.27, 0.13, 0.07)], ["Copper", Color(0.48, 0.2, 0.08)],
	["Sand", Color(0.68, 0.55, 0.35)], ["Ash grey", Color(0.47, 0.47, 0.48)],
	["Snow white", Color(0.88, 0.88, 0.86)], ["Moss", Color(0.07, 0.15, 0.08)],
	["Night blue", Color(0.06, 0.08, 0.2)],
]
## Cloth dyes: [name, colour].
const DYES := [
	["Indigo", Color(0.13, 0.15, 0.32)], ["Persimmon", Color(0.55, 0.24, 0.1)],
	["Charcoal", Color(0.11, 0.11, 0.12)], ["Unbleached", Color(0.84, 0.81, 0.73)],
	["Moss", Color(0.24, 0.3, 0.16)], ["Rust", Color(0.42, 0.17, 0.1)],
	["Ochre", Color(0.62, 0.46, 0.16)], ["Slate", Color(0.28, 0.33, 0.4)],
	["Plum", Color(0.3, 0.14, 0.24)], ["Ink", Color(0.05, 0.05, 0.07)],
	["Ash", Color(0.55, 0.55, 0.53)], ["Pine", Color(0.1, 0.22, 0.2)],
	["Sand", Color(0.66, 0.58, 0.44)], ["Brick", Color(0.5, 0.16, 0.13)],
]
## Dyes that sit quietly under a bright one (random looks lean on them).
const QUIET_DYES := [2, 3, 9, 10, 12, 7]

const _SYLLABLES := ["ka", "ki", "ko", "sa", "su", "so", "ta", "to", "na", "no", "ha", "hi", "ma", "mi",
	"mo", "ya", "yu", "ra", "ri", "ro", "wa", "ju", "ei", "ao", "ke", "se", "te", "ne", "fu", "chi", "sho", "ryo"]
const _ENDINGS := ["", "", "", "n", "e", "o", "a"]
## Names the generator must never land on.
const _AVOID := ["gon", "kite", "wing", "zushi", "hisoka", "killua", "kurapika", "leorio", "illumi", "netero",
	"biscuit", "chrollo", "meruem", "komugi", "shizuku", "machi", "feitan", "nobunaga", "knuckle", "shoot",
	"kaito", "ging", "mito", "alluka", "nanika", "pakunoda", "uvogin", "senritsu", "ikalgo", "morel"]

var name := "Apprentice"
## 0..1 sliders.
var height := 0.5
var build := 0.4
var shoulders := 0.5
var hips := 0.5
var skin := 2
var head := 0
var face := 1
var hair := 2
var hair_color := 0
var outfit := 0
var belt := 1
var wraps := 1
var footwear := 0
var primary := 0
var secondary := 2
var accent := 3

## Fields with a fixed list of choices: field -> list size.
const CHOICES := {
	"skin": 8, "head": 5, "face": 5, "hair": 6, "hair_color": 9, "outfit": 7, "belt": 5,
	"wraps": 6, "footwear": 4, "primary": 14, "secondary": 14, "accent": 14,
}
const SLIDERS := ["height", "build", "shoulders", "hips"]


# --- Derived values -----------------------------------------------------------------

## Uniform scale of the model (1 = the X Bot's 1.81 m).
func height_scale() -> float:
	return lerpf(HEIGHT_SCALE.x, HEIGHT_SCALE.y, height)


## Standing height in metres (to the top of the head).
func height_metres() -> float:
	return 1.81 * height_scale()


func skin_color() -> Color:
	return SKIN_TONES[skin]


func hair_tint() -> Color:
	return HAIR_COLORS[hair_color][1]


func dye(slot: int) -> Color:
	return DYES[[primary, secondary, accent][clampi(slot, 0, 2)]][1]


## How much wider than the bare mannequin the dressed body is, for the aura's
## capsules (1 = the X Bot; a heavy build in a coat is about 1.3).
func girth() -> float:
	var cloth := 1.06
	if outfit == 3:
		cloth = 1.12
	elif outfit in [2, 4]:
		cloth = 1.09
	return cloth * lerpf(0.94, 1.14, build)


# --- Serialisation ------------------------------------------------------------------

func to_dict() -> Dictionary:
	var d := {"v": VERSION, "name": name}
	for key: String in SLIDERS:
		d[key] = snappedf(get(key), 0.001)
	for key: String in CHOICES:
		d[key] = get(key)
	return d


## A valid appearance from any dict (missing / wrong / out-of-range fields
## fall back to the defaults or are clamped).
static func from_dict(d: Variant) -> Appearance:
	var a := Appearance.new()
	if not (d is Dictionary):
		return a
	var data: Dictionary = d
	if data.has("name"):
		a.name = clean_name(str(data.name))
	for key: String in SLIDERS:
		var v: Variant = data.get(key)
		if v is float or v is int:
			a.set(key, clampf(float(v), 0.0, 1.0))
	for key: String in CHOICES:
		var v: Variant = data.get(key)
		if v is float or v is int:
			a.set(key, clampi(int(v), 0, CHOICES[key] - 1))
	return a


func duplicate() -> Appearance:
	return Appearance.from_dict(to_dict())


func equals(other: Appearance) -> bool:
	return other != null and to_dict() == other.to_dict()


## Trims, drops control characters and caps the length. Empty -> "Apprentice".
static func clean_name(text: String) -> String:
	var out := ""
	for i in text.length():
		var c := text.unicode_at(i)
		if c >= 32 and c != 127:
			out += char(c)
	out = out.strip_edges()
	while out.contains("  "):
		out = out.replace("  ", " ")
	out = out.substr(0, NAME_MAX).strip_edges()
	return out if not out.is_empty() else "Apprentice"


# --- Randomness ---------------------------------------------------------------------

## A whole look from a seed (the same seed always gives the same look).
static func random(seed_value: int) -> Appearance:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var a := Appearance.new()
	a.name = random_name(rng)
	for category: String in ["body", "head", "outfit", "colours"]:
		a.randomize_category(category, rng)
	return a


## Re-rolls one creator category ("body", "head", "outfit", "colours").
func randomize_category(category: String, rng: RandomNumberGenerator) -> void:
	match category:
		"body":
			height = clampf(0.5 + rng.randfn(0.0, 0.22), 0.0, 1.0)
			build = clampf(0.42 + rng.randfn(0.0, 0.22), 0.0, 1.0)
			shoulders = clampf(0.5 + rng.randfn(0.0, 0.2), 0.0, 1.0)
			hips = clampf(0.5 + rng.randfn(0.0, 0.2), 0.0, 1.0)
			skin = rng.randi_range(0, SKIN_TONES.size() - 1)
		"head":
			head = rng.randi_range(0, HEADS.size() - 1)
			face = _weighted(rng, [1, 4, 3, 1, 1])
			hair = _weighted(rng, [1, 3, 2, 2, 2, 2])
			hair_color = _weighted(rng, [5, 4, 2, 1, 1, 1, 1, 1, 1])
		"outfit":
			outfit = rng.randi_range(0, OUTFITS.size() - 1)
			belt = _weighted(rng, [1, 4, 2, 2, 2])
			wraps = _weighted(rng, [2, 3, 2, 2, 2, 1])
			footwear = _weighted(rng, [3, 2, 2, 2])
		"colours":
			primary = rng.randi_range(0, DYES.size() - 1)
			secondary = QUIET_DYES[rng.randi_range(0, QUIET_DYES.size() - 1)]
			if secondary == primary:
				secondary = 2 if primary != 2 else 9
			accent = rng.randi_range(0, DYES.size() - 1)
			if accent == primary:
				accent = (primary + 7) % DYES.size()


static func random_name(rng: RandomNumberGenerator) -> String:
	for attempt in 20:
		var text := ""
		for i in rng.randi_range(2, 3):
			text += _SYLLABLES[rng.randi_range(0, _SYLLABLES.size() - 1)]
		text += _ENDINGS[rng.randi_range(0, _ENDINGS.size() - 1)]
		if text.length() < 3 or text.length() > 9 or text in _AVOID:
			continue
		return text.capitalize()
	return "Asahi"


static func _weighted(rng: RandomNumberGenerator, weights: Array) -> int:
	var total := 0.0
	for w: float in weights:
		total += w
	var pick := rng.randf() * total
	for i in weights.size():
		pick -= weights[i]
		if pick <= 0.0:
			return i
	return weights.size() - 1


# --- Words --------------------------------------------------------------------------

## The option's display name for a choice field.
static func choice_label(field: String, index: int) -> String:
	match field:
		"outfit": return OUTFITS[index][0]
		"hair": return HAIR_STYLES[index]
		"head": return HEADS[index][0]
		"face": return FACES[index]
		"belt": return BELTS[index]
		"wraps": return WRAPS[index]
		"footwear": return FOOTWEAR[index]
		"hair_color": return HAIR_COLORS[index][0]
		"primary", "secondary", "accent": return DYES[index][0]
		"skin": return "Tone %d" % (index + 1)
	return str(index)


## One line the mentor might say about this look when they first meet.
func mentor_remark() -> String:
	if outfit == 3:
		return "A travelling coat. Either you came a long way, or you want me to think you did."
	if outfit == 6 or outfit == 1:
		return "Bare arms. Good. You'll feel the air move before you feel the fist."
	if wraps >= 4:
		return "Wrapped hands and shins. You've been hit before, then. Or you expect to be."
	if hair == 0:
		return "Shaved clean. Nothing to grab. Practical."
	if hair == 4:
		return "That hair will tell me which way the wind blows before you do."
	if belt == 0:
		return "No sash? We'll see what holds you together instead."
	return "Plain clothes, tied properly. That's more than most bring up this hill."
