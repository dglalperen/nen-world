# Development

How to work on Nen World: setup, the test layers, launch flags, adding content, and the asset pipeline. The methodology for AI-assisted development lives in `CLAUDE.md` and in the skills under `.claude/skills/`:

| Skill | Use |
|---|---|
| `game-tdd` | Test-driven game development: unit tests, playtest suites, the duel sim, clean criteria, disk hygiene |
| `feature` | One feature end to end: Nen rule → design → test → implement → visuals and sound → suite → review |
| `dev-round` | A round of parallel work: themes, briefs with contract-first file ownership, integration, commit |
| `hatsu-part` | Adding a carrier, property, effect or trigger |
| `visual-check` | Looking at the game through AutoTest screenshots |

## Setup

- **Godot:** 4.7.x, standard build, on `PATH` as `godot` (on macOS: `brew install --cask godot`, or symlink the app's binary).
- **First import:** `godot --headless --path . --import`. Run it again after adding or renaming any `class_name`.
- **Audio generators (optional):** Python 3 with NumPy, SciPy, soundfile, and FFmpeg on `PATH`.

## The three test layers

Pick the cheapest layer that can prove the behaviour, then check it shows in the real game.

| Layer | Proves | Speed |
|---|---|---|
| **Unit tests** (`tests/test_<area>.gd`) | Rules, numbers, state machines, save formats, net packing | Seconds, headless |
| **AutoTest suites** (`scripts/debug/suites/<name>.gd`) | Behaviour in the running game: input, physics, story flow, UI, visuals | Minutes, **opens a window**, takes screenshots |
| **Duel sim** (`scripts/hatsu/sim/duel_sim.gd`) | Hatsu balance | Minutes, headless |

### Unit tests

```sh
godot --headless --path . -s tests/test_damage_balance.gd
for t in tests/test_*.gd; do godot --headless --path . -s "$t" >/dev/null 2>&1 || echo "FAIL $t"; done
```

- Each file is a `SceneTree` script that prints `PASS` or `FAIL` per check and exits non-zero on failure.
- Wait one `process_frame` before touching autoloads, and set `Settings.autotest = true` so the player's saved files are never touched.
- **`-s` scripts compile before autoloads exist.** A class that names an autoload can't be preloaded from a `-s` main script. `load()` it inside `_initialize` instead, or mirror the constant (as `sim_duel.gd` does for `ComposedHatsu.CHARGE_COST`).

| Area | Test files |
|---|---|
| Nen | `test_aura_state`, `test_aura_flow`, `test_ryu_bias`, `test_ken_in_shu`, `test_nen_type`, `test_nen_progress`, `test_aura_fade` |
| Combat | `test_combat`, `test_combat_depth`, `test_damage_balance`, `test_guard_state`, `test_moveset`, `test_animation`, `test_low_targets` |
| Hatsu | `test_hatsu_body`, `test_hatsu_compose`, `test_hatsu_design`, `test_hatsu_effects`, `test_hatsu_round3`, `test_hatsu_tint`, `test_hatsu_combat`, `test_hatsu_knowledge`, `test_hatsu_range`, `test_builder_draft` |
| Opponents | `test_opponent`, `test_opponent_live`, `test_wanderers`, `test_challenge`, `test_partner_progress` |
| Island | `test_island_core`, `test_island_slips`, `test_island_world`, `test_island_rivals` |
| Net | `test_net`, `test_net_sync`, `test_net_session` |
| Story and world | `test_story_capstone`, `test_world_time` |
| UI and settings | `test_settings`, `test_controls`, `test_progress_ui`, `test_appearance` |

### AutoTest suites (scripted playtests)

```sh
OUT=$(mktemp -d)
godot --path . -- --autotest="$OUT" --suite=combat_moves,ryu_split
```

- **How a suite works:** it's a `RefCounted` with `func run(t) -> void` (it may await). It drives the real game through `AutoTest`'s helpers: `t.player`, `wait`, `wait_until`, `press_once`, `route`, `shot` (screenshot) and `log_line`. Its `PASS` and `FAIL` lines are the asserts.
- **Clean run:** a run is clean only with **no** `SCRIPT ERROR`, `FAIL`, `leaked`, `never freed` or `still in use` lines.
- **Order:** story suites depend on it. Run `onboarding` before `trials_*`, `opponent*`, `sparring` and `capstone`, in one process.
- **Net suites** run as two processes started together:

  ```sh
  godot --path . -- --autotest="$OUT/h" --suite=net_spar_host &
  godot --path . -- --autotest="$OUT/c" --suite=net_spar_client
  ```

  The pairs are `net_host`/`net_client`, `net_social_*` and `net_spar_*`. `net_quad` is one host plus three clients (`--quad=host` / `--quad=client`; the clients can run headless).
- **Write output to a fresh `mktemp -d`, never inside the repo.** Look at the screenshots, then delete the PNGs; old screenshots once filled 45 GB of disk. Kill leftover `godot` processes when you abandon a run.
- **Island suites:** `island_world`, `island_slips`, `island_ui`, `island_rivals` (shared helpers in `island_common.gd`) drive Fudajima end to end: the crossings, every slip source, the HUD and case panel, every working, win and death, rivals and ambushes. They run in one process in about 10 minutes.
- **The full set** (every suite, in batches) takes most of an hour and takes over the machine. Run it before a release or at the end of a round, not for small changes.

| Group | Suites |
|---|---|
| Movement and feel | `combat_feel`, `flow_smoke`, `controls` |
| Combat | `combat`, `combat_moves`, `sparring`, `ryu_split`, `anim_showcase` |
| Nen | `techniques`, `aura_look`, `gyo_hud`, `ken_in_shu`, `divination` |
| Hatsu | `hatsu_smoke`, `hatsu_body`, `hatsu_shape`, `hatsu_design`, `hatsu_builder`, `hatsu_builder_compose`, `hatsu_compose`, `hatsu_effects`, `hatsu_round3`, `carriers_btms`, `carriers_ec` |
| Story | `onboarding`, `trials_ryu_ko`, `trials_ken_in_shu`, `trials_hatsu_en`, `capstone`, `progression`, `training_spots` |
| Opponents | `opponent`, `opponent_hatsu`, `wanderers` |
| World | `world_land`, `world_vegetation`, `world_architecture`, `world_life` |
| Audio | `audio_nen`, `audio_hatsu`, `audio_world`. Master is muted, so these check what *would* play |
| UI | `settings_menu`, `creator`, `net_ui` |
| Net | `net_mirror` (one process), `net_host`/`net_client`, `net_social_*`, `net_spar_*`, `net_quad` |
| Performance | `perf_cpu`, `perf_gpu` |

### Smoke run

```sh
godot --headless --path . --quit-after 900
```

Loads the main scene headless for 900 frames. It catches parse errors, startup crashes and leaks without opening a window.

## Launch flags

Pass these after `--`:

| Flag | Effect |
|---|---|
| `--autotest=<dir>` | Run AutoTest, write logs and screenshots to `<dir>`, then quit |
| `--suite=a,b,c` | The suites to run (with `--autotest`) |
| `--no-gen-cache` | Don't use `user://gen_cache` (rebuild generated world data) |
| `--no-warmup` | Skip the shader and first-use warm-up |
| `--warmup-log` | Log what the warm-up compiles and how long it takes |
| `--no-world` | Skip `WorldSystems` (time, weather, water, life, world audio), to isolate a problem |
| `--audio-log` | Log the Nen, combat and Hatsu sounds played (on by default in `audio_*` suites) |

## Adding content

| What | Where and how |
|---|---|
| **A Nen rule** | In the pure-logic class (`AuraState`, `AuraFlow`, `NenProgress`…) with a unit test first. Then the visual and the sound that read it |
| **A combat move** | A `StrikeMove` plus its pose in `CombatPose`, wired in `StrikeSequencer`. Test in `test_moveset`, show in `combat_moves` / `anim_showcase` |
| **A Hatsu part** | See [hatsu.md](hatsu.md#adding-a-part) and the `hatsu-part` skill. Always check the duel sim |
| **An input** | `InputSetup` tables. Bump `LAYOUT` if a default changes. Add it to the Settings `CATALOG`, `ControlHints` and the Layout drawing |
| **A suite** | `scripts/debug/suites/<name>.gd`, copying the pattern of a nearby suite |
| **A save field** | Its owner's save and load, backwards compatible (old files must load). A unit test for the round trip |
| **A network field** | `NetSnapshot` / `NetHit` / `NetEffect` packing with a test in `test_net_sync`. Bump `FORMAT` and `Net.PROTOCOL` |
| **An effect or shader** | Built in code. Give it a Low path for `GraphicsQuality` and use `UiStyle` / `HatsuTint` colours. White smoke for the plain aura |

## Code conventions

- Typed GDScript, tabs, one `class_name` per system.
- `##` doc comments on every class and non-trivial function, explaining *why*.
- Pure logic in `RefCounted` classes with tests; nodes only present it.
- Build UI in code with `UiStyle`. Everything fades (`UiStyle.FADE_TIME`), nothing pops.
- Size UI in logical px. Read room from `get_viewport().get_visible_rect()`.
- **Original content only.** No canon names anywhere, tests and placeholders included.

### Engine gotchas

- Never set `Engine.time_scale` (and never to 0). Use `TimeScaleCoordinator`.
- Never name a `GPUParticles3D` before `add_child`: it leaks its process material shader.
- `is_equal_approx` has a 1e-5 floor. Snap tiny easing values to exactly 0.
- Story coroutines must await through the director, never a raw `process_frame`.
- Don't parent world-space helpers (trails, ribbons) under an animated model whose skins are being rebuilt. Add them to the current scene and free them on `_exit_tree`.

## Asset pipeline

### Audio (`tools/audio/`)

| Script | Builds |
|---|---|
| `gen_world.py <downloads> <project>` | Foley, ambience beds, UI clicks and music from the downloaded CC0 recordings (see the README credits) plus synthesis |
| `gen_nature.py <project>` | Waterfall, stream, rain, crickets, owls. Fully synthesised and seeded |
| `gen_hatsu.py [filter…]` | Every composed-Hatsu sound: carrier lifecycles, property layers, effect onsets and loops |
| `gen_nen.py [filter…]` | Nen and combat sounds. Needs the `synth` and `recipes_*` modules, which are **not in the repo yet** |
| `mix_hatsu.py [out.wav]` | Offline mix check: renders a three-fighter scene and measures peak and loudness levels |

Run them with `python -I`. Output goes straight into `assets/audio/`. Loop flags are set in the `.import` files and in code.

### Other tools

- `tools/measure_clip_speed.gd`: measures the ground speed each locomotion clip was authored at, to remove foot sliding (`godot --headless --path . -s tools/measure_clip_speed.gd`).

### Models and textures

- **Character:** the X Bot rig from Mixamo (`assets/characters/xbot/xbot.glb`). Everything addresses `mixamorig_*` bones.
- **Poly Haven (CC0):** textures and models under `assets/textures/` and `assets/models/`, each in a folder named by its Poly Haven id.
- **Generated in code:** keep new world geometry procedural where possible; large source meshes (Poly Haven trees run to hundreds of MB) are avoided.

## Git

- **Commits:** commit after each finished round or feature, with a message that says what changed for the player.
- **Ignored:** `.godot/` (the import cache) and export output, by `.gitignore`.
- **Remote:** `origin` is the public repository `github.com/dglalperen/nen-world`.
