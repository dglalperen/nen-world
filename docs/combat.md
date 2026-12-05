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

**Aim:** with lock-on, strikes turn to the target, the step circles it, and the camera frames both. Without lock-on, a target in front still pulls the strike. The fist aims at the head or the body depending on camera pitch.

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

`CombatTips` shows a short first-time tip for each of these the first time it matters (parry, guard break, counter, Ren flare, Ren held, juggle, Ko into a limb, momentum and so on).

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

### Wanderers
`Wanderer`: Nen users passing through the valley.
- Each is generated from a seed (`WandererIdentity`): a name, a story, a look, a type, a tier, a temper, and a composed Hatsu with per-move mastery.
- They can be greeted, read with Gyo (`WandererReading`) and fought.
- The journal's *Encountered* page remembers them.

### Oboro (graduation)
`MentorFighter` and `MentorProfile`: the mentor fights you for real at the end of the apprenticeship, in phases, with his Hatsu *Veiled Moon* (Manipulation).

### Shared move data
`OpponentMoves` describes every opponent's blows as data (tell, active frames, recovery, wear, knockback), so the AI and the tests share one definition.
