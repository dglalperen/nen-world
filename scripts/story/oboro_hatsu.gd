class_name OboroHatsu
extends WandererHatsu
## Oboro's Hatsu: 朧月 Veiled Moon (Manipulation).
##
## Why it is theirs: Oboro's first teacher made them sit out on spring nights
## and say where the moon was. On a hazy night everyone points at the bright
## smear in the cloud; the moon is a hand's width off it. What people watch is
## a thing you can put somewhere. A Manipulator who never steers a body
## directly when an eye will do, Oboro built an ability out of attention:
## something faint and bright is put where you will look, and the thing that
## matters arrives from where you won't. Their limitation is the old
## teacher's: every move must leave something to be seen (none of it is
## invisible to Gyo), so all of it can be read by someone who looks.
##
## Moves (composed from the same parts and carriers as the player's):
## - Paper Lantern (seeker; compel): a slow, pale orb drifted at you from an
##   angle, turning after you (after a marked body first). If it touches you,
##   your feet are walked a few steps where Oboro steers them. Meant to be
##   watched: in the last exchange it is the bright smear in the cloud.
## - Moon in the Well (mine; impact, mark): a charge of aura lobbed at the
##   ground by your feet and left lying. Hidden with In from the second phase:
##   only Gyo shows it. Step on it and it bursts and marks you, and the
##   lanterns find you after that.
## - Ripple (field, on hit; slow): left lying under the skin; strike Oboro
##   while it waits and the ground round them goes thick as dusk water.
## The three fit an ordinary mind's capacity (HatsuDesign.CAPACITY): a
## master's Hatsu is small and well used, not large.
##
## No spoken name (Tsumugi's limitation is hers): the tell is two fingers
## raised to the lips, for a breath. Under In (concealed()), the moves'
## carriers are hidden too, and the HUD-level name is not shown.

const ABILITY_NAME := "Veiled Moon"
const ABILITY_KANJI := "朧月"
const OBORO_TYPE := NenType.Type.MANIPULATOR
const LANTERN := &"line"
const RIPPLE := &"cocoon"
## Oboro's own role: a trap set down by the opponent's feet.
const WELL := &"well"
const ROLES: Array[StringName] = [LANTERN, WELL, RIPPLE]
const OBORO_REASON := "Oboro's teacher made them find the moon on hazy nights. What people watch can be put somewhere; what matters comes from where they don't."
## The breath of the tell (s).
const TELL := 0.55

## 0..1 how hidden by In the carriers are (MentorFighter sets it per phase).
var hide := 0.0:
	set(value):
		hide = clampf(value, 0.0, 1.0)
		_conceal_all()


static func oboro_design() -> HatsuDesign:
	var d := HatsuDesign.composed(ABILITY_NAME, [lantern_move(), well_move(), ripple_move()])
	return d


static func lantern_move() -> Dictionary:
	return HatsuParts.make_move("Paper Lantern", &"seeker", [{"id": &"compel", "level": 0}], &"plain", &"press",
		{&"carrier": {&"tracking": 0.35}})


static func well_move() -> Dictionary:
	return HatsuParts.make_move("Moon in the Well", &"mine", [{"id": &"impact", "level": 0}, {"id": &"mark", "level": 0}],
		&"plain", &"press", {&"carrier": {&"blast": 0.2, &"sensitivity": 0.4, &"patience": 0.25}})


static func ripple_move() -> Dictionary:
	return HatsuParts.make_move("Ripple", &"field", [{"id": &"slow", "level": 0}], &"plain", &"on_hit",
		{&"carrier": {&"radius": 0.1, &"duration": 0.15, &"anchor": 0.0}, &"slow": {&"drag": 0.5, &"duration": 0.25}})


func _init() -> void:
	custom_design = oboro_design()
	roles = ROLES.duplicate()
	nen_type_id = OBORO_TYPE
	ability = ABILITY_NAME
	ability_kanji_text = ABILITY_KANJI
	chant = TELL
	skill = 1.0


func setup(partner_: Node3D, aura_: AuraState, tier: int) -> void:
	super(partner_, aura_, tier)
	# No filament: Oboro draws nothing off the hands.
	draw_thread = false


## The move's name, as a caption over Oboro while it is used, unless In hides it.
func move_name(id: StringName) -> String:
	return "" if hide > 0.3 else super(id)


## A thrown move (the well) aims at the ground by the opponent's feet.
func is_thrown(id: StringName) -> bool:
	return id == WELL


func _carrier(i: int) -> HatsuCarrier:
	var c := super(i)
	if c and not is_equal_approx(c.concealment, hide):
		c.concealment = hide
		c.on_concealment_changed()
	return c


func _conceal_all() -> void:
	for i in _carriers.size():
		var c := carrier_of_index(i)
		if c and not is_equal_approx(c.concealment, hide):
			c.concealment = hide
			c.on_concealment_changed()
