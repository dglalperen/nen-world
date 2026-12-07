# Combat

Fighting in Nen World is two contests at once: a *physical* one (timing, spacing, reading the opponent's tells) and an *aura* one (where your aura sits when a blow lands). The same rules apply to every fighter: the player, Tsumugi, the wanderers and Oboro.

| Class | File | Test |
|---|---|---|
| `PlayerCombat` | `scripts/combat/player_combat.gd` | `tests/test_combat_depth.gd`, `test_moveset.gd` |
| `StrikeSequencer`, `StrikeMove`, `Strike` | `scripts/combat/strike_*.gd`, `strike.gd` | `tests/test_moveset.gd` |
| `DamageModel` | `scripts/combat/damage_model.gd` | `tests/test_combat.gd`, `test_damage_balance.gd` |
| `GuardState` | `scripts/combat/guard_state.gd` | `tests/test_guard_state.gd` |
| `Grapple` | `scripts/combat/grapple.gd` | `tests/test_combat_depth.gd` |
| `OpponentBrain`, `OpponentTier`, `OpponentMoves` | `scripts/opponent/` | `tests/test_opponent.gd`, `test_opponent_live.gd` |

## Moveset

| Move | Input | Notes |
|---|---|---|
| Light string | strike, repeated | Jab → cross → lead hook. A hit (or block) lets the next press cut in |
| Heavy | heavy, or guard + strike (empty hands) | A planted power straight, or an uppercut to finish a string. Longer windup; floors a body it lands on cleanly |
| Charged heavy | hold heavy | Held at 75% of the windup, charges for up to 0.6 s: more damage and knockback. At full charge it breaks a guard |
| Kick | kick | Sweeps the shin and foot. Ryu goes into that leg, so leg density decides kick damage |
| Axe kick | guard + kick | A downward kick |
| Grab → throw | strike + kick together | Unblockable and slow to start. A connected hold becomes a lift and throw that launches |
| Air strike / stomp | strike / kick or heavy in the air | The stomp drives the body down and ends on a punishable landing |
| Dash-in strike | strike out of a step or a sprint | Carries the run's speed: hits harder, pushes further (momentum). At a sprint, a kick is a flying kick off a hop |
| Held object | strike with a stave in hand | Swings along the stave at the object's density; guard + strike throws it. A bare stave snaps on a real blow; a Shu-coated one holds |

**Cancels and buffering:**
- Presses made during a strike are buffered.
- A step may cut into:
  - a move's windup: a free feint
  - its recovery after contact, for a small AP cost
  - a whiff's late recovery, for more AP
- The guard cuts in only after contact.
- A landed uppercut can be jump-cancelled into the air.
- A heavy or kick that misses earns extra recovery that can't be cancelled (`whiff_recover`), so it can be punished.

**Aim:** with lock-on, strikes turn to the target, the step circles it, and the camera frames both. Without lock-on, a target in front still pulls the strike. The fist aims at the head or the body depending on camera pitch. A low target (a chest on the ground, a crouching beast: colliders under 1.3 m tall) is aimed at just under its top (`Strike.aim_point`): punches sink into the knees and fold over a downward fist, kicks drop the shin to its height, stave chops come down onto it. Hatsu seekers use the same aim point.

## Defence

`GuardState` makes the guard a skill rather than a held button:

| | Rule |
|---|---|
| **Parry** | A guard raised within **0.14 s** before a blow arrives turns it aside for free. The attacker is opened up, and the next blow within **0.6 s** is a **counter** (more damage, a sure stagger). Re-raising within 0.6 s of the last window gives no new one, so mashing doesn't work |
| **Block** | Every blocked blow wears the guard by the move's `guard_wear`, divided by the forearms' aura density (a Ryu guard wears far slower; a Zetsu guard twice as fast). Holding the guard recovers slowly, lowering it quickly |
| **Break** | A guard worn to nothing breaks: no guard for **1.1 s**, and that blow lands |
| **Grab break** | Press guard or strike as the hands land, or within the break window, to slip free |
| **Step** | The aura step has an evasion window that blows pass through |

**Taking blows:**
- A flinch depends on where it lands: the head snaps, the body folds, the legs buckle.
- A hard, clean hit staggers, and a heavy one knocks down.
- A blocked blow shows white aura splashing off the forearms. It's denser the more Ryu they hold.
- How you get up is your choice: plain, a kip-up (jump), or a roll away (step).

## Combos and pressure

- **Counter-hit:** a blow that lands during the receiver's windup does extra damage and stuns ("COUNTER-HIT"). It works both ways.
- **Launch and juggle:** an uppercut, a throw or a Ko heavy lifts a clean hit. Air blows on that body within 1.6 s are juggle hits with scaled damage, **capped at 3**. Then the body falls and techs.
- **Wall splat:** a body thrown or knocked hard into a wall bounces off and is open for 0.7 s.

## Nen in a fight

| Technique | In combat |
|---|---|
| **Ryu (automatic)** | A strike pulls aura into the striking limb during its windup, so a patient punch lands reinforced and a spammed one thinner. The guard pulls it into the forearms |
| **Ryu split** | Guard + wheel (or d-pad). Leaning toward offence makes blows land harder but leaves you thinner when hit. Opponents read your lean with Gyo, and you read theirs (`RyuSplitRead`) |
| **Ko** | Gather with Ko, then throw any move: the charge snaps into *that* limb (fist, leg, foot). A novice's quick Ko kick lands thinner because the snap hasn't arrived. While charging, every other region is bare, so any hit taken then lands at about 3×. A Ko heavy past half charge launches |
| **Ren flare** | Raising Ren with an enemy close bursts the aura outward: everyone in range is shoved and their windup broken. Costs 8 AP, then a 6 s cooldown (Ren rises without a flare in that time) |
| **Ren held** | Every region thickens, so strikes land harder and the body takes less. Strikes carry extra knockback. Light blows don't flinch you ("ABSORBED"), though heavies, Ko, head kicks, counters and launches still do. Past 4 s it tires and the push sags until you let it down |
| **Ken** | Ren held steady and long, for defence. Blows taken cost AP |
| **Zetsu** | Hides you, but a Zetsu body takes about 3× from a Ten fist |
| **In** | Hides your aura, including your Ryu split, from anyone without Gyo |
| **Gyo** | Shows In-hidden aura, the opponent's lean, and hidden Hatsu parts |
| **Shu** | A coated stave hits like steel and holds |

`CombatTips` shows a short first-time tip for each of these the first time it matters (parry, guard break, counter, Ren flare, Ren held, juggle, Ko into a limb, momentum and so on), and for the Hatsu skills: direct casting, the feint, casting under In, Lying in Wait traps, and the read card and Dossier. Tips are never marked seen during autotest runs or unit tests (`Settings.autotest`).

## Damage model

A blow is a contest between the aura in the striking region and the aura covering the spot it lands on, both read as `AuraFlow` densities.

```
offence  = BODY_OFFENCE + attacker_density, flattened above a Ten fist:
           REF · (1 + OFFENCE_LOG · ln(offence / REF))        (REF = 1.5)
defence  = BODY_TOUGHNESS + defender_density                  (linear)
physical = strength ^ PHYSICAL_EXP
mult     = physical × offence / defence, soft-capped above a knee of 4× toward a ceiling of 7×
damage   = base × mult × (BLOCK_FACTOR if blocked)
```

**Why the asymmetry:** aura hardens a fist far more than it deepens the wound, but a body with no aura has nothing to stop any of it. So offence gives diminishing returns, and defence keeps its full weight.

| Situation | × base damage |
|---|---|
| Ten fist on Ten | 1.0 |
| Ryu fist on Ten | ~1.55 |
| Ryu fist on a Ryu guard | ~0.36 |
| Ten fist on a Zetsu body | 3.0 |
| Zetsu fist on Ten | 0.33 |
| Full Ko on a bare spot | ~5.8 |
| Ren + Ryu heavy on Ten | ~3.5 |

Nothing lands harder than 7× base.

**Objects:** an object has no aura of its own. It strikes with its own hardness (a stick ~0.6, a stone ~0.9). Shu adds the arm's aura to it and makes it tougher.

## Hit feel

- **Hit-stop and slow motion:** requested through `TimeScaleCoordinator`.
- **Camera trauma** on hits.
- **On impact:** `HitEffect` (a white flash and a pressure ring), `DamageNumber`, and `StrikeTrail` (a brief white aura smear behind a fast limb).
- **Sound:** per-material sounds (`NenSfx`, `assets/audio/combat/`).
- **Animation:** procedural, from `CombatPose`, `ReactionPoses` and `ProceduralPose`, with foot IK keeping the feet planted (`PlayerFootIK`, `OpponentLegIK`). The `anim_showcase` suite photographs every strike and reaction.

## Opponents

### Training dummies
`TrainingDummy`: a padded mannequin on a spring post. It reports the density of each hit and can throw telegraphed counter-strikes for sparring practice.

### Tsumugi (sparring partner)
`SparringPartner`: Oboro's other apprentice, an original character who fights by the same rules.
- **Her Nen:** her own `AuraState`, `AuraFlow` and `NenStats`, derived from an `OpponentTier`'s `NenProgress` exactly like the player's.
- **Her fighting:**
  - She holds Ten, and puts Ryu into her striking limb and her guard.
  - She flares Ren when she commits to a heavy.
  - At adept tier she hides her Ryu with In, reads yours with Gyo, and throws a true Ko when she trusts it.
- **Her Hatsu:** *Raw Silk* (Transmutation), on the same carriers as the player's composed Hatsu.
- **`OpponentBrain`:** decides only from what she can *see* (the `Seen` struct, including the Ryu read she gets). `OpponentNotebook` remembers how you fight over a bout.
- **`OpponentTier`:** her reaction time, tell length, feint rate and aura reading all follow from her training. A partner with a quicker Ryu also guards in time more often.
- **Bouts:** in free training, walk up and interact to bow in. She yields at low health.
- **She remembers** (`PartnerProgress`, `user://partner.cfg`): her level and a record of bouts, wins, losses and draws, kept apart for free training and the story (a new apprenticeship resets only the story record). Her bow-in prompt shows the tally. In free training, the third win at Adept earns a **Master** bout: she asks for a real one, and her free bouts stay at Master from then on. In the story she stops at Adept. Challenge-board bouts don't count toward her record.

### Wanderers
`Wanderer`: Nen users passing through the valley.
- Each is generated from a seed (`WandererIdentity`): a name, a story, a look, a type, a tier, a temper, and a composed Hatsu with per-move mastery.
- They can be greeted, read with Gyo (`WandererReading`) and fought.
- The journal's *Encountered* page remembers them.

### Oboro (graduation)
`MentorFighter` and `MentorProfile`: the mentor fights you for real at the end of the apprenticeship, in phases, with their Hatsu *Veiled Moon* (Manipulation).

## The information war

In the source, the best fighters win by **knowing** the opponent's ability and hiding their own. `HatsuKnowledge` (`scripts/nen/hatsu_knowledge.gd`, tested in `tests/test_hatsu_knowledge.gd`) models this for every pair of fighters, in both directions: what you know of them, and what they know of you.

**What is known:** each move of an opponent's Hatsu has four facets, each from 0 to 1. At 0.5 a facet is *glimpsed* ("word?"); at 1.0 it is *known*.

| Facet | Weight in the move's read |
|---|---|
| Carrier | 0.35 |
| Effects | 0.3 |
| Trigger | 0.25 |
| Conditions | 0.1 |

**How you learn:**

| Source | Carrier | Effects | Trigger | Conditions |
|---|---|---|---|---|
| Seeing it used | 0.6 | 0.2 | 0.4 | 0 |
| Being hit by it | 0.3 | 0.7 | 0.2 | 0 |
| Hearing its name | 0 | 0 | 0 | 0.5 |
| **Gyo while it's out** (per second, at full reading) | 0.9 | 0.55 | 0.8 | 0.45 |

- **Gyo teaches most,** and it's the only way to learn conditions besides hearing them.
- **Hidden moves teach nothing:** a move cast under In, or a cloaked carrier, below visibility 0.3 teaches nothing, unless Gyo pierces it. A hidden hit teaches effects at half rate.
- **Familiarity:** fighting the same person again builds it (1 − e^(−bouts/4)), worth up to +0.15 on every read.

**What knowledge changes** (kept modest: it sharpens play, it doesn't win by itself):

| | Effect |
|---|---|
| Brace | A known move's effect is up to 20% weaker. An unknown one lands with +15% surprise |
| Tell highlight | At a read of 0.45 or more, its windup shows a glyph in the move's colour over the target |
| Counter window | At a read of 0.5 or more, a dodge started within 0.1 s of the hit evades it outright. A clean blow during a known tell staggers the caster ("READ") |
| Break-out | You break out of a known bind, seal or stun up to 1.4× faster |
| Wear | After two uses in a bout, each further use of the same move is braced a little more (up to −12%), so spamming one move stops working |
| Traps | A setup the opponent doesn't know about lands at +15%. One they've spotted with Gyo is braced |
| Bluffs | Fake tells lower how far the opponent believes your tells |

**Where you see it:**
- **The journal's Dossier spread** (手の内) lists everyone you've met. For each, it shows their ability with unknown parts as ink blots that fill in as you learn, and "what they know of you".
- **In a fight,** a two-line card over the locked target (`TargetRead`) shows what you know, e.g. "Tether · pulls, binds · on press".

**Persistence:** knowledge of the wanderers and partners is saved (`user://hatsu_knowledge.cfg`, at most 64 records). A returning wanderer remembers you and says so. Knowledge of other players lasts only for the session.

### How opponents use it

The opponent AI (`OpponentBrain`, `KnowledgeWatch`) keeps its own knowledge of *your* Hatsu and fights with it, scaled by tier:

| | Novice | Steady | Adept |
|---|---|---|---|
| Probes before using its Hatsu (s) | 0 | 3 | 7 |
| Hides a cast under In | never | never | 55% (if it uses In) |
| Fake Hatsu tells | 0 | 12% | 30% |
| Saves its best move until you commit | 0 | 30% | 85% |
| Gyo when you go quiet | 0 | 20% | 55% |
| Prefers moves you haven't read | 0 | 35% | 80% |
| Counters your known moves | 15% | 60% | 100% |

- **Probing:** it opens with feints until it has read you, or until you show your own Hatsu.
- **Faking and hiding:** it fakes tells you'd recognise, and hides moves you don't know yet.
- **Gyo:** it uses Gyo when you go quiet or it suspects In.
- **Answering your tells:** against a known tell it responds:
  - a Ren burst against holds up close
  - stepping aside from ranged or area moves
  - a guard otherwise

  Unknown tells get no answer.
- **Novices** stay honest and readable.
- **Temperament changes the style of wanderers** (steady and adept only):
  - calm: probes longer
  - proud: shows off
  - curious: uses more Gyo
  - gruff: never feints
  - playful: fakes and hides more
  - weary: uses less of everything
- **Oboro** is the most cunning of all. The first time any opponent reads you, they remark on it.

### Master level and the challenge board

**Master** (`OpponentTier.Level.MASTER`) sits above Adept. A Master can only be beaten if you use the whole system. It's reached through the challenge board, or in free training by beating Tsumugi three times at Adept (she then fights at Master).

| | Adept | Master |
|---|---|---|
| Reaction (s) | 0.17–0.24 | 0.18–0.22 (never frame-perfect) |
| Tell length | 0.92 | 0.80 |
| Parry | 0.35 | 0.40, up to +0.5 against a steady rhythm |
| Punishes a whiff | 80%, +1.0 m reach | 100%, +1.6 m reach |
| Grab / charged heavy | 0.45 / 0.45 | 0.60 / 0.60 |
| Ren flare / armour | 0.60 / 0.45 | 0.72 / 0.55 |
| Hides casts with In | 0.55 | 0.75 |
| Adapts within a bout | 1.0 | 1.3 |
| Health / aura reserve | 198 / 175 | 212 / 203 |

**What it does:**
- **Rhythm parry:** once it hears a steady beat, it times its guard for your *next* blow.
- **Turtling:** a guard held past 0.6 s gets a charged heavy; past 1.2 s, a grab.
- **Ko:** only into an opening (a whiff, a broken guard, a recovery).
- **Against strings:** a Ren flare, then Ken.
- **Ryu split:** it answers the lean it reads with Gyo.
- **Feints:** it tells a feint from a real whiff.

**Its weaknesses (find them):**
- **Recovery:** after its own heavy it stands open for 0.6 s, or 0.85 s on a miss, with no defence.
- **Aura:** every defence costs AP. Below 28% reserve it's **WINDED**: slower reactions, no flare, no Ko.
- **Feints:** it believes tells it has read, so it bites on a feint about 80% of the time and reels (**FOOLED**). It only partly learns this within a bout.
- **Rhythm:** a varied beat defeats the rhythm parry.

**Challenge board** (`scripts/opponent/challenge/`, `tests/test_challenge.gd`): a wooden board with paper slips just south-east of the dojo, by the Hatsu range. It's available in free training only, offline. Walk up and press interact.

| Choice | Options |
|---|---|
| Opponent | Tsumugi; five fixed wanderers of different styles: Doosa (calm Enhancer), Otaeaen (proud Conjurer), Maworo (gruff Manipulator), Rebifu (playful Transmuter), Chatsune (curious Specialist); **Oboro** (a free rematch, outside the story) |
| Level | Novice, Steady, Adept, Master |
| Modifiers | Their Hatsu unknown, known or fully known to you (your real dossier is untouched); your aura halved |

**Records** (`user://challenges.cfg`) keep wins, losses, best time and fewest hits taken, per opponent and level. A slip gets a red seal once you've beaten that opponent at Master.

**Debrief:** after every challenge bout, a card shows what happened and what to practise.
- **The numbers:**
  - clean hits landed and taken
  - parries on both sides
  - whiffs punished on both sides
  - Ko thrown, landed, and hits taken while gathering
  - time spent in Zetsu or bare
  - their hidden casts, and how many you missed
- **What beat you:** the two or three biggest lessons, picked from what actually happened (`ChallengeLessons`). For example: *"They parried 5 blows: your blows came on one beat… Hold half a beat, or feint."* or *"You never used Gyo, and they hid 2 casts under In."*
- **What you did well:** one line.

**Balance check:** in a headless live sim against Master, a naive scripted player lost 6 of 6 and a good one (parries, punishes the recovery, feints, varies the beat) won 6 of 6.

### Shared move data
`OpponentMoves` describes every opponent's blows as data (tell, active frames, recovery, wear, knockback), so the AI and the tests share one definition.
