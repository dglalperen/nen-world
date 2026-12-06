class_name IslandRules
extends RefCounted
## CONTRACT (main agent). The fixed rules of the Isle of Slips (Fudajima),
## shared by every system that touches the island. Change a number here and
## everything follows; change a rule's meaning only with the main agent.
##
## The fiction: the island is a Hatsu. A long-dead Nen master conjured it
## and bound it with conditions; those conditions are the rules every
## visitor lives under, and they are why the island is so strong (a Hatsu
## grows with its limits). Everything of worth on it is sealed into paper
## slips (fuda).
##
## The rules, as the game enforces them:
## - One island is one world (one server). Its slips are finite: each
##   treasure exists in at most `copies` copies on the whole island at once
##   (SlipCatalog). A slip that dissolves or is spent frees its copy.
## - Every visitor carries a slip case: POCKETS pockets. Pocketed slips stay
##   sealed. A slip just taken is loose: it dissolves after LOOSE_LIFE
##   seconds unless pocketed, and at most LOOSE_MAX can be loose at once
##   (the oldest dissolves first).
## - Winning: the first visitor whose pockets hold one of every slip in the
##   register (SlipCatalog.register()) wins the island. The island records
##   the winner and closes: no new treasures are made, visitors may stay.
## - Yielding (beaten, health at the yield point): every loose slip
##   dissolves. Pocketed slips are kept.
## - Death (health reaches zero with ISLAND_LETHAL on, or a lethal rule):
##   the visitor's whole case dissolves and they are barred from this island
##   for good (by their profile token; in single-player, by the save). They
##   are sent back to the valley.
## - Leaving by the pier keeps the case; the island remembers it for the
##   next visit (persistent per island).

## Pockets in a case. The register (~20 treasures) plus room for workings.
const POCKETS := 32
## Seconds a loose (unpocketed) slip lasts before it dissolves.
const LOOSE_LIFE := 120.0
## Most loose slips at once; taking another dissolves the oldest.
const LOOSE_MAX := 6
## Health share at which a fighter on the island yields instead of dying,
## when the blow is not lethal. Below it, with a lethal blow, they die.
const YIELD_AT := 0.0
## On the island, blows can kill: a fighter at 0 health who takes a hard
## clean hit (a Ko, a heavy, a Hatsu impact at Deep) dies instead of yielding.
const ISLAND_LETHAL := true
## A blow with no move behind it (a Hatsu impact, an aura shot, a thrown
## object) counts as hard enough to kill at this much damage after the
## defender's aura. Ko blows, heavies and Kind.KO moves are hard by kind.
const LETHAL_HIT_DAMAGE := 14.0
## Seconds a visitor is protected after arriving (no slips can be taken
## from them, no lethal blows): time to get one's bearings.
const ARRIVAL_GRACE := 20.0
## How many AI rival hunters live on a fresh island (first playable).
const RIVALS := 3

enum Outcome { NONE, WON, DIED, YIELDED, LEFT }
