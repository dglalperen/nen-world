# Nen World

An original third-person action game about **Nen**, the aura system from *Hunter × Hunter*, built in **Godot 4.7** (GDScript, Jolt physics, Forward+).

The aim is the most faithful Nen system we can build. Aura is a finite resource you hold, push, hide and shape. You learn it in an apprenticeship with a mentor, test it in sparring, and grow it into a Hatsu you compose yourself from parts. A Nen user who knows more fights better: they read the opponent's aura, hide their own and set things up, instead of just hitting harder.

> Nen World is a fan-inspired, non-commercial project. It borrows the *rules* of Nen, never the source's characters, names, places, art or story. Every character, ability and location here is original. It is not affiliated with or endorsed by the rights holders of *Hunter × Hunter*.

---

## Contents

- [Features](#features)
- [Getting started](#getting-started)
- [Controls (short)](#controls-short)
- [Project layout](#project-layout)
- [Documentation](#documentation)
- [Testing](#testing)
- [References and credits](#references-and-credits)

## Features

**The Nen system** ([docs/nen-system.md](docs/nen-system.md))
- **Aura simulation:**
  - The aura states are leak, Ten, Zetsu and Ren (plus Ken), and a dormant body has none.
  - Aura is a finite pool of AP (aura points). It regenerates, holding techniques costs upkeep, and running dry closes your nodes for a while.
- **The techniques move aura between body regions:**
  - Ryu shifts aura between regions, including an offence/defence split that two fighters can read off each other.
  - Ko puts all of it into the limb that strikes.
  - Gyo lets you see things hidden with In.
  - En spreads your aura into a sphere and senses everything inside it.
  - In hides your aura.
  - Shu coats an object you're holding.
- **The six types** sit on the affinity hexagon. Water divination reveals yours, and how you played the onboarding pushes it one way or another.
- **Growth in three qualities:** Quantity, Output and Control, trained through practice rather than a single level.

**Combat** ([docs/combat.md](docs/combat.md))
- **Every blow is a contest of aura densities:** the striking limb's aura against the aura on the spot it lands. The damage model is unit-tested.
- **Moves:**
  - Light strike strings, charged heavies and kicks, including an axe kick.
  - Grabs and throws, air strikes and stomps, dash-in strikes.
  - Juggles, wall splats and counter-hits.
- **Defence is a skill:** a well-timed guard parries, blocks wear the guard down, and a worn guard breaks.
- **Nen in a fight:**
  - Ko goes into any limb.
  - A Ren flare pushes back close attackers, and holding Ren gives armour.
  - The Ryu split is a mind game between attack and defence.
- **Feel:** procedural animation with foot IK, hit-stop, aura trails, lock-on and slow motion.

**Hatsu** ([docs/hatsu.md](docs/hatsu.md))
- **A classic technique per type:**
  - Surge (Enhancement)
  - Cling and Current (Transmutation)
  - Aura Shot (Emission)
  - Condensed Slab (Conjuration)
  - Puppet Line (Manipulation)
  - Foresight and Rewind (Specialization)
- **Composed Hatsu:** up to 3 moves, each built from:
  - a **carrier** (21, e.g. shot, beam, tether, field, puppet)
  - a **property** (8, e.g. elastic, edged, electric)
  - **effects** (15, e.g. bind, seal, drain, swap, mark)
  - a **trigger** (7, e.g. on press, charged, on hit, proximity)
- **A memory budget:** a Hatsu's parts must fit the user's memory capacity, and parts far from the user's type cost more.
- **Conditions and vows:** limits make a Hatsu stronger, and breaking a vow is punished.
- **A brush-and-ink builder** with 19 original presets ([full catalog](docs/hatsu-catalog.md)) and a place to try a draft. The first design is sealed with a calligraphy scroll.
- **Per-move mastery,** and a headless duel simulator for balance.
- **A Hatsu test range** in free training (F3): wear any preset at any mastery and test it on a strafing target, a guard post, a wall, props or Tsumugi, with live numbers.

**Story and world** ([docs/story-and-world.md](docs/story-and-world.md))
- **An apprenticeship with the mentor Oboro:**
  - You arrive, your nodes are awakened, and you learn Ten, Zetsu and Ren.
  - Divination reveals your type, then a Gyo trial follows.
  - After that come trials for every technique, and a graduation bout.
- **Free training mode:** everything unlocked from the start.
- **Opponents:**
  - Tsumugi, a sparring partner who fights with Nen.
  - Wandering Nen users, generated from a seed, each with their own Hatsu.
  - A **challenge board**: fight Tsumugi, five strong wanderers or Oboro at any level up to **Master**, with records and a debrief after every bout that tells you what beat you.
- **A living valley:**
  - Terrain and vegetation, and a training compound with a dojo.
  - Day and night, and weather.
  - Training spots (waterfall, boulders, candle shrine, meditation stone).
  - Secrets hidden with In.
- **Sound:** all audio is procedural or processed CC0 recordings, with a sparse music director.
- **Interface:** a character creator, a journal, and a settings menu with full rebinding. The UI is sized for Retina screens.

**Fudajima, the Isle of Slips** ([docs/island.md](docs/island.md))
- **An island apart**, reached by ferry: a town, a dark forest, a marsh and cliffs, and 20 register slips hidden across them. The first visitor to pocket the whole register wins the island.
- **Finding slips is Nen:** Gyo shows slips hidden with In, En finds buried ones, a Ko blow breaks seals, trials test Ren, Ryu, Shu and Hatsu, and conjured aura beasts carry the rest. Eight one-use workings travel, track, read and steal.
- **Real stakes:** loose slips dissolve unless pocketed, yielding loses them, and dying bars you from that island for good.
- **Three AI rival hunters** race you with their own temperaments, techniques and Hatsu.

**Multiplayer** ([docs/multiplayer.md](docs/multiplayer.md))
- **LAN or direct-address play** in a shared valley, up to 4 players by default (ENet, LAN discovery, reconnects).
- **Sparring between players:**
  - Hits are found on the attacker's machine and settled on the defender's, with lag compensation.
  - Hatsu designs, casts and effects are copied to every machine.
  - The host's world, dummies, Tsumugi and the wanderers are shared with everyone.

## Getting started

**Requirements**
- [Godot 4.7.x](https://godotengine.org/download), the standard build (not .NET). Developed with 4.7.2 on macOS (Apple Silicon, Metal).
- About 300 MB of disk for the repository and assets. Godot also builds a `.godot/` import cache on first open.

**Run**
```sh
git clone https://github.com/dglalperen/nen-world.git
cd nen-world
godot --path . --import     # first time: import assets (or just open the project in the editor)
godot --path .              # play
```
Or open `project.godot` in the Godot editor and press **F5**. The main scene is `scenes/sandbox.tscn`.

On the start screen, choose:
- **Apprenticeship:** the story, with techniques unlocked one by one.
- **Free training:** a sandbox with everything unlocked. Multiplayer is available from here.

Settings and rebinding live in the pause menu (**Esc** / **Menu**), which includes a *Layout* page that draws your current bindings.

## Controls (short)

Two layouts: keyboard + mouse, or a controller. Every combat and Nen input sits under the left hand or the triggers. The full table and the combinations are in [docs/controls.md](docs/controls.md).

| | Keyboard + mouse | Controller |
|---|---|---|
| Move / look | WASD / mouse | Left stick / right stick |
| Strike / heavy / kick | LMB / F (Mouse 4) / Q (Mouse 5) | X / RB / Y |
| Guard (parry by timing) | RMB | LT |
| Jump / step (hold: sprint) | Space / Shift | A / B |
| Lock on | MMB | R3 |
| Ten / Zetsu / Ren / Ko | T / C / R / X | L3 / hold d-pad right / RT / LB |
| Gyo / En | G / B | D-pad up / down |
| Cast Hatsu move 1 / 2 / 3 (last move) | 1 / 2 / 3 (V) | Hold d-pad left + X / Y / B (tap d-pad left) |
| Ryu split | Guard + mouse wheel | Guard + d-pad up / down |
| Ken / In / Shu | Guard + Ren / Zetsu / Ten | Guard + Ren / Zetsu / Ten |
| Journal / menu | Tab / Esc | View / Menu |

## Project layout

```
nen-world/
├── project.godot          engine config, autoloads, Jolt physics
├── scenes/                main scene (sandbox.tscn), the island (island.tscn) and the player scene; most nodes are built in code
├── scripts/
│   ├── core/              input layout, generation cache, shader warm-up
│   ├── nen/               AuraState, AuraFlow, NenController, aura visuals, Gyo/En/In/Ken/Shu, classic Hatsu
│   ├── combat/            strikes, DamageModel, GuardState, grapple, lock-on, time scale, hit feel
│   ├── hatsu/             HatsuDesign, vows, compose/ (carriers, effects, presets), ui/ (builder), sim/ (duel sim)
│   ├── player/  camera/  character/   controller, procedural pose, foot IK, camera, appearance and creator
│   ├── opponent/  wanderers/          Tsumugi's AI and Hatsu, the wandering Nen users
│   ├── story/             StoryDirector, lessons, trials, the mentor, graduation
│   ├── island/            Fudajima: rules, slips and cases, the Island autoload, world/, slips/, ui/, rivals/
│   ├── progression/       NenProgress and the Progress autoload
│   ├── world/             terrain, vegetation, architecture, time, weather, water, training spots, secrets
│   ├── net/               multiplayer (Net autoload, snapshots, PvP, Hatsu sync, shared world)
│   ├── audio/             Sfx autoload, Nen/combat/Hatsu/world sound, music
│   ├── settings/  ui/     settings and menu, HUD, journal, hints, UiStyle
│   └── debug/             AutoTest autoload and its scripted playtest suites
├── shaders/               aura, Hatsu, world and UI shaders
├── assets/                models, textures, HDRI, audio (see credits)
├── tests/                 headless unit tests (test_*.gd)
├── tools/                 offline asset generators (audio) and measuring tools
├── docs/                  project documentation
└── CLAUDE.md, .claude/    development methodology and AI-assistant skills
```

## Documentation

| Document | Contents |
|---|---|
| [docs/architecture.md](docs/architecture.md) | Engine setup, autoloads, how a frame flows, logic and presentation kept apart, save data, performance and Retina |
| [docs/nen-system.md](docs/nen-system.md) | Aura states, AP, stats and progression, AuraFlow (Ryu, Ko, Gyo, En, the split), Ken/In/Shu, types |
| [docs/combat.md](docs/combat.md) | Moveset, defence, Nen in a fight, the damage model, opponents and their AI |
| [docs/hatsu.md](docs/hatsu.md) | Classic techniques, composed Hatsu parts, capacity, vows, mastery, colours, the builder, the test range, the duel sim |
| [docs/hatsu-catalog.md](docs/hatsu-catalog.md) | **Every Hatsu in the game:** all 19 presets move by move (how to cast, what it does, the plan), Tsumugi's and Oboro's Hatsu, wanderers |
| [docs/story-and-world.md](docs/story-and-world.md) | The apprenticeship and trials, characters, the valley, time and weather, training spots, audio |
| [docs/island.md](docs/island.md) | Fudajima, the Isle of Slips: rules, the island, slip sources, beasts, workings, the case, AI rivals, the catalog |
| [docs/multiplayer.md](docs/multiplayer.md) | Sessions, the protocol, snapshots, PvP, Hatsu sync, the shared world |
| [docs/controls.md](docs/controls.md) | The full input layout for both devices, the combinations, rebinding |
| [docs/development.md](docs/development.md) | Workflow, tests and playtest suites, the duel sim, launch flags, adding content, asset pipeline |

Every class also carries `##` doc comments that explain *why* it works the way it does. They are the most detailed reference.

## Testing

```sh
godot --headless --path . -s tests/test_damage_balance.gd    # one unit test file (31 in tests/)
godot --headless --path . -s scripts/hatsu/sim/duel_sim.gd -- --random=40 --seeds=2   # Hatsu balance
godot --path . -- --autotest=$(mktemp -d) --suite=combat_moves                        # scripted playtest (opens a window)
```
See [docs/development.md](docs/development.md) for the suites, flags and conventions.

## References and credits

### Inspiration
- **Hunter × Hunter** by Yoshihiro Togashi: the rules of Nen (the four basic principles, the advanced techniques, the six types and the hexagon, conditions and vows). Only the *system* is used. Characters, abilities, names and story are not.
- Combat design draws on modern third-person action and fighting games in general: parry windows, guard meters, hit-confirms, juggles. It doesn't copy any one game.

### Engine and tools
- [Godot Engine 4.7](https://godotengine.org): [documentation](https://docs.godotengine.org/en/stable/), MIT licence
- [Jolt Physics](https://github.com/jrouwe/JoltPhysics): built into Godot, MIT licence
- Python 3 with [NumPy](https://numpy.org), [SciPy](https://scipy.org), [soundfile](https://github.com/bastibe/python-soundfile) and [FFmpeg](https://ffmpeg.org): the offline audio generators in `tools/audio/`
- Developed with [Claude Code](https://claude.com/claude-code). The methodology is in `CLAUDE.md` and `.claude/skills/`.

### 3D models and textures
- **Character rig:** "X Bot" from [Mixamo](https://www.mixamo.com) (Adobe), under Mixamo's terms of use. Bones are `mixamorig_*`. Outfits, hair and body shaping are procedural.
- **[Poly Haven](https://polyhaven.com), CC0:**
  - HDRI: [Kloofendal 38d Partly Cloudy (Pure Sky)](https://polyhaven.com/a/kloofendal_38d_partly_cloudy_puresky)
  - Ground textures: rocks_ground_02, rock_face_03, sparse_grass, forest_ground_04, snow_02
  - Architecture textures: brown_leather, bicolour_gravel, rock_surface, wood_planks_grey, japanese_stone_wall, lichen_rock, weathered_planks, hinoki_planks, rough_wood, tatami_mat, white_rough_plaster
  - Vegetation models: boulder_01, dandelion_01, dead_tree_trunk, fern_02, flower_empodium, namaqualand_stones_01, rock_07, rock_moss_set_01, rock_moss_set_02, shrub_02, shrub_03, shrub_04, shrub_sorrel_01, stone_01, tree_stump_01
  - Prop: wooden_bucket_01
  - Bark and twig textures from fir_tree_01 and pine_tree_01. The conifers themselves are built in code.
- Everything else is procedural in code or shaders: the terrain, conifers and broadleaf trees, grass, the compound's architecture and roofs, water, the aura and every Hatsu effect.

### Audio
Most sound is **synthesised** by the generators in `tools/audio/`:
- Nen and aura sounds, all combat sounds, and all Hatsu sounds
- Wind, insects, water, rain, night ambience, UI, and props and foley layers

**Recordings, processed** (recorded as CC0 when imported; check the source pages before any redistribution):
- **Kenney, *Impact Sounds*** ([kenney.nl](https://kenney.nl)), taken from the GitHub port *Boyquotes/kenney-impact-sounds-for-godot*: footsteps on grass, concrete, wood, carpet and snow, plus wood and soft impacts
- **Kenney, *50 RPG Sound Effects*** ([OpenGameArt](https://opengameart.org)): footsteps, cloth, creaks
- **artisticdude, *RPG Sound Pack*** (OpenGameArt): heavy cloth
- **TinyWorlds, *Forest Ambience*** (OpenGameArt): the forest bed
- **syncopika, *Bird chirping sounds*** (OpenGameArt): chirps
- **[Wikimedia Commons](https://commons.wikimedia.org):**
  - chaffinch song (Adam Clark)
  - Iberian chiffchaff (Sonothèque ADVL)
  - Roadside Hawk call (Nosferattus)

**Music:** "Self Discipline" by **Tsorthan Grove** (OpenGameArt, CC0).

### Licence
This repository doesn't yet include a licence file, so the code is all rights reserved by default. Third-party assets stay under their own licences, listed above.
