class_name NenType
extends RefCounted
## The six Nen categories and how well each user can use each of them.
##
## Every Nen user is born with one type. Categories are arranged on a hexagon;
## the further a category sits from your own, the less of it you can master:
## your own 100%, the neighbours 80%, two steps away 60%, the opposite 40%.
## Specialization is the exception: only Specialists can use it at all.
##
## The enum follows the hexagon clockwise from the top, so hexagon distance is
## simply the index distance around the ring.

enum Type { ENHANCER, TRANSMUTER, CONJURER, SPECIALIST, MANIPULATOR, EMITTER }

const COUNT := 6

## The person ("Enhancer") and the category ("Enhancement").
const USER_NAMES := {
	Type.ENHANCER: "Enhancer",
	Type.TRANSMUTER: "Transmuter",
	Type.CONJURER: "Conjurer",
	Type.SPECIALIST: "Specialist",
	Type.MANIPULATOR: "Manipulator",
	Type.EMITTER: "Emitter",
}
const CATEGORY_NAMES := {
	Type.ENHANCER: "Enhancement",
	Type.TRANSMUTER: "Transmutation",
	Type.CONJURER: "Conjuration",
	Type.SPECIALIST: "Specialization",
	Type.MANIPULATOR: "Manipulation",
	Type.EMITTER: "Emission",
}
const KANJI := {
	Type.ENHANCER: "強化系",
	Type.TRANSMUTER: "変化系",
	Type.CONJURER: "具現化系",
	Type.SPECIALIST: "特質系",
	Type.MANIPULATOR: "操作系",
	Type.EMITTER: "放出系",
}
## What water divination shows for each type: hands around a glass of water
## with a leaf floating on it, performing Ren.
const DIVINATION := {
	Type.ENHANCER: "The water rises and spills over the rim.",
	Type.TRANSMUTER: "The water looks the same, but its taste has changed.",
	Type.CONJURER: "Impurities form and drift in the water.",
	Type.SPECIALIST: "Something that fits no other sign happens.",
	Type.MANIPULATOR: "The leaf moves on its own.",
	Type.EMITTER: "The water changes colour.",
}
## The order categories are usually listed and bound to keys 1–6.
const LIST_ORDER: Array[int] = [
	Type.ENHANCER, Type.TRANSMUTER, Type.EMITTER, Type.CONJURER, Type.MANIPULATOR, Type.SPECIALIST,
]

const _AFFINITY_BY_DISTANCE: Array[float] = [1.0, 0.8, 0.6, 0.4]


## Steps around the hexagon between two categories (0..3).
static func distance(a: int, b: int) -> int:
	var d := absi(a - b) % COUNT
	return mini(d, COUNT - d)


## How much of `category` a user of type `user` can master (0..1).
static func affinity(user: int, category: int) -> float:
	if category == Type.SPECIALIST and user != Type.SPECIALIST:
		return 0.0
	return _AFFINITY_BY_DISTANCE[distance(user, category)]
