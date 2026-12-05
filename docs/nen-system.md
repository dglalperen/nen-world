# The Nen system

The core of the game. Each rule here lives in a pure-logic class with headless tests. The visuals and sounds only read it.

| Class | File | Test |
|---|---|---|
| `AuraState` | `scripts/nen/aura_state.gd` | `tests/test_aura_state.gd` |
| `AuraFlow` | `scripts/nen/aura_flow.gd` | `tests/test_aura_flow.gd`, `test_ryu_bias.gd` |
| `NenStats` | `scripts/nen/nen_stats.gd` | (through the tests above) |
| `NenProgress` | `scripts/progression/nen_progress.gd` | `tests/test_nen_progress.gd` |
| `NenType` | `scripts/nen/nen_type.gd` | `tests/test_nen_type.gd` |
| `InVeil`, Ken, Shu | `scripts/nen/in_veil.gd`, `aura_state.gd`, `shu_coat.gd` | `tests/test_ken_in_shu.gd` |
| `NenController` | `scripts/nen/nen_controller.gd` | (glue: input → logic → visuals) |

## Aura and AP

Aura is measured in **aura points (AP)**. The body produces aura into a reserve (`reserve_max`, `regen`). The shroud's **intensity** is relative: 0 means no aura, 1 a steady Ten, and above 1 reinforced.

| Mode | What happens |
|---|---|
| `DORMANT` | Nodes never opened. Aura seeps away unseen and there's no Nen input |
| `LEAK` | Nodes open but uncontrolled: aura drifts off (`leak_rate`), and you can see it pouring |
| `TEN` | Aura held around the body at a small upkeep, below regen so it can be kept up. A novice's Ten (`ten_stability` < 1) flickers and leaks under strain |
| `ZETSU` | Nodes closed: no shroud, nothing lost, faster recovery, but the body is bare (defence density 0) |
| `REN` | Aura pushed out past Ten. The cost rises steeply, with (intensity − 1)^1.5. Power builds up toward the held input |
| Ken (a flag on `REN`) | Ren held steady at an even, high intensity (`ken_output`) for as long as `ken_endurance` lasts. Near the end it sags, and at the end it gives out back to Ten. Blows taken in Ken cost AP |

**Exhaustion:** when the reserve runs dry, the nodes slam shut for `exhaust_time` seconds.

## Where the aura sits: AuraFlow

The shroud is split between body regions: head, eyes, torso, both arms and both legs. At rest each region holds a share proportional to its surface. Everything else in the game reads `flow.density(region)`: 1.0 is a Ten-covered region, 0 is bare, and above 1 is reinforced.

| Technique | Effect | Limited by |
|---|---|---|
| **Ryu** | Moves part of the aura into one or a few regions. Strikes pull it to the striking limb, and the guard to the forearms | `ryu_max_focus` (largest share), `ryu_flow_rate` (speed) |
| **Ko** | All aura into one region. That region becomes devastating, and every other region is as bare as in Zetsu | `ko_charge_rate`. Gathers in the right fist (apprentice) or the core (once learned), then snaps into whichever limb strikes (`release_ko(region)`). A slow snap lands thinner (`ko_arrival`) |
| **Gyo** | A share gathers in the eyes. You can see things hidden with In, and read other fighters' aura | Proficiency: a novice's Gyo is slow and faint, a master's instant and clear. The reading falls off with distance (`GyoReading`) |
| **En** | The shroud spreads into a sphere, and every body inside is felt (pings, markers, and Nen users beat stronger) | The cost grows with radius². `en_steadiness`: a novice's sphere wavers |

### The Ryu split (offence vs defence)

On top of the automatic Ryu of strikes and guards, you choose how the whole shroud **leans** (`AuraFlow.set_bias`):
- **The scale:** −1 is all defence, +1 all offence. It shows as percentages, so a bias of 0.4 reads "70 / 30".
- **Offence lean:** the limbs carry more and the torso and head less. Strikes and kicks deliver more, the guard less.
- **Defence lean:** the torso and head thicken. The guard is reinforced and strikes carry less.
- **Skill:**
  - A novice leans 60/40, slowly.
  - Free training allows 80/20.
  - A master leans 90/10, quickly.
- **No cost:** the lean itself costs no AP. Ko overrides it, it relaxes to 0 while the nodes are shut, and it does nothing until Ryu is learned.
- **Reading an opponent:** `AuraFlow.read_bias(flow, gyo, hidden_by_in)` is what an observer sees.
  - With Gyo and no In: the true lean.
  - With Gyo against In: a blurred half of it.
  - Without Gyo: a vague, noisy lean.
  - Without Gyo against In: almost nothing.

The opponent AI uses the same reading.

## In, Ken and Shu

These are done as a base principle with the guard held, so a controller needs no extra buttons:

| | Input | Rule |
|---|---|---|
| **Ken** | guard + Ren | Ren held steady; it stays on until you release it, Zetsu, or the endurance runs out |
| **In** | guard + Zetsu | An "advanced Zetsu for the aura alone": the nodes stay open and every technique keeps working, but what shows is thinned (`InVeil.strength`). Ren and Ken limit how deep it settles; striking or being hit flares it for a moment. Gyo sees through it (`visibility(strength, gyo)`): a light Gyo is beaten by a deep In, and a full Gyo always sees a good part |
| **Shu** | guard + Ten | Coats a held object with the arm's aura. The object then hits harder (`hardness + coat × shu_density × arm_density × gain`) and stops snapping on real blows |

## Strength from the aura

The shroud's intensity strengthens the body (`strength_per_intensity`). `NenController.strength_multiplier` is a force multiplier used for pushing and movement. Damage takes only its fourth root, so Ren isn't counted twice (see [combat.md](combat.md#damage-model)).

## Growth: NenProgress

Power is **three qualities, not one level.** In the source, raw power rarely decides a fight: control and information do.

| Quality | Meaning | Drives |
|---|---|---|
| **Quantity** | How much aura is held | `reserve_max`, `regen` |
| **Output** | How much can be pushed at once | `ren_ceiling`, `ren_charge_rate`, `ren_cost` |
| **Control** | How precisely and fast it moves | `flare_rate`, `settle_rate`, Ryu, Gyo, En, `ko_charge_rate` |

- A quality's level is `1 − exp(−experience / SOFT_CAP)`, so early training counts a lot and later training less.
- `train(strain)` turns effort near your limit into experience. Strain below a floor teaches nothing, and gains grow with the square of how close to the limit you were.
- **Fatigue** tapers a session, and rest (sleep, or meditating in Zetsu) brings it back.
- **Techniques** start locked and open one by one, through a mentor's trial or a first success. Each has a proficiency from 0 to 1 that changes how it *behaves*, not just its numbers.
- **Sandbox mode** (free training and every scripted test) unlocks everything at the base stats.
- Training happens through ordinary play and at the valley's training spots (see [story-and-world.md](story-and-world.md)).

## The six types

Every Nen user is born with one type (`NenType.Type`, ordered clockwise around the hexagon):

**Enhancer → Transmuter → Conjurer → Specialist → Manipulator → Emitter**

- **Affinity by distance on the hexagon:** your own type 100%, its neighbours 80%, two steps away 60%, the opposite 40%.
- **Specialization** is usable only by Specialists.
- **Affinity sets** the strength of every Hatsu part of that category and its memory cost (see [hatsu.md](hatsu.md)).

**Water divination** (`scripts/world/divination_station.gd`): hold Ren with your hands around the glass, and the water and leaf show your type:
- Enhancer: the water rises.
- Transmuter: the taste changes.
- Emitter: the colour changes.
- Conjurer: grains appear.
- Manipulator: the leaf moves.
- Specialist: something else entirely.

**Temperament** (`scripts/story/temperament.gd`): in the apprenticeship, the type isn't random. It leans from how you played the onboarding:

| How you played | Leans toward |
|---|---|
| Rushing straight at things | Enhancer |
| Detours and tricks | Transmuter |
| Impatience | Emitter |
| Care and patience | Conjurer |
| Order and rhythm | Manipulator |

Several distinct unusual behaviours are needed for Specialist.

## Hidden things

Nodes in the `in_hidden` group are invisible to plain sight and fade in with `set_gyo_reveal(amount)` while Gyo is up. The valley hides several of them:
- a message brushed on the south wall
- footprints
- a needle in a crate
- a thread on a pebble
- the mentor's numbers in the Gyo trial

A remote player's In and a cloaked Hatsu use the same reading.
