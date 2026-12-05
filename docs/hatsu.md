# Hatsu

A Hatsu is a Nen user's own ability. Nen World has two layers of it:
- a **classic technique** per type, the first real Hatsu an apprentice learns
- a **composed Hatsu**, assembled from parts in the builder: up to three moves, bound by vows, grown by mastery

| Class | File | Test |
|---|---|---|
| `HatsuTechnique` (+ one per category) | `scripts/nen/hatsu/` | `tests/test_hatsu_body.gd` |
| `HatsuDesign` | `scripts/hatsu/hatsu_design.gd` | `tests/test_hatsu_design.gd` |
| `HatsuConditions`, `HatsuVows` | `scripts/hatsu/hatsu_conditions.gd`, `hatsu_vows.gd` | `tests/test_hatsu_design.gd` |
| `HatsuParts`, `HatsuPresets` | `scripts/hatsu/compose/` | `tests/test_hatsu_compose.gd`, `test_hatsu_round3.gd` |
| `ComposedHatsu` | `scripts/nen/hatsu/composed.gd` | `tests/test_hatsu_compose.gd` |
| `HatsuCarrier` + `carriers/*` | `scripts/hatsu/compose/` | `tests/test_hatsu_compose.gd` |
| `HatsuEffects`, `NenEffects` | `scripts/hatsu/compose/` | `tests/test_hatsu_effects.gd` |
| `HatsuTint` | `scripts/hatsu/compose/hatsu_tint.gd` | `tests/test_hatsu_tint.gd` |
| `HatsuDraft` (builder logic) | `scripts/hatsu/ui/hatsu_draft.gd` | `tests/test_builder_draft.gd` |
| Duel simulator | `scripts/hatsu/sim/` | (it is the test) |

## Classic techniques

| Category | Technique | What it does |
|---|---|---|
| Enhancement | **Surge** | Pours aura into the body itself: stronger, faster, tougher while it lasts |
| | **One Point** | All the aura pooled into the right fist |
| Transmutation | **Cling** | Aura on the palms and soles turned tacky: climb and crawl walls with planted limbs |
| | **Current** | Aura on the fists turned to electricity |
| Emission | **Aura Shot** | A ball gathered between the palms and thrust out. Its damage falls off with distance |
| Conjuration | **Condensed Slab** | Aura pressed into a real, solid object: cover, a step, a wall |
| Manipulation | **Puppet Line** | A thread of aura into a loose object, then steered or thrown |
| | **Sentinel** | An object soaked in aura that acts on its own |
| Specialization | **Foresight** | A reflex state: the world slows around you |
| | **Rewind** | The last seconds of the body's path kept, and returned to |

Each category's techniques can also run as **carriers** inside a composed Hatsu.

## Composed Hatsu

A Hatsu has **1–3 moves**, like a fighter's three variations of one ability. Each move is made of:

| Part | Meaning | Count |
|---|---|---|
| **Carrier** | How the aura reaches the world | 21 |
| **Property** | What the aura is like (optional) | 8 |
| **Effects** | What it does to whatever it reaches, each at Light, Firm or Deep | 1–3 per move, 15 to choose from |
| **Trigger** | When it fires | 7 |

Every part belongs to a Nen category. **Its strength is the user's affinity for that category**: an Emitter's shot is strong, the same Emitter's conjured chain weak.

### Carriers

| Category | Carriers |
|---|---|
| Enhancement | Whole Body (`body`), Laden Blows (`strike`), One Point |
| Transmutation | Tacky Grip (`cling`), Current |
| Emission | Aura Shot, Seeker Orb, Aura Mine, Ray (`beam`), Expanse (`field`), Relay Burst |
| Conjuration | Condensed Slab, Bulwark, Rising Pillar, Tether, Conjured Arm (`weapon`) |
| Manipulation | Puppet Line, Sentinel, Possession (`puppet`) |
| Specialization | Foresight, Rewind (Specialists only) |

### Properties
Every property is Transmutation; `plain` is free.

**Plain · Elastic · Adhesive · Edged · Electric · Heavy · Mist · Barbed**

Each changes how the carrier behaves and looks. For example, an elastic tether stretches and snaps back, and a heavy shot drops and hits like wet stone.

### Effects

| Effect (id) | Category | |
|---|---|---|
| Impact (`impact`) | Enhancement | Damage through `DamageModel` |
| Mending (`heal`) | Enhancement | Restores health |
| Hardening (`shield`) | Conjuration | Raises defence for a while |
| Repulsion (`knockback`) | Emission | Thrown away from the contact |
| Reeling (`pull`) | Manipulation | Drawn toward the user |
| Command (`compel`) | Manipulation | Forced to move as the user steers, briefly |
| Brand (`mark`) | Manipulation | Tagged: found anywhere, and other moves home in on it |
| Binding (`bind`) | Conjuration | Held fast |
| Node Seal (`seal`) | Conjuration | Nodes forced shut (Zetsu) for a while |
| Drag (`slow`) | Transmutation | Movement dragged down |
| Jolt (`stun`) | Transmutation | Can't act for a moment |
| Siphon (`drain`) | Specialization | Aura taken and given to the user |
| Exchange (`swap`) | Specialization | User and target trade places |
| Unveiling (`reveal`) | Specialization | In-hidden things shown as if by Gyo |
| Covenant (`pact`) | Manipulation | A term pressed into the body: striking the user breaks it, and it strikes back |

Lasting effects live on the target's `NenEffects` and each has its own look (`effects/*_visual.gd`) and a caption over the body ("BOUND · DRAINED").

### Triggers

| Trigger | Name | |
|---|---|---|
| `press` | On Press | Fires at once |
| `charge` | Charged | Hold to gather, release to fire; stronger the longer the gather (×1.3) |
| `after_strike` | Follow-through | Waits in the fist; fires when one of your blows lands |
| `on_hit` | Riposte | Waits under the skin; answers the instant you are struck |
| `proximity` | Lying in Wait | Set, it fires when someone comes close |
| `delay` | Fuse | Set, it fires by itself after a fixed time |
| `echo` | Echo | Fires, then a fainter copy follows a moment later |

## Memory capacity

A mind holds **100** capacity (`HatsuDesign.CAPACITY`). The cost of each part is:
- its base cost
- plus, for every tunable, `cost × scale × value`
- all multiplied by its category's **distance from the user's type**: ×1.0 for your own type, then ×1.35, ×1.8 and ×2.4 for the opposite

An effect's level scales its cost and strength. A home-type move of a carrier and two effects takes about 22–32, so **three moves fit only when they stay close to the user's nature**. A design that is too full can't be sealed.

## Conditions and vows

Limits make an ability stronger, by how much they restrict it (`HatsuConditions`). Each is something the game can see happen, never flavour text. A design can carry only a few.

| Kind | Conditions |
|---|---|
| **Precondition**: the ability won't start unless it holds | Follow-through (a strike just landed), Rooted (standing still), Last Reserves (low aura), Answer Only (struck first), Spoken Name (chanted) |
| **Cost**: paid on every use | Spent Nodes (forced Zetsu after), Blood Price (health), Counted Uses (a few per session) |
| **Vow**: a promise kept while in use; breaking it is punished as sworn | Blind Oath (no Gyo), Quiet Oath (no Ren), Oath of Ground (don't move), Oath of Answer (only in answer to a blow) |

A vow's level is the penalty sworn: *sealed for 3 minutes* (×1.4), *aura burnt out, 45 s of Zetsu* (×1.8), or *the ability is lost* (×2.4). `HatsuVows` enforces them in play, and `VowBreakEffect` shows the aura snapping shut.

## Mastery

Every move of your own Hatsu has its own **mastery** (0–1), grown by using it well (`NenProgress.hatsu_mastery`). The written values sit at mastery 0.5. Each aspect scales from its value at mastery 0 to its value at mastery 1:

| Aspect | At mastery 0 → 1 |
|---|---|
| potency (effect strength) | 0.82 → 1.15 |
| steady (carrier holds, flight) | 0.80 → 1.12 |
| duration | 0.80 → 1.20 |
| cost (AP) | 1.25 → 0.72 |
| form (charge, forming speed) | 0.75 → 1.30 |
| tempo (a carrier's windup) | 0.80 → 1.35 |

- **Milestones** at 25 / 50 / 75 / 95% show a progress slip. At *skilled* and *mastered*, the carrier's signature tunable is refined, e.g. "your tether reels faster now".
- **Balance:** a clumsy move does about 70% of its written damage per AP, a mastered one about 150%. You feel the difference, but it never decides a fight alone; a type match is worth more.

## Colour

The plain aura is always white smoke. **What a Hatsu makes takes its own colour** (`HatsuTint`):

| Rule | |
|---|---|
| Order | A move's own tint → the design's chosen colour → a story character's signature → derived |
| Derived from the property | elastic violet-pink, adhesive gum pink, electric pale blue, heavy deep amber, mist grey-teal, barbed crimson, edged steel white-cyan |
| Leaned 20% toward the type | Enhancement warm white, Transmutation pearl lilac, Emission bright, Conjuration blue-white, Manipulation cool, Specialization opal (slow shimmer) |
| Always luminous | Saturation ≤ 0.62 and value ≥ 0.86, so colours read as coloured smoke (never neon) and show at night |

- **Where you choose it:** in the builder's Name step: Auto, one of 12 smoke colours, or fine-tuned by hue and brightness. It's saved in the design (`"color": "#rrggbb"`); old saves derive one.
- **Where it shows:**
  - Every carrier, effect, cast flash (`HatsuFlash`) and impact accent.
  - The caster's own aura flame, but only while a move is charging or out. It drains back to pure white afterwards.
- **Who has one:** Tsumugi, Oboro and every wanderer (deterministic from their design and name). Other players' colours travel with their design.

## Using a Hatsu in a fight

**Take highlight** (`TakeHighlight`): with a Puppet Line or Sentinel move equipped, loose objects in reach near the crosshair get a faint aura outline in the move's colour, and the one a tap would take is brighter. It uses the same reach and aim rules as the take itself (including a design's reach), and hides while the line is out or the nodes are shut. Low quality: one shell, half the scan rate.

Casting is one input, and a skilled user casts faster, cheaper and more hidden than a novice (`ComposedHatsu`, `tests/test_hatsu_combat.gd`).

**Inputs**
- **Keyboard:** **1 / 2 / 3** cast that move directly: a tap is a press, and holding charges, aims or holds, depending on the trigger. **V** uses the last move.
- **Controller:** hold **d-pad left** and press **X / Y / B** for moves 1 / 2 / 3. A tap of d-pad left uses the last move, and holding it charges the last move. With a single move, d-pad left works as before.
- **Guard + Hatsu** steps to the next move without casting.
- **Feint:** guard + a cast input (guard + 1/2/3; pad: guard + d-pad left + X/Y/B) plays only that move's tell, for 2 AP. It baits a reader: opponents who know the tell may react, and repeated bluffs make them trust your tells less. You can't feint while a tell is still playing.

**Flow**
- **Speed:** a press-trigger move starts in the same physics tick.
- **Buffer:** a press blocked by a swing, a stun or a carrier cooldown is held for 150 ms (up to 0.6 s while the key stays down).
- **Chaining:**
  - Strike → Hatsu: a landed strike cancels into the cast at the end of its active frames. A whiff waits for its recovery, by the same rules as strike chains.
  - Hatsu → strike: after a cast, strikes wait a short follow-through (0.24 s for a novice, 0.08 s mastered). A cast that reaches a person ends the wait at once.
- **Charging:** a tapped charge move snaps out at once with a little charge (none for a novice, 0.13 as written, 0.40 mastered). You can walk while charging, at 50–85% speed by mastery.
- **Aim:** casts aim at the lock-on target. Without a lock they aim at the crosshair, bent toward a nearby body (5°–9°, by mastery).
- **The tell:** every cast shows a short, readable tell (a flick of the hands, a puff in the move's colour, a whoosh) that never delays the cast. It lasts 0.32 s for a novice, 0.21 s as written and 0.10 s mastered.

**Nen skill makes the Hatsu better.** Every factor is 1 for a move as written with no lean, so balance numbers are unchanged:

| Skill | Effect on the Hatsu |
|---|---|
| Move mastery | Potency, steadiness, AP cost, charge speed and carrier tempo (see [Mastery](#mastery)), plus the tell, follow-through, aim assist, snap charge and walking speed |
| Ryu split | Offence effects (impact, knockback, drain, stun, pull) gain up to +20% × lean × Ryu skill. Defence effects (shield, heal, bind, seal, slow) gain the other way |
| Shu (once learned) | Conjured carriers (slab, bulwark, pillar, tether, weapon, puppet line) and their effects gain up to +20% |
| In | A cast under In cloaks its carrier and tell by the veil's strength, so only Gyo sees it. Costs extra AP: 5 AP for a novice down to 1.5 for a master (× concealment) |
| Gyo | Mines and proximity traps are always partly hidden (at least 0.35), and fully hidden under In. Gyo reveals them |
| En | Other users' traps inside your En sphere are sensed and pinged, even under In |

**The Hatsu bar** (`HatsuBar`, above the type panel) shows the three moves for each slot:
- the key or pad chord
- the name and mastery pips
- the AP of the last use
- its state: ready, gathering, waiting, armed, fuse, out or cooldown

The last move used is lit, and a slot flashes on press. A strip above it shows a hidden cast (隠 +N AP), the Ryu lean's effect (攻 / 守), and traps sensed by En (罠).

**Costs:** a cast costs AP, a held cast costs upkeep, and a charge costs extra (`ComposedHatsu.CHARGE_COST`).

**Information:** opponents learn your Hatsu by watching it, being hit by it and reading it with Gyo, and you learn theirs the same way. A known move is weaker against the one who knows it, and an unknown one lands harder. See [the information war](combat.md#the-information-war).

## The builder

Open it from the journal's Hatsu page (Tab), or in the story through Oboro's Hatsu trial. The `HatsuBuilder` is a washi sheet in sumi ink over the paused game, with a dark capacity panel beside it. It has five steps:

1. **一 Begin:** a blank sheet or a preset. Each preset says what it is, who it suits, how well it fits your type, and what it would take of your memory.
2. **二 Moves:** add, reorder and rename moves, then pick each part:
   - carriers are grouped by category with your affinity for each
   - properties have a living swatch
   - effects come at three levels
   - tunables are brushed sliders

   Clashes are marked and explained, never silently refused. The move reads back as one plain sentence (`HatsuParts.describe`).
3. **三 Limits & Vows**
4. **四 Name** and **colour**
5. **五 Seal:** hold an ensō to seal. A calligraphy scroll ceremony and an aura pulse follow.

**Modes:**
- **Create** a new ability, **review** a sealed one, or **rewrite** it.
- In free training, rewriting is free. In the story only Oboro opens a rewrite, and forgetting the old ability scars part of your memory capacity for good.
- **Try it** (free training): the draft is applied, you're set on the dojo mat facing the dummies, and going back restores your design.

**Presets** (`HatsuPresets`), all original. Each is explained move by move in the [Hatsu catalog](hatsu-catalog.md):

| Type | Presets |
|---|---|
| Enhancement | Mending Knuckle, Anvil Fall, Second Thunder |
| Transmutation | Rubber Snare, Hook and Thorn, Tar Step |
| Emission | Lamplighter, Grey Tide, Lantern Volley |
| Conjuration | Tally Blade, Iron Vine, Stone Bell |
| Manipulation | Hollow Crown, Kite Warden, Handshake, Oathkeeper |
| Specialization | Changeling Step, Debt Collector, Sleepwalker |

## The in-game guide

Every Hatsu explains itself in the game (`HatsuGuide`, `scripts/hatsu/guide/`, `tests/test_hatsu_guide.gd`). The guide covers:
- **Overview:** the idea, a "how to play it" line, your fit and capacity.
- **Per move:**
  - how to cast it, with your live keys
  - what it needs (a loose object, a mark, a target in aim…)
  - what each effect does and how long it holds
  - its strength and cost for your type
  - its mastery and next milestone
  - an honest "watch out" list
- **Rules:** every condition and vow, with what breaks it and the sworn penalty, plus the general rules (type distance, capacity, mastery, being read).

**Where to read it:**
- the F3 range panel's *How it plays* sheet, beside the list
- a *How to cast* strip on the range readout
- the journal's *How it plays* spread for your own Hatsu, right after the Hatsu spread

When a cast finds nothing to work on, the status line says so (e.g. "Nothing loose in reach: aim at a crate, stave or stone").

## The Hatsu test range (free training)

A place to try every Hatsu quickly and see the numbers (`scripts/hatsu/range/`, `tests/test_hatsu_range.gd`).

**Keys**

| Key | Action |
|---|---|
| **F3** | Open the range panel (pauses the game) |
| Arrows / d-pad | Move through the panel |
| Enter / click / A | Wear the selected design |
| ← / → | Change the mastery stop |
| LB / RB (panel open) | Step designs on a pad |
| **[ / ]** | Previous / next design, without the panel |
| **Backspace** | Reset the numbers |

**When it's available:** in free training only, once your nodes are open. It's offline only, and not while the builder is open.

**The panel**
- **Designs:** your own Hatsu, every preset grouped by type, and a random design per type.
- **Switches:**
  - *Keep my type*: by default your type follows the design.
  - *Mastery*: yours, novice, steady, as written, skilled or mastered.
  - *Endless aura*: on by default.
- **Buttons:** *Go to the range*, *Call Tsumugi*, *Reset stats*, *Leave range*.

**What changes and what's restored:** a design is worn like a Try-it, so your saved design, type and mastery are never written. They're all restored, along with your position, when you leave the range, open the journal or leave free training. A vow that would cost you the ability can't wipe your saved design while you're testing.

**The range** is on open ground east of the dojo. Its targets exist only while you're testing:

| Target | For |
|---|---|
| Training dummy | Plain hits, damage, effects |
| Strafer (a sled on a track) | Aim, leading, seekers, beams. Bind stops it, stun halts it, slow drags it, compel steers it, knockback is measured |
| Guard post | Keeps a Ryu guard up and turns to you. Blows from the front are blocked and wear it until it breaks; blows from behind or below land |
| Plank wall | Shots, mines, anchors, anything that sticks |
| Loose props (crates, staves, stones) | Puppet line, sentinel, tether, knockback on objects |
| Tsumugi (on call) | A real bout against someone who fights back and learns |

**The readout** (right edge) shows:
- the Hatsu's colour, its name, your type, its fit and your mastery
- the **last cast:** its trigger, the AP it cost (lump, gather and upkeep), its time to contact, and whether it was hidden or seen
- the **last contact:**
  - damage
  - each effect with its level, and a live bar for how long it really held
  - knockback distance
- the **session:** casts, hits, damage per AP, the hidden/seen count, and the last six casts

## Balance: the duel simulator

```sh
godot --headless --path . -s scripts/hatsu/sim/duel_sim.gd -- --random=40 --seeds=2
```

**What it runs:** every preset, plus N random valid designs per type, fought against scripted opponents.

**What it reports:**

| Metric | Meaning |
|---|---|
| win | Share of duels won |
| ttw | Time to win |
| power | 1–1.5 for a win (by speed), or partial credit for a loss |
| edge | Power over bare fists |
| d/AP | Hatsu damage per AP spent |
| held | Share of the fight the opponent could not act |
| seal | Share of the fight the opponent's nodes were sealed |
| sus | Self-sustain: health mended plus AP drained |
| c.eff | Capacity efficiency |

**Aggregates:** power by type and by distance from type, with and without conditions, each part's lift, and the worst chain-lock seen.

**Options:**

| Option | Effect |
|---|---|
| `--only=<preset>` | Run one preset |
| `--as=<type>` | With `--only`, put the preset in another type's hands |
| `--mastery=X` | Perform every move at mastery X |
| `--experiments` | Distance-penalty and vow-gain tests |
| `--csv=<path>` | One row per design |
| `--no-dr` | Diminishing returns off |
| `--seed=N` | Fix the seed |
| `--knowledge[=X]` | The opponent has read the design (brace X, default 1): how much a design leans on surprise |

**Targets:**
- every preset at power ≥ 0.85
- type averages within about 0.1 of each other
- no chain-lock that keeps an opponent helpless for long

## Adding a part

Follow the `hatsu-part` skill (`.claude/skills/hatsu-part/SKILL.md`):
1. Declare the id in `HatsuParts` with its category.
2. Write the carrier script (`carriers/<id>.gd`, with `part_params()` for its tunables) or the effect in `HatsuEffects` (`effect_params(id)`).
3. Give it a look that uses `HatsuTint`, a Low path and a sound (`scripts/audio/hatsu/`, `tools/audio/gen_hatsu.py`).
4. Add unit tests, then check it in the duel sim.
